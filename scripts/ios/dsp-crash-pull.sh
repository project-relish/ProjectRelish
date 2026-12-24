#!/bin/sh
# After a Qualcomm crashdump at boot: how far wland (modem), adspd (audio) and slpid (sensors) got before it. On the Mac, from
# the next boot that comes up:   sh scripts/ios/dsp-crash-pull.sh PHONE_IP
# Changes nothing on the phone. Result: research/motion/MMDD-HHMM-crash/ (gitignored: system logs)
set -u
[ $# -eq 1 ] || { sed -n 2,4p "$0"; exit 2; }
O=$(cd "$(dirname "$0")/../.." && pwd)/research/motion/$(date +%m%d-%H%M)-crash
mkdir -p "$O"
p() { ssh -C -o LogLevel=ERROR -o ConnectTimeout=8 -o HostName="$ip" guac "$@" 2>/dev/null </dev/null; }
ip=$1
p true || { echo "phone not reached at $ip"; exit 1; }
p 'date; sysctl kern.boottime; echo "unfinished early starts:"; cat /var/local/slpid.early' | tee "$O/state.txt"
p 'sysctl kern.sweet_log_prev' > "$O/prev-kernel.txt"
for f in slpid wland adspd; do p "tail -c 400000 /var/local/$f.out" > "$O/$f.out"; done
echo "== sensors, the last starts"; grep -aE "^daemon:|^boot:|^qmp:|smmu fault|FAILURE|ERR-FATAL" "$O/slpid.out" | tail -45
echo "== Wi-Fi, the last starts"; grep -aE "^wland up|^up:|ERR-FATAL|failed" "$O/wland.out" | tail -24
echo "== audio, the last starts"; grep -aE "^serve:|^boot:|^qmp:" "$O/adspd.out" | tail -20
echo "== kernel log of the boot before: $(wc -c < "$O/prev-kernel.txt") bytes, its end:"; tail -25 "$O/prev-kernel.txt" | cut -c1-200
echo "saved in $O"
