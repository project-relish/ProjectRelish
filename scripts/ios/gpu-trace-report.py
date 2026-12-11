#!/usr/bin/env python3
"""gpu-trace-report.py frames.trace [--top N]
Summarise the render server's GPU frame trace (NativeAdrenoMetal with diag=1 gpu-trace=1: 72-byte TraceRec records,
NativeBridgeMetalFrontend.mm "frame trace"). Uses the type 7 records (a render pass from Turnip's ring: size, GMEM or
SYSMEM, attachments, draws, format, kpx, and when the GPU began and ended it) to show where the GPU's time goes:
render passes grouped by size, mode and format, with their count, draws and GPU milliseconds, and the share of all
pass time; plus the GPU-busy share of the captured span. Command buffers (type 1) give the frame count."""
import collections, struct, sys

path = sys.argv[1]
top = int(sys.argv[sys.argv.index('--top') + 1]) if '--top' in sys.argv else 30
data = open(path, 'rb').read()
REC = struct.Struct('<IIQQQQIIIIIIII')
passes, cbs = [], []
for off in range(0, len(data) - REC.size + 1, REC.size):
    typ, idx, t0, t1, t2, t3, a, b, c, d, tid, cpu0, cpu1, tid2 = REC.unpack_from(data, off)
    if typ == 7 and t2 and t3 > t2:
        passes.append((t0, a & 0xffff, a >> 16, b & 0xff, (b >> 8) & 0xff, (b >> 16) & 0xff, c & 0xffff, c >> 16, d,
                       t2, t3))
    elif typ == 1 and t3:
        cbs.append((t0, t3))
if not passes:
    sys.exit('no render passes with GPU times in the trace (diag=1 and gpu-trace=1 on, and the render server restarted?)')
passes.sort(key=lambda p: p[9])
span = (passes[-1][10] - passes[0][9]) / 1e6
busy, end = 0, 0
for p in passes:                       # union of the passes' GPU intervals
    b0, b1 = max(p[9], end), p[10]
    if b1 > b0:
        busy += b1 - b0
    end = max(end, p[10])
total = sum(p[10] - p[9] for p in passes)
MODE = {0: 'GMEM', 1: 'SYS-auto', 2: 'SYS'}
groups = collections.defaultdict(lambda: [0, 0, 0, 0])
for p in passes:
    key = (f'{p[1]}x{p[2]}', MODE.get(p[3], str(p[3])), p[7], p[4], 'L' if p[5] & 8 else '-', 'S' if p[5] & 16 else '-')
    g = groups[key]
    g[0] += 1
    g[1] += p[6]
    g[2] += p[10] - p[9]
    g[3] = max(g[3], p[10] - p[9])
print(f'{len(passes)} render passes over {span:.1f} s of GPU time line; GPU busy {100 * busy / 1e6 / span:.0f}% of it; '
      f'{len(cbs)} command buffers ({len(cbs) / span:.0f}/s)')
print(f'{"size":>11} {"mode":>8} {"vkfmt":>5} {"col":>3} ld st {"passes":>6} {"/s":>5} {"draws":>7} {"GPU ms":>8} '
      f'{"avg us":>7} {"max us":>7} {"share":>6}')
for key, g in sorted(groups.items(), key=lambda kv: -kv[1][2])[:top]:
    size, mode, fmt, col, ld, st = key
    print(f'{size:>11} {mode:>8} {fmt:>5} {col:>3} {ld}  {st}  {g[0]:>6} {g[0] / span:>5.0f} {g[1]:>7} {g[2] / 1000:>8.1f} '
          f'{g[2] / g[0]:>7.0f} {g[3]:>7} {100 * g[2] / total:>5.1f}%')
