#!/usr/bin/env python3
"""hitch-report.py HITCH.txt [--dsc DIR] [--bundle DIR] [--worst N]
What made frames late: the records of kern.sweet_hitch_log (bsd/dev/sweet_hitch.c has their format) with names from the
iOS 27.2 shared cache's symbols and the GPU driver's own. Each late frame gets one cause (who was busy, or what the thread
everything waited for was stuck in), then the causes are added up."""
import bisect, collections, os, re, struct, sys

def arg(n, d):
    return sys.argv[sys.argv.index(n) + 1] if n in sys.argv else d

HERE = os.path.dirname(os.path.abspath(__file__))
DSC = os.path.expanduser(arg('--dsc', os.path.join(HERE, '../../../../ios-sweet-latest/research/ios27.2/dsc-system')))
BUNDLE = arg('--bundle', os.path.join(HERE, '../../../relish-gpu/out/m5-plugin-ios27/NativeAdrenoMetal.bundle'))
WORST = int(arg('--worst', '20'))
HINT = {0: 'something in the kernel', 1: 'a kernel lock', 2: 'a message', 3: 'a message', 4: 'room to send a message',
        5: 'a message on its way', 6: 'a semaphore', 7: 'a kernel lock', 8: 'a kernel lock', 9: 'a kernel lock', 10: 'a lock',
        11: 'a mutex', 12: 'a read-write lock', 13: 'a read-write lock', 14: 'a condition variable', 15: 'work (parked)',
        16: 'a dispatch queue', 18: 'free memory or work of another thread in the kernel', 20: 'the memory compressor', 22: 'a memory page',
        23: 'a memory page', 25: 'paging', 27: 'free memory', 28: 'paging', 29: 'paging'}

class Cache:
    """names in the shared cache, by unslid address"""
    def __init__(self, d):
        self.ok, self.t, self.dir = False, {}, d
        try:
            m = open(os.path.join(d, 'dyld_shared_cache_arm64e'), 'rb')
            self.f = open(os.path.join(d, 'dyld_shared_cache_arm64e.symbols'), 'rb')
        except OSError as e:
            print(f'(no shared cache for names: {e})')
            return
        h = m.read(0x400)
        base = struct.unpack_from('<Q', h, struct.unpack_from('<I', h, 0x10)[0])[0]
        io, ic = struct.unpack_from('<2I', h, 0x1c0)
        m.seek(io)
        d = m.read(ic * 32)
        self.img = []
        for i in range(ic):
            a, _, _, po, _ = struct.unpack_from('<QQQII', d, i * 32)
            m.seek(po)
            self.img.append((a, os.path.basename(m.read(256).split(b'\0')[0].decode())))
        self.img.sort()
        self.at = [a for a, _ in self.img]
        self.lso = struct.unpack_from('<Q', self.f.read(0x400), 0x48)[0]
        self.f.seek(self.lso)
        self.nlo, _, self.sto, _, eno, enc = struct.unpack('<6I', self.f.read(24))
        self.f.seek(self.lso + eno)
        e = self.f.read(enc * 16)
        self.ent = {}
        for i in range(enc):
            off, start, cnt = struct.unpack_from('<QII', e, i * 16)
            self.ent[base + off] = (start, cnt)
        # every subcache's mappings, to reach each image's own symbol table (its exported names)
        self.maps = []
        for n in sorted(os.listdir(self.dir)):
            if re.fullmatch(r'dyld_shared_cache_arm64e(\.\d+(\.\w+)?)?', n):
                f = open(os.path.join(self.dir, n), 'rb')
                h = f.read(0x20)
                if h[:4] != b'dyld':
                    continue
                mo, mc = struct.unpack_from('<2I', h, 0x10)
                f.seek(mo)
                d = f.read(mc * 32)
                for i in range(mc):
                    va, size, fo = struct.unpack_from('<3Q', d, i * 32)
                    self.maps.append((va, va + size, fo, f))
        self.ok = True

    def read(self, va, n):
        for lo, hi, fo, f in self.maps:
            if lo <= va < hi:
                f.seek(fo + va - lo)
                return f.read(n)
        return b''

    def exports(self, a):
        """[(address, name)] of the image at a, from its own symbol table"""
        h = self.read(a, 32)
        out, link, sym = [], None, None
        if len(h) < 32:
            return out
        nc, sz = struct.unpack_from('<2I', h, 16)
        d, q = self.read(a + 32, sz), 0
        for _ in range(nc):
            c, l = struct.unpack_from('<2I', d, q)
            if c == 0x19 and d[q + 8:q + 18] == b'__LINKEDIT':
                va, _, fo = struct.unpack_from('<3Q', d, q + 24)
                link = (va, fo)
            elif c == 2:
                sym = struct.unpack_from('<4I', d, q + 8)
            q += l
        if not link or not sym:
            return out
        so, n, to, ts = sym
        t = self.read(link[0] + so - link[1], n * 16)
        for i in range(len(t) // 16):
            x, typ, _, _, v = struct.unpack_from('<IBBHQ', t, i * 16)
            if not typ & 0xe0 and typ & 0x0e == 0x0e and v:
                out.append((v, link[0] + to - link[1] + x))
        return out

    def syms(self, a):
        if a not in self.t:
            start, cnt = self.ent.get(a, (0, 0))
            self.f.seek(self.lso + self.nlo + start * 16)
            d, s = self.f.read(cnt * 16), []
            for i in range(cnt):
                x, typ, _, _, v = struct.unpack_from('<IBBHQ', d, i * 16)
                if not typ & 0xe0 and typ & 0x0e == 0x0e and v:
                    s.append((v, x))
            s += [(v, -x) for v, x in self.exports(a)]      # negative: the name's own address
            s.sort()
            self.t[a] = s
        return self.t[a]

    def name(self, pc):
        i = bisect.bisect_right(self.at, pc) - 1 if self.ok else -1
        if i < 0:
            return '%x' % pc
        a, img = self.img[i]
        s = self.syms(a)
        j = bisect.bisect_right(s, (pc, 1 << 40)) - 1
        if j >= 0 and pc - s[j][0] < 0x40000:
            if s[j][1] < 0:
                return img + '`' + self.read(-s[j][1], 400).split(b'\0')[0].decode(errors='replace')
            self.f.seek(self.lso + self.sto + s[j][1])
            return img + '`' + self.f.read(400).split(b'\0')[0].decode(errors='replace')
        return f'{img}+{pc - a:#x}'

class Macho:
    """names in a local copy of an image outside the cache"""
    def __init__(self, path):
        self.s = []
        try:
            d = open(path, 'rb').read()
        except OSError:
            return
        o = struct.unpack('>5I', d[8:28])[2] if d[:4] == b'\xca\xfe\xba\xbe' else 0
        q = o + 32
        for _ in range(struct.unpack_from('<I', d, o + 16)[0]):
            c, l = struct.unpack_from('<2I', d, q)
            if c == 2:
                so, n, to, _ = struct.unpack_from('<4I', d, q + 8)
                for i in range(n):
                    x, typ, _, _, v = struct.unpack_from('<IBBHQ', d, o + so + i * 16)
                    if not typ & 0xe0 and typ & 0x0e == 0x0e and v:
                        e = d.index(b'\0', o + to + x)
                        self.s.append((v, d[o + to + x:e].decode(errors='replace')))
            q += l
        self.s.sort()

    def name(self, off):
        j = bisect.bisect_right(self.s, (off, '\uffff')) - 1
        return self.s[j][1] if j >= 0 and off - self.s[j][0] < 0x20000 else None

head, H, proc, kname = '', [], {}, {}
last = None
for line in open(sys.argv[1], errors='replace'):
    f = line.split()
    if line.startswith('hitch 1:'):
        head = line.strip()
    elif not f:
        continue
    elif f[0] == 'H' and len(f) >= 12:
        H.append({'n': int(f[1]), 'at': int(f[2]), 'gap': int(f[3]), 'touch': int(f[4]), 'samples': int(f[5]), 'gpu': int(f[6]),
                  'mhz': f[7:11], 'idle': int(f[11]), 'C': [], 'W': [], 'S': [], 'K': [], 'M': None})
    elif f[0] == 'C' and H and len(f) == 11:
        H[-1]['C'].append(dict(tid=int(f[1]), pid=int(f[2]), name=f[3], cpu=int(f[4]), big=int(f[5]), runq=int(f[6]),
                               blocked=int(f[7]), pri=int(f[9]), cpus=f[10]))
    elif f[0] == 'W' and H and len(f) >= 10:
        H[-1]['W'].append(dict(tid=int(f[1]), pid=int(f[2]), name=f[3], at=int(f[4]), len=int(f[5]), hint=int(f[6]),
                               by=int(f[7]), byname=f[9]))
    elif f[0] == 'S' and H and len(f) >= 7:
        H[-1]['S'].append(dict(pid=int(f[1]), name=f[2], tid=int(f[3]), how=f[4], n=int(f[5]), a=[int(x, 16) for x in f[6:]]))
    elif f[0] == 'M' and H and len(f) == 6:
        H[-1]['M'] = [int(x) for x in f[1:]]
    elif f[0] == 'K' and H and len(f) >= 5:
        H[-1]['K'].append(line.strip())
    elif f[0] == 'N' and len(f) >= 3:
        kname[int(f[1])] = ' '.join(f[2:])
    elif f[0] == 'P' and len(f) >= 5:
        last = proc[int(f[1])] = {'name': f[2], 'slide': int(f[3], 16), 'img': []}
    elif f[0] == 'img' and last is not None and len(f) >= 3 and f[1].startswith('0x'):
        last['img'].append((int(f[1], 16), line.rstrip('\n').split(' ', 2)[2]))
for p in proc.values():
    p['img'].sort()

cache, machos, memo = Cache(DSC), {}, {}
def name(pid, pc):
    k = (pid, pc)
    if k not in memo:
        p = proc.get(pid)
        if not p:
            memo[k] = '%x' % pc
        elif 0x180000000 <= pc - p['slide'] < 0x300000000 and pc >= 0x180000000:
            memo[k] = cache.name(pc - p['slide'])
        else:
            i = bisect.bisect_right(p['img'], (pc, '\uffff')) - 1
            if i < 0:
                memo[k] = '%x' % pc
            else:
                b, path = p['img'][i]
                base = os.path.basename(path)
                if base not in machos:
                    machos[base] = Macho(os.path.join(BUNDLE, base))
                memo[k] = f'{base}`{machos[base].name(pc - b) or hex(pc - b)}'
    return memo[k]

def frames(s):
    return [name(s['pid'], a if i == 0 else a - 4) for i, a in enumerate(s['a'])]

SHADER = re.compile(r'\bir3_|\bnir_|air_to_nir|air_run|libvulkan_freedreno.*(compile|shader)|newRenderPipelineState|newComputePipelineState|'
                    r'newLibrary|newFunction|makeRenderPipeline|relish-air|_compile_', re.I)
DULL = re.compile(r'libsystem_kernel|libsystem_pthread|libsystem_platform|libdispatch|CFRunLoop|GSEventRunModal|UIApplicationMain|dyld|'
                  r'libobjc|`_?main$|^[0-9a-f]+$|libsystem_c|CoreFoundation\+0x')
PARKED = re.compile(r'CFRunLoopServiceMachPort|CFRunLoopRun$|_dispatch_mgr|__workq_kernreturn|_pthread_wqthread')

def clean(n):
    return re.sub(r'\s+', ' ', n)[:110]

def telling(s):
    """the innermost frame that says what it was doing"""
    fr = frames(s)
    for n in fr:
        if not DULL.search(n):
            return clean(n)
    return clean(fr[0])

def parked(s):
    fr = frames(s)
    first = [n for n in fr if not re.search(r'libsystem_kernel|libsystem_pthread', n)]
    return bool(first) and bool(PARKED.search(first[0]))

def draws(pid, nm):
    """does it make frames? SpringBoard, backboardd and apps; a daemon only takes CPU time from them"""
    p = proc.get(pid)
    path = p['img'][0][1] if p and p['img'] else ''
    return nm in ('SpringBoard', 'backboardd') or '/Applications/' in path or ('.app/' in path and 'ReportCrash' not in path)

def cause(h):
    """(short cause, detail)"""
    n = max(h['samples'], 1)
    busy, stuck, shader = collections.Counter(), {}, None
    who = {}
    for s in h['S']:
        if not draws(s['pid'], s['name']):
            continue
        k = (s['name'], 'main' if s['how'] in 'Mm' else 'render' if s['how'] in 'Ss' and s['name'] == 'backboardd' else 'other')
        if s['how'].isupper():
            busy[k] += s['n']
            who.setdefault(k, []).append(s)
            if any(SHADER.search(x) for x in frames(s)):
                shader = shader or s
        elif s['how'] == 'm' and s['name'] != 'backboardd' and not parked(s):
            if k not in stuck or stuck[k]['n'] < s['n']:
                stuck[k] = s
    runq = [c for c in h['C'] if c['runq'] > h['gap'] * 0.25 and any(s['tid'] == c['tid'] and draws(s['pid'], s['name']) for s in h['S'])]
    if shader:
        return f"compiling shaders in {shader['name']}", telling(shader)
    top = [(c, k) for k, c in busy.items() if k[1] in ('main', 'render')]
    top.sort(reverse=True)
    if top and top[0][0] >= n * 0.4:
        k = top[0][1]
        d = collections.Counter()
        for s in who[k]:
            d[telling(s)] += s['n']
        return f"{k[0]} {'main' if k[1] == 'main' else 'render'} thread busy", d.most_common(1)[0][0]
    if runq:
        c = max(runq, key=lambda c: c['runq'])
        hog = [x for x in h['C'] if x['tid'] != c['tid']]
        return f"{c['name']} waited for a CPU", f"{c['runq'] / 1000:.0f} ms; on the CPUs: " + ', '.join(
            f"{x['name']} {x['cpu'] / 1000:.0f} ms" for x in hog[:3])
    if stuck:
        k, s = max(stuck.items(), key=lambda x: x[1]['n'])
        w = [w for w in h['W'] if w['tid'] == s['tid']]
        w = max(w, key=lambda w: w['len']) if w else None
        return f"{k[0]} main thread stuck waiting", telling(s) + (
            f" ({w['len'] / 1000:.0f} ms for {HINT.get(w['hint'], 'kind %d' % w['hint'])}, woken by {w['byname']}{' ' + kname[w['by']] if w['by'] in kname else ''})" if w else '')
    if h['gpu'] >= n * 0.6 and h['samples']:
        return 'the GPU was still drawing', f"{h['gpu']}/{h['samples']} samples, {h['mhz'][0]} MHz"
    if top:
        k = top[0][1]
        return f"{k[0]} {k[1]} thread partly busy", telling(who[k][0])
    if h['C'] and h['C'][0]['cpu'] > h['gap'] * 0.4 and draws(h['C'][0]['pid'], h['C'][0]['name']):
        c = h['C'][0]
        return f"{c['name']} working, not on its main thread", f"{c['cpu'] / 1000:.0f} ms"
    return 'nobody busy (nothing new to draw?)', ''

print(head)
if not H:
    print('no late frames recorded')
    sys.exit(0)
tot, cnt, det = collections.Counter(), collections.Counter(), collections.defaultdict(collections.Counter)
for h in H:
    h['cause'], h['detail'] = cause(h)
    tot[h['cause']] += h['gap']
    cnt[h['cause']] += 1
    det[h['cause']][re.sub(r'\d+ ms', '..', h['detail'])] += 1
b = [sum(1 for h in H if lo <= h['gap'] / 1000 < hi) for lo, hi in ((0, 34), (34, 50), (50, 100), (100, 200), (200, 1e9))]
print(f'{len(H)} late frames: {b[0]} under 34 ms, {b[1]} of 34-50, {b[2]} of 50-100, {b[3]} of 100-200, {b[4]} longer\n')
# how much of the drawing threads' CPU time in the late frames was on the small cores (relish75 is to keep them off)
place = collections.defaultdict(lambda: [0, 0])
for h in H:
    main = {(s['tid'], s['name'], 'main thread' if s['how'] in 'Mm' else 'render thread') for s in h['S']
            if (s['name'] == 'SpringBoard' and s['how'] in 'Mm') or (s['name'] == 'backboardd' and s['how'] in 'Ss')}
    for tid, nm, what in main:
        for c in h['C']:
            if c['tid'] == tid:
                place[nm + ' ' + what][0] += c['cpu']
                place[nm + ' ' + what][1] += c['big']
for k, (cpu, big) in sorted(place.items()):
    print(f'{k}: {cpu / 1000:.0f} ms of CPU in them, {100 - 100 * big / max(cpu, 1):.0f} % of it on the small cores')
print()
print('== causes (ms late in all, frames)')
for c, t in tot.most_common():
    print(f'{t / 1000:7.0f} ms {cnt[c]:4d}  {c}')
    for d, k in det[c].most_common(4):
        if d:
            print(f'                 {k:3d}x {d}')
print('\n== CPU time while frames were late, by process')
cpu = collections.Counter()
for h in H:
    for c in h['C']:
        cpu[c['name']] += c['cpu']
gap = sum(h['gap'] for h in H)
for n, t in cpu.most_common(14):
    print(f'{t / 1000:7.0f} ms  {100 * t / gap:4.0f}% of one core  {n}')
print('\n== functions on the busy threads (share of their samples; anything they were called from counts too)')
groups = collections.defaultdict(lambda: [0, collections.Counter()])
for h in H:
    for s in h['S']:
        if s['how'].isupper():
            g = groups[(s['name'], {'M': 'main', 'S': 'render'}.get(s['how'], 'other threads'))]
            g[0] += s['n']
            for n in set(frames(s)):
                if not DULL.search(n):
                    g[1][clean(n)] += s['n']
for k, (n, c) in sorted(groups.items(), key=lambda x: -x[1][0])[:7]:
    print(f'-- {k[0]} {k[1]}: {n} samples')
    for f, m in c.most_common(18):
        print(f'   {100 * m / n:4.0f}%  {f}')
print(f'\n== the {min(WORST, len(H))} worst')
for h in sorted(H, key=lambda h: -h['gap'])[:WORST]:
    print(f"#{h['n']} at {h['at'] / 1000:.1f} s: {h['gap'] / 1000:.0f} ms, {h['cause']}: {h['detail']}")
    print(f"     GPU busy {h['gpu']}/{h['samples']}, MHz GPU {h['mhz'][0]} A55 {h['mhz'][1]} A76 {h['mhz'][2]} prime {h['mhz'][3]}, CPUs idle {h['idle']}%"
          f"; " + ', '.join(f"{c['name']} {c['cpu'] / 1000:.0f}" + (f" (+{c['runq'] / 1000:.0f} queued)" if c['runq'] > 2000 else '') for c in h['C'][:5]))
    if h['M'] and h['M'][3] < h['M'][4]:
        print(f"     memory: {h['M'][3]} pages free at the lowest, {h['M'][4]} wanted free, {h['M'][1] + h['M'][2]} threads waiting for a page at the end")
    for k in h['K'][:3]:
        print(f'     in the kernel: {k[2:]}')
