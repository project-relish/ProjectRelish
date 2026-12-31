#!/bin/bash
# The dock is up, macOS draws frames for the monitor, and it is black: are the pixels black, or does the monitor not take the mode?
#   bash scripts/macos/dock-black.sh PHONE_IP      -> research/dock/black-MMDD-HHMM.txt (gitignored)
# On the Mac, monitor plugged in, about 60 s. WATCH THE MONITOR at steps 1 to 3. It ends in 2560x1440 at 60 Hz. Reads macOS's sound switches as well.
set -u
[ $# -eq 1 ] || { sed -n 2,4p "$0"; exit 2; }
R=$(cd "$(dirname "$0")/../.." && pwd); mkdir -p "$R/research/dock"; O=$R/research/dock/black-$(date +%m%d-%H%M).txt
ssh -o LogLevel=ERROR -o ConnectTimeout=10 -o ServerAliveInterval=5 -o ServerAliveCountMax=6 -o HostName="$1" guacmac 'bash -s' <<'PHONE' 2>&1 | tee "$O" | grep --line-buffered -E '^(==|>>|  \*)' | cut -c1-230
D=/var/local/bin/dpaux; S() { sysctl -n "$1" 2>&1; }
pk() { $D peek "$@" 2>/dev/null </dev/null | awk '/ = /{printf "%s ", $3}'; }
po() { $D poke "$1" "$2" >/dev/null 2>&1 </dev/null; }
pixels() {	# 60 pixels of each buffer the monitor is fed from: how many are not black
	set -- $(S kern.sweet_fb_dp | awk '{for (i = 1; i < NF; i++) if ($i == "w" || $i == "h" || $i == "pitch" || $i == "pa0" || $i == "pa1") print $(i + 1)}')
	for b in $4 $5; do
		l=; for y in 1 3 5 7 9 11; do for x in 1 3 5 7 9 11 13 15 17 19; do l="$l $((b + $2 * y / 12 * $3 + $1 * x / 20 * 4))"; done; done
		v=$(pk $l); echo "  * buffer $b ($1x$2): $(echo $v | tr ' ' '\n' | grep -vc '000000$') of $(echo $v | wc -w | tr -d ' ') pixels are not black"; echo "    $v"
	done
}
state() {
	n=0; for i in 1 2 3 4 5; do po 0xae01018 0x03000000; sleep 0.2; v=$(pk 0xae01014); [ $((0x${v% } >> 24 & 1)) = 0 ] || n=$((n + 1)); done
	echo "  * $1: mode $(S kern.sweet_fb_dp_mode), no pixels in $n of 5 looks, $(S kern.sweet_fb_dp | sed 's/.* front/front/')"
	echo "    CTL1 layer2 layer3 flush intf merge: $(pk 0xae02208 0xae0220c 0xae02218 0xae022f4 0xae022e4)"
	echo "    LM2 op out | LM3 op out | merge3d mode: $(pk 0xae47000 0xae47004) | $(pk 0xae48000 0xae48004) | $(pk 0xae84104)"
	echo "    DMA0: $(pk 0xae25000 0xae2500c 0xae25010 0xae25014 0xae25024 0xae25030 0xae25034) DMA1: $(pk 0xae27000 0xae2700c 0xae27010 0xae27014 0xae27024 0xae27030 0xae27034)"
	echo "    INTF0 hsync hctl active mux frame line: $(pk 0xae6b008 0xae6b03c 0xae6b040 0xae6b25c 0xae6b0ac 0xae6b0b0)"
}
echo "== sound switches"
ls -la /System/Library/FeatureFlags /System/Library/FeatureFlags/Unified /System/Library/FeatureFlags/Unified/* /Library/Preferences/FeatureFlags /Library/Preferences/FeatureFlags/* 2>/dev/null | head -60
for f in $(grep -rlE "Event_Link|EventLink" /System/Library/FeatureFlags /Library/Preferences/FeatureFlags 2>/dev/null) /System/Library/FeatureFlags/Domain/AudioHAL.plist /System/Library/FeatureFlags/Domain/AudioHAL.plist.apple; do echo "  * $f"; plutil -p "$f" 2>&1 | grep -iE -A4 'event_?link' | head -12; done
ls -l /usr/bin/featureflagutil /usr/libexec/featureflagsd 2>&1; [ -x /usr/bin/featureflagutil ] && /usr/bin/featureflagutil dump 2>&1 </dev/null | grep -iE 'AudioHAL|event_?link' | head -20
echo "== the monitor now"
[ "$(S kern.sweet_fb_dp_on)" = 1 ] || { echo "  * not docked: nothing to look at"; tail -12 /var/local/dp/dockd.log; exit 1; }
echo ">> 1 as it is (5 s)"; pixels; state "as it is"; echo "    $(S kern.sweet_fb_dp_frames)"; sleep 3; pixels
echo "-- dockd.log"; tail -12 /var/local/dp/dockd.log; echo "-- dock-last.log"; tail -c 9000 /var/local/dp/dock-last.log
if [ "$(S kern.sweet_fb_dp_mode | awk '{print ($1 > 2560)}')" = 1 ]; then
	echo ">> 2 a plain colour instead of macOS (10 s): does the monitor show ANY colour?"
	a=$(pk 0xae02208); b=$(pk 0xae0220c)
	for lm in 0xae47000 0xae48000; do po $((lm + 8)) 0x0fff0000; po $((lm + 16)) 0x0; done
	po 0xae02208 0x01000000; po 0xae0220c 0x01000000; po 0xae02218 0x00020300
	sleep 8; echo "    flush now $(pk 0xae02218)"; state "plain colour"
	po 0xae02208 0x${a% }; po 0xae0220c 0x${b% }; for lm in 0xae47000 0xae48000; do po $((lm + 8)) 0x0; done; po 0xae02218 0x00021b00
	sleep 2
fi
d=$(pgrep -f '[r]elish-dockd.sh' | head -1); [ -z "$d" ] || kill -STOP $d		# it would dock again in the middle
echo ">> 3 2560x1440 at 60 Hz, the mode that worked (about 20 s): macOS on the monitor?"
$D retime nopause notpg mode=2560x1440@60 > /var/local/dp/retime-last.log 2>&1 </dev/null; echo "  * dpaux rc $?, docked $(S kern.sweet_fb_dp_on)"
[ -z "$d" ] || kill -CONT $d
sleep 5; pixels; state "2560x1440"
echo "-- retime-last.log"; tail -c 9000 /var/local/dp/retime-last.log
echo "-- kernel"; dmesg | grep -aE 'SWEET FB' | grep -avE ' sel [0-9]+ in | 5s: ' | tail -60
echo "== done: what did the monitor show at 1, 2 and 3?"
PHONE
echo "whole: $O ($(wc -l < "$O") lines)"
