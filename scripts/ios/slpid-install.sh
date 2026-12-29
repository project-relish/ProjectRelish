#!/bin/bash
# Build the sensor daemon (relish-userland/ios/adsp/adspd.c, -DSLPI) with wland and adspd, which share its DSP lock, and put
# them on the phone, or show how the sensors started. On the Mac:
#   bash scripts/ios/slpid-install.sh PHONE_IP          build, test the motion code here, install; it runs from the next boot
#   bash scripts/ios/slpid-install.sh PHONE_IP --log    this boot's log: when each sensor came up, rates, compass state
# The running daemon is left alone: the sensor DSP can be started once a boot. Device motion needs relish60 or later.
set -euo pipefail
[ $# -ge 1 ] || { sed -n 2,6p "$0"; exit 2; }
R=$(cd "$(dirname "$0")/../../.." && pwd)
U=$R/relish-userland/ios
P="ssh -o LogLevel=ERROR -o HostName=$1 guac"
if [ "${2:-}" = "--log" ]; then
	$P 'n=$(grep -an "s since boot.*wland" /var/local/slpid.out | tail -1 | cut -d: -f1); tail -n +${n:-1} /var/local/slpid.out > /tmp/slpid.boot
		grep -aE "^daemon:|waiting for another|calibration:|PD FAILURE|ERR-FATAL|^hid:|listener: next2" /tmp/slpid.boot | head -40
		echo "config files read so far: $(grep -ac "^files:" /tmp/slpid.boot)"
		echo "== last minute"; grep -aE "sensors:|^motion:" /tmp/slpid.boot | tail -7; grep -a "^raise:" /tmp/slpid.boot | tail -10; uptime
		echo "== motion services"; sysctl kern.sweet_hid_motion_want kern.sweet_hid_motion_asked kern.sweet_hid_motion_mute
		echo "== power votes"; sysctl kern.sweet_rpmh_diag | head -8 | cut -c1-200; grep -aE "^vote .*-> [^0]" /tmp/slpid.boot | head -5
		echo "== Wi-Fi start"; L=$(grep -an "^wland up" /var/local/wland.out | tail -1 | cut -d: -f1); tail -n +${L:-1} /var/local/wland.out | grep -aE "^up: \+|waiting for another|priority ->|^wlan power:.*-> [^0]|^vote .*-> [^0]|tftp: read done|FW READY|\*\*\* joined|dhcp rx: ACK" | cut -c1-120 | head -20'
	exit 0
fi
W=$(mktemp -d /tmp/slpid.XXXXXX)
trap 'rm -rf "$W"' EXIT
cc -O2 -Wall -o "$W/fusion-test" "$U/adsp/fusion-test.c" -lm
"$W/fusion-test"
cc -O2 -Wall -o "$W/raise-test" "$U/adsp/raise-test.c" -lm
"$W/raise-test"
cd "$U"
xcrun --sdk iphoneos clang -arch arm64 -mios-version-min=16.0 -isysroot "$(xcrun --sdk iphoneos --show-sdk-path)" -O2 -Wall -Wextra \
	-Wno-unused-parameter -Wno-unused-function -DSLPI -Iwland -o "$W/slpid" \
	adsp/adspd.c adsp/edge.c wland/smem.c wland/qmi.c wland/pmem.c
F="xcrun --sdk iphoneos clang -arch arm64 -mios-version-min=16.0 -isysroot $(xcrun --sdk iphoneos --show-sdk-path) -O2 -Wall -Wextra -Wno-unused-parameter -Wno-unused-function"
$F -Iwland -o "$W/adspd" adsp/adspd.c adsp/edge.c wland/smem.c wland/qmi.c wland/pmem.c
(cd wland && $F -o "$W/wland" wland.c smem.c pmem.c glink.c link.c qmi.c rmtfs.c pdmapper.c tftp.c scm.c wlfw.c radio.c ipnet.c \
	bridge.c dms.c gnss.c mdm.c gps5g.c -framework IOKit -framework CoreFoundation)
codesign -f -s - "$W/slpid" "$W/adspd" "$W/wland"
echo "== built; installing on $1"
# all three or none: they share the DSP lock (wland/dsplock.h). The old ones stay as NAME.prev.
for b in wland adspd slpid; do
	$P "cat > /var/local/bin/$b.new && chmod 755 /var/local/bin/$b.new" < "$W/$b"
	want=$(cksum < "$W/$b"); got=$($P "cksum < /var/local/bin/$b.new" </dev/null)
	[ "$want" = "$got" ] || { echo "$b did not arrive whole ($got, not $want): nothing changed"; exit 1; }
done
$P 'cd /var/local/bin && for b in wland adspd slpid; do { [ ! -f $b ] || cp -p $b $b.prev; } && mv $b.new $b || exit 1; done; sync; ls -l wland adspd slpid' </dev/null
echo "== installed: it runs from the next boot"
