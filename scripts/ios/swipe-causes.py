#!/usr/bin/env python3
"""swipe-causes.py DIR... [--stacks N]: only what counts in the score (swipe-score.py): the missed refreshes inside the swipes' windows, by swipe and time since the finger
came down, each with the late frame the kernel recorded for it (hitch-N.txt): who used the CPU, which thread was waited for, what the stacks say. Several tests are added up."""
import collections, glob, io, os, re, sys, contextlib
HERE = os.path.dirname(os.path.abspath(__file__))
dirs = [a for a in sys.argv[1:] if os.path.isdir(a)]
nst = int(sys.argv[sys.argv.index('--stacks') + 1]) if '--stacks' in sys.argv else 25
sys.path.insert(0, HERE)
src = open(os.path.join(HERE, 'swipe-score.py')).read().replace('\nsys.exit(main())', '')
score = {'__file__': os.path.join(HERE, 'swipe-score.py'), '__name__': 'score'}
exec(compile(src, 'swipe-score.py', 'exec'), score)
NAMES = {'pages': ['>widgets', '>1', '>2', '>library', '<2', '<1 from 2'], 'widgets': ['>widgets', '>1'], 'cc': ['cc opens', 'cc closes']}

def hitch(path):
    """hitch-report.py's own reading and naming, without its text"""
    code = open(os.path.join(HERE, 'hitch-report.py')).read()
    old, sys.argv = sys.argv, ['x', path]
    g = {'__file__': os.path.join(HERE, 'hitch-report.py'), '__name__': 'hitch'}
    try:
        with contextlib.redirect_stdout(io.StringIO()):
            exec(compile(code, 'hitch-report.py', 'exec'), g)
    except SystemExit:
        pass
    sys.argv = old
    return g

missed, norec, rec = collections.Counter(), 0, []
total = 0
by_time = collections.Counter()
for d in dirs:
    route = d.rstrip('/').rsplit('-', 1)[-1]
    win = score['WINDOW'].get(route, score['DEFAULT'])
    with contextlib.redirect_stdout(io.StringIO()):
        ms = score['period'](d)
    nm = NAMES.get(route, ['swipe'])
    for p in sorted(glob.glob(os.path.join(d, 'play-*.txt'))):
        state, g, f = score['read'](p)
        h = hitch(p.replace('play-', 'hitch-'))
        H = h['H']
        for i, (t, _) in enumerate(g):
            s = [x for x in f if t <= x < t + win]
            total += 1
            for a, b in zip(s, s[1:]):
                k = max(0, round((b - a) / ms) - 1)
                if not k:
                    continue
                missed[nm[i % len(nm)]] += k
                by_time[int((b - t) // 50) * 50] += k
                # the hand-over that came late lies up to three refreshes before its flip
                c = [x for x in H if -3.5 * ms < x['at'] / 1 - b < 2]
                if c:
                    x = max(c, key=lambda x: x['gap'])
                    rec.append((k, nm[i % len(nm)], b - t, b - a, x, h, p))
                else:
                    norec += k
                    rec.append((k, nm[i % len(nm)], b - t, b - a, None, h, p))
n = sum(missed.values())
print(f'{n} missed refreshes in {total} swipes ({n / max(total, 1):.2f} a swipe); {norec} without a late hand-over in the kernel\'s record')
print('by swipe: ' + ', '.join(f'{k} {v}' for k, v in missed.most_common()))
print('by time since the finger came down: ' + ', '.join(f'{k}: {by_time[k]}' for k in sorted(by_time)))
cause, cpu, waits = collections.Counter(), collections.defaultdict(list), collections.Counter()
stacks = collections.defaultdict(collections.Counter)
leaf = collections.defaultdict(collections.Counter)
for k, sw, at, gap, x, h, p in rec:
    if not x:
        cause['handed over in time, shown late'] += k
        continue
    cause[h['cause'](x)[0]] += k
    seen = collections.Counter()
    for c in x['C']:
        seen[(c['name'], h['kname'].get(c['tid'], ''))] += c['cpu']
    for s in x['S']:
        if not s['how'].isupper():
            continue
        who = (s['name'], {'M': 'main', 'S': 'render'}.get(s['how'], 'other'))
        fr = h['frames'](s)
        for q in set(fr):
            if not h['DULL'].search(q):
                stacks[who][h['clean'](q)] += s['n']
        leaf[who]['*'] += s['n']
print('\n== cause (missed refreshes)')
for c, k in cause.most_common():
    print(f'  {k:4d}  {c}')
print(f'\n== stacks inside those frames (share of the thread\'s samples)')
for who, c in sorted(leaf.items(), key=lambda x: -x[1]['*'])[:6]:
    print(f"-- {who[0]} {who[1]}: {c['*']} samples")
    for q, m in stacks[who].most_common(nst):
        print(f"   {100 * m / c['*']:4.0f}%  {q}")
print('\n== the longest')
for k, sw, at, gap, x, h, p in sorted(rec, key=lambda r: -r[3])[:14]:
    print(f"{sw} +{at:.0f} ms: {gap:.0f} ms without a new frame ({os.path.basename(p)})", end='')
    if not x:
        print(': no record')
        continue
    print(f": hand-over gap {x['gap'] / 1000:.0f} ms, {': '.join(h['cause'](x))}")
    print('      ' + ', '.join(f"{c['name']}/{c['tid']} {c['cpu'] / 1000:.0f}" + (f" +{c['runq'] / 1000:.0f}q" if c['runq'] > 1500 else '') for c in x['C'][:7]) + f"; GPU {x['gpu']}/{x['samples']}")
    d = collections.Counter()
    for s in x['S']:
        if s['how'].isupper():
            d[(s['name'], s['how'], h['telling'](s))] += s['n']
    for (a, b, c), m in d.most_common(5):
        print(f'      {m}x {a} {b} {c}')
