#!/bin/bash
# What does Liquid Glass's frosted fill read when the glass is clear, and which process holds the GPU's memory? Log lines only, no recording of pictures.
# Needs relish-gpu 401 or later. On the Mac:
#   bash scripts/ios/glass-log.sh PHONE_IP            turns the log on, resprings, waits for the glass to go wrong (or not), fetches
#   bash scripts/ios/glass-log.sh PHONE_IP --fetch    only fetches what the last run logged (it stays on the phone)
# The glass does not have to become right again. Result: research/glass/log-MMDD-HHMM/ (gitignored)
set -u
[ $# -ge 1 ] || { sed -n 2,7p "$0"; exit 2; }
R=$(cd "$(dirname "$0")/../.." && pwd); ip=$1; O=$R/research/glass/log-$(date +%m%d-%H%M)
p() { ssh -C -o LogLevel=ERROR -o ConnectTimeout=8 -o HostName="$ip" guac "$@" 2>/dev/null </dev/null; }
p true || { echo "phone not reached at $ip"; exit 1; }
trap 'p "rm -f /var/local/relish-nmb-glass-log"' EXIT; trap 'exit 130' INT TERM
mkdir -p "$O"
memory() { p "date -u +%H:%M:%S; sysctl hw.memsize kern.memorystatus_level kern.memorystatus_vm_pressure_level vm.page_free_count vm.page_speculative_count vm.page_purgeable_count vm.pages_grabbed kern.sweet_surface_bytes kern.sweet_surface_refused kern.sweet_gpu_pool; sysctl vm | grep -i wire; sysctl vm | grep -E 'compress(or|ed).*(bytes|count|used|size|pages)' | head -20; echo '   pid       KB  name'; ps axo pid,rss,comm | sort -k2 -n -r | head -25"; }
if [ "${2:-}" != --fetch ]; then
	p "find /tmp/ -maxdepth 1 -name 'relish-glass-*' -exec rm -f {} +; touch /var/local/relish-nmb-glass-log; /var/local/bin/relish-settingsd do respring"
	echo "== respring; the log runs from its start"
	echo "== 1. Unlock, open the App Library (frosted).  2. Safari, phone sideways, back upright.  3. The App Library again (clear)."
	printf '%s\n' "   g and Return while it looks right (1), Return alone while it is clear (3), then q and Return."
	while read -r a; do
		case $a in q) break ;; g) w=right ;; *) w=WRONG ;; esac
		p "echo \$(date -u +%H:%M:%S) $w" | tee -a "$O/marks.txt"
	done
	p 'rm -f /var/local/relish-nmb-glass-log'
fi
echo "== memory now"; memory | tee "$O/memory.txt"
p dmesg > "$O/kernel.txt"
echo "== fetching the log (the last run's)"
# from the last time the switch went on in backboardd
p "L=/var/local/relish-metal.log; n=\$(grep -an 'backboardd\]: switch glass-log: on' \$L | tail -1 | cut -d: -f1); [ -n \"\$n\" ] && tail -n +\$n \$L | grep -aE 'glass-|refused|switch|frametimes 10|frame gap|system memory|slow|put right' | head -c 40000000" > "$O/metal.log"
p "tail -c 60000000 /var/local/relish-metal.log | grep -aE 'MB of system memory|put right' | tail -400" > "$O/held.log"
mkdir -p "$O/pictures"; p "cd /tmp/ && find . -maxdepth 1 -name 'relish-glass-*' -print0 | xargs -0 tar cf -" | tar -xf - -C "$O/pictures"
echo "== pictures: $(ls "$O/pictures" | grep -c picture)"
echo "== GPU buffers each process holds (its last line), and texture states put right"
python3 - "$O" <<'P'
import re, sys
last = {}
for l in open(sys.argv[1] + '/held.log', errors='replace'):
    m = re.search(r'\[(\d+ [^\]]+)\]: (.*)', l)
    if m: last[m[1], 'put right' in m[2] and m[2].split('(')[0]] = l.split()[0][:9] + ' ' + m[2]
for k, v in last.items(): print('  %-34s %s' % (k[0], v))
P
python3 - "$O" <<'P'
import collections, re, sys
O = sys.argv[1]; S = collections.OrderedDict(); n = 0
for l in open(O + '/metal.log', errors='replace'):
    m = re.search(r'^(\d\d:\d\d:\d)\d\S* .*\[(\d+) backboardd\]: glass-log: \S+ \w+ \d+x\d+ \w+: (\d+) draws, fill (\d+) other (\d+)', l)
    if not m: continue
    n += 1
    if int(m[3]) < 20: continue
    c = S.setdefault((m[1] + '0', m[2]), collections.Counter()); c['fill' if int(m[4]) else 'outline, no fill' if int(m[5]) else 'no glass'] += 1
print(n, 'passes logged; every 10 s (frames of over 20 draws):')
for (t, pid), c in S.items(): print(' ', t, 'backboardd', pid, dict(c))
R = collections.Counter()
for l in open(O + '/metal.log', errors='replace'):
    for part in l.split(' | reads')[1:]:
        R[' '.join('%s %s' % (i, 'never' if b == 'never' else 'target' if b.startswith('the') else 'old' if int(b.split()[0]) > 100 else 'new') for i, b in re.findall(r' (\d+):0x\S+ \S+ \S+ \(([^)]*)\)', part))] += 1
E = H = 0; seen = collections.defaultdict(list)
for l in open(O + '/metal.log', errors='replace'):
    if 'glass-end:' not in l: continue
    for part in l.split(' | ')[1:]:
        E += 1; H += 'CHANGED' in part
        m = re.search(r'(\[.*?\]) (\w{16}).* bgr (\d+) (\d+) (\d+) rough (\d+)', part)
        if m: seen[m[1], m[2]].append(tuple(map(int, m.groups()[2:])))
print(E, 'fills finished,', H, 'with uniforms changed before the GPU was done')
jump = sum(max(abs(a - b) for a, b in zip(x, y)) > 12 for v in seen.values() for x, y in zip(v, v[1:]))
print(len(seen), 'different fills; the same fill came out visibly different from one time to the next', jump, 'times')
print('read back by the client:', sum('glass-read:' in l for l in open(O + '/metal.log', errors='replace')))
print('what the fill read (texture index: written lately, long ago, never):')
for k, v in R.most_common(12): print('  %5d  %s' % (v, k))
if not n: print('no glass-log lines: relish-gpu 401 not on the phone, or the switch was never on')
P
echo "== the tint: what iOS asked for (face opacity) and what was drawn, for the large pieces of glass"
python3 - "$O" <<'P'
# A wrong fill is a right one without its tint: 8 to 11 steps darker on every channel, which is what face_opacity = 0 draws (tried on the Mac's GPU, 2026-12-28).
# Asked for 1 and drawn without: the driver. Asked for 0: iOS itself (SpringBoard or Core Animation) wants clear glass.
import collections, re, struct, sys
P, F, marks, n = {}, collections.OrderedDict(), [], 0
try: marks = [l.split()[:2] for l in open(sys.argv[1] + '/marks.txt')]
except OSError: pass
for l in open(sys.argv[1] + '/metal.log', errors='replace'):
    m = re.search(r'backboardd\]: glass-params (\w{16}) \[.*?\] (\w+)', l)
    if m: P[m[1]] = bytes.fromhex(m[2]); n += 1
    if 'backboardd]: glass-end' not in l: continue
    for part in l.split(' | ')[1:]:
        m = re.match(r'\S+ \[(\d+), (\d+), (\d+), (\d+)\] (\w{16}).*? bgr (\d+) (\d+) (\d+)', part)
        if not m or int(m[3]) * int(m[4]) < 60000: continue
        q = P.get(m[5]); h = lambda o: struct.unpack_from('<e', q, o)[0]
        # (the fill that computes its shape has its settings in another order: a highlight of negative height gives it away)
        ask = 'not logged' if q is None or len(q) < 226 else 'computed shape' if h(216) < 0 else 'opacity %.2f offset %.3f' % (h(182), h(86))
        c = F.setdefault(', '.join(m.groups()[:4]), collections.OrderedDict())
        k = (ask, ' '.join(m.groups()[5:8])); t = l[:8]
        c[k] = (c[k][0], t, c[k][2] + 1) if k in c else (t, t, 1)
print('settings logged:', n, '(it stops at 6000)', ' marks:', ' '.join('%s=%s' % tuple(m) for m in marks if len(m) == 2))
for r, c in sorted(F.items(), key=lambda x: -sum(v[2] for v in x[1].values()))[:8]:
    print('  glass at', r)
    for (ask, bgr), (a, b, k) in list(c.items())[:10]: print('    %s-%s %4d times: asked %-28s drawn bgr %s' % (a, b, k, ask, bgr))
P
echo "GLASS LOG DONE: research/glass/$(basename "$O")"
