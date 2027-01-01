#!/bin/bash
# Fingerprint sensor, step 2: OnePlus's own library starts the sensor in iOS. On the Mac, the phone in iOS:
#   [FP_Y=2436] bash scripts/ios/fp-start.sh PHONE_IP [add|check|install] [FOLDER]		(FP_Y: the sensor's middle, panel pixels from the top)
# add (kernel relish137 or later): then a finger is added and looked for; a ring on the screen shows where, the lines marked >>> say what to do. The finger
# is kept by the sensor's program only, encrypted, under /var/local/fp; iOS does not know it yet. Set Auto-Lock to 5 minutes first, these touches do not count.
# check: first fingers that were never added (all must be refused), then the added one. It waits for Return before each half.
# install: only put the helper and its files on the phone (finger-install.sh does the rest). The tests borrow the sensor from the lock screen meanwhile.
# FOLDER (research/fingerprint/hotdogg) holds what comes from the phone's own Android and goes into no repo: hal.so (odm/lib64/libgf_hal_19861_G5_oplus.so),
# libdrmfs.so, librpmb.so, libqcbor.so, libkeymasterutils.so, libkeymasterdeviceutils.so (vendor/lib64),
# gatekeeper.so (vendor/lib64/hw/android.hardware.gatekeeper@1.0-impl-qti.so), persist/ (the folder data of the persist partition: the factory's calibration). The program for TrustZone is put on the
# phone by fp-probe.sh. The phone keeps copies in /var/local/fp; its real persist partition is not touched. No restart is needed between two runs.
set -euo pipefail
[ $# -ge 1 ] || { sed -n 2,13p "$0"; exit 2; }
S=$(cd "$(dirname "$0")" && pwd); top=$(cd "$S/../../.." && pwd); U=$top/relish-userland/ios/fp; ip=$1
mode=; case "${2:-}" in add|check|install) mode=$2; set -- "$1" "${3:-}";; esac
F=${2:-$top/ProjectRelish/research/fingerprint/hotdogg}
L="hal.so libdrmfs.so librpmb.so libqcbor.so libkeymasterutils.so libkeymasterdeviceutils.so gatekeeper.so"
for f in $L persist; do [ -e "$F/$f" ] || { echo "no $f in $F"; exit 1; }; done
W=$(mktemp -d /tmp/fpstart.XXXXXX); trap 'rm -rf "$W"' EXIT
p() { ssh -C -o LogLevel=ERROR -o ConnectTimeout=8 -o HostName="$ip" guac "PATH=\$PATH:/usr/sbin:/sbin; $1" 2> >(grep -v '^debug1:' >&2); }
xcrun --sdk iphoneos clang -arch arm64 -mios-version-min=16.0 -isysroot "$(xcrun --sdk iphoneos --show-sdk-path)" -O2 -Wall -Wextra -o "$W/relish-fpd" \
	"$U"/{relish-fpd.c,elf.c,bionic.c,bionic.S,qsee.c,sensor.c,tz.c,gk.c,touch.c,rpmb.c,serve.c}
codesign -f -s - -i org.relish.fpd --entitlements "$U/relish-fpd.plist" "$W/relish-fpd"
p true </dev/null || { echo "phone not reached at $ip"; exit 1; }
p 'ls /var/local/fp/image/gfp*.mdt >/dev/null 2>&1' </dev/null || { echo "first: bash scripts/ios/fp-probe.sh $ip"; exit 1; }
echo "== the library, the file service and a copy of the calibration go to the phone"
mkdir -p "$W/fp/root/mnt/vendor/persist/data"
for f in $L; do cp "$F/$f" "$W/fp/"; done; cp -R "$F/persist/." "$W/fp/root/mnt/vendor/persist/data/"
# the copy is made once: what the sensor's program changes in it later stays
p '[ -e /var/local/fp/root/mnt/vendor/persist/data/.copied ]' </dev/null && rm -rf "$W/fp/root" || : > "$W/fp/root/mnt/vendor/persist/data/.copied"
COPYFILE_DISABLE=1 tar -C "$W/fp" -cf - . | p 'tar --no-same-owner -xf - -C /var/local/fp && chmod 700 /var/local/fp'
for f in $L; do
	[ "$(cksum < "$F/$f")" = "$(p "cksum < /var/local/fp/$f" </dev/null)" ] || { echo "$f did not arrive whole"; exit 1; }
done
p 'cat > /var/local/bin/relish-fpd.new && chmod 755 /var/local/bin/relish-fpd.new && mv /var/local/bin/relish-fpd.new /var/local/bin/relish-fpd; sync' < "$W/relish-fpd"
[ "$mode" != install ] || { echo "the helper and its files are on the phone"; exit 0; }
# the lock screen's helper lets go of the sensor until we are done
p "touch /var/local/fp/hold; killall relish-fpd 2>/dev/null && sleep 4; true" </dev/null
trap 'p "rm -f /var/local/fp/hold" </dev/null; rm -rf "$W"' EXIT
O=$top/ProjectRelish/research/fingerprint/start-$(date +%m%d-%H%M).txt
[ -z "$mode" ] || p 'sysctl -n kern.sweet_fp' </dev/null || { echo "$mode needs a kernel with kern.sweet_fp (relish137)"; exit 1; }
echo "== the test"
if [ "$mode" = check ]; then
	# only what to do and what came of it on the screen; the file has all of it
	half() {
		p "/var/local/bin/relish-fpd -v /var/local/fp $1 ${FP_Y:-2436}; echo \"exit \$?\"" </dev/null 2>&1 | tee -a "$O" |
			grep --line-buffered -E '^(>>>|RESULT|    lift|CHECKED|NOT |CRASH|TOO LONG|FP END|no )' || true
	}
	printf '\nPART 1 of 2: 4 touches with fingers you did NOT add. Use your OTHER HAND. Do not use the added finger in this part.\nPress Return to begin. '
	read -r _; echo "(the sensor takes 5 seconds to start)"; half other
	printf '\nPART 2 of 2: 2 touches with the finger you ADDED.\nPress Return to begin. '
	read -r _; echo "(the sensor takes 5 seconds to start)"; half mine
else
# the file has all of it, the screen what matters
p "/var/local/bin/relish-fpd -v /var/local/fp $mode${mode:+ ${FP_Y:-2436}}; echo \"exit \$?\"" </dev/null 2>&1 | tee "$O" | grep --line-buffered -vE \
	'\] (enter|exit)$|carveout|errno = GF_SUCCESS|DUMP_OP|HalDump\]|request token|sem value|receive length|not exist$|exit\. err=GF_ERROR_OPEN_SEC|fts_open|gxfile|asked for the setting|no file /data|0x[0-9a-f]+, what|[cC]reate(Timer|Thread)|algo_check_config|test (statu|pc_p)|ioctl|retvalue=|load so\(|load group_id|Load finger|g_qsee_params|load_auth_token|mDumpCali|\] msg :' || true
fi
[ -z "$mode" ] || p 'sysctl -n kern.sweet_fp' </dev/null | tee -a "$O"
p 'dmesg | grep -aE "relish-fpd|AMFI.*fpd|SWEET (PANEL|TOUCH)|SWEET PMEM: smc" | tail -15' </dev/null | tee -a "$O"
echo "FP START DONE: ${O#"$top"/}"
