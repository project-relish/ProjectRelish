#!/bin/bash
# The flashlight (relish-userland/ios/jb/torchd.c drives the LEDs; the camera service passes on iOS's level). On the Mac:
#   bash scripts/ios/flashlight-install.sh PHONE_IP           lights the LEDs for two seconds, then installs; ends with a respring to do
#   bash scripts/ios/flashlight-install.sh PHONE_IP --check   after using the flashlight: what each side said
# For the OnePlus 7 Pro and 7T Pro 5G (the same LED driver chip). Needs the cameras installed (camera-install.sh). No reboot.
set -euo pipefail
[ $# -ge 1 ] || { sed -n 2,5p "$0"; exit 2; }
ip=$1; S=$(cd "$(dirname "$0")" && pwd); U=$(cd "$S/../../../relish-userland/ios" && pwd)
p() { ssh -o LogLevel=ERROR -o ConnectTimeout=8 -o HostName="$ip" guac "$@"; }
step() { printf '\n== %s\n' "$*"; }
if [ "${2:-}" = --check ]; then
	p 'ps ax -o pid,etime,command | grep "[t]orchd"; tail -15 /var/local/torchd.out; /var/local/bin/torchd status
		echo "== camera service"; grep -a "flashlight" /var/tmp/sweetcam.log 2>/dev/null | tail -8
		echo "== iOS says it has one"; /var/local/bin/mgtool get camera-flash' </dev/null
	exit 0
fi
W=$(mktemp -d /tmp/torch.XXXXXX); trap 'rm -rf "$W"' EXIT
put() {	# FILE PATH MODE: whole or not at all
	p "cat > $2.new && chmod $3 $2.new" < "$1"
	[ "$(cksum < "$1")" = "$(p "cksum < $2.new" </dev/null)" ] || { echo "$2 did not arrive whole: not used"; exit 1; }
	p "mv $2.new $2" </dev/null
}
step "build"
xcrun --sdk iphoneos clang -arch arm64 -mios-version-min=16.0 -isysroot "$(xcrun --sdk iphoneos --show-sdk-path)" -O2 -Wall -Wextra -fblocks \
	-I"$U/wland" -o "$W/torchd" "$U/jb/torchd.c" "$U/wland/pmem.c"
codesign -f -s - "$W/torchd"

step "the LEDs: dim, then brighter, two seconds in all"
p "killall torchd 2>/dev/null || true" </dev/null
put "$W/torchd" /var/local/bin/torchd 755
p 'T=/var/local/bin/torchd; $T status && $T 50 && sleep 1 && $T 500 && sleep 1; r=$?; $T 0; exit $r' </dev/null || { echo "the LED driver did not take it (above): nothing else installed"; exit 1; }

step "the helper: now, and with the phone"
p '/bin/zsh -c "/var/local/bin/torchd serve > /var/local/torchd.out 2>&1 < /dev/null &!"; for i in 1 2 3; do sleep 1; grep -q ready /var/local/torchd.out && break; done; cat /var/local/torchd.out' </dev/null
L=/System/Library/xpc/launchd.plist
p "cat $L" </dev/null > "$W/l.plist"
python3 "$S/launchd-add-job.py" "$W/l.plist" "$W/l2.plist" torchd
put "$W/l2.plist" $L 644

step "iOS is told the phone has a flash"
put "$U/jb/sweet-mgfix.sh" /var/local/bin/sweet-mgfix 755
p '/var/local/bin/mgtool setbool camera-flash true | tail -1; sync' </dev/null

bash "$S/camera-install.sh" "$ip" --update
printf '\nFLASHLIGHT INSTALLED. Now respring:\n  ssh -o HostName=%s guac "killall backboardd"\n' "$ip"
