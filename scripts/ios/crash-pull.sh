#!/bin/bash
# The crash reports of the last minutes, from the phone. On the Mac:
#   bash scripts/ios/crash-pull.sh PHONE_IP [MINUTES]     (default 60)      Result: research/crash/MMDD-HHMM/ (gitignored)
set -u
[ $# -ge 1 ] || { sed -n 2,3p "$0"; exit 2; }
R=$(cd "$(dirname "$0")/../.." && pwd); ip=$1; m=${2:-60}; O=$R/research/crash/$(date +%m%d-%H%M)
p() { ssh -C -o LogLevel=ERROR -o ConnectTimeout=8 -o HostName="$ip" guac "$@" 2>/dev/null </dev/null; }
p true || { echo "phone not reached at $ip"; exit 1; }
mkdir -p "$O"
p "cd /private/var && find mobile/Library/Logs/CrashReporter root/Library/Logs/CrashReporter -type f -mmin -$m -size -4096k 2>/dev/null | tar -cf - -T -" | tar -xf - -C "$O" 2>/dev/null
p "tail -400 /var/local/relish-metal.log" > "$O/relish-metal.log"
p "sysctl -n kern.sweet_gpu_stuck" > "$O/gpu-stuck.txt"
echo "== the last $m minutes"; find "$O" -type f -name '*.ips*' | sed 's#.*/##' | sort | tail -30
echo "$O"
