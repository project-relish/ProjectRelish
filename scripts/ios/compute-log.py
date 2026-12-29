#!/usr/bin/env python3
"""For compute-test.sh --log. Copyright 2026 Project Relish. MIT
  compute-log.py log.txt names.txt               prints what the driver refused (up to 403: gave to metal2vulkan) and why; the kernels' names to names.txt
  compute-log.py --recipes recipes.tar names.txt bc.txt    the phone's files (bitcode and recipes) of these kernels to bc.txt"""
import collections, re, struct, sys, tarfile

if sys.argv[1] == '--recipes':
    names = set(open(sys.argv[3]).read().split('\n')) - {''}
    out, found = set(), set()
    for m in (t := tarfile.open(sys.argv[2])):
        d = t.extractfile(m).read()
        # relish_gallium.c rg_air_kernel_recipe: magic, entry, count, 16 bytes a constant, the bitcode's BLAKE3
        end = d.index(b'\0', 4)
        entry = d[4:end].decode('utf-8', 'replace')
        if entry not in names:
            continue
        at = end + 1 + 3 & ~3
        n, = struct.unpack_from('<I', d, at)
        key = d[at + 4 + 16 * n:][:32]
        found.add(entry)
        out |= {m.name.removeprefix('./'), 'bc/%s.bc' % key.hex()}
    open(sys.argv[4], 'w').write('\n'.join(sorted(out)))
    print('== %d of the %d kernels have a recipe on the phone' % (len(found), len(names)))
    sys.exit()

why, names, last, draw = collections.Counter(), {}, {}, collections.Counter()
lines = open(sys.argv[1], errors='replace').readlines()
# every install ends with the precompile (relish-air-warm): what came before it was an older driver, or not used since
start = max((n + 1 for n, l in enumerate(lines) if ' relish-air-warm]' in l), default=0)
for line in lines[start:]:
    who = re.search(r'\[([^\]]*)\]', line)
    who = who.group(1) if who else '?'
    m = re.search(r'(?:metal2vulkan|pipeline refused): kernel (.*?): (.*)', line)
    if m:
        k, w = m.groups()
        w = re.sub(r' \(block .*', '', w)
        w = re.sub(r' -- .*', '', w)
        why[who.split(' ', 1)[-1], w] += 1
        names.setdefault((who.split(' ', 1)[-1], w), set()).add(k)
        continue
    m = re.search(r'stays on metal2vulkan: (.*)|pipeline (?:through metal2vulkan|refused): (.*)', line)
    if m:
        draw[who.split(' ', 1)[-1], re.sub(r' \(block .*| -- .*', '', m.group(1) or m.group(2))] += 1
        continue
    m = re.search(r'start: (\d+) by relish alone, (\d+) by metal2vulkan.*?compute (\d+) / (\d+) / (\d+)', line)
    if m:
        last[who] = m.groups()
    m = re.search(r'start: (\d+) made, (\d+) refused; compute (\d+) / (\d+)', line) # since 404
    if m:
        last[who] = m.groups() + ('0',)
print('== kernels refused, by process and reason, since the last install')
for (who, w), n in why.most_common(40):
    k = sorted(names[who, w])
    print('%4d %s: %s\n       %s%s' % (len(k), who, w[:200], ', '.join(k[:12]), ' and %d more' % (len(k) - 12) if len(k) > 12 else ''))
if not why:
    print('none')
print('== drawing refused, by process and reason')
for (who, w), n in draw.most_common(40):
    print('%4d %s: %s' % (n, who, w[:220]))
if not draw:
    print('none')
print('== pipelines of each process: drawing made, refused; compute made, refused (up to 403, for refused: by metal2vulkan), later given to metal2vulkan')
for who, n in list(last.items())[-30:]:
    print('  %s: %s, %s; %s, %s, %s' % (who, *n))
open(sys.argv[2], 'w').write('\n'.join(sorted(set().union(*names.values()))) if names else '')
