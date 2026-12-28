#!/bin/bash
# The phone's sensors by themselves, without iOS's camera: the ultra-wide and the telephoto (kernel relish77 or later), or others.
#   bash scripts/ios/camera-lens-test.sh PHONE_IP [SENSORS]     SENSORS: "3 4" (default); 1 main, 2 front, 3 ultra-wide, 4 telephoto
# Reads the chips' IDs, takes a picture with each (exposure and focus set by the picture), and brings them to research/camera/lenses
# (gitignored). Closes the Camera app. No reboot; as often as you like.
set -euo pipefail
[ $# -ge 1 ] || { sed -n 2,5p "$0"; exit 2; }
IP=$1; which=${2:-3 4}
here=$(cd "$(dirname "$0")/../.." && pwd); C=$here/../relish-userland/ios/camera; B=$here/../build/cs
out=$here/research/camera/lenses/$(date +%m%d-%H%M)
p() { ssh -o LogLevel=ERROR -o ConnectTimeout=8 -o HostName="$IP" guac "$@"; }
[ "$(p 'sysctl -n kern.sweet_camhw_bayer_tele 2>/dev/null || true' </dev/null)" ] ||
	{ echo "the phone's kernel is older than relish77, or the phone is not reached at $IP"; exit 1; }
mkdir -p "$B" "$out"
xcrun --sdk iphoneos clang -arch arm64e -miphoneos-version-min=16.0 -isysroot "$(xcrun --sdk iphoneos --show-sdk-path)" -O2 -Wall \
	-I"$C" -o "$B/camlens" "$C/camlens.c"
codesign -f -s - "$B/camlens"
python3 "${LOWER_MACHO:-$here/../relish-shim/tools/pac/lower-macho.py}" "$B/camlens"
p 'mkdir -p /var/local/camlens && cat > /var/local/camlens/camlens && chmod 755 /var/local/camlens/camlens' < "$B/camlens"
{
	p 'killall Camera 2>/dev/null; sleep 1; for m in 6 7; do sysctl -w kern.sweet_camhw=$m >/dev/null; done
dmesg | grep -aE "SWEET CAMHW: ((IMX481|S5K3M5) chip|focus motor)" | tail -4 | cut -c1-200' </dev/null || true
	for s in $which; do p "cd /var/local/camlens && ./camlens $s now-$s.bmp" </dev/null || true; done
	echo "== the kernel"
	p 'dmesg | grep -a "SWEET CAMHW" | grep -aE "started in|did not start|FAULT|failed|not acknow|stopped:|NOT |STUCK" | tail -14 | cut -c1-230' </dev/null || true
} | tee "$out/log.txt"
for s in $which; do
	p "cat /var/local/camlens/now-$s.bmp 2>/dev/null; rm -f /var/local/camlens/now-$s.bmp" </dev/null > "$out/sensor$s.bmp" || true
	[ ! -s "$out/sensor$s.bmp" ] || sips -s format png "$out/sensor$s.bmp" --out "$out/sensor$s.png" >/dev/null
done
ls -l "$out"
