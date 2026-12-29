#!/usr/bin/env python3
"""app-prof.py DIR [--top N] [--thread INDEX]
What the drawing and the main thread of an app did (app-slow.sh, prof.txt.gz): how much of the time each ran, in whose code, the functions it was in
(with all they call, "in"; itself, "self"), and what it waited in."""
import bisect, collections, gzip, os, sys
HERE = os.path.dirname(os.path.abspath(__file__))
def opt(n, d): return type(d)(sys.argv[sys.argv.index(n) + 1]) if n in sys.argv else d
d, top, only = sys.argv[1], opt('--top', 25), opt('--thread', -1)
code = open(os.path.join(HERE, 'hitch-report.py')).read(); code = code[:code.index("head, H, proc, kname")]
h = {'__file__': os.path.join(HERE, 'hitch-report.py'), '__name__': 'h'}; av, sys.argv = sys.argv, ['x', 'y']; exec(compile(code, 'h', 'exec'), h); sys.argv = av
cache = h['Cache'](h['DSC']); machos = {}
T = []
for l in gzip.open(os.path.join(d, 'prof.txt.gz'), 'rt', errors='replace'):
    f = l.split()
    if not f: continue
    if f[0] == 'Q': T.append({'name': f[2], 'slide': 0, 'img': [], 'S': [], 'W': []})
    elif f[0] == 'C': T[-1]['slide'] = int(f[1], 16)
    elif f[0] == 'I': T[-1]['img'].append((int(f[1], 16), l.split(' ', 2)[2].strip()))
    elif f[0] in 'SW': T[-1][f[0]].append((int(f[2]) / 1000, [int(x, 16) for x in f[3:]]))
if not T: sys.exit('no samples')
def namer(t):
    memo = {}; t['img'].sort()
    def n(pc):
        if pc in memo: return memo[pc]
        u = pc - t['slide']
        if 0x180000000 <= u < 0x300000000: r = ('system', cache.name(u))
        else:
            i = bisect.bisect_right(t['img'], (pc, '\uffff')) - 1
            if i < 0: r = ('?', '%x' % pc)
            else:
                b, p = t['img'][i]; q = os.path.basename(p); s = None
                if q.startswith(('librelish', 'NativeAdreno')):
                    if q not in machos: machos[q] = h['Macho'](next(x for x in (os.path.join(h['BUNDLE'][:-6] + 'dSYM/Contents/Resources/DWARF', q), os.path.join(h['BUNDLE'], q)) if os.path.exists(x)))
                    s = machos[q].name(pc - b)
                r = ('driver' if q.startswith(('librelish', 'NativeAdreno')) else 'app', f"{q}`{s or hex(pc - b)}")
        memo[pc] = r; return r
    return n
for k, t in enumerate(T):
    if only >= 0 and k != only: continue
    n = namer(t); S = t['S']; al = sorted(x[0] for x in S + t['W'])
    if not S: print(f'-- thread {k}: no samples'); continue
    print(f"-- {['the drawing thread', 'the main thread'][k] if k < 2 else k}: {len(S)} samples running" + (f", {len(t['W'])} waiting ({100 * len(S) / len(al):.0f} % of the time running)" if t['W'] else f" in {(al[-1] - al[0]) / 1000:.1f} s"))
    who, inn, slf = collections.Counter(), collections.Counter(), collections.Counter()
    for _, pcs in S:
        ch = [n(a if j == 0 else a - 4) for j, a in enumerate(pcs) if j != 1 or len(pcs) < 3]
        kinds = {c[0] for c in ch}
        who['our driver' if 'driver' in kinds else 'the app itself' if ch[0][0] == 'app' else 'system functions the app called'] += 1
        slf[ch[0][1]] += 1
        for x in {c[1] for c in ch}: inn[x] += 1
    print('   ' + ', '.join(f'{a} {100 * c / len(S):.0f} %' for a, c in who.most_common()))
    for title, c in (('in', inn), ('self', slf)):
        for a, m in c.most_common(top): print(f'   {title:4} {100 * m / len(S):5.1f} %  {a[:140]}')
    if t['W']:
        w = collections.Counter()
        for _, pcs in t['W']:
            ch = [n(a if j == 0 else a - 4) for j, a in enumerate(pcs) if j != 1 or len(pcs) < 3]
            w[' < '.join(c[1].split('`')[-1][:44] for c in ch[:5])] += 1
        for a, m in w.most_common(8): print(f"   wait {100 * m / len(al):5.1f} % of the time  {a}")
