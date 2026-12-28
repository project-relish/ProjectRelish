#!/bin/bash
# Which part of the GPU driver makes Liquid Glass clear after landscape? Turns one part of it off at a time, 10 s each, while the glass
# is clear, and reads from the driver's log what colour the glass comes out. A search only: everything is back on at the end.
# On the Mac, with the glass clear (no respring before it; if it is right, turn Safari sideways once and back):
#   bash scripts/ios/glass-probe.sh PHONE_IP
# Result: research/glass/probe-MMDD-HHMM/ (gitignored). Can be run again; needs relish-gpu 400.
set -u
[ $# -eq 1 ] || { sed -n 2,8p "$0"; exit 2; }
R=$(cd "$(dirname "$0")/../.." && pwd); ip=$1; O=$R/research/glass/probe-$(date +%m%d-%H%M)
p() { ssh -C -o LogLevel=ERROR -o ConnectTimeout=8 -o HostName="$ip" guac "$@" 2>/dev/null </dev/null; }
p true || { echo "phone not reached at $ip"; exit 1; }
S="no-cull no-dedupe flush-passes sysmem no-texture-pool no-heap-alias"
off="cd /var/local && rm -f relish-nmb-glass-log $(for s in $S; do printf 'relish-nmb-%s ' "$s"; done)"
trap 'p "$off"' EXIT; trap 'exit 130' INT TERM
mkdir -p "$O"
p 'touch /var/local/relish-nmb-glass-log'
read -r -p "== With the glass clear: press Return, then swipe App Library, page before it, App Library ..., resting a second on each, until this is done (75 s). " _
for s in none $S; do
	[ "$s" = none ] || p "touch /var/local/relish-nmb-$s"
	echo "$(p 'date -u +%H:%M:%S') $s" | tee -a "$O/marks.txt"
	sleep 10
	[ "$s" = none ] || p "rm -f /var/local/relish-nmb-$s"
done
echo "$(p 'date -u +%H:%M:%S') end" | tee -a "$O/marks.txt"
p "$off"
p "tail -c 30000000 /var/local/relish-metal.log | grep -aE 'backboardd\]: (glass-|switch)'" > "$O/metal.log"
python3 - "$O" <<'P' | tee "$O/result.txt"
import collections, re, sys
O = sys.argv[1]
M = [l.split() for l in open(O + '/marks.txt')]
W = collections.OrderedDict((n, collections.defaultdict(collections.Counter)) for _, n in M[:-1])
on = {}
for l in open(O + '/metal.log', errors='replace'):
    t = l[:8]; w = None
    for (a, n), (b, _) in zip(M, M[1:]):
        if a <= t < b: w = n
    if not w: continue
    m = re.search(r'switch (\S+): on', l)
    if m: on.setdefault(m[1], t)
    if 'glass-end:' not in l: continue
    F = collections.defaultdict(list)
    for part in l.split(' | ')[1:]:
        q = re.search(r'\[(\d+), (\d+), (\d+), (\d+)\] \w{16}.* bgr (\d+ \d+ \d+)', part)
        if q: F[tuple(map(int, q.groups()[:4]))].append(q[5])
    for r, c in F.items():
        # drawn once a frame: with the shape image; three times: with the computed shape
        k = {(1232, 388): 'dock', (1148, 2353): 'folders', (349, 195): 'widget'}.get(r[2:])
        if k: W[w][k + (' image' if len(c) == 1 or k == 'folders' else ' computed')][c[0]] += 1
for n, d in W.items():
    print('%-16s seen by the driver: %s' % (n, on.get(n, '-' if n == 'none' else 'NO')))
    for k in sorted(d): print('      %-18s %s' % (k, ', '.join('%s (%d)' % x for x in d[k].most_common(5))))
P
echo "GLASS PROBE DONE: research/glass/$(basename "$O")"
