#!/bin/bash
# Why is an app or game slow? 20 s of it while you play: frame times with the CPU's and GPU's share, where the app's threads spend their time,
# whether its frames go through the kernel's scaler, and the clock speeds. No reboot or respring. With "clock" as a third word then 25 s more with the GPU's clock by the
# other rule (kern.sweet_gpufreq_frame_us 5500: the longest piece of work, relish115 and later; 0: the average load), to compare; it goes back to how it was. On the Mac:
#   bash scripts/ios/app-slow.sh PHONE_IP minecraftpe          (the app's process name)
# Result: research/slow/NAME-MMDD-HHMM/ (gitignored). The frame time switch goes back to how it was.
set -u
[ $# -eq 2 ] || [ "${3:-}" = clock ] || { sed -n 2,6p "$0"; exit 2; }
ip=$1 name=$2
here=$(cd "$(dirname "$0")/../.." && pwd)
O=$here/research/slow/$name-$(date +%m%d-%H%M)
p() { ssh -o LogLevel=ERROR -o ConnectTimeout=8 -o HostName="$ip" guac "$@" 2>/dev/null </dev/null; }
p true || { echo "phone not reached at $ip"; exit 1; }
p "killall -0 '$name'" || { echo "$name is not running: open it, go into a world, then run this again"; exit 1; }
# the sampler (relish-userland/ios/jb/swprof.c), built and put on the phone when it changed
U=$here/../relish-userland/ios/jb; W=$(mktemp -d); tag=$(cksum < "$U/swprof.c" | cut -d' ' -f1)
if [ "$(p 'cat /var/local/bin/swprof.tag')" != "$tag" ]; then
	xcrun --sdk iphoneos clang -arch arm64 -mios-version-min=16.0 -isysroot "$(xcrun --sdk iphoneos --show-sdk-path)" -O2 -Wall -o "$W/swprof" "$U/swprof.c" &&
	codesign -f -s - --entitlements "$U/tsample.plist" "$W/swprof" 2>/dev/null &&
	ssh -o LogLevel=ERROR -o ConnectTimeout=8 -o HostName="$ip" guac "cat > /var/local/bin/swprof.new && chmod 755 /var/local/bin/swprof.new && mv /var/local/bin/swprof.new /var/local/bin/swprof && echo $tag > /var/local/bin/swprof.tag" < "$W/swprof" 2>/dev/null ||
	{ echo "the sampler could not be built or sent"; rm -rf "$W"; exit 1; }
fi
rm -rf "$W"
sw=/var/local/relish-nmb-frametimes
had=$(p "[ -e $sw ] && echo yes")
off="true"; [ "$had" = yes ] || off="rm -f $sw"
p "[ -e $sw ] || touch $sw"
clock=$(p 'sysctl -n kern.sweet_gpufreq_frame_us' | tr -dc 0-9)
trap 'p "$off; [ -z \"$clock\" ] || sysctl kern.sweet_gpufreq_frame_us=$clock"' EXIT; trap 'exit 130' INT TERM
state='sysctl kern.sweet_scaler_stats; sysctl kern.sweet_cpufreq_stats; sysctl kern.sweet_gpufreq_stats; sysctl kern.sweet_fb_refresh; sysctl kern.sweet_yield_sleeps; dmesg | grep -a -c "RECOVER.*stuck"'
echo ">>> Get to where it is slow, then press Return here and keep playing until it says STOP (about 40 seconds)."
read -r _
mkdir -p "$O"
from=$(p 'wc -c < /var/local/relish-metal.log' | tr -dc 0-9); from=${from:-0}
p "$state" > "$O/before.txt"
echo "GO: keep playing"
pid=$(p "grep -a ' $name\]' /var/local/relish-metal.log | tail -1" | sed -n 's/.*\[\([0-9]*\) .*/\1/p')
# every thread's core, priority and (kernel relish74) CPU time, ten times over the run
for i in 1 2 3 4 5 6 7 8 9 10; do
	{ echo "== $i $(date +%s)"; p "sysctl kern.sweet_sched_info=x:=$pid >/dev/null; sysctl -n kern.sweet_sched_info"; echo; } >> "$O/threads.txt"
	[ $i != 5 ] || p "$state" > "$O/middle.txt"
	sleep 2
done
p "$state" > "$O/after.txt"
echo "now what the drawing and the main thread do, 10 s more"
p "/var/local/bin/swprof 10 1000 $name:f $name:m > /var/tmp/swprof.txt 2>/var/tmp/swprof.err; cat /var/tmp/swprof.err"
ssh -C -o LogLevel=ERROR -o ConnectTimeout=10 -o HostName="$ip" guac 'cat /var/tmp/swprof.txt; rm -f /var/tmp/swprof.txt /var/tmp/swprof.err' </dev/null 2>/dev/null | gzip > "$O/prof.txt.gz"
turn=$(p 'wc -c < /var/local/relish-metal.log' | tr -dc 0-9)
if [ -n "$clock" ] && [ "${3:-}" = clock ]; then
	other=5500; [ "$clock" = 0 ] || other=0
	p "sysctl kern.sweet_gpufreq_frame_us=$other >/dev/null; date -u +%H:%M:%S" > "$O/clock.txt"
	echo "second half: the other clock rule, keep playing the same way"
	for i in 1 2 3 4; do sleep 6; p 'sysctl kern.sweet_gpufreq_stats' >> "$O/clock.txt"; done
fi
echo "STOP"
p "tail -c +$((from + 1)) /var/local/relish-metal.log" > "$O/everyone.log"
p "tail -c +$((${turn:-0} + 1)) /var/local/relish-metal.log" | grep -a " $name\]" > "$O/driver-clock.log"
grep -a " $name\]" "$O/everyone.log" > "$O/driver.log"
echo "== frames ($name)"; grep -a "frametimes 10 s" "$O/driver.log" | cut -c1-420
[ "${3:-}" != clock ] || echo "== frames with the other clock rule (the first line is half and half)"; [ "${3:-}" != clock ] || grep -a "frametimes 10 s" "$O/driver-clock.log" | cut -c1-420
echo "== GPU clock before, in the middle, after; then with the other rule"
grep -h gpufreq_stats "$O/before.txt" "$O/middle.txt" "$O/after.txt" "$O/clock.txt" 2>/dev/null | sed 's/.*gov/gov/' | cut -c1-200
echo "== game threads (driver 437 and later)"; p "grep -a 'game threads' /var/local/relish-metal.log | tail -3"
echo "== where the driver waited"; grep -a "frametimes kernel calls" "$O/driver.log" | tail -1 | cut -c1-600
echo "== scaler, before and after"; for f in before after; do grep -a scaler_stats "$O/$f.txt" | cut -c1-300; done
echo "== threads that ran most (CPU ms over the run; the cores they were seen on: 0-3 slow, 4-7 fast)"
python3 - "$O/threads.txt" <<'PY'
import re, sys
rounds = open(sys.argv[1], errors='replace').read().split('== ')[1:]
seen = {}
for r in rounds:
    for tid, cpu, qos, pri, ms, name in re.findall(r'thread=(\d+) cpu=(-?\d+) qos=(\S+) base_pri=(\d+) ms=(\d+) name=(.*)', r):
        seen.setdefault(tid, []).append((int(cpu), qos, int(ms), 'priority ' + pri + '  ' + name.replace('\0', '')))
rows = sorted(((v[-1][2] - v[0][2], v) for v in seen.values()), key=lambda x: -x[0])
for ms, v in rows[:14]:
    print('%6d ms  cores %-20s %-18s %s' % (ms, ''.join(str(x[0]) for x in v), v[-1][1], v[-1][3]))
if not rows:
    print('no CPU times (kernel before relish74)')
PY
grep -a yield_sleeps "$O/before.txt" "$O/after.txt"
echo "== the drawing and the main thread"; python3 "$here/scripts/ios/app-prof.py" "$O" --top 16 | cut -c1-170
echo "$O"
