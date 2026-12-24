#!/bin/sh
# What crashed today and how memory and storage stand, from the running phone; changes nothing on it. On the Mac:
#   sh scripts/ios/health-pull.sh PHONE_IP      (before a reboot: the counters are since boot)
# Result: research/health/MMDD-HHMM/ (gitignored: system logs)
#   crashes/  crash, memory and jetsam reports of the last 24 h     memory.txt  vm counters, processes by size
#   kernel.txt  storage, GPU and memory lines of this boot's kernel log
set -u
[ $# -eq 1 ] || { sed -n 2,6p "$0"; exit 2; }
here=$(cd "$(dirname "$0")/../.." && pwd)
O=$here/research/health/$(date +%m%d-%H%M)
p() { ssh -C -o LogLevel=ERROR -o ConnectTimeout=8 -o HostName="$ip" guac "$@" 2>/dev/null </dev/null; }
ip=$1
p true || { echo "phone not reached at $ip"; exit 1; }
mkdir -p "$O/crashes"
p 'date; uptime; echo "== vm_stat"; vm_stat; echo "== sysctl"; sysctl hw.memsize vm kern.memorystatus_level kern.memorystatus_vm_pressure_level kern.sweet_ufs_stats kern.sweet_ufs_fast kern.sweet_gpufreq_stats; echo "== processes by size (KB)"; ps axo pid,rss,vsz,etime,comm | sort -k2 -n -r | head -40; echo "== newest processes"; ps axo pid,etime,comm | sort -n -r | head -25' > "$O/memory.txt"
p 'dmesg' | grep -aiE "ufs|memorystatus|jetsam|low swap|GPU pool|pool|zone|out of|no pages|exited|crash" | tail -400 > "$O/kernel.txt"
p 'cd /private/var && find mobile/Library/Logs/CrashReporter root/Library/Logs/CrashReporter -type f -mtime -1 -size -4096k 2>/dev/null | tar -cf - -T -' > "$O/crashes.tar"
tar -xf "$O/crashes.tar" -C "$O/crashes" 2>/dev/null
echo "== reports of the last 24 h, newest last"
find "$O/crashes" -type f | sed 's#.*/##' | sed -E 's/^(.*)-(20[0-9]{2}-[0-9]{2}-[0-9]{2}-[0-9]+)/\2  \1/' | sort | tail -30
echo "== memory"
sed -n '/== vm_stat/,/== sysctl/p' "$O/memory.txt" | grep -E "free|active|wired|compress|occupied|Pageouts|Swap"
grep -E "sweet_ufs_stats|memorystatus_level|pressure_level|hw.memsize" "$O/memory.txt"
echo "saved in $O"
