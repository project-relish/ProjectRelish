#!/bin/bash
# Build the iOS 27.2 (24B119, iPhone15,2) root image on macOS (hdiutil + bsdtar) or Linux (bsdtar + mkhfs.py; HFS+ only), from the
# tars and overlays in research/ios27.2 (NOTES.md "iOS 27.2 arm64e userland lowering"). Derived from
# tools/mkios26root-mac.sh, plus what was patched on the phone by hand for iOS 26 (NOTES 2026-11-13): launchd's
# Boot.fips task gets -N (tools/launchd-fips-noverify.py), job com.apple.fairplayd.H2 leaves launchd.plist, and the
# DriverKit cache overlay. Same layout as tools/mkiosroot.sh makes for iOS 16:
# case-sensitive journaled HFS+, OS volume at /, SystemOS cryptex at /private/preboot/Cryptexes/OS,
# AppOS at .../App, the shared cache and cryptex-only files hard-linked to their root paths.
#
#   tools/mkios27root-mac.sh [SIZE]        (SIZE default 30g)  -> research/ios27.2/ios27-root.cdr (raw)
#
# Environment (2026-11-29, for other boards; the defaults build guacamole's root as before):
#   IOS27_RESEARCH=DIR  the tars, overlays and extras/ (default ProjectRelish/research/ios27.2, as in the other scripts)
#   ROOT_NAME=NAME      output DIR/NAME.{sparseimage,cdr,simg} (default ios27-root)
#   EXTRAS_FW=DIR       the firmware tree instead of extras/fw (tools/hotdogg-extras.sh makes hotdogg's)
#   USERLAND_OUT=DIR    the built userland (default userland/out beside tools/)
#   NO_WIFI=1           do not stop when the phone's firmware is missing (scripts/ios/mkwlanfw.sh copies it from the phone)
#   METAL_BUNDLE=DIR    the NativeAdrenoMetal.bundle build (default relish-gpu's out/m5-plugin-ios27)
#   HANDMADE=TAR        a phone's by-hand state (var/..., System/...) laid over the image last
#   FS=apfs             2026-12-07: a case-sensitive APFS container instead of HFS+ -> NAME.apfs (the bare container,
#                       cut from the GPT image by tools/apfs-container-extract.py) for a root file on userdata
#   ROOTFILE_MAP=MAP    2026-12-28: the root goes into a file on userdata (/data/apple/apple.img; MAP is its apple.img.map, sweet-rootfile/rootfile.sh):
#                       the volume gets exactly the file's size, and NAME-userdata.simg is what fastboot writes to userdata, only inside that file.
#                       With HFS+ (the default) build the boot image with -iosroot hfsfile; with FS=apfs as before
# On Linux: needs python3, sudo and bsdtar (Debian: libarchive-tools), about 30 GB free beside the output, and curl. The programs only a Mac can build are
#   downloaded from our releases (scripts/fetch-prebuilt.sh), or USERLAND_OUT=DIR (scripts/linux/userland.sh makes the helpers, not the Relish app) and METAL_BUNDLE=DIR name your own. No driver and nothing is mounted.
#
# Needs sudo (ownership). Writes nothing to the phone.
set -euo pipefail
LINUX=0; TAR=tar; SHA="shasum -a 256"
if [ "$(uname -s)" = Linux ]; then
	LINUX=1; TAR='env LC_ALL=C.UTF-8 bsdtar'; SHA=sha256sum	# (sudo may drop LC_ALL)
	export LC_ALL=C.UTF-8           # names in the tars are UTF-8
	[ "${FS:-hfs}" = hfs ] || { echo "FS=apfs needs a Mac: Linux writes HFS+ only" >&2; exit 1; }
	for t in bsdtar python3 sudo ssh-keygen; do command -v $t >/dev/null || { echo "install $t first (bsdtar is in libarchive-tools)" >&2; exit 1; }; done
	if [ -z "${USERLAND_OUT:-}" ] || [ -z "${METAL_BUNDLE:-}" ]; then	# they are built on a Mac: the released ones
		pre=$(bash "$(cd "$(dirname "$0")" && pwd)/../fetch-prebuilt.sh") || exit 1
		USERLAND_OUT=${USERLAND_OUT:-$pre/userland}; METAL_BUNDLE=${METAL_BUNDLE:-$pre/NativeAdrenoMetal.bundle}
		echo "ready-made programs: $pre"
	fi
fi
absolute() { case "$1" in /*) echo "$1" ;; *) echo "$PWD/$1" ;; esac; }
for v in USERLAND_OUT METAL_BUNDLE EXTRAS_FW HANDMADE ROOTFILE_MAP; do [ -z "${!v:-}" ] || export $v="$(absolute "${!v}")"; done
TOOLS="$(cd "$(dirname "$0")" && pwd)"
# Relish's layout: the userland sources and the PAC lowering are in the sibling repos (the old one: beside tools/)
USRC=$TOOLS/../../../relish-userland/ios; [ -d "$USRC" ] || USRC=$TOOLS/../userland
PAC=$TOOLS/../../../relish-shim/tools/pac; [ -d "$PAC" ] || PAC=$TOOLS/pac
# the Relish app and sbkeep: a release has them; on a Mac they are built now when they are missing
O=${USERLAND_OUT:-$USRC/out}
if [ $LINUX = 0 ] && { [ ! -f "$O/Relish.app/Relish" ] || [ ! -f "$O/relish-settingsd" ] || [ ! -f "$O/sbkeep.dylib" ]; }; then
	bash "$TOOLS/app-install.sh" --build "$O"; bash "$TOOLS/sbkeep-install.sh" --build "$O"
fi
RES=${IOS27_RESEARCH:-$TOOLS/../../research/ios27.2}
[ -d "$RES" ] || { echo "no folder $RES: scripts/ios/ios27-source-tars.sh makes it (another place: IOS27_RESEARCH=DIR)" >&2; exit 1; }
cd "$RES"
NAME=${ROOT_NAME:-ios27-root}
# OUT_DIR=DIR (2026-12-07): put the images (sparseimage, .cdr / .apfs) there instead of next to the tars, e.g. on
# the external SSD when the internal disk is short of space.
if [ -n "${OUT_DIR:-}" ]; then
	mkdir -p "$OUT_DIR"
	NAME="$(cd "$OUT_DIR" && pwd)/$NAME"
fi
size=${1:-30g}
if [ -n "${ROOTFILE_MAP:-}" ]; then	# as large as the file on the phone
	size=$(python3 -c "import struct,sys; h = open(sys.argv[1], 'rb').read(64); assert h[:8] == b'SWRFEXT1', 'not a root file map'; print(struct.unpack_from('<Q', h, 32)[0])" "$ROOTFILE_MAP")
	echo "root file: $((size >> 20)) MiB"
	[ $LINUX = 1 ] || size=$((size / 512))b
fi
# The phone's own firmware: without it the root has no Wi-Fi (modem/, rmtfs/) and no graphics driver (gpu/), and nobody can hand it out. Asked before anything long starts (NO_WIFI=1: go on without asking).
fw_missing=()
for f in modem/modem.mdt modem/modem.b00 modem/wlanmdsp.mbn rmtfs/modemst1.img rmtfs/modemst2.img rmtfs/fsg.img gpu/a630_sqe.fw gpu/a640_gmu.bin gpu/a640_zap.mdt; do
	[ -s "${EXTRAS_FW:-$PWD/extras/fw}/$f" ] || fw_missing+=("$f")
done
if [ ${#fw_missing[@]} -gt 0 ]; then
	cat >&2 <<TXT

*** NO WI-FI OR NO GRAPHICS: this phone's firmware is missing in ${EXTRAS_FW:-$PWD/extras/fw}
    missing: ${fw_missing[*]}
    Without modem/ and rmtfs/: no Wi-Fi. Without gpu/: everything is drawn by the CPU, slowly and with faults.
    It is Qualcomm's and OnePlus's, so it is in no download: it is copied from your own phone.
    Start Android on the phone (rooted, or LineageOS and the like with Rooted debugging; USB debugging on), connect it by USB, and in another terminal:
        ${EXTRAS_FW:+EXTRAS_FW='$EXTRAS_FW' }${IOS27_RESEARCH:+IOS27_RESEARCH='$PWD' }bash '$TOOLS/mkwlanfw.sh'
    Use only the files of the phone this root is for. More: docs/hfs-roots.md
TXT
	if [ -n "${NO_WIFI:-}" ]; then echo "    NO_WIFI is set: going on without it" >&2
	elif ! { exec 3</dev/tty; } 2>/dev/null; then echo "    Nobody to ask here: stopped. NO_WIFI=1 goes on without it." >&2; exit 1
	else
		while :; do
			printf '\n[r] look again   [c] continue without it   [q] quit: ' >&2
			IFS= read -r a <&3 || a=q
			case "$a" in
			r | R)	left=(); for f in "${fw_missing[@]}"; do [ -s "${EXTRAS_FW:-$PWD/extras/fw}/$f" ] || left+=("$f"); done
				[ ${#left[@]} -gt 0 ] || { echo "found: going on" >&2; break; }
				echo "still missing: ${left[*]}" >&2 ;;
			c | C)	echo "going on WITHOUT this firmware" >&2; break ;;
			q | Q)	echo "stopped, nothing built" >&2; exit 1 ;;
			esac
		done
		exec 3<&-
	fi
fi
R=/tmp/ios27-root
for f in os-root.tar systemos-cryptex.tar appos-cryptex.tar overlay/os-root-lowered.tar \
	overlay/systemos-cryptex-lowered.tar overlay/appos-cryptex-lowered.tar overlay/dsc-lowered-0.tar \
	overlay/driverkit-dsc-lowered.tar; do
	[ -f "$f" ] || { echo "missing $PWD/$f" >&2; exit 1; }
done
[ ! -e "$NAME.sparseimage" ] || { echo "$PWD/$NAME.sparseimage exists: remove it first" >&2; exit 1; }

if [ $LINUX = 1 ]; then
	[ ! -e "$NAME.cdr" ] || { echo "$NAME.cdr exists: remove it first" >&2; exit 1; }
	R=$(mktemp -d "$(dirname "$(absolute "$NAME")")/ios27-root.XXXXXX")	# a plain folder; mkhfs.py makes the volume from it
	sudo chown 0:0 "$R"; sudo chmod 0755 "$R"
elif [ "${FS:-hfs}" = apfs ]; then
	hdiutil create -size "$size" -type SPARSE -fs "Case-sensitive APFS" -volname iOSRoot27 "$NAME"
else
	hdiutil create -size "$size" -type SPARSE -fs "Case-sensitive Journaled HFS+" -layout NONE -volname iOSRoot27 "$NAME"
fi
if [ $LINUX = 0 ]; then
	hdiutil attach -owners on -nobrowse -mountpoint "$R" "$NAME.sparseimage"
	trap 'hdiutil detach "$R" >/dev/null 2>&1 || true' EXIT
fi

# 2026-12-07: TARX extracts without macOS metadata. The regenerated source tars carry the UF_COMPRESSED file flag
# of the IPSW's compressed files, and macOS tar -p then wrote them compressed (decmpfs) into the image; the iOS kernel
# has no decompressor kexts, so every compressed file failed to open with EINVAL (/etc/master.passwd: every
# xpcproxy exited 78). The tars hold the full file data, so plain files are written instead.
TARX="--no-mac-metadata --no-xattrs --no-fflags"
x() {	# extract tar $1 into $2 as root, keeping owners and modes, without macOS AppleDouble files
	echo "extract $1 -> ${2#"$R"}/"
	sudo mkdir -p "$2"
	sudo $TAR -xpf "$1" -C "$2" $TARX --exclude '._*' --exclude './._*'
}
x os-root.tar "$R"
x overlay/os-root-lowered.tar "$R"
x systemos-cryptex.tar "$R/private/preboot/Cryptexes/OS"
x overlay/systemos-cryptex-lowered.tar "$R/private/preboot/Cryptexes/OS"
x overlay/driverkit-dsc-lowered.tar "$R/private/preboot/Cryptexes/OS"
for t in overlay/dsc-lowered-*.tar; do x "$t" "$R/private/preboot/Cryptexes/OS"; done
x appos-cryptex.tar "$R/private/preboot/Cryptexes/App"
x overlay/appos-cryptex-lowered.tar "$R/private/preboot/Cryptexes/App"

# Shared cache where dyld looks without cryptex mounts: hard links (no extra space).
dsc=private/preboot/Cryptexes/OS/System/Library/Caches/com.apple.dyld
# the 24 MHz clock read without a kernel trap (sound needs 24 MHz); safe with any kernel
sudo python3 "$TOOLS/tb24-patch.py" "$R/$dsc/dyld_shared_cache_arm64e.42"
sudo mkdir -p "$R/System/Library/Caches/com.apple.dyld"
for f in "$R/$dsc"/*; do
	sudo ln -f "$f" "$R/System/Library/Caches/com.apple.dyld/${f##*/}"
done
# Cryptex files with no counterpart in the OS root: hard-linked (symlinks copied) to their root paths.
for c in OS App; do
	(cd "$R/private/preboot/Cryptexes/$c" && sudo find . ! -type d ! -path './System/Library/Caches/com.apple.dyld/*') |
	while IFS= read -r f; do
		f=${f#./}
		if ! sudo test -e "$R/$f" && ! sudo test -L "$R/$f"; then
			sudo mkdir -p "$R/$(dirname "$f")"
			src="$R/private/preboot/Cryptexes/$c/$f"
			if sudo test -L "$src"; then sudo cp -P "$src" "$R/$f"; else sudo ln "$src" "$R/$f"; fi
		fi
	done
done

# Removable system apps (Safari, Camera, Photos, ...): 27.2's installd stages them through MIStagingManager, which
# refuses any volume that is not APFS ("Expected install path file:///private/var/ to be located on an APFS formatted
# volume; got hfs", mobile_installation_helper.log, 2026-11-14) and the staged copies are then discarded. Put them in
# /Applications instead: LaunchServices registers /Applications apps as system apps, no installd involved.
st="$R/private/var/staged_system_apps"
if sudo test -d "$st"; then
	n=0
	for a in $(cd "$st" && sudo find . -maxdepth 1 -name '*.app' | sed 's#^\./##'); do
		if sudo test -e "$R/Applications/$a"; then
			echo "staged app $a: /Applications/$a exists, left in place"
		else
			sudo mv "$st/$a" "$R/Applications/$a"; n=$((n + 1))
		fi
	done
	echo "staged system apps moved to /Applications: $n"
fi

# launchd: Boot.fips -N (lowered corecrypto fails cc_fips_test's integrity HMAC; POST tests still run).
sudo python3 "$TOOLS/launchd-fips-noverify.py" "$R/sbin/launchd" /tmp/ios27-launchd.new --no-reboot-task sysstatuscheck
sudo sh -c 'cat /tmp/ios27-launchd.new > "$1"' _ "$R/sbin/launchd"	# keeps owner, mode, hard links
sudo rm -f /tmp/ios27-launchd.new
# BlueTool: alias the BCM4357B1/USI legacy row (whose HCD is built into BlueTool) to D73's ProductHash, so the
# btbridge-emulated BCM4357B1 finds a row. Without it: "HCD file corrupt!", then "no firmware for this platform",
# and Bluetooth restarts forever. Page hashes are refreshed by the script; the signature and entitlements stay.
sudo python3 "$TOOLS/patch-bluetool27-profile.py" "$R/usr/sbin/BlueTool" /tmp/ios27-BlueTool.new
sudo sh -c 'cat /tmp/ios27-BlueTool.new > "$1"' _ "$R/usr/sbin/BlueTool"	# keeps owner, mode, hard links
sudo rm -f /tmp/ios27-BlueTool.new
# powerd: this phone has no Apple battery authentication; take powerd's own "not supported" path (legacy devices
# without auth) instead of waiting forever for an auth service, which left Settings' Battery Health spinning.
# One branch (tools/patch-powerd-battauth.py); page hashes refreshed, signature and entitlements stay. 2026-11-26.
PD="$R/System/Library/CoreServices/powerd.bundle/powerd"
sudo python3 "$TOOLS/patch-powerd-battauth.py" "$PD" /tmp/ios27-powerd.new
sudo sh -c 'cat /tmp/ios27-powerd.new > "$1"' _ "$PD"	# keeps owner, mode, hard links
sudo rm -f /tmp/ios27-powerd.new
# Settings' Battery pane asks the same battery-auth question and shows an auth spinner forever; same treatment
# (tools/patch-bui-battauth.py: its two MGGetBoolAnswer calls answer false). 2026-11-27.
BUI="$R/System/Library/PreferenceBundles/BatteryUsageUI.bundle/BatteryUsageUI"
sudo python3 "$TOOLS/patch-bui-battauth.py" "$BUI" /tmp/ios27-BUI.new
sudo sh -c 'cat /tmp/ios27-BUI.new > "$1"' _ "$BUI"	# keeps owner, mode, hard links
sudo rm -f /tmp/ios27-BUI.new
# wifid (WiFiPolicy is built in): its auto-join RSSI threshold for this phone is above any real signal, so a known
# network at -47 dBm was refused ("Below minimum RSSI threshold") and Wi-Fi never joined by itself. One branch
# (tools/patch-wifid-ajrssi.py: b.lt -> nop); the scan's own -80 dBm minimum still applies. 2026-11-27.
WD="$R/usr/sbin/wifid"
sudo python3 "$TOOLS/patch-wifid-ajrssi.py" "$WD" /tmp/ios27-wifid.new
sudo sh -c 'cat /tmp/ios27-wifid.new > "$1"' _ "$WD"	# keeps owner, mode, hard links
sudo rm -f /tmp/ios27-wifid.new
# launchd.plist: no FairPlay here; com.apple.fairplayd.H2 exits -42306 and KeepAlive restarts it forever.
# 2026-11-19: com.apple.cameracaptured goes too: the synthetic camera kept restarting it (about 400 MB of GPU pool,
# then a jetsam kill, every few seconds), which resprung SpringBoard when leaving a game. backboardd gets
# MallocDeferredReclaim=1 MallocLargeCache=1: its frame buffers no longer go back to the kernel (madvise) every frame.
sudo python3 - "$R/System/Library/xpc/launchd.plist" <<'PYEOF'
import plistlib, sys
p = sys.argv[1]
d = plistlib.load(open(p, 'rb'))
# 2026-11-20: com.apple.PerfPowerServices too: it loops forever over SMC keys (no AppleSMC here), a core at 100 %.
gone = [k for k, j in d['LaunchDaemons'].items() if j.get('Label') in ('com.apple.fairplayd.H2', 'com.apple.cameracaptured',
                                                                   'com.apple.PerfPowerServices')]
for k in gone:
    del d['LaunchDaemons'][k]
for j in d['LaunchDaemons'].values():
    if j.get('Label') == 'com.apple.backboardd':
        j.setdefault('EnvironmentVariables', {}).update(MallocDeferredReclaim='1', MallocLargeCache='1')
data = plistlib.dumps(d, fmt=plistlib.FMT_BINARY)
with open(p, 'r+b') as f:	# rewrite in place: owner and mode stay
    f.write(data)
    f.truncate()
print('launchd.plist: removed', gone)
PYEOF

# 2026-11-20: files the old phone root was given by hand (boxes, SSH), all kept in tools/ios27root/:
#  - no Setup: purplebuddy + purplebuddy.notbackedup (SetupDone, SetupFinishedAllSteps, ForceNoBuddy, UserChoseLanguage,
#    SetupVersion/TVSetupVersion 99, every "<Pane>Presented" key in 27.2's Setup binary);
#  - CoreAnimation: no deep / compressed framebuffers (else backboardd makes '&BGA' surfaces and colours go wrong,
#    NOTES 2026-11-14 18:15): com.apple.backboardd (backboardd runs as mobile) and .GlobalPreferences, + en-US;
#  - Wi-Fi: SystemConfiguration preferences.plist with a Wi-Fi service on en0 in set "Automatic" (27.2 does not create
#    one; without it configd never configures en0 and there is no IP, NOTES 2026-11-14 20:45);
#  - GPU: NativeAdrenoMetal.primelist (the 310 .metallibs to prime; else backboardd walks the whole disk, 2026-11-17).
F="$TOOLS/ios27root"
pref="$R/private/var/mobile/Library/Preferences"
sudo install -d -o 501 -g 501 -m 0755 "$pref"
for f in com.apple.purplebuddy.plist com.apple.purplebuddy.notbackedup.plist com.apple.backboardd.plist .GlobalPreferences.plist; do
	sudo install -o 501 -g 501 -m 0600 "$F/$f" "$pref/$f"
done
echo "Setup skipped: purplebuddy prefs installed; CoreAnimation framebuffer prefs installed"
sc="$R/private/var/preferences/SystemConfiguration"
sudo install -d -o 0 -g 0 -m 0755 "$sc"
sudo install -o 0 -g 0 -m 0644 "$F/preferences.plist" "$sc/preferences.plist"
echo "Wi-Fi: network service for en0 installed"
sudo install -o 0 -g 0 -m 0644 "$F/NativeAdrenoMetal.primelist" "$R/System/Library/Extensions/NativeAdrenoMetal.primelist"
echo "GPU: shader priming list installed"

# Network extras (all optional; local files only, never in git: research/ is ignored).
#   research/ios27.2/extras/bootstrap-ssh-iphoneos-arm64.tar.zst   Procursus rootless bootstrap with OpenSSH
#       (https://apt.procurs.us/bootstraps/1900/) -> /var/jb; host keys made here; launchd job com.sweet.sshd
#   research/ios27.2/extras/ssh_host_keys/                         sshd host keys, reused by every root (made on first build)
#   research/ios27.2/extras/authorized_keys                         -> /var/root/.ssh and /var/mobile/.ssh
#   research/ios27.2/extras/fw/{modem,rmtfs}/...                    -> /var/local/fw (userland/wland/README.md)
#   research/ios27.2/extras/wlan.conf (ssid=, psk=)                 -> /var/local/wlan.conf (0600)
#   research/ios27.2/extras/fw/gpu/*                                -> /usr/standalone/firmware/sweet
#   research/ios27.2/extras/fw/modem-all/adsp.*                     -> /var/local/fw/adsp
#   research/ios27.2/extras/fw/tfa98xx.cnt                          -> /var/local/fw/tfa98xx.cnt
#   userland/out/wland, userland/out/netsvc                         -> /var/local/bin; launchd job com.sweet.wland
#   userland/out/sweet-displayd                                      -> /var/local/bin; launchd job com.sweet.displayd
#   userland/out/sweet-gnssfeed                                      -> /var/local/bin; launchd job com.sweet.gnssfeed
#   userland/out/rebootbl                                            -> /var/local/bin + /var/jb/usr/bin link (no job)
#   userland/out/sweet-bars                                          -> /var/local/bin; launchd job com.sweet.bars
#   userland/out/HakiosAudio.driver                                  -> system HAL plugin; ADSP job only if TFA container exists
X="$PWD/extras"
XF=${EXTRAS_FW:-$X/fw}
U=${USERLAND_OUT:-$USRC/out}
echo "firmware tree: $XF; userland: $U"
jobs=()
if [ -d "$XF/gpu" ]; then
	sudo install -d -m 0755 "$R/usr/standalone/firmware/sweet"
	sudo cp -R "$XF/gpu/." "$R/usr/standalone/firmware/sweet/"
	sudo chown -R 0:0 "$R/usr/standalone/firmware/sweet"
	sudo find "$R/usr/standalone/firmware/sweet" -type f -exec chmod 0644 {} \;
	echo "GPU firmware: $(cd "$XF/gpu" && find . -type f | wc -l | tr -d ' ') files -> /usr/standalone/firmware/sweet"
fi
bs="$X/bootstrap-ssh-iphoneos-arm64.tar.zst"
if [ -f "$bs" ]; then
	echo "extract $bs -> /private/var/jb"
	# rootless entries are ./var/jb/...; /var is a symlink on the image, so rewrite to ./private/var/...
	sudo $TAR -xpf "$bs" -C "$R" $TARX -s '#^\./var/#./private/var/#' -s '#^var/#private/var/#' --exclude '._*'
	sudo test -x "$R/private/var/jb/usr/sbin/sshd" || { echo "bootstrap: no /var/jb/usr/sbin/sshd" >&2; exit 1; }
	sudo mkdir -p "$R/private/var/jb/etc/ssh"
	# 2026-11-20: the same host keys in every root (kept in the git-ignored research/ios27.2/extras/ssh_host_keys/),
	# so a reflash no longer trips "REMOTE HOST IDENTIFICATION HAS CHANGED" on the Mac. Made once, then reused.
	hk="$X/ssh_host_keys"
	if ls "$hk"/ssh_host_*_key >/dev/null 2>&1; then
		sudo cp "$hk"/ssh_host_* "$R/private/var/jb/etc/ssh/"
		echo "ssh host keys: reused from $hk"
	else
		sudo ssh-keygen -A -f "$R/private/var/jb"
		mkdir -p "$hk"
		sudo cp "$R/private/var/jb/etc/ssh/"ssh_host_* "$hk/"
		sudo chown "$(id -u):$(id -g)" "$hk"/ssh_host_*
		chmod 0600 "$hk"/ssh_host_*_key
		echo "ssh host keys: made and saved to $hk"
	fi
	sudo chown 0:0 "$R/private/var/jb/etc/ssh/"ssh_host_*
	sudo chmod 0600 "$R/private/var/jb/etc/ssh/"ssh_host_*_key
	sudo chmod 0644 "$R/private/var/jb/etc/ssh/"ssh_host_*.pub
	# Procursus ships root locked ("!"); give root the same password as mobile ("alpine") so ssh root@ works.
	mp="$R/private/var/jb/etc/master.passwd"
	mh=$(sudo awk -F: '$1=="mobile"{print $2}' "$mp")
	[ -n "$mh" ] && sudo awk -F: -v OFS=: -v h="$mh" '$1=="root" && $2=="!"{$2=h}1' "$mp" | sudo tee "$mp.new" >/dev/null &&
		sudo chmod 0600 "$mp.new" && sudo mv "$mp.new" "$mp" && echo "root password set (alpine)"
	# login shells in /etc/master.passwd are /bin/sh etc., which iOS does not ship
	for sh in sh bash zsh; do
		if ! sudo test -e "$R/bin/$sh" && ! sudo test -L "$R/bin/$sh"; then
			for t in "/var/jb/bin/$sh" "/var/jb/usr/bin/$sh"; do
				if sudo test -e "$R/private$t" || sudo test -L "$R/private$t"; then
					sudo ln -s "$t" "$R/bin/$sh"; echo "/bin/$sh -> $t"; break
				fi
			done
		fi
	done
	if [ -f "$X/authorized_keys" ]; then
		# Procursus rootless has its own /var/jb/etc/master.passwd: homes /var/jb/var/root and /var/jb/var/mobile
		# (root's password is locked "!", mobile's is "alpine"). Keys go there; the system homes too, harmless.
		for h in root:0:0 mobile:501:501; do
			IFS=: read -r who uid gid <<<"$h"
			for home in "$R/private/var/jb/var/$who" "$R/private/var/$who"; do
				sudo install -d -o "$uid" -g "$gid" -m 0755 "$home"
				sudo install -d -o "$uid" -g "$gid" -m 0700 "$home/.ssh"
				sudo install -o "$uid" -g "$gid" -m 0600 "$X/authorized_keys" "$home/.ssh/authorized_keys"
			done
		done
		echo "authorized_keys installed for root and mobile (/var/jb/var/* and /var/*)"
	fi
	jobs+=(sshd pwdmkdb)
fi
if [ -f "$U/wland" ] && [ -f "$U/netsvc" ]; then
	sudo install -d -m 0755 "$R/private/var/local/bin"
	sudo install -m 0755 "$U/wland" "$U/netsvc" "$R/private/var/local/bin/"
	if [ -d "$XF" ]; then
		sudo mkdir -p "$R/private/var/local/fw"
		sudo cp -R "$XF/." "$R/private/var/local/fw/"
		sudo chown -R 0:0 "$R/private/var/local/fw"
		echo "firmware: $(cd "$XF" && find . -type f | wc -l | tr -d ' ') files -> /var/local/fw"
	else
		echo "WARNING: no extras/fw: wland cannot boot the modem" >&2
	fi
	if [ -f "$X/wlan.conf" ]; then
		sudo install -o 0 -g 0 -m 0600 "$X/wlan.conf" "$R/private/var/local/wlan.conf"
	fi
	jobs+=(wland)
fi
if [ -f "$U/sweet-displayd" ]; then
	sudo install -d -m 0755 "$R/private/var/local/bin"
	sudo install -m 0755 "$U/sweet-displayd" "$R/private/var/local/bin/sweet-displayd"
	jobs+=(displayd)
	echo "sweet-displayd: installed signed userland daemon"
fi
# 2026-11-29: rebootbl (userland/jb/rebootbl.c: PMIC restart reason "bootloader", then reboot) in /var/local/bin,
# and on the shell's PATH through /var/jb/usr/bin, so `rebootbl` (or `ssh guac rebootbl`) lands in fastboot.
if [ -f "$U/rebootbl" ]; then
	sudo install -d -m 0755 "$R/private/var/local/bin" "$R/private/var/jb/usr/bin"
	sudo install -m 0755 "$U/rebootbl" "$R/private/var/local/bin/rebootbl"
	sudo ln -sf /var/local/bin/rebootbl "$R/private/var/jb/usr/bin/rebootbl"
	echo "rebootbl: installed, linked into /var/jb/usr/bin"
fi
if [ -f "$U/sweet-gnssfeed" ]; then
	sudo install -d -m 0755 "$R/private/var/local/bin"
	sudo install -m 0755 "$U/sweet-gnssfeed" "$R/private/var/local/bin/sweet-gnssfeed"
	jobs+=(gnssfeed)
	echo "sweet-gnssfeed: installed; boot job enabled (GPS needs /var/local/gnss.on, see userland/wland/gnss.c)"
fi
if [ -f "$U/sweet-bars" ]; then
	sudo install -d -m 0755 "$R/private/var/local/bin"
	sudo install -m 0755 "$U/sweet-bars" "$R/private/var/local/bin/sweet-bars"
	jobs+=(bars)
	echo "sweet-bars: installed; boot job enabled (bars from /var/local/bars.conf)"
fi
if [ -d "$U/HakiosAudio.driver" ]; then
	plugin="$R/System/Library/Audio/Plug-Ins/HAL/HakiosAudio.driver"
	sudo install -d -m 0755 "$plugin"
	sudo cp -R "$U/HakiosAudio.driver/." "$plugin/"
	sudo chown -R 0:0 "$plugin"
	echo "HakiosAudio.driver: installed HAL plugin"
fi
if [ -f "$U/adspd" ] && [ -f "$U/tfa" ] && [ -f "$XF/modem-all/adsp.mdt" ]; then
	local="$R/private/var/local"
	sudo install -d -m 0755 "$local/bin" "$local/fw/adsp"
	sudo install -m 0755 "$U/adspd" "$U/tfa" "$local/bin/"
	for f in "$XF"/modem-all/adsp.*; do
		[ -f "$f" ] && sudo install -o 0 -g 0 -m 0644 "$f" "$local/fw/adsp/"
	done
	if [ -f "$XF/modem-all/adspr.jsn" ]; then
		sudo install -o 0 -g 0 -m 0644 "$XF/modem-all/adspr.jsn" "$local/fw/adsp/"
	fi
	if [ -f "$XF/modem-all/adspua.jsn" ]; then
		sudo install -o 0 -g 0 -m 0644 "$XF/modem-all/adspua.jsn" "$local/fw/adsp/"
	fi
	sudo install -m 0644 "$USRC/adsp/adspd.boot" "$local/adspd.boot"
	if [ -f "$XF/tfa98xx.cnt" ]; then
		sudo install -o 0 -g 0 -m 0644 "$XF/tfa98xx.cnt" "$local/fw/tfa98xx.cnt"
		jobs+=(adspd)
		echo "ADSP speaker stack: installed; boot job enabled"
	else
		echo "ADSP speaker stack: binaries/firmware staged; no boot job (extras/fw/tfa98xx.cnt missing)"
	fi
fi
# 2026-11-20: everything the old phone root had by hand goes into the image (a fresh 80g root came up without the
# GPU driver, Bluetooth, the switch files and the debugging tools).
# GPU: the NativeAdrenoMetal bundle (newest build: METAL_BUNDLE, default relish-gpu's last iOS 27 build) + .publish.
MB=${METAL_BUNDLE:-$TOOLS/../../../relish-gpu/out/m5-plugin-ios27/NativeAdrenoMetal.bundle}
if [ -f "$MB/NativeAdrenoMetal" ] && [ -f "$MB/librelish_nmb.dylib" ]; then
	ext="$R/System/Library/Extensions"
	sudo rm -rf "$ext/NativeAdrenoMetal.bundle"
	sudo cp -R "$MB" "$ext/NativeAdrenoMetal.bundle"
	sudo chown -R 0:0 "$ext/NativeAdrenoMetal.bundle"
	sudo find "$ext/NativeAdrenoMetal.bundle" -type d -exec chmod 0755 {} \;
	sudo find "$ext/NativeAdrenoMetal.bundle" -type f -exec chmod 0644 {} \;
	sudo chmod 0755 "$ext/NativeAdrenoMetal.bundle/NativeAdrenoMetal" "$ext/NativeAdrenoMetal.bundle/"*.dylib
	# (its PAC instructions are lowered by its own build: relish-gpu build-m5-plugin.sh)
	sudo install -o 0 -g 0 -m 0644 /dev/null "$ext/NativeAdrenoMetal.publish"
	echo "GPU: NativeAdrenoMetal.bundle from $MB ($($SHA "$MB/NativeAdrenoMetal" | cut -c1-16))"
	[ ! -f "$ext/NativeAdrenoMetal.bundle/relish-air-warm" ] || sudo chmod 0755 "$ext/NativeAdrenoMetal.bundle/relish-air-warm"
	# the shared shader cache, and the log every process may write
	sudo install -d -m 0755 "$R/private/var/local"
	C="$R/private/var/local/relish-shader-cache/mesa_shader_cache"
	sudo install -d -m 1777 "$R/private/var/local/relish-shader-cache" "$C" "$R/private/var/local/relish-shader-cache/nir"
	for a in 0 1 2 3 4 5 6 7 8 9 a b c d e f; do for b in 0 1 2 3 4 5 6 7 8 9 a b c d e f; do sudo install -d -m 1777 "$C/$a$b"; done; done
	sudo install -o 0 -g 0 -m 0666 /dev/null "$C/index"
	sudo install -o 0 -g 0 -m 0666 /dev/null "$R/private/var/local/relish-metal.log"
	# the crash guard's counters (relish-gpu tools/m5/relish_plugin.c; SpringBoard runs as mobile and cannot create its own)
	for g in backboardd SpringBoard; do sudo install -o 0 -g 0 -m 0666 /dev/null "$R/private/var/local/relish-metal-guard-$g"; done
else
	echo "ERROR: no NativeAdrenoMetal bundle at $MB (set METAL_BUNDLE): the root would have no GPU" >&2; exit 1
fi
# Switch files the phone had (read at process start): rs-atcall = backboardd encodes at the call (kept 2026-11-20),
# rotate-flip = landscape framebuffer orientation (2026-11-19).
sudo install -d -m 0755 "$R/private/var/local"
for f in sweet-rs-atcall sweet-rotate-flip; do sudo install -o 0 -g 0 -m 0644 /dev/null "$R/private/var/local/$f"; done
# Bluetooth: btbridge (UART <-> bluetoothd), started at boot, retried until wland has the rails up.
# OpenGL ES on ANGLE (userland/out/angle): /usr/lib/libsweet-gl.dylib, libsweet-glapp.dylib (tools/angle-app.sh adds it to an
# app) and ANGLE's libGLESv2/libEGL in /usr/lib/angle. Without them a game patched with angle-app.sh can't start.
if [ -f "$U/angle/libsweet-glapp.dylib" ]; then
	sudo mkdir -p "$R/usr/lib/angle"
	sudo install -m 0755 "$U/angle/libsweet-gl.dylib" "$U/angle/libsweet-glapp.dylib" "$R/usr/lib/"
	sudo install -m 0755 "$U/angle/libGLESv2.dylib" "$U/angle/libEGL.dylib" "$R/usr/lib/angle/"
	echo "OpenGL ES (ANGLE) libraries -> /usr/lib"
fi
# Balatro's App Store receipt refresh answered as cancelled, without the Apple Account sheet (userland/jb/skquiet.m): add it
# to an app with EXTRA_DYLIBS=/usr/lib/libsweet-skquiet.dylib tools/angle-app.sh
[ -f "$U/libsweet-skquiet.dylib" ] && sudo install -m 0755 "$U/libsweet-skquiet.dylib" "$R/usr/lib/" && echo "skquiet -> /usr/lib"
if [ -f "$U/btbridge" ]; then
	sudo install -d -m 0755 "$R/private/var/local/bin"
	sudo install -m 0755 "$U/btbridge" "$R/private/var/local/bin/btbridge"
	jobs+=(btbridge)
	echo "btbridge: installed; boot job enabled"
else
	echo "ERROR: no userland/out/btbridge (sh userland/build.sh): the root would have no Bluetooth" >&2; exit 1
fi
# Tools and helper jobs: spinwatch (restarts locationd and ResolverService when they spin a core), bootlog (first 4 min of oslog per boot),
# tsample / ptop / oslog for debugging.
sudo install -d -m 0755 "$R/private/var/local/bin"
for t in spinwatch tsample ptop oslog mgtool perfstate torchd; do
	[ -f "$U/$t" ] && sudo install -m 0755 "$U/$t" "$R/private/var/local/bin/$t" && echo "tool: $t"
done
[ -f "$U/spinwatch" ] && jobs+=(spinwatch)
[ -f "$U/torchd" ] && jobs+=(torchd)	# the flashlight
# The Relish app (settings, speed, resolution, apps from IPA files, updates) with its root half; iOS lists what is in /Applications at the first start.
if [ -f "$U/Relish.app/Relish" ] && [ -f "$U/relish-settingsd" ]; then
	sudo mkdir -p "$R/Applications" "$R/usr/lib"
	sudo cp -R "$U/Relish.app" "$R/Applications/"; sudo chown -R 0:0 "$R/Applications/Relish.app"
	sudo find "$R/Applications/Relish.app" -type d -exec chmod 0755 {} \;
	sudo find "$R/Applications/Relish.app" -type f -exec chmod 0644 {} \;
	sudo chmod 0755 "$R/Applications/Relish.app/Relish"
	for t in relish-settingsd relish-ipa relish-clean relish-update relish-tweaks lsreg mgq panelbright; do
		sudo install -o 0 -g 0 -m 0755 "$U/$t" "$R/private/var/local/bin/$t"
	done
	sudo install -o 0 -g 0 -m 0755 "$U/libsweet-tweaks.dylib" "$R/usr/lib/libsweet-tweaks.dylib"	# loads nothing until tweaks are turned on
	jobs+=(settingsd)
	if [ -f "$U/relish-storaged" ]; then	# iPhone Storage in Settings; release 1.0 has none yet
		sudo install -o 0 -g 0 -m 0755 "$U/relish-storaged" "$R/private/var/local/bin/relish-storaged"; jobs+=(storaged)
	fi
	echo "Relish app: installed; its helper starts with the phone"
else
	echo "WARNING: no Relish app in $U (scripts/ios/app-install.sh --build DIR): the root is without it" >&2
fi
# The Home Screen that stays built (sbkeep.m): the library, and SpringBoard told to load it. Never the one without the other.
if [ -f "$U/sbkeep.dylib" ]; then
	SBX="$R/System/Library/CoreServices/SpringBoard.app/SpringBoard"
	sudo python3 "$TOOLS/sbkeep-springboard.py" "$SBX" /tmp/ios27-SpringBoard.new
	sudo install -o 0 -g 0 -m 0755 "$U/sbkeep.dylib" "$R/usr/lib/sbkeep.dylib"
	sudo sh -c 'cat /tmp/ios27-SpringBoard.new > "$1"' _ "$SBX"	# keeps owner, mode, hard links
	sudo rm -f /tmp/ios27-SpringBoard.new
	sudo install -o 0 -g 0 -m 0666 /dev/null "$R/private/var/local/gl.log"
	echo "sbkeep: installed, SpringBoard loads it"
else
	echo "WARNING: no sbkeep.dylib in $U (scripts/ios/sbkeep-install.sh --build DIR): Home Screen swipes will stutter" >&2
fi
# MobileGestalt answers (Bluetooth's WifiVendor, cellular, haptics, @2x layout): the cache only exists after the first
# boot, so a boot job applies them whenever the cache is new (userland/jb/sweet-mgfix.sh).
[ -f "$U/mgtool" ] || { echo "ERROR: no userland/out/mgtool: Bluetooth and cellular need it" >&2; exit 1; }
sudo install -m 0755 "$USRC/jb/sweet-mgfix.sh" "$R/private/var/local/bin/sweet-mgfix"
jobs+=(mgfix)
# GPS through the modem (userland/wland/gnss.c): on, with the engine lock lifted for our client.
echo unlock=all | sudo tee "$R/private/var/local/gnss.on" >/dev/null
# Landscape games (2026-12-08): the Metal plug-in turns CoreAnimation's landscape framebuffer into the portrait panel only
# while /var/local/NativeAdrenoMetal.rotation exists (NativeBridgeMetalFrontend.mm rotatedSurfacePathEnabled); without it
# a landscape app draws and touches wrong until the phone is turned a few times (the HFS root had the marker by hand).
sudo touch "$R/private/var/local/NativeAdrenoMetal.rotation" "$R/private/var/local/sweet-rotate-ccw"	# ccw: the direction (both phones)
[ -f "$U/oslog" ] && jobs+=(bootlog)
if [ ${#jobs[@]} -gt 0 ]; then
sudo python3 - "$R/System/Library/xpc/launchd.plist" "${jobs[@]}" <<'PYEOF'
import plistlib, sys
p, want = sys.argv[1], sys.argv[2:]
J = {
    'wland': ('/System/Library/LaunchDaemons/com.sweet.wland.plist', {
        'Label': 'com.sweet.wland', 'ProgramArguments': ['/var/local/bin/wland', 'up', '0'], 'RunAtLoad': True,
        # PMEM_DIRECT=1 (2026-11-26): /dev/pmem through a direct mapping once the radio is up (userland/wland/pmem.c)
        'EnvironmentVariables': {'PMEM_DIRECT': '1'},
        'POSIXSpawnType': 'Interactive', 'StandardOutPath': '/var/local/wland.out',
        'StandardErrorPath': '/var/local/wland.out',
        # 2026-11-30: out of jetsam's idle band (killed under memory pressure, and a second wland cannot boot the modem)
        'JetsamProperties': {'JetsamPriority': 19, 'JetsamMemoryLimit': -1}}),
    'sshd': ('/System/Library/LaunchDaemons/com.sweet.sshd.plist', {
        'Label': 'com.sweet.sshd', 'ProgramArguments': ['/var/jb/usr/sbin/sshd', '-D', '-e'], 'RunAtLoad': True,
        'KeepAlive': True, 'POSIXSpawnType': 'Interactive', 'StandardErrorPath': '/var/local/sshd.out'}),
}
J['pwdmkdb'] = ('/System/Library/LaunchDaemons/com.sweet.pwdmkdb.plist', {
    # Procursus' libiosexec looks users up in /var/jb/etc/pwd.db / spwd.db only; the bootstrap tar has none
    # (normally its postinst runs pwd_mkdb). Without them sshd sees every user as invalid.
    'Label': 'com.sweet.pwdmkdb', 'ProgramArguments': ['/var/jb/usr/sbin/pwd_mkdb', '-p', '/var/jb/etc/master.passwd'],
    'RunAtLoad': True, 'POSIXSpawnType': 'Interactive', 'StandardOutPath': '/var/local/pwdmkdb.out',
    'StandardErrorPath': '/var/local/pwdmkdb.out'})
J['displayd'] = ('/System/Library/LaunchDaemons/com.sweet.displayd.plist', {
    'Label': 'com.sweet.displayd', 'ProgramArguments': ['/var/local/bin/sweet-displayd'], 'RunAtLoad': True,
    'KeepAlive': True, 'POSIXSpawnType': 'Interactive', 'StandardOutPath': '/var/local/displayd.out',
    'StandardErrorPath': '/var/local/displayd.out'})
J['gnssfeed'] = ('/System/Library/LaunchDaemons/com.sweet.gnssfeed.plist', {
    # GPS through the modem (userland/wland/gnss.c -> /var/local/gnss.fix -> userland/jb/sweet-gnssfeed.m -> locationd)
    'Label': 'com.sweet.gnssfeed', 'ProgramArguments': ['/var/local/bin/sweet-gnssfeed'], 'RunAtLoad': True,
    'KeepAlive': True, 'POSIXSpawnType': 'Interactive', 'StandardOutPath': '/var/local/gnssfeed.out',
    'StandardErrorPath': '/var/local/gnssfeed.out'})
J['bars'] = ('/System/Library/LaunchDaemons/com.sweet.bars.plist', {
    # fake cellular bars / carrier text from /var/local/bars.conf (userland/jb/sweet-bars.m)
    'Label': 'com.sweet.bars', 'ProgramArguments': ['/var/local/bin/sweet-bars'], 'RunAtLoad': True,
    'KeepAlive': True, 'POSIXSpawnType': 'Interactive', 'StandardOutPath': '/var/local/bars.out',
    'StandardErrorPath': '/var/local/bars.out'})
J['adspd'] = ('/System/Library/LaunchDaemons/com.sweet.adspd.plist', {
    'Label': 'com.sweet.adspd', 'ProgramArguments': ['/var/local/bin/adspd', 'serve'], 'RunAtLoad': True,
    'KeepAlive': True, 'EnvironmentVariables': {'ADSPD_BOOT': '30', 'PMEM_DIRECT': '1'}, 'POSIXSpawnType': 'Interactive',
    'StandardOutPath': '/var/local/adspd.out', 'StandardErrorPath': '/var/local/adspd.out'})
J['btbridge'] = ('/System/Library/LaunchDaemons/com.sweet.btbridge.plist', {
    'Label': 'com.sweet.btbridge', 'ProgramArguments': ['/var/local/bin/btbridge', '-q'], 'RunAtLoad': True,
    'KeepAlive': True, 'EnvironmentVariables': {'PMEM_DIRECT': '1'}, 'ThrottleInterval': 10, 'POSIXSpawnType': 'Interactive',
    'StandardOutPath': '/var/local/btbridge.out', 'StandardErrorPath': '/var/local/btbridge.out'})
J['spinwatch'] = ('/System/Library/LaunchDaemons/com.sweet.spinwatch.plist', {
    'Label': 'com.sweet.spinwatch', 'ProgramArguments': ['/var/local/bin/spinwatch', 'locationd', 'ResolverService'], 'RunAtLoad': True,
    'KeepAlive': True, 'ProcessType': 'Background',
    'StandardOutPath': '/var/local/spinwatch.log', 'StandardErrorPath': '/var/local/spinwatch.log'})
J['torchd'] = ('/System/Library/LaunchDaemons/com.relish.torchd.plist', {
    'Label': 'com.relish.torchd', 'ProgramArguments': ['/var/local/bin/torchd', 'serve'], 'RunAtLoad': True,
    'KeepAlive': True, 'ThrottleInterval': 10, 'POSIXSpawnType': 'Interactive',
    'StandardOutPath': '/var/local/torchd.out', 'StandardErrorPath': '/var/local/torchd.out'})
J['settingsd'] = ('/System/Library/LaunchDaemons/org.relish.settingsd.plist', {
    'Label': 'org.relish.settingsd', 'ProgramArguments': ['/var/local/bin/relish-settingsd', 'serve'], 'RunAtLoad': True,
    'KeepAlive': True, 'ThrottleInterval': 10, 'POSIXSpawnType': 'Interactive',
    'StandardOutPath': '/var/local/relish-settingsd.out', 'StandardErrorPath': '/var/local/relish-settingsd.out'})
J['storaged'] = ('/System/Library/LaunchDaemons/com.apple.spaceattributiond.plist', {
    'Label': 'com.apple.spaceattributiond', 'ProgramArguments': ['/var/local/bin/relish-storaged'], 'POSIXSpawnType': 'Interactive',
    'MachServices': {'com.apple.spaceattributiond': True, 'com.apple.spaceattributiond.public': True},
    'StandardOutPath': '/var/local/relish-storaged.out', 'StandardErrorPath': '/var/local/relish-storaged.out'})	# in the place of Apple's, which launchd leaves out here (launchd-add-job.py)
J['mgfix'] = ('/System/Library/LaunchDaemons/com.sweet.mgfix.plist', {
    'Label': 'com.sweet.mgfix', 'ProgramArguments': ['/var/local/bin/sweet-mgfix'], 'RunAtLoad': True,
    'KeepAlive': False, 'POSIXSpawnType': 'Interactive',
    'StandardOutPath': '/var/local/mgfix.out', 'StandardErrorPath': '/var/local/mgfix.out'})
J['bootlog'] = ('/System/Library/LaunchDaemons/com.sweet.bootlog.plist', {
    'Label': 'com.sweet.bootlog', 'RunAtLoad': True, 'KeepAlive': False, 'POSIXSpawnType': 'Interactive',
    'ProgramArguments': ['/bin/zsh', '-c', '[ -e /var/local/bootlog.on ] || exit 0; exec > /var/local/boot-oslog.txt 2>&1; '
                         'for p in /usr/local/bin/oslog /var/local/bin/oslog; do '
                         '[ -x $p ] && exec $p -t 240; done; echo no oslog']})
d = plistlib.load(open(p, 'rb'))
for w in want:
    k, j = J[w]
    d['LaunchDaemons'][k] = j
data = plistlib.dumps(d, fmt=plistlib.FMT_BINARY)
with open(p, 'r+b') as f:
    f.write(data)
    f.truncate()
print('launchd.plist: added', ', '.join(J[w][1]['Label'] for w in want))
PYEOF
sudo install -d -m 0755 "$R/private/var/local"
fi

# logd stores (owner _logd 272, .migrated markers) and the system keybag, as for iOS 16.
db="$R/private/var/db"
sudo install -d -o 272 -g 272 -m 0751 "$db/diagnostics"
sudo install -d -o 272 -g 272 -m 0755 "$db/uuidtext" "$db/diagnostics/timesync"
for d in diagnostics uuidtext diagnostics/timesync; do
	sudo install -o 272 -g 272 -m 0644 /dev/null "$db/$d/.migrated"
done
sudo install -d -m 0700 -o 0 -g 0 "$R/private/var/keybags"
printf '%s\n' '<?xml version="1.0" encoding="UTF-8"?>' \
	'<!DOCTYPE plist PUBLIC "-//Apple//DTD PLIST 1.0//EN" "http://www.apple.com/DTDs/PropertyList-1.0.dtd">' \
	'<plist version="1.0"><dict><key>KeyBagKeys</key><data>U1dFRVQ=</data></dict></plist>' |
	sudo tee "$R/private/var/keybags/systembag.kb" >/dev/null
sudo chown 0:0 "$R/private/var/keybags/systembag.kb"; sudo chmod 0600 "$R/private/var/keybags/systembag.kb"

# HANDMADE=TAR (2026-12-07): the by-hand state of a phone root (tar of var/... and System/... as on the phone, e.g.
# hotdogg-ios27-handmade-20261206.tar) laid over the image last. /var is a symlink to private/var on iOS, and tar does
# not extract through symlinks, so var/ goes under private/.
if [ -n "${HANDMADE:-}" ]; then
	[ -f "$HANDMADE" ] || { echo "HANDMADE tar not found: $HANDMADE" >&2; exit 1; }
	echo "hand-made state: $HANDMADE"
	sudo $TAR -xpf "$HANDMADE" -C "$R/private" $TARX --exclude '._*' var
	sudo $TAR -xpf "$HANDMADE" -C "$R" $TARX --exclude '._*' System 2>/dev/null || true
fi
# 2026-12-07: no decmpfs-compressed file may be left (see TARX); a stray one fails to open on the phone with EINVAL.
ncomp=0	# Linux has no such files
[ $LINUX = 1 ] || ncomp=$(sudo find "$R" -xdev -flags +compressed 2>/dev/null | wc -l | tr -d ' ')
echo "compressed files in the image: $ncomp"
if [ "$ncomp" != 0 ]; then
	{ sudo find "$R" -xdev -flags +compressed 2>/dev/null || true; } | head -5 || true
	echo "decompressing them in place (tools/apfs-root-decompress.py)"
	sudo python3 "$TOOLS/apfs-root-decompress.py" "$R"
	ncomp=$(sudo find "$R" -xdev -flags +compressed 2>/dev/null | wc -l | tr -d ' ')
	echo "compressed files left: $ncomp"
	[ "$ncomp" = 0 ] || { echo "compressed files remain in the image" >&2; exit 1; }
fi

df -h "$R"
if [ $LINUX = 1 ]; then
	sudo python3 "$TOOLS/mkhfs.py" "$R" "$size" "$NAME.cdr" --name iOSRoot27
	sudo chown "$(id -u):$(id -g)" "$NAME.cdr"
	command -v fsck.hfsplus >/dev/null && fsck.hfsplus -n -f "$NAME.cdr"
	echo "the folder it was made from can go: sudo rm -r $R"
else
	hdiutil detach "$R"
	trap - EXIT
fi
if [ "${FS:-hfs}" = apfs ]; then
	# 2026-12-07: no 39 GiB raw .cdr in between. Attach the sparse image without mounting and copy the APFS
	# container straight from its partition device; apfs-container-extract.py writes only the non-zero data.
	dev=$(hdiutil attach -nomount -noverify "$NAME.sparseimage" | awk '/Apple_APFS/ {print $1; exit}')
	[ -n "$dev" ] || { echo "no Apple_APFS partition in $NAME.sparseimage" >&2; exit 1; }
	trap 'hdiutil detach "${dev%s*}" >/dev/null 2>&1 || true' EXIT
	sudo python3 "$TOOLS/apfs-container-extract.py" "/dev/r${dev#/dev/}" "$NAME.apfs"
	sudo chown "$(id -u):$(id -g)" "$NAME.apfs"
	hdiutil detach "${dev%s*}"
	trap - EXIT
	ls -ls "$NAME.apfs"
	[ -z "${ROOTFILE_MAP:-}" ] || python3 "$TOOLS/rootfile-simg.py" "$ROOTFILE_MAP" "$NAME.apfs" "$NAME-userdata.simg"
	exit 0
fi
# The partition gets the bare volume: a raw image (UDTO) of the sparse image, no partition map.
[ $LINUX = 1 ] || hdiutil convert "$NAME.sparseimage" -format UDTO -o "$NAME"
ls -l "$NAME.cdr"
$SHA "$NAME.cdr"
# Sparse image for fastboot: ONLY with tools/hfs2simg.py. A generic converter drops all-zero blocks that HFS uses
# (2026-11-20: corrupted dyld and the cache on the phone, launchd crashed).
if [ -n "${ROOTFILE_MAP:-}" ]; then
	python3 "$TOOLS/rootfile-simg.py" "$ROOTFILE_MAP" "$NAME.cdr" "$NAME-userdata.simg"
	echo "flash (writes only inside the root file): fastboot -S 512M flash userdata $NAME-userdata.simg"
else
	python3 "$TOOLS/hfs2simg.py" "$NAME.cdr" "$NAME.simg"
fi
