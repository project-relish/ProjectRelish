#!/bin/sh
# Why does the interface stutter? Records every late frame while you use the phone, then names the causes. On the Mac:
#   sh scripts/ios/hitch.sh PHONE_IP [SECONDS]        (default 60; relish58 and later; no reboot or respring between runs)
# Kernel side: bsd/dev/sweet_hitch.c (kern.sweet_hitch, off outside a run). Output: research/hitch/TIME/
#   hitch.txt    the records        report.txt    hitch-report.py's account of them
# The app names and code addresses in it stay on this Mac (research/ is not in the repo).
set -eu
[ $# -ge 1 ] || { sed -n 2,7p "$0"; exit 2; }
here=$(cd "$(dirname "$0")/../.." && pwd)
P="ssh -o LogLevel=ERROR -o HostName=$1 guac"
secs=${2:-60}
O=$here/research/hitch/$(date +%m%d-%H%M%S)
$P 'sysctl kern.sweet_hitch=1' 2>/dev/null || { echo "no recorder in this kernel (needs relish58)"; exit 1; }
mkdir -p "$O"
echo "GO: $secs s. Do what stutters: swipe home pages, open and close apps, scroll, pull down Control Center"
sleep "$secs"
echo "STOP"
$P 'sysctl kern.sweet_hitch=0 >/dev/null; sysctl -n kern.sweet_hitch_log' 2>/dev/null > "$O/hitch.txt"
$P 'sysctl kern.sweet_cpufreq_stats; sysctl kern.sweet_gpufreq_stats; sysctl kern.sweet_fb_refresh' 2>/dev/null > "$O/state.txt" || true
python3 "$here/scripts/ios/hitch-report.py" "$O/hitch.txt" | tee "$O/report.txt"
echo "== done: $O"
