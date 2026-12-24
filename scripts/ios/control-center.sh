#!/bin/bash
# What Control Center costs the GPU, pass by pass, and which of the driver's three tile memory rules is cheapest
# (relish-gpu 368, patches/mesa/0043). On the Mac:
#   bash scripts/ios/control-center.sh PHONE_IP
# The phone resprings twice (the driver reads its switches when backboardd starts). Result: research/control/MMDD-HHMM/
# (gitignored).
set -u
[ $# -eq 1 ] || { sed -n 2,7p "$0"; exit 2; }
R=$(cd "$(dirname "$0")/../.." && pwd)
G=$(cd "$R/../relish-gpu" && pwd) || exit 1
ip=$1
O=$R/research/control/$(date +%m%d-%H%M)
p() { ssh -o LogLevel=ERROR -o ConnectTimeout=8 -o HostName="$ip" guac "$@" </dev/null; }
p true || { echo "phone not reached at $ip"; exit 1; }
D=/var/local/relish-gputrace
off='rm -f /var/local/relish-nmb-gputrace /var/local/relish-nmb-gmem-ab'
trap 'p "$off"' EXIT
mkdir -p "$O"
r0=$(p 'sysctl -n kern.sweet_gpu_stuck' | head -1)
p "mkdir -p $D; chmod 1777 $D; rm -f $D/backboardd-*.csv; printf backboardd > /var/local/relish-nmb-gputrace; : > /var/local/relish-nmb-gmem-ab; killall -9 backboardd" || exit 1
echo "== The phone resprings. Unlock it, then open and close Control Center for about 20 seconds,"
echo "   leaving it open a moment each time. Then press Return here."
read -r _
f=$(p "ls -t $D/backboardd-*.csv 2>/dev/null | head -1")
[ -n "$f" ] || { echo "no trace: is driver 368 installed?"; p "$off; killall -9 backboardd"; exit 1; }
p "$off; killall -9 backboardd; sleep 1; true"
n=$(p "wc -c < $f" | tr -d ' ')
ssh -C -o LogLevel=ERROR -o ConnectTimeout=8 -o HostName="$ip" guac "cat $f" </dev/null > "$O/backboardd-1.csv"
[ "$(wc -c < "$O/backboardd-1.csv" | tr -d ' ')" = "$n" ] || { echo "the trace did not arrive whole; it is still on the phone: $f"; exit 1; }
p "rm -f $D/backboardd-*.csv"
echo "== the three rules"; python3 "$G/tools/gputrace-rules.py" "$O/backboardd-1.csv"
echo; echo "== where the GPU time goes"; python3 "$G/tools/gputrace-summary.py" "$O/backboardd-1.csv" --top 15
echo; echo "== GPU resets before: $r0"; echo "              after:  $(p 'sysctl -n kern.sweet_gpu_stuck' | head -1)"
gzip -f "$O/backboardd-1.csv"
echo "saved in $O"
