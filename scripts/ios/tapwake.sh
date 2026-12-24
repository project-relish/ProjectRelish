#!/bin/bash
# Tap to wake: tell iOS the touch screen can do it (MobileGestalt's DeviceSupportsTapToWake, else read from Apple's touch
# controller in the device tree). Needs relish63: its touch driver marks taps with the display off. On the Mac:
#   bash scripts/ios/tapwake.sh PHONE_IP           turn it on; takes effect at the next respring or reboot
#   bash scripts/ios/tapwake.sh PHONE_IP --undo    take the answer out again
#   bash scripts/ios/tapwake.sh PHONE_IP --log     60 s of what iOS makes of taps and raises, display off
# Then Settings > Accessibility > Touch has a "Tap to Wake" switch.
set -euo pipefail
[ $# -ge 1 ] || { sed -n 4,8p "$0"; exit 2; }
P="ssh -o LogLevel=ERROR -o HostName=$1 guac"
case "${2:-}" in
--log)
	O=$(cd "$(dirname "$0")/../.." && pwd)/research/motion/$(date +%m%d-%H%M)-wake
	mkdir -p "$O"
	echo "== recording 60 s: lock the phone, wait 3 s, tap the screen; lock it, lay it down, raise it; twice each"
	$P '/var/local/bin/oslog -t 60 -l SpringBoard backboardd' > "$O/oslog.txt" 2>/dev/null </dev/null || true
	$P 'grep -a "^raise:" /var/local/slpid.out | tail -20; sysctl kern.sweet_display_off' </dev/null | tee "$O/raise.txt"
	grep -aE "TTW|[Tt]apToWake|ignoring touch|LiftToWake|Lift to wake|\[Gesture|WakeGesture" "$O/oslog.txt" | cut -c1-260 | awk '!s[substr($0,14)]++' | tail -60 || true
	echo "saved in $O"
	exit 0 ;;
--undo) CMD='unset DeviceSupportsTapToWake' ;;
"") CMD='setbool DeviceSupportsTapToWake true' ;;
*) sed -n 4,8p "$0"; exit 2 ;;
esac
# mgfix re-applies its own values at boot when the cache is newer than its mark: keep the mark newer, so only this changes
$P "M=/var/local/bin/mgtool; [ -x \$M ] || { echo 'no mgtool on the phone'; exit 1; }
	\$M $CMD; \$M get DeviceSupportsTapToWake ProductType ArtworkTraits/ArtworkDeviceSubType
	[ -f /var/local/mgfix.done ] && : > /var/local/mgfix.done; true" </dev/null
echo "== done: takes effect at the next respring or reboot"
