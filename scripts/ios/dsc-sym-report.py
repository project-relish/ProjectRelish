#!/usr/bin/env python3
"""dsc-sym-report.py SAMPLES.txt [--dsc DIR] [--top N] [--image NAME]
Symbolicate a tsample capture against the iOS 27.2 dyld shared cache's local symbols (the .symbols subcache, which
holds the private names: ObjC methods, Swift and C statics) and print self/total profiles by function.
Frames outside the cache stay image+offset. --image limits the 'total' table to frames of that image."""
import bisect, collections, os, struct, sys

def arg(n, d):
    return sys.argv[sys.argv.index(n) + 1] if n in sys.argv else d

path = sys.argv[1]
dsc = os.path.expanduser(arg('--dsc', os.path.join(os.path.dirname(os.path.abspath(__file__)),
      '../../ios-sweet-latest/research/ios27.2/dsc-system')))
top = int(arg('--top', '40'))
only = arg('--image', None)

slide, images, samples = 0, {}, []
for line in open(path, errors='replace'):
    if line.startswith('C '):
        slide = int(line.split()[1], 16)
    elif line.startswith('I '):
        _, base, p = line.rstrip('\n').split(' ', 2)
        images[int(base, 16)] = p
    elif line.startswith('S '):
        samples.append([int(x, 16) for x in line.split()[2:]])
bases = sorted(images)

main = open(os.path.join(dsc, 'dyld_shared_cache_arm64e'), 'rb')
h = main.read(0x400)
mo = struct.unpack_from('<I', h, 0x10)[0]
cbase = struct.unpack_from('<Q', h, mo)[0]
io, ic = struct.unpack_from('<2I', h, 0x1c0)
main.seek(io)
idata = main.read(ic * 32)
cache_imgs = {}
for i in range(ic):
    a, _, _, po, _ = struct.unpack_from('<QQQII', idata, i * 32)
    main.seek(po)
    cache_imgs[main.read(256).split(b'\0')[0].decode()] = a

symf = open(os.path.join(dsc, 'dyld_shared_cache_arm64e.symbols'), 'rb')
sh = symf.read(0x400)
lso = struct.unpack_from('<Q', sh, 0x48)[0]
symf.seek(lso)
nlo, nlc, sto, sts, eno, enc = struct.unpack('<6I', symf.read(24))
symf.seek(lso + eno)
entries = {}
edata = symf.read(enc * 16)
for i in range(enc):
    off, start, cnt = struct.unpack_from('<QII', edata, i * 16)
    entries[cbase + off] = (start, cnt)

def strat(o):
    symf.seek(lso + sto + o)
    b = symf.read(512)
    return b.split(b'\0')[0].decode(errors='replace')

tables = {}
def table(loaded_base):
    if loaded_base in tables:
        return tables[loaded_base]
    p = images.get(loaded_base)
    t = None
    ua = cache_imgs.get(p)
    if ua is not None and ua + slide == loaded_base and ua in entries:
        start, cnt = entries[ua]
        symf.seek(lso + nlo + start * 16)
        nd = symf.read(cnt * 16)
        syms = []
        for i in range(cnt):
            strx, typ, sect, desc, val = struct.unpack_from('<IBBHQ', nd, i * 16)
            if typ & 0xe0 or (typ & 0x0e) != 0x0e or val == 0:
                continue
            syms.append((val, strx))
        syms.sort()
        t = ([a for a, _ in syms], [s for _, s in syms], {})
    tables[loaded_base] = t
    return t

def name(pc):
    i = bisect.bisect_right(bases, pc) - 1
    if i < 0:
        return '?%x' % pc
    b = bases[i]
    img = os.path.basename(images[b])
    t = table(b)
    if t:
        addrs, strs, cache = t
        j = bisect.bisect_right(addrs, pc - slide) - 1
        if j >= 0 and pc - slide - addrs[j] < 0x40000:
            s = cache.get(strs[j])
            if s is None:
                s = cache[strs[j]] = strat(strs[j])
            return f'{img}`{s}'
    return f'{img}+{pc - b:#x}'

selfc, totc = collections.Counter(), collections.Counter()
for s in samples:
    names = [name(pc) for pc in s]
    selfc[names[0]] += 1
    for n in set(names):
        if only is None or n.startswith(only + '`') or n.startswith(only + '+'):
            totc[n] += 1
N = len(samples) or 1
print(f'{len(samples)} samples, slide {slide:#x}')
if '--stalls' in sys.argv:
    # runs of consecutive samples where the thread was not parked in mach_msg (libsystem_kernel+0xcd4): long ones are
    # the main thread stuck in one piece of work (a sample is ~4 ms apart, plus tsample's own overhead)
    idle = [name(s[0]) == 'libsystem_kernel.dylib+0xcd4' for s in samples]
    runs, i = [], 0
    while i < len(idle):
        if idle[i]:
            i += 1
            continue
        j = i
        while j < len(idle) and not idle[j]:
            j += 1
        runs.append((i, j - i))
        i = j
    skip = ('CFRunLoop', 'GSEvent', 'GetHardwareKeyboard', 'UIApplicationSceneKeyboard', 'GCC_except', '_start',
            '__pthread', 'UIApplicationMain', '_main')
    for start, ln in sorted(runs, key=lambda r: -r[1])[:int(arg('--stalls', '5'))]:
        c = collections.Counter()
        for smp in samples[start:start + ln]:
            for n in set(name(pc).split('`')[-1] for pc in smp):
                c[n] += 1
        print(f'\n### stall at sample {start}: {ln} samples busy in a row (~{ln * 4} ms or more)')
        for n, k in c.most_common(60):
            if k >= ln * 0.3 and not any(x in n for x in skip):
                print(f'  {100 * k / ln:4.0f}%  {n[:120]}')
    sys.exit(0)
print('\n== self (innermost frame) ==')
for n, c in selfc.most_common(top):
    print(f'{100*c/N:5.1f}%  {n}')
print('\n== total (anywhere on the stack)' + (f', {only} only' if only else '') + ' ==')
for n, c in totc.most_common(top):
    print(f'{100*c/N:5.1f}%  {n}')
