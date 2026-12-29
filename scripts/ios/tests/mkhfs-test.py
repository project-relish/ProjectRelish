#!/usr/bin/env python3
"""mkhfs.py with a made-up tree, checked two ways: Apple's fsck_hfs (Linux package hfsprogs) and a small reader of its own below, which walks the catalog's index from
the root and compares every file, mode, owner, time, link and symbolic link. Run as root (owners). python3 tests/mkhfs-test.py [FILES]"""
import os, random, shutil, stat, struct, subprocess, sys, tempfile, unicodedata
from pathlib import Path
M = Path(__file__).resolve().parent.parent / 'mkhfs.py'
if not M.exists(): M = Path(__file__).resolve().parent / 'mkhfs.py'
N = int(sys.argv[1]) if len(sys.argv) > 1 else 20000
rnd = random.Random(7)
T = Path(tempfile.mkdtemp(prefix='mkhfs')); top = T / 'r'; top.mkdir()
dirs, files = [top], []
for i in range(N):
    d = rnd.choice(dirs)
    n = rnd.choice(['f%d', 'Info%d.plist', 'été%d', '日本%d', 'a:b%d', 'UPPER%d', 'x' * 200 + '%d', '.h%d']) % (i // 2)
    if rnd.random() < .3: n = n.swapcase()
    p = d / n
    if os.path.lexists(p): continue
    k = rnd.random()
    if k < .12: p.mkdir(rnd.choice([0o755, 0o700, 0o1777])); dirs.append(p); continue
    if k < .2: p.symlink_to(rnd.choice(['../a/b', '/private/var/tmp', 'été'])); os.lchown(p, 0, 80); continue
    if k < .27 and files: os.link(rnd.choice(files), p); continue
    s = rnd.choice([0, 1, 100, 4095, 4096, 4097, 9000]); p.write_bytes(rnd.randbytes(s)); files.append(p)
    os.chmod(p, rnd.choice([0o644, 0o755, 0o4755, 0o600])); os.chown(p, *rnd.choice([(0, 0), (501, 501), (0, 80)])); os.utime(p, (1.7e9, rnd.randrange(10 ** 9, 18 * 10 ** 8)))
with open(top / 'sparse', 'wb') as f: f.truncate(30 << 20); f.seek(20 << 20); f.write(b'middle')
img = T / 'o.img'
bad = 0
for extra in ([], ['--no-journal']):
    print(subprocess.run([sys.executable, M, top, '1g', img, *extra], capture_output=True, text=True, check=True).stdout.strip())
    r = subprocess.run(['fsck.hfsplus', '-n', '-f', img], capture_output=True, text=True)
    ok = r.returncode == 0 and 'appears to be OK' in r.stdout; bad += not ok
    print('ok   fsck_hfs' if ok else 'FAIL ' + r.stdout + r.stderr)
f = open(img, 'rb')
def at(o, n): f.seek(o); return f.read(n)
vh = at(1024, 512); assert at(os.path.getsize(img) - 1024, 512) == vh
cat, = struct.unpack_from('>I', vh, 272 + 16); cat *= 4096
node, = struct.unpack_from('>H', at(cat, 100), 32); root, = struct.unpack_from('>I', at(cat, 100), 16)
def recs(no):
    b = at(cat + no * node, node); n, = struct.unpack_from('>H', b, 10); o = struct.unpack_from('>%dH' % (n + 1), b, node - 2 * (n + 1))[::-1]
    r = []
    for i in range(n):
        kl, = struct.unpack_from('>H', b, o[i]); r.append((b[o[i] + 2:o[i] + 2 + kl], b[o[i] + 2 + kl:o[i + 1]]))
    return struct.unpack_from('>b', b, 8)[0], r, struct.unpack_from('>I', b, 0)[0]
def k(key): return struct.unpack('>I', key[:4])[0], [struct.unpack_from('>H', key, i)[0] for i in range(6, len(key), 2)]
def find(parent, name):
    want, no = (parent, [c for c in struct.unpack('>%dH' % (len(name) // 2), name)]), root
    while True:
        kind, rs, _ = recs(no)
        hit = [r for r in rs if k(r[0]) <= want]
        if not hit: return None
        if kind == -1: return hit[-1][1] if k(hit[-1][0]) == want else None
        no, = struct.unpack('>I', hit[-1][1][:4])
def u(s): return unicodedata.normalize('NFD', s).replace(':', '/').encode('utf-16-be')
priv = struct.unpack_from('>I', find(2, u('\0\0\0\0HFS+ Private Data')), 8)[0]
ids, n, links = {2: top}, 0, {}
for base, ds, fs in os.walk(top):
    pid = next(i for i, p in ids.items() if str(p) == base) if base != str(top) else 2
    del ids[pid]
    for name in ds + fs:
        p = Path(base) / name; s = p.lstat(); r = find(pid, u(name)); n += 1
        if r is None: bad += 1; print('FAIL missing', p); continue
        t, _, first, cid = struct.unpack_from('>HHII', r); mode = struct.unpack_from('>H', r, 42)[0]
        if t == 1: ids[cid] = p
        elif r[48:56] == b'hlnkhfs+':
            r = find(priv, u('iNode%d' % struct.unpack_from('>I', r, 44)[0])); links.setdefault(s.st_ino, set()).add(struct.unpack_from('>I', r, 8)[0])
            assert struct.unpack_from('>I', r, 44)[0] == s.st_nlink
            mode = struct.unpack_from('>H', r, 42)[0]
        good = mode == s.st_mode and struct.unpack_from('>II', r, 32) == (s.st_uid, s.st_gid) and struct.unpack_from('>I', r, 16)[0] == int(s.st_mtime) + 2082844800
        if t == 2:
            size, _, bl, st = struct.unpack_from('>QIII', r, 88)
            good &= at(st * 4096, size) == (os.readlink(p).encode() if p.is_symlink() else p.read_bytes())
        if not good: bad += 1; print('FAIL differs', p)
bad += any(len(v) != 1 for v in links.values())
print('%d items compared, %d with several names' % (n, len(links)))
print('ALL OK' if not bad else '%d FAILED' % bad); shutil.rmtree(T); sys.exit(bad != 0)
