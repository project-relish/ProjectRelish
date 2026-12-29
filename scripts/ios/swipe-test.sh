#!/bin/sh
# The same swipes every time, and how smooth they were. On the Mac:
#   sh scripts/ios/swipe-test.sh PHONE_IP [ROUTE] [RUNS] [NOTE]
#     ROUTE  pages    page 1, widget page, page 1, page 2, App Library, page 2, page 1 (default; a Home Screen of two pages)
#            widgets  page 1 and the widget page, back and forth
#            cc       Control Center down and up
#            unlock   only swipes up, twice: from the lock screen (no passcode) or anywhere else to page 1
#            respring resprings the phone and unlocks it before the lock screen turns the display off
#     RUNS   how often it is measured (default 3); NOTE: what is being tried, for the table
# Needs relish112. Before: the phone unlocked, on its charger, Auto-Lock "Never", nothing on the glass. A finger on the glass stops it.
# Each run also records what made frames late (hitch-report.py). Output: research/swipe/TIME/, one line a test in research/swipe/scores.tsv.
set -eu
[ $# -ge 1 ] || { sed -n 2,13p "$0"; exit 2; }
here=$(cd "$(dirname "$0")/../.." && pwd)
P="ssh -o LogLevel=ERROR -o ConnectTimeout=10 -o ServerAliveInterval=3 -o ServerAliveCountMax=3 -o HostName=$1 guac"
route=${2:-pages}; runs=${3:-3}; what=${4:-}
case $runs in ''|*[!0-9]*) echo "RUNS is a number"; exit 2;; esac
R="s 260 1700 1240 1700 130; w 870; "		# the page to the left (finger to the right)
L="s 1180 1700 200 1700 130; w 870; "		# the page to the right
case $route in
pages)   cycle="$R$L$L$L$R$R"; n=4; c=6;;
widgets) cycle="$R$L"; n=12; c=2;;
cc)      cycle="s 1330 8 1330 1500 180; w 1100; s 720 3112 720 1300 140; w 1100; "; n=6; c=3;;
unlock|respring) cycle=; n=0; c=0;;
*) echo "ROUTE is pages, widgets, cc, unlock or respring"; exit 2;;
esac
home="s 720 3112 720 1300 140; w 1500; s 720 3112 720 1300 140; w 1500; "	# to page 1, wherever it is
all=; i=0; while [ $i -lt $n ]; do all="$all$cycle"; i=$((i + 1)); done

play() {	# plays $1, which takes about $2 s. No look in between: a login costs the phone a frame
	$P "sysctl 'kern.sweet_touch_play=$1' > /dev/null" || { echo "not played: relish112 or later? display on? a finger on the glass?"; return 1; }
	sleep $(($2 + 1)); t=0
	while $P 'sysctl -n kern.sweet_touch_play | head -1' | grep -q playing; do
		sleep 2; t=$((t + 1)); [ $t -lt 100 ] || return 1
	done
	$P 'sysctl -n kern.sweet_touch_play | head -1' | grep -q done || { echo "stopped: a finger on the glass, or the display went off"; return 1; }
}
fetch() {	# the text of sysctl $1 into file $2; three tries
	for try in 1 2 3; do
		$P "sysctl -n $1" > "$2" || true
		[ "$(wc -c < "$2")" -lt 20 ] || return 0
		echo "   $1 did not arrive (try $try)"; sleep 3
	done
	echo "stopped: the phone's answer did not come"; return 1
}
trap '$P "sysctl kern.sweet_hitch=0 kern.sweet_touch_play=stop" > /dev/null 2>&1 || true' EXIT INT TERM

$P 'sysctl -n kern.sweet_touch_play > /dev/null' 2>/dev/null || { echo "no swipe player in this kernel (needs relish112)"; exit 1; }
if [ "$route" = respring ]; then
	$P '/var/local/bin/relish-settingsd do respring' || true
	sleep 12
fi
# relish113 can press the power button (only if the display is off); relish112 says no to the word
if $P "sysctl 'kern.sweet_touch_play=p' > /dev/null" 2>/dev/null; then home="p; $home"; sleep 7; fi
case $home in p*) ;; *) false;; esac || [ "$($P 'sysctl -n kern.sweet_display_off')" = 0 ] || { echo "the display is off: press the power button (from relish113 on this wakes it by itself)"; exit 1; }
case $route in unlock|respring) false;; esac || { play "$home" 4 && echo "swiped up twice"; exit; }
O=$here/research/swipe/$(date +%m%d-%H%M%S)-$route
mkdir -p "$O"
$P 'sysctl -n kern.sweet_fb_refresh kern.boottime kern.sweet_fb_promise_stats kern.sweet_cpufreq_stats; uptime' > "$O/state.txt" 2>/dev/null || true
echo "== to page 1, then once through without measuring"
play "$home$cycle" $((4 + c))
r=1
while [ $r -le "$runs" ]; do
	echo "== run $r of $runs"
	play "$home" 4
	$P 'sysctl kern.sweet_hitch=16 > /dev/null'
	play "$all" $((n * c))
	$P 'sysctl kern.sweet_hitch=0 > /dev/null'
	fetch kern.sweet_hitch_log "$O/hitch-$r.txt"
	fetch kern.sweet_touch_play "$O/play-$r.txt"
	python3 "$here/scripts/ios/hitch-report.py" "$O/hitch-$r.txt" > "$O/report-$r.txt" 2>&1 || true
	r=$((r + 1))
done
python3 "$here/scripts/ios/swipe-score.py" "$O" "$route" "$what" | tee "$O/score.txt"
echo "== $O"
