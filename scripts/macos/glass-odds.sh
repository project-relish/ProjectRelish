#!/bin/bash
# macOS: glass that is there in some redraws and gone in others: how often, with each of the driver's live switches. glass-sweep.sh measures each switch
# once, which says nothing about a fault that comes and goes. Here the switches take turns, ROUNDS times; each turn the Dock starts again and with it the
# whole screen. "There" = the place is much less sharp than its sharpest reading (frosted). All switches off again at the end. On the Mac, Maps open on
# the phone with its sidebar in sight, nothing touched meanwhile:
#   bash scripts/macos/glass-odds.sh PHONE_IP [ROUNDS [SWITCH ...]]      -> research/glass/odds-MMDD-HHMM.txt; about 6 s a turn
set -u
[ $# -ge 1 ] || { sed -n 2,7p "$0"; exit 2; }
R=$(cd "$(dirname "$0")/../.." && pwd); ip=$1; N=${2:-8}; shift; [ $# -gt 0 ] && shift
SW=${*:-gmem wait-idle no-dedupe flush-passes flush-all no-fb-barrier}
O=$R/research/glass/odds-$(date +%m%d-%H%M).txt; mkdir -p "$R/research/glass"
H="-C -o LogLevel=ERROR -o ConnectTimeout=10 -o ServerAliveInterval=5 -o ServerAliveCountMax=6 -o HostName=$ip"
off="cd /var/local && rm -f relish-nmb-glass-log $(for s in $SW; do printf 'relish-nmb-%s ' "$s"; done)"
trap 'ssh $H guacmac "$off" </dev/null' EXIT; trap 'exit 130' INT TERM
{ echo "SW='$SW' N=$N"; cat <<'PHONE'
L=/var/local/relish-metal.log; V=/var/local/relish-nmb
touch $V-glass-log; sleep 1
for n in $(seq 1 $N); do for s in nothing $SW; do
	[ "$s" = nothing ] || touch "$V-$s"
	from=$(stat -f %z $L); sleep 1.3; killall Dock; sleep 4
	tail -c +$((from + 1)) $L | grep -a 'WindowServer\]: glass-end' | grep -oaE '\[[0-9]+, [0-9]+, [0-9]+, [0-9]+\] [0-9a-f]{16}( CHANGED)? bgr [0-9]+ [0-9]+ [0-9]+ rough [0-9]+' |
		sed -E "s/^\[([0-9]+), ([0-9]+), ([0-9]+), ([0-9]+)\].*bgr ([0-9]+) ([0-9]+) ([0-9]+) rough ([0-9]+)/$n $s \1,\2,\3x\4 \5 \6 \7 \8/"
	[ "$s" = nothing ] || rm -f "$V-$s"
done; done
rm -f $V-glass-log; sysctl -n kern.sweet_gpu_stuck | head -1 | sed 's/^/# /'
PHONE
} | ssh $H guacmac 'bash -s' > "$O.raw" 2>&1
python3 - "$O.raw" <<'P' | tee "$O"
import collections, sys
last = {}; order = []; places = []
for l in open(sys.argv[1], errors='replace'):
    w = l.split()
    if len(w) != 7 or not w[0].isdigit(): continue
    if w[1] not in order: order.append(w[1])
    if w[2] not in places: places.append(w[2])
    last[(w[2], w[1], w[0])] = tuple(map(int, w[3:]))      # the turn's last redraw of the place
big = [p for p in places if int(p.split(',')[2].split('x')[0]) * int(p.split('x')[1]) >= 6000]
for p in big[:6]:
    v = collections.Counter(x for k, x in last.items() if k[0] == p)
    print('==', p, ' readings (blue green red rough: times):', ', '.join('%d/%d/%d/%d: %d' % (*x, c) for x, c in v.most_common(6)))
    for s in order: print('   %-15s' % s, ' '.join('%3d' % x[3] for k, x in last.items() if k[0] == p and k[1] == s))
P
grep '^#' "$O.raw"; echo "whole: $O"
