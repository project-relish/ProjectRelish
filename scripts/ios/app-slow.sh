#!/bin/bash
# Why is an app or game slow? 20 s of it while you play: frame times with the CPU's and GPU's share, where the app's threads spend their time,
# whether its frames go through the kernel's scaler, and the clock speeds. No reboot or respring. On the Mac:
#   bash scripts/ios/app-slow.sh PHONE_IP minecraftpe          (the app's process name)
# Result: research/slow/NAME-MMDD-HHMM/ (gitignored). The frame time switch goes back to how it was.
set -u
[ $# -eq 2 ] || { sed -n 2,6p "$0"; exit 2; }
ip=$1 name=$2
here=$(cd "$(dirname "$0")/../.." && pwd)
O=$here/research/slow/$name-$(date +%m%d-%H%M)
p() { ssh -o LogLevel=ERROR -o ConnectTimeout=8 -o HostName="$ip" guac "$@" 2>/dev/null </dev/null; }
p true || { echo "phone not reached at $ip"; exit 1; }
p "killall -0 '$name'" || { echo "$name is not running: open it, go into a world, then run this again"; exit 1; }
sw=/var/local/relish-nmb-frametimes
had=$(p "[ -e $sw ] && echo yes")
[ "$had" = yes ] || trap 'p "rm -f $sw"' EXIT
p "[ -e $sw ] || touch $sw"
state='sysctl kern.sweet_scaler_stats; sysctl kern.sweet_cpufreq_stats; sysctl kern.sweet_gpufreq_stats; sysctl kern.sweet_fb_refresh; sysctl kern.sweet_yield_sleeps; dmesg | grep -a -c "RECOVER.*stuck"'
echo ">>> Get to where it is slow, then press Return here and keep playing for 25 seconds."
read -r _
mkdir -p "$O"
from=$(p 'wc -c < /var/local/relish-metal.log' | tr -dc 0-9); from=${from:-0}
p "$state" > "$O/before.txt"
p "sysctl kern.sweet_profile='$name 20' >/dev/null"
echo "GO: keep playing"
pid=$(p "grep -a ' $name\]' /var/local/relish-metal.log | tail -1" | sed -n 's/.*\[\([0-9]*\) .*/\1/p')
# every thread's core, priority and (kernel relish74) CPU time, ten times over the run
for i in 1 2 3 4 5 6 7 8 9 10; do
	{ echo "== $i $(date +%s)"; p "sysctl kern.sweet_sched_info=x:=$pid >/dev/null; sysctl -n kern.sweet_sched_info"; echo; } >> "$O/threads.txt"
	[ $i != 5 ] || p "$state" > "$O/middle.txt"
	sleep 2
done
echo "STOP"
p 'sysctl -n kern.sweet_profile' > "$O/profile.txt"
p "$state" > "$O/after.txt"
p "tail -c +$((from + 1)) /var/local/relish-metal.log" > "$O/everyone.log"
grep -a " $name\]" "$O/everyone.log" > "$O/driver.log"
echo "== frames ($name)"; grep -a "frametimes 10 s" "$O/driver.log" | cut -c1-420
echo "== where the driver waited"; grep -a "frametimes kernel calls" "$O/driver.log" | tail -1 | cut -c1-600
echo "== scaler, before and after"; for f in before after; do grep -a scaler_stats "$O/$f.txt" | cut -c1-300; done
echo "== profile"; sed -n 1,3p "$O/profile.txt" | cut -c1-200
echo "== threads that ran most (CPU ms over the run; the cores they were seen on: 0-3 slow, 4-7 fast)"
python3 - "$O/threads.txt" <<'PY'
import re, sys
rounds = open(sys.argv[1], errors='replace').read().split('== ')[1:]
seen = {}
for r in rounds:
    for tid, cpu, qos, ms, name in re.findall(r'thread=(\d+) cpu=(-?\d+) qos=(\S+) base_pri=\d+ ms=(\d+) name=(.*)', r):
        seen.setdefault(tid, []).append((int(cpu), qos, int(ms), name.replace('\0', '')))
rows = sorted(((v[-1][2] - v[0][2], v) for v in seen.values()), key=lambda x: -x[0])
for ms, v in rows[:14]:
    print('%6d ms  cores %-20s %-18s %s' % (ms, ''.join(str(x[0]) for x in v), v[-1][1], v[-1][3]))
if not rows:
    print('no CPU times (kernel before relish74)')
PY
grep -a yield_sleeps "$O/before.txt" "$O/after.txt"
ls -l "$O" | awk '{print $5,$9}'; echo "$O"
