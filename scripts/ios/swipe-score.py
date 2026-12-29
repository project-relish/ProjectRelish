#!/usr/bin/env python3
"""swipe-score.py DIR ROUTE [NOTE]: how smooth the played swipes were (swipe-test.sh), from the panel's page flips (play-N.txt).
A swipe's window is WINDOW ms from the finger's coming down. In it, the time between two frames is counted in refreshes of the panel;
every refresh without a new frame is a missed one. The wait for the first frame is given by itself. One line more in scores.tsv."""
import glob, os, re, statistics as st, sys, time

PERIOD = 11.135         # ms, 89.8 Hz: only if state.txt does not have what the kernel measured (kern.sweet_fb_refresh)
WINDOW = {'cc': 700}
DEFAULT = 550           # a page is still moving then

def read(path):
    g, f, state = [], [], '?'
    for l in open(path, errors='replace').read().replace('\0', '').split('\n'):        # sysctl ends its text with a NUL
        p = l.split()
        if p and p[0] == 'play':
            state = p[1]
        elif p and p[0] == 'g':
            g.append((int(p[1]) / 1000, p[2:]))
        elif p and p[0] == 'f':
            f = [int(x) / 1000 for x in p[1:]]
    return state, g, f

def period(d):
    try:
        m = re.search(r'(\d{7,8}) ns = [\d.]+ Hz', open(os.path.join(d, 'state.txt'), errors='replace').read())
    except OSError:
        m = None
    if m:
        return int(m[1]) / 1e6
    print(f'(the panel\'s refresh was not read: {PERIOD} ms taken)')
    return PERIOD

def main():
    d, route, note = sys.argv[1], sys.argv[2], sys.argv[3] if len(sys.argv) > 3 else ''
    win = WINDOW.get(route, DEFAULT)
    ms = period(d)
    print(f'panel: {1000 / ms:.1f} Hz, a refresh every {ms:.2f} ms')
    runs, every = [], {}
    for path in sorted(glob.glob(os.path.join(d, 'play-*.txt'))):
        state, g, f = read(path)
        if state != 'done' or not g or not f:
            print(f'{os.path.basename(path)}: {state}, {len(g)} swipes, {len(f)} frames: left out')
            continue
        missed = shown = 0
        worst, first = [], []
        for i, (t, _) in enumerate(g):
            s = [x for x in f if t <= x < t + win]
            m = w = 0
            if s:
                first.append(s[0] - t)
            else:
                w = win
                m = round(win / ms)
            for a, b in zip(s, s[1:]):
                k = max(0, round((b - a) / ms) - 1)
                m += k
                w = max(w, b - a)
            missed += m
            shown += len(s)
            worst.append(w)
            every.setdefault(i, []).append((m, w))
        runs.append((100 * shown / max(shown + missed, 1), missed / len(g), max(worst), sum(1 for w in worst if w > 34), st.median(first) if first else 0, len(g)))
    if not runs:
        print('nothing to score')
        return 1
    print('run   on time   missed a swipe   worst gap   swipes with a gap over 34 ms   first frame')
    for i, r in enumerate(runs):
        print(f'{i + 1:3d}   {r[0]:5.1f} %   {r[1]:14.1f}   {r[2]:6.0f} ms   {r[3]:15d} of {r[5]:<10d}   {r[4]:6.0f} ms')
    m = [st.median(r[k] for r in runs) for k in range(5)]
    print(f'\nmedian: {m[0]:.1f} % of the refreshes had a new frame, {m[1]:.1f} missed a swipe, worst gap {m[2]:.0f} ms')
    n = {'pages': 6, 'widgets': 2, 'cc': 2}.get(route, 1)
    name = {'pages': ['to the widget page', 'back to page 1', 'to page 2', 'to the App Library', 'back to page 2', 'back to page 1 from 2'],
            'widgets': ['to the widget page', 'back to page 1'], 'cc': ['Control Center opens', 'closes']}.get(route, ['swipe'])
    print('by swipe:  missed (mean)   worst gap')
    for k in range(n):
        v = [x for i, l in every.items() if i % n == k for x in l]
        if v:
            print(f'  {name[k]:24s} {st.mean(x[0] for x in v):6.1f}   {max(x[1] for x in v):6.0f} ms')
    table = os.path.join(os.path.dirname(os.path.abspath(d)), 'scores.tsv')
    new = not os.path.exists(table)
    with open(table, 'a') as t:
        if new:
            t.write('time\troute\truns\ton_time_%\tmissed_a_swipe\tworst_ms\tswipes_over_34ms\tfirst_frame_ms\tnote\n')
        t.write('\t'.join([time.strftime('%Y-%m-%d %H:%M'), route, str(len(runs))] + ['%.1f' % x for x in m] + [note.replace('\t', ' ')]) + '\n')
    return 0

sys.exit(main())
