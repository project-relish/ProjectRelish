#!/bin/sh
# The phone's panel at 60 or 90 Hz, without a reboot, and how evenly iOS then draws. Run on the Mac:
#   sh scripts/ios/panel-hz.sh PHONE_IP 60|90
# Sends the panel's own command (DCS 53 20 / 53 30, relish-userland/ios/jb/panelbright.c; needs boot-arg sweetpmem=1),
# has the kernel time the panel again (kern.sweet_fb_relock), resprings (backboardd reads the rate when it starts), then
# counts frames for 25 s while you use the phone. A reboot goes back to 90 Hz.
set -eu
[ $# -eq 2 ] || { sed -n 2,6p "$0"; exit 2; }
case $2 in
60) code=20; lo=16000; hi=17500 ;;
90) code=30; lo=10500; hi=11700 ;;
*) sed -n 2,6p "$0"; exit 2 ;;
esac
here=$(cd "$(dirname "$0")/../.." && pwd)
P="ssh -o LogLevel=ERROR -o HostName=$1 guac"
if ! $P '[ -x /var/local/bin/panelbright ]'; then
	T=$(mktemp -d /tmp/panelbright.XXXXXX)
	xcrun --sdk iphoneos clang -arch arm64e -mios-version-min=17.0 -isysroot "$(xcrun --sdk iphoneos --show-sdk-path)" \
		-O2 -Wall "$here/../relish-userland/ios/jb/panelbright.c" -o "$T/panelbright"
	codesign -f -s - "$T/panelbright"
	python3 "${LOWER_MACHO:-$here/../relish-shim/tools/pac/lower-macho.py}" "$T/panelbright"
	$P 'mkdir -p /var/local/bin && cat > /var/local/bin/panelbright && chmod 755 /var/local/bin/panelbright' < "$T/panelbright"
	echo "installed /var/local/bin/panelbright"
fi
echo "== panel to $2 Hz"
$P "/var/local/bin/panelbright raw 53 $code && sleep 1 && sysctl kern.sweet_fb_relock=1 >/dev/null; sysctl kern.sweet_fb_refresh"
us=$($P 'sysctl -n kern.sweet_fb_relock' | tr -dc 0-9)
if [ "${us:-0}" -lt "$lo" ] || [ "${us:-0}" -gt "$hi" ]; then
	echo "the panel did not go to $2 Hz (a frame is ${us:-?} us): no respring, nothing more done"
	exit 1
fi
echo "a frame is $us us; respringing"
$P 'killall backboardd' || true
printf 'Unlock the phone and wait for the home screen, then press Return here: '
read -r _ < /dev/tty
echo
echo "GO: 25 s. Swipe between home pages, open and close apps, scroll Settings"
sleep 25
echo "STOP"
$P 'dmesg' | grep -aE 'SWEET FB: 5s: ([0-9]+ swaps|vsyncs sent|timer ticks|page flips)|SWEET FB: panel refresh measured|IOMFBDisplayRefresh' | tail -20 | cut -c1-260
