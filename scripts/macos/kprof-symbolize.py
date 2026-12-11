#!/usr/bin/env python3
"""kprof-symbolize.py REPORT KERNEL: put function names on a kernel_task interrupt-PC profile (2026-12-11).

  REPORT  the text of `sysctl -n kern.sweet_profile` after `sysctl -w kern.sweet_profile="kernel_task SECS"`
  KERNEL  the prelinked kernel that is running (build.sh: ../build/<device>-macos-<name>/prelink/
          mach.development.sweet.kexts; the payload is not slid, so its addresses are the report's)

Prints the report with "pc FUNCTION (lr CALLER)" after each sample line, then a total per function over all CPUs.
Uses Xcode's atos. Writes nothing.
"""
import collections, re, subprocess, sys

rep, kern = sys.argv[1], sys.argv[2]
text = open(rep, errors='replace').read().replace('\\n', '\n')
lines = text.splitlines()
addrs = sorted({a for l in lines for a in re.findall(r'(?:pc|lr) (0x[0-9a-f]+)', l)})
# the profiler keeps the low 39 bits (PROF_VA_MASK); kernel addresses are 0xffffff80_00000000 and up
full = lambda a: '0x%x' % (int(a, 16) | 0xffffff8000000000)
names = {}
if addrs:
    out = subprocess.run(['xcrun', 'atos', '-arch', 'arm64', '-o', kern] + [full(a) for a in addrs],
                         capture_output=True, text=True).stdout
    for a, n in zip(addrs, out.splitlines()):
        names[a] = re.sub(r' \(in [^)]*\)', '', n).strip()
total = collections.Counter()
for l in lines:
    m = re.match(r'\s+(\d+) pc (0x[0-9a-f]+) lr (0x[0-9a-f]+)', l)
    if m:
        n, pc, lr = int(m.group(1)), m.group(2), m.group(3)
        f = names.get(pc, pc)
        total[f] += n
        print(f'{l}\n      {f}   <- {names.get(lr, lr)}')
    else:
        print(l)
print('\n== by function, all CPUs')
for f, n in total.most_common(25):
    print(f'{n:7d}  {f}')
