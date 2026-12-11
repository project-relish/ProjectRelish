#!/usr/bin/env python3
"""dsc-dis.py PATTERN [--image NAME] [--max N] [--dsc DIR]
Disassemble functions of the iOS 27.2 dyld shared cache whose (local) symbol name contains PATTERN, with call
targets and loaded addresses named from the cache's local symbols (selector stubs show as _objc_msgSend$sel).
Needs aarch64-linux-gnu-objdump (or objdump with aarch64 support)."""
import bisect, glob, os, re, struct, subprocess, sys

def arg(n, d):
    return sys.argv[sys.argv.index(n) + 1] if n in sys.argv else d

pats = sys.argv[1].split("||")
want_img = arg('--image', None)
maxf = int(arg('--max', '20'))
dsc = os.path.expanduser(arg('--dsc', os.path.join(os.path.dirname(os.path.abspath(__file__)),
      '../../ios-sweet-latest/research/ios27.2/dsc-system')))
main_path = os.path.join(dsc, 'dyld_shared_cache_arm64e')

maps = []   # (addr, size, path, fileoff)
for p in [main_path] + sorted(glob.glob(main_path + '.*')):
    if p.endswith(('.symbols', '.atlas', '.a2s', '.map')):
        continue
    with open(p, 'rb') as f:
        h = f.read(0x200)
        if not h.startswith(b'dyld_v1'):
            continue
        mo, mc = struct.unpack_from('<2I', h, 0x10)
        f.seek(mo)
        md = f.read(mc * 32)
    for i in range(mc):
        a, s, fo, _, _ = struct.unpack_from('<QQQII', md, i * 32)
        maps.append((a, s, p, fo))
maps.sort()
fh = {}
def read(addr, n):
    for a, s, p, fo in maps:
        if a <= addr < a + s:
            f = fh.get(p) or fh.setdefault(p, open(p, 'rb'))
            f.seek(fo + addr - a)
            return f.read(min(n, a + s - addr))
    return None

f = open(main_path, 'rb'); h = f.read(0x400)
cbase = maps[0][0]
io, ic = struct.unpack_from('<2I', h, 0x1c0)
f.seek(io); idata = f.read(ic * 32)
imgs = []
for i in range(ic):
    a, _, _, po, _ = struct.unpack_from('<QQQII', idata, i * 32)
    f.seek(po); imgs.append((a, f.read(256).split(b'\0')[0].decode()))
imgs.sort()

symf = open(os.path.join(dsc, 'dyld_shared_cache_arm64e.symbols'), 'rb')
lso = struct.unpack_from('<Q', symf.read(0x400), 0x48)[0]
symf.seek(lso)
nlo, nlc, sto, sts, eno, enc = struct.unpack('<6I', symf.read(24))
symf.seek(lso + eno); ed = symf.read(enc * 16)
def strat(o):
    symf.seek(lso + sto + o); return symf.read(400).split(b'\0')[0].decode(errors='replace')

# load all symbols of the wanted image plus stubs everywhere lazily: we load every image's table (names on demand)
allsyms = []
for i in range(enc):
    off, start, cnt = struct.unpack_from('<QII', ed, i * 16)
    symf.seek(lso + nlo + start * 16); nd = symf.read(cnt * 16)
    for j in range(cnt):
        strx, typ, sect, desc, val = struct.unpack_from('<IBBHQ', nd, j * 16)
        if typ & 0xe0 or (typ & 0x0e) != 0x0e or val == 0:
            continue
        allsyms.append((val, strx))
allsyms.sort()
addrs = [a for a, _ in allsyms]
names = {}
def sym(a, exact=False):
    j = bisect.bisect_right(addrs, a) - 1
    if j < 0: return None
    if exact and addrs[j] != a: return None
    s = names.get(j)
    if s is None: s = names[j] = strat(allsyms[j][1])
    return s if addrs[j] == a else f'{s}+{a - addrs[j]:#x}'
def imgof(a):
    j = bisect.bisect_right([x for x, _ in imgs], a) - 1
    return imgs[j][1] if j >= 0 else '?'

def stubname(t):
    b = read(t, 12)
    if not b or len(b) < 12: return None
    i0, i1, i2 = struct.unpack('<3I', b)
    if (i0 & 0x9f000000) != 0x90000000: return None
    rd = i0 & 0x1f
    imm = (((i0 >> 5) & 0x7ffff) << 2) | ((i0 >> 29) & 3)
    if imm & (1 << 20): imm -= 1 << 21
    page = (t & ~0xfff) + (imm << 12)
    if (i1 & 0xff800000) == 0x91000000:          # add imm
        a = page + (((i1 >> 10) & 0xfff) << (12 if i1 & (1 << 22) else 0))
    elif (i1 & 0xffc00000) == 0xf9400000:        # ldr
        v = read(page + ((i1 >> 10) & 0xfff) * 8, 8)
        if not v: return None
        a = struct.unpack('<Q', v)[0] & 0xfffffffff
    else:
        return None
    if rd == 1:                                   # selector stub: x1 = selector
        sb = read(a, 200)
        return '[' + sb.split(b'\0')[0].decode(errors='replace') + ']' if sb else None
    if rd in (16, 17) and i2 in (0xd61f0200, 0xd61f0220, 0xd71f0a1f, 0xd71f0a3f) or rd in (16, 17):
        return '-> ' + (sym(a, True) or sym(a) or hex(a))
    return None

objdump = 'aarch64-linux-gnu-objdump'
found = 0
for j, (a, strx) in enumerate(allsyms):
    s = names.get(j) or strat(strx)
    if not any(p in s for p in pats): continue
    if want_img and os.path.basename(imgof(a)) != want_img: continue
    end = addrs[j + 1] if j + 1 < len(addrs) else a + 0x400
    size = min(end - a, 0x3000)
    code = read(a, size)
    tmp = '/tmp/dscdis.bin'
    open(tmp, 'wb').write(code)
    out = subprocess.run([objdump, '-D', '-b', 'binary', '-m', 'aarch64', f'--adjust-vma={a:#x}', tmp],
                         capture_output=True, text=True).stdout
    print(f'\n===== {s}  @{a:#x}  ({os.path.basename(imgof(a))}, {size} bytes)')
    page = {}
    for line in out.splitlines():
        m = re.match(r'\s*([0-9a-f]+):\s+[0-9a-f]{8}\s+(.*)', line)
        if not m: continue
        pc, ins = int(m.group(1), 16), m.group(2)
        note = ''
        t = re.search(r'\b(bl|b|cbz|cbnz|tbz|tbnz|b\.\w+)\s.*?0x([0-9a-f]+)', ins)
        if t and t.group(1) in ('bl', 'b'):
            n = stubname(int(t.group(2), 16)) or sym(int(t.group(2), 16)); note = n or ''
        r = re.match(r'adrp\s+(x\d+), 0x([0-9a-f]+)', ins)
        if r: page[r.group(1)] = int(r.group(2), 16)
        r = re.match(r'(add|ldr)\s+(x\d+), \[?(x\d+)(?:, #?(0x[0-9a-f]+|\d+))?', ins)
        if r and r.group(3) in page:
            tgt = page[r.group(3)] + (int(r.group(4), 0) if r.group(4) else 0)
            if r.group(1) == 'add':
                b = read(tgt, 120)
                if b and b[:1].isascii() and b.split(b'\0')[0].isascii() and len(b.split(b'\0')[0]) > 2:
                    note = '"' + b.split(b'\0')[0].decode() + '"'
                else:
                    note = sym(tgt, True) or f'{tgt:#x}'
            else:
                v = read(tgt, 8)
                if v:
                    p = struct.unpack('<Q', v)[0] & 0xfffffffff
                    b = read(p, 120)
                    if b and len(b.split(b'\0')[0]) > 2 and all(32 <= c < 127 for c in b.split(b'\0')[0]):
                        note = '*"' + b.split(b'\0')[0].decode() + '"'
                    else:
                        note = '*' + (sym(p, True) or f'{p:#x}')
        print(f'  {pc:x}: {ins:<48} {("; " + note) if note else ""}')
    found += 1
    if found >= maxf: break
