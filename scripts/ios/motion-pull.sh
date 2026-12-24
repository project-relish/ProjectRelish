#!/bin/sh
# Why Compass or the parallax does nothing: settings, the sensor daemon's log, and 45 s of what iOS says while you try them.
# On the Mac, phone unlocked on the home screen:
#   sh scripts/ios/motion-pull.sh PHONE_IP
# Changes nothing on the phone. Result: research/motion/MMDD-HHMM/ (gitignored: system logs)
set -u
[ $# -eq 1 ] || { sed -n 2,6p "$0"; exit 2; }
here=$(cd "$(dirname "$0")/../.." && pwd)
O=$here/research/motion/$(date +%m%d-%H%M)
ip=$1
p() { ssh -C -o LogLevel=ERROR -o ConnectTimeout=8 -o HostName="$ip" guac "$@" 2>/dev/null </dev/null; }
p true || { echo "phone not reached at $ip"; exit 1; }
mkdir -p "$O"
for f in com.apple.Accessibility com.apple.springboard com.apple.UIKit .GlobalPreferences; do
	p "cat /var/mobile/Library/Preferences/$f.plist" > "$O/$f.plist"
done
echo "== settings that turn the motion effects off (none listed: all at their defaults)"
for f in "$O"/*.plist "$O"/.GlobalPreferences.plist; do
	plutil -p "$f" 2>/dev/null | grep -iE "ReduceMotion|MotionEffect|Parallax|ReduceTransparency|LowPower|BatterySaver"
done | sort -u
p 'uname -v; sysctl kern.sweet_lowpower kern.sweet_hid_motion_want kern.sweet_hid_motion_mute; cat /var/local/sensors-mag.cal' | tee "$O/state.txt"
p 'cat /var/local/slpid.out' > "$O/slpid.txt"
echo "== sensor daemon"
grep -aE "^daemon:|^motion:|sensors:|calibration:|FAILURE|ERR-FATAL" "$O/slpid.txt" | tail -40
echo
echo "== recording for 45 s, starting now:"
echo "   1. home screen: tilt the phone left and right for 10 s"
echo "   2. lock it, wake it, tilt it on the lock screen for 10 s, unlock"
echo "   3. open Compass, turn the phone in a figure eight until this ends"
p '/var/local/bin/oslog -t 46 -l SpringBoard Compass locationd PosterBoard Poster' > "$O/oslog.txt" &
p 'zmodload zsh/zselect; for i in {1..90}; do echo "$(date +%T) $(sysctl -n kern.sweet_hid_motion_want)"; zselect -t 50; done' > "$O/want.txt" &
wait
echo "== intervals asked of the sensors (us, 0 = nobody asked)"
awk '$2 != last { print; last = $2 }' "$O/want.txt"
echo "== log"
wc -l < "$O/oslog.txt"
grep -aiE "compass service|numberOfClients |UIMotionEffect|power conserv|parallax|DeviceMotionEffect|Empty payload|Undecodable|not ready|heading" "$O/oslog.txt" |
	cut -c14-230 | sed -E 's/0x[0-9a-f]+/0x_/g' | sort | uniq -c | sort -rn | head -40
echo "saved in $O"
