#!/usr/bin/env python3
"""swipe-prof.py DIR [--who NAME] [--swipe N] [--from MS] [--to MS] [--min MS] [--flat]
What a thread spent its time on between --from and --to ms after the finger came down (swipe-prof.sh), as a call tree: ms a swipe, averaged over the swipes of that kind
(N: 0.. in the route's order, -1 all). First a line for each swipe kind: ms of work in every 10 ms."""
import collections, contextlib, gzip, io, os, sys
HERE = os.path.dirname(os.path.abspath(__file__))
def opt(n, d): return type(d)(sys.argv[sys.argv.index(n) + 1]) if n in sys.argv else d
d = sys.argv[1]; who, sw, lo, hi, least = opt('--who', 'SpringBoard'), opt('--swipe', -1), opt('--from', 30.0), opt('--to', 110.0), opt('--min', 0.6)
code = open(os.path.join(HERE, 'hitch-report.py')).read(); code = code[:code.index("head, H, proc, kname")]
h = {'__file__': os.path.join(HERE, 'hitch-report.py'), '__name__': 'h'}; av, sys.argv = sys.argv, ['x', 'y']; exec(compile(code, 'h', 'exec'), h); sys.argv = av
cache = h['Cache'](h['DSC']); machos = {}
play = [int(l.split()[1]) / 1000 for l in open(os.path.join(d, 'play-1.txt'), errors='replace') if l.startswith('g ')]
route = open(os.path.join(d, 'route')).read().strip(); per = {'pages': 6, 'widgets': 2, 'cc': 2}[route]
T, cur = [], None
for l in gzip.open(os.path.join(d, 'prof.txt.gz'), 'rt', errors='replace'):
    f = l.split()
    if not f: continue
    if f[0] == 'Q': cur = {'name': f[2], 'slide': 0, 'img': [], 's': []}; T.append(cur)
    elif f[0] == 'C': cur['slide'] = int(f[1], 16)
    elif f[0] == 'I': cur['img'].append((int(f[1], 16), l.split(' ', 2)[2].strip()))
    elif f[0] == 'S': cur['s'].append((int(f[2]) / 1000, [int(x, 16) for x in f[3:]]))
import bisect
def namer(t):
    memo = {}; t['img'].sort()
    def n(pc):
        if pc in memo: return memo[pc]
        u = pc - t['slide']
        if 0x180000000 <= u < 0x300000000: r = cache.name(u)
        else:
            i = bisect.bisect_right(t['img'], (pc, '\uffff')) - 1
            if i < 0: r = '%x' % pc
            else:
                b, p = t['img'][i]; q = os.path.basename(p)
                if q not in machos: machos[q] = h['Macho'](os.path.join(h['BUNDLE'], q))
                r = f"{q}`{machos[q].name(pc - b) or hex(pc - b)}"
        r = r.split('`', 1)[-1] if '`' in r and not r.startswith(('librelish', 'Native', 'sbkeep')) else r
        memo[pc] = r; return r
    return n
def at(ts):
    i = bisect.bisect_right(play, ts) - 1
    return (i, ts - play[i]) if i >= 0 else (-1, 0)
for t in T:
    s = t['s']; print(f"== {t['name']}: {len(s)} samples")
    row = collections.defaultdict(lambda: collections.Counter()); cnt = collections.Counter(i % per for i in range(len(play)) if s and s[0][0] < play[i] < s[-1][0] - 300)
    seen = {i for i in range(len(play)) if s and s[0][0] < play[i] < s[-1][0] - 300}
    tree = {}; tot = 0
    for k, (ts, pcs) in enumerate(s):
        w = min((s[k + 1][0] - ts) if k + 1 < len(s) else 1, 1.2)
        i, o = at(ts)
        if i not in seen: continue
        if o < 700: row[i % per][int(o // 10)] += w
        if t['name'].startswith(who) and lo <= o < hi and (sw < 0 or i % per == sw):
            if 'n' not in t: t['n'] = namer(t)
            tot += w; node = tree
            chain = [t['n'](a if j == 0 else a - 4) for j, a in enumerate(pcs) if j != 1 or len(pcs) < 3]      # lr repeats the first frame's caller
            if '--flat' in sys.argv: chain = sorted(set(chain))
            for q in (chain if '--flat' in sys.argv else reversed(chain)):
                e = node.setdefault(q, [0, {}]); e[0] += w
                if '--flat' not in sys.argv: node = e[1]
    for k in range(per):
        if cnt[k]: print(f"  swipe {k}: ms of work in each 10 ms from the touch: " + ' '.join('%.0f' % (row[k][j] / cnt[k]) if row[k][j] / cnt[k] >= .5 else '.' for j in range(60)))
    if t['name'].startswith(who):
        N = sum(cnt[k] for k in cnt if sw < 0 or k == sw) or 1
        print(f"  -- {lo:.0f} to {hi:.0f} ms: {tot / N:.1f} ms of work a swipe ({N} swipes)")
        def show(node, dep):
            for q, (w, sub) in sorted(node.items(), key=lambda x: -x[1][0]):
                if w / N < least: continue
                while len(sub) == 1 and dep:                                        # a chain with one way: only its last
                    (q2, (w2, sub2)), = sub.items()
                    if w2 < w * .93: break
                    q, w, sub = q2, w2, sub2
                print(f"{w / N:7.1f}  {'. ' * dep}{q[:150]}"); show(sub, dep + 1)
        if '--flat' in sys.argv:
            for q, (w, _) in sorted(tree.items(), key=lambda x: -x[1][0]):
                if w / N >= least: print(f"{w / N:7.1f}  {q[:170]}")
        else: show(tree, 0)
