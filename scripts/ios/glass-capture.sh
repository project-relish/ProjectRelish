#!/bin/bash
# Why Liquid Glass turns clear (after Minecraft, until a respring): records the glass drawn wrong and drawn right. On the Mac:
#   bash scripts/ios/glass-capture.sh PHONE_IP
# Two resprings (the driver reads its debug switch when a process starts, and a respring is what makes the glass right again).
# If the glass does not go wrong, press Control-C: the switches are taken off. Can be run again without a reboot.
# Result: research/glass/MMDD-HHMM/ (gitignored: system pictures and shaders): bad/ and good/ (captures), *.log, state.txt
set -u
[ $# -eq 1 ] || { sed -n 2,7p "$0"; exit 2; }
R=$(cd "$(dirname "$0")/../.." && pwd)
O=$R/research/glass/$(date +%m%d-%H%M)
ip=$1
want='glass_|downsample|backdrop|variable_blur:40'
p() { ssh -C -o LogLevel=ERROR -o ConnectTimeout=8 -o HostName="$ip" guac "$@" 2>/dev/null </dev/null; }
p true || { echo "phone not reached at $ip"; exit 1; }
off='rm -f /var/local/relish-nmb-debug /var/local/relish-nmb-capture /var/local/relish-nmb-dump-libs /var/local/relish-nmb-nan-check'
clear_tmp="find /private/var/tmp /tmp/ -maxdepth 1 \\( -name 'relish-capture-*' -o -name 'relish-lib-*' \\) -exec rm -rf {} + 2>/dev/null"
trap 'p "$off; $clear_tmp"' EXIT
trap 'exit 130' INT TERM
mkdir -p "$O"
state() { p "date; pgrep -x backboardd; sysctl kern.sweet_fb_size kern.sweet_gpu_pool kern.memorystatus_level kern.sweet_gpu_stuck; ps axo pid,etime,time,comm | grep -E 'backboardd|SpringBoard.app/SpringBoard|minecraft' | grep -v grep"; }
take() {	# bad | good
	echo "== $1" | tee -a "$O/state.txt"; state | tee -a "$O/state.txt"
	p "printf %s '$want' > /var/local/relish-nmb-capture; sleep 6; touch /var/local/relish-nmb-nan-check"
	echo "   Recording: swipe slowly between the App Library and the page before it."
	local n=0 last=-1 i
	for i in $(seq 1 10); do
		sleep 3; n=$(p "ls -d /tmp/relish-capture-*/capture.json 2>/dev/null | wc -l" | tr -d ' '); n=${n:-0}
		echo "   $n pictures"
		[ "$n" -gt 0 ] && [ "$n" = "$last" ] && [ "$i" -gt 4 ] && break
		last=$n
	done
	p "rm -f /var/local/relish-nmb-capture /var/local/relish-nmb-nan-check"; sleep 2
	mkdir -p "$O/$1"
	p "cd /tmp/ && find . -maxdepth 1 -name 'relish-capture-*' -print0 | xargs -0 tar cf -" | tar -xf - -C "$O/$1"
	p 'tail -c 6000000 /var/local/relish-metal.log' > "$O/$1.log"
}
echo "== the driver's log so far"
p 'wc -c < /var/local/relish-metal.log; grep -aE "backboardd\]|SpringBoard\]" /var/local/relish-metal.log | grep -avE "frametimes|completion rows|shaderstats" | tail -n 60000' > "$O/before.log"
wc -l < "$O/before.log"
p "$clear_tmp; touch /var/local/relish-nmb-debug /var/local/relish-nmb-dump-libs; killall -9 backboardd; true"
echo "== The phone resprings. Unlock it, play Minecraft until the glass is clear, then open the App Library."
read -r -p "   With the clear glass on the screen, press Return here: " _
take bad
p "cd /tmp/ && find . -maxdepth 1 -name 'relish-lib-*' -print0 | xargs -0 tar cf -" > "$O/libs.tar"
p "$clear_tmp; killall -9 backboardd; true"
echo "== It resprings once more. Unlock it and open the App Library: the glass should be right now."
read -r -p "   With the right glass on the screen, press Return here: " _
take good
p "$off; $clear_tmp"
echo "== NaN found while wrong / while right"; for n in bad good; do grep -ac 'nan check: pass' "$O/$n.log"; done
grep -a 'nan check: pass' "$O/bad.log" | cut -c1-260 | sort -u -k5 | head -8
echo "== refused or failed in the driver's log before"; grep -aiE 'refused|failed|no function|out of memory' "$O/before.log" | sed 's/^[^:]*:[^:]*:[^ ]* //' | cut -c1-170 | sort | uniq -c | sort -rn | head -12
echo "GLASS CAPTURE DONE: $(find "$O/bad" -name capture.json | wc -l | tr -d ' ') wrong, $(find "$O/good" -name capture.json | wc -l | tr -d ' ') right, saved in research/glass/$(basename "$O")"
