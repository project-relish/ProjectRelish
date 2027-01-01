#!/usr/bin/env python3
"""ios-patch-check.py NEW [OLD]: does everything Relish changes in iOS fit another version of it? Nothing is installed and no file of NEW or OLD is changed.

NEW and OLD are research folders with os-root.tar, systemos-cryptex.tar and appos-cryptex.tar (ios27-source-tars.sh); OLD is a version that works (default:
27.2, IOS27_RESEARCH or ios-sweet-latest/research/ios27.2). Each patch of mkios27root-mac.sh is tried on a copy of NEW's file; the rest is compared with OLD:
the files and boot jobs we touch, the system calls Apple's libraries make, the classes and methods our own programs ask for by name. A few minutes on a Mac or
Linux, 2 GB free in the temporary folder. The answer is on the screen and in NEW/patch-check.txt. MIT; holds nothing of Apple's."""
import importlib.util, io, os, plistlib, re, struct, subprocess, sys, tarfile, tempfile
from pathlib import Path

HERE = Path(__file__).resolve().parent
TOP = HERE.parents[2]
DSC = 'System/Library/Caches/com.apple.dyld/'
OUT = []
BAD = []


def say(s=''):
    OUT.append(s)
    print(s, flush=True)


def result(ok, what, more=''):
    if not ok:
        BAD.append(what)
    say('  %-13s %s%s' % ('fits' if ok else 'DOES NOT FIT', what, ': ' + more if more else ''))


def module(file):
    spec = importlib.util.spec_from_file_location(re.sub(r'\W', '_', file), HERE / file)
    m = importlib.util.module_from_spec(spec)
    spec.loader.exec_module(m)
    return m


class Version:
    """the files of one iOS, read where they lie in the tars"""
    def __init__(self, folder):
        self.folder, self.at, self.links = Path(folder), {}, {}
        for tar, top in (('appos-cryptex', 'private/preboot/Cryptexes/App/'), ('systemos-cryptex', 'private/preboot/Cryptexes/OS/'), ('os-root', '')):
            p = self.folder / (tar + '.tar')
            if not p.is_file():
                sys.exit('missing %s (scripts/ios/ios27-source-tars.sh makes it)' % p)
            with tarfile.open(p, 'r:') as t:
                for m in t:
                    n = m.name[2:] if m.name.startswith('./') else m.name
                    e = (p, m.offset_data, m.size) if m.isreg() else (p, None, 0)
                    if m.islnk():
                        k = m.linkname[2:] if m.linkname.startswith('./') else m.linkname
                        e = self.at.get(top + k, e)
                    if m.issym():
                        self.links[n] = m.linkname
                    self.at[top + n] = e
                    if top:                          # the root maker puts what only a cryptex has at the same place in the root
                        self.at.setdefault(n, e)
                    t.members = []
        v = plistlib.loads(self.read('System/Library/CoreServices/SystemVersion.plist'))
        self.name = 'iOS %s (%s)' % (v['ProductVersion'], v['ProductBuildVersion'])
        self.cache = {k[len(DSC):]: v for k, v in self.at.items() if k.startswith(DSC + 'dyld_shared_cache_arm64e') and v[1] is not None}
        self.maps = []
        for n, (p, o, size) in self.cache.items():
            h = self.piece(n, 0, 0x200)
            if n.endswith(('.symbols', '.atlas', '.map', '.a2s')) or not h.startswith(b'dyld_v1'):
                continue
            mo, mc = struct.unpack_from('<2I', h, 0x10)
            for i in range(mc):
                a, s, fo, _, prot = struct.unpack('<QQQII', self.piece(n, mo + 32 * i, 32))
                self.maps.append((a, s, n, fo, prot))
        self.maps.sort()
        io_, ic = struct.unpack('<2I', self.piece('dyld_shared_cache_arm64e', 0x1c0, 8))
        self.images = {}
        for i in range(ic):
            a, _, _, po, _ = struct.unpack('<QQQII', self.piece('dyld_shared_cache_arm64e', io_ + 32 * i, 32))
            self.images[self.piece('dyld_shared_cache_arm64e', po, 512).split(b'\0')[0].decode()] = a

    def has(self, n):
        return n in self.at

    def read(self, n):
        p, o, size = self.at[n]
        with open(p, 'rb') as f:
            f.seek(o)
            return f.read(size)

    def piece(self, n, o, size):
        p, base, whole = self.cache[n]
        with open(p, 'rb') as f:
            f.seek(base + o)
            return f.read(max(0, min(size, whole - o)))

    def va(self, a, size):
        for lo, s, n, fo, _ in self.maps:
            if lo <= a < lo + s:
                return self.piece(n, fo + a - lo, size)
        return b''

    def chunks(self, step=1 << 25, over=4096):
        for n, (p, o, size) in sorted(self.cache.items()):
            if n.endswith(('.symbols', '.atlas', '.map', '.a2s')):
                continue
            for at in range(0, size, step):
                yield n, at, self.piece(n, at, step + over)

    def owner(self, a):
        return max((x, i) for i, x in self.images.items() if x <= a)[1]

    def exports(self, image, part):
        a, link, trie, o = self.images.get(image), None, None, 32
        if a is None:
            return {}
        n, size = struct.unpack('<2I', self.va(a + 16, 8))
        h = self.va(a, 32 + size)
        for _ in range(n):
            cmd, cs = struct.unpack_from('<2I', h, o)
            if cmd == 0x19 and h[o + 8:o + 24].rstrip(b'\0') == b'__LINKEDIT':
                link = struct.unpack_from('<QQQ', h, o + 24)
            elif cmd == 0x80000033:
                trie = struct.unpack_from('<2I', h, o + 8)
            elif cmd in (0x22, 0x80000022) and trie is None and struct.unpack_from('<I', h, o + 44)[0]:
                trie = struct.unpack_from('<2I', h, o + 40)
            o += cs
        if not link or not trie:
            return {}
        t, found, todo = self.va(link[0] + trie[0] - link[2], trie[1]), {}, [(0, b'')]

        def leb(i):
            r = k = 0
            while True:
                r |= (t[i] & 0x7f) << k
                k, i = k + 7, i + 1
                if not t[i - 1] & 0x80:
                    return r, i
        while todo:
            i, name = todo.pop()
            size, i = leb(i)
            if size and part.encode() in name:
                flags, j = leb(i)
                if not flags & 8:
                    found[name.decode()] = a + leb(j)[0]
            i += size
            kids, i = t[i], i + 1
            for _ in range(kids):
                e = t.index(b'\0', i)
                to, k = leb(e + 1)
                todo.append((to, name + t[i:e]))
                i = k
        return found

    def symbol(self, image, part):
        """addresses of IMAGE's symbols with PART in their name, from the cache's file of local symbols"""
        s, found = 'dyld_shared_cache_arm64e.symbols', self.exports(image, part)
        if s not in self.cache or image not in self.images:
            return found
        lso, = struct.unpack('<Q', self.piece(s, 0x48, 8))
        nlo, _, sto, _, eno, enc = struct.unpack('<6I', self.piece(s, lso, 24))
        ents, want = self.piece(s, lso + eno, enc * 16), self.images[image] - self.maps[0][0]
        for i in range(enc):
            off, start, cnt = struct.unpack_from('<QII', ents, 16 * i)
            if off != want:
                continue
            nl = self.piece(s, lso + nlo + 16 * start, 16 * cnt)
            for j in range(cnt):
                strx, _, _, _, v = struct.unpack_from('<IBBHQ', nl, 16 * j)
                name = self.piece(s, lso + sto + strx, 300).split(b'\0')[0].decode(errors='replace')
                if part in name:
                    found[name] = v
        return found


def patches(new, tmp):
    say('Patches to programs')
    for what, path, args, more in (
            ('launchd starts without the FIPS check', 'sbin/launchd', ['launchd-fips-noverify.py'], ['--no-reboot-task', 'sysstatuscheck']),
            ('Bluetooth (BlueTool)', 'usr/sbin/BlueTool', ['patch-bluetool27-profile.py'], []),
            ('Battery (powerd)', 'System/Library/CoreServices/powerd.bundle/powerd', ['patch-powerd-battauth.py'], []),
            ('Battery page in Settings', 'System/Library/PreferenceBundles/BatteryUsageUI.bundle/BatteryUsageUI', ['patch-bui-battauth.py'], []),
            ('Wi-Fi joins by itself (wifid)', 'usr/sbin/wifid', ['patch-wifid-ajrssi.py'], []),
            ('Home Screen stays built (SpringBoard)', 'System/Library/CoreServices/SpringBoard.app/SpringBoard', ['sbkeep-springboard.py'], [])):
        if not new.has(path):
            result(False, what, 'no ' + path)
            continue
        a, b = tmp / 'in', tmp / 'out'
        a.write_bytes(new.read(path))
        b.unlink(missing_ok=True)
        r = subprocess.run([sys.executable, str(HERE / args[0]), str(a), str(b)] + more, capture_output=True, text=True)
        lines = (r.stderr + r.stdout).strip().splitlines()
        ok = r.returncode == 0 and b.is_file() and b.stat().st_size > 0 and b.read_bytes() != a.read_bytes()
        result(ok, what, '' if ok else (lines[-1] if lines else 'exit %d' % r.returncode))


def clock(new):
    say('The shared cache')
    old = module('tb24-patch.py').OLD
    hits = sorted({(n, at + m.start()) for n, at, d in new.chunks() if old[:16] in d for m in re.finditer(re.escape(old), d)})
    ours = [(n, o) for n, o in hits for a, size, m, fo, _ in new.maps if m == n and fo <= o < fo + size and new.owner(a + o - fo).endswith('/libsystem_kernel.dylib')]
    result(len(ours) == 1, 'fast clock (sound)', ', '.join('%s at %#x' % h for h in ours) or 'the clock function is written differently')


ABP = [0x90000008, 0x91000108, 0x38bfc108, 0x36000088, 0x90000008, 0x39400100, 0xd65f03c0]
MASK = [0x9f00001f, 0xffc003ff, 0xffffffff, 0xffffffff, 0x9f00001f, 0xffc003ff, 0xffffffff]


def modem(new, old):
    img = next((i for i in new.images if i.endswith('/libTelephonyCapabilities.dylib')), None)
    if not img:
        result(False, 'CommCenter without a baseband', 'no libTelephonyCapabilities')
        return
    src = (TOP / 'relish-xnu-sm8150/bsd/dev/sweet_abp.c').read_text()
    known = {(int(a, 16)) for a in re.findall(r'SHOULDBOOT_VA\w*\s+(0x[0-9a-fA-F]+)', src)} | {int(a, 16) for a in re.findall(r'\{\s*(0x1[0-9a-f]{8})ull', src, re.I)}
    fits = []
    for name, a in new.symbol(img, 'shouldBootEv').items():
        d = new.va(a, 28)
        w = struct.unpack('<7I', d) if len(d) == 28 else ()
        if w and all(x & m == p for x, m, p in zip(w, MASK, ABP)):
            fits.append((name, a, w))
    ours = [f for f in fits if f[1] in known]
    say('  %-13s CommCenter without a baseband: %s' % ('fits' if ours else 'KERNEL', '%#x' % ours[0][1] if ours else 'the kernel (sweet_abp.c) needs this address:'))
    if not ours:
        BAD.append('CommCenter without a baseband (an address for the kernel)')
        for name, a, w in fits:
            say('       %#x  %s  %s' % (a, ' '.join('%08x' % x for x in w), name))
        if not fits:
            say('       not found: ' + (', '.join('%s %#x' % x for x in new.symbol(img, 'shouldBoot').items()) or 'no such symbol'))


SCRIPT_NEW = re.compile(r'^(private/var/(jb|local|preboot)|usr/lib/(angle|sbkeep|libsweet)|usr/standalone/firmware/sweet|Applications/Relish)')


def frames(new):
    # how long the record is that IOMobileFramebuffer hands the kernel for every frame; a length the kernel does not know gave a black screen (27.3.1)
    what = "a frame's record (IOMobileFramebuffer)"
    img = next((i for i in new.images if i.endswith('/IOMobileFramebuffer')), None)
    at = new.symbol(img, 'kern_SwapEnd').get('_kern_SwapEnd') if img else None
    size = next(((x >> 5) & 0xffff for x in struct.unpack('<32I', new.va(at, 128)) if x & 0xffe0001f == 0x52800003), None) if at else None     # mov w3, #size
    src = (TOP / 'relish-xnu-sm8150/iokit/Kernel/arm/SweetFramebuffer.cpp').read_text()
    known = {int(x, 16) for x in re.findall(r'structureInputSize == (0x[0-9a-f]+)', src)}
    say('  %-13s %s: %s' % ('fits' if size in known else 'KERNEL', what, 'not found' if size is None else '%#x bytes' % size))
    if size not in known:
        BAD.append("a frame's record has another layout (SweetFramebuffer.cpp, kSweetFBSwapEnd)")


def places(new, old):
    say('Files and boot jobs')
    text = (HERE / 'mkios27root-mac.sh').read_text()
    asked = {p.rstrip('/.') for p in re.findall(r'\$R/([A-Za-z0-9_./+-]+)', text)} | {'System/Library/FeatureFlags/Domain/WiFiSettingsKit.plist'}
    gone = sorted(p for p in asked if old.has(p) and not new.has(p) and not SCRIPT_NEW.match(p))
    result(not gone, 'files the root maker needs (%d)' % sum(old.has(p) for p in asked), ', '.join(gone))
    job = [{j.get('Label'): j for j in plistlib.loads(v.read('System/Library/xpc/launchd.plist'))['LaunchDaemons'].values()} for v in (new, old)]
    scripts = ''.join((HERE / f).read_text() for f in ('mkios27root-mac.sh', 'launchd-add-job.py', 'launchd-jetsam.py', 'launchd-disable.py', 'launchd-env.py', 'trim-daemons.sh') if (HERE / f).is_file())
    ours = sorted(l for l in set(re.findall(r'com\.apple\.[A-Za-z0-9._-]+', scripts)) if l in job[1])
    gone = [l for l in ours if l not in job[0]]
    result(not gone, "Apple's boot jobs we change (%d)" % len(ours), ', '.join(gone))
    a, b = (set(j) - {None} for j in job)
    say('       new jobs: %s' % (', '.join(sorted(a - b)) or 'none'))
    say('       jobs gone: %s' % (', '.join(sorted(b - a)) or 'none'))
    flags = 'System/Library/FeatureFlags/Domain/WiFiSettingsKit.plist'
    if old.has(flags) and new.has(flags):
        f = [set(plistlib.loads(v.read(flags))) for v in (new, old)]
        want = {'WiFiType', 'WiFiBand'} & f[1]
        result(want <= f[0], 'Wi-Fi details in Settings', ', '.join(sorted(want - f[0])))


def calls(v):
    out = set()
    for n, at, d in v.chunks(over=0):
        i = d.find(b'\x01\x10\x00\xd4')
        while i >= 0:
            if i % 4 == 0 and i >= 4:
                w, = struct.unpack_from('<I', d, i - 4)
                if w & 0x7fe0001f == 0x52800010:
                    out.add(w >> 5 & 0xffff)
                elif w & 0x7fe0001f == 0x12800010:
                    out.add(~(w >> 5 & 0xffff))
            i = d.find(b'\x01\x10\x00\xd4', i + 1)
    return out


def syscalls(new, old):
    say('System calls')
    a, b = calls(new), calls(old)
    names = {}
    for l in (TOP / 'relish-xnu-sm8150/bsd/kern/syscalls.master').read_text().splitlines():
        m = re.match(r'(\d+)\s+(\S+)\s+(\S+)\s+\{\s*(?:\S+\s+)+?\**(\w+)\s*\(', l)
        if m:
            names.setdefault(int(m[1]), m[4])
    more = sorted(a - b)
    unknown = [n for n in more if n < 0 or names.get(n, 'nosys') in ('nosys', 'enosys')]
    say('       %d known already, new in this version: %s' % (len(a & b), ', '.join('%d %s' % (n, names.get(n, '') if n >= 0 else '(mach)') for n in more) or 'none'))
    result(not unknown and len(a) > 300, 'calls the kernel knows', ', '.join(map(str, unknown)) if unknown else '' if len(a) > 300 else 'only %d found' % len(a))


def names(new, old):
    say('Names our programs ask for')
    want = {}
    for top in ('relish-userland/ios', 'relish-gpu'):
        for r, ds, fs in os.walk(TOP / top):
            ds[:] = [d for d in ds if not d.startswith('.') and d not in ('out', 'target', 'build', 'mesa', 'node_modules', '_to_delete', 'macos')]
            for f in fs:
                if not f.endswith(('.m', '.mm', '.c', '.h', '.rs')) or os.path.getsize(os.path.join(r, f)) > 4 << 20:
                    continue
                t = Path(r, f).read_text(errors='replace')
                for x in re.findall(r'(?:NSClassFromString\(@|NSSelectorFromString\(@|objc_getClass\(|objc_lookUpClass\(|objc_getProtocol\(|NSProtocolFromString\(@|sel_registerName\(|sel_getUid\()"([^"\\]+)"', t) + \
                        re.findall(r'@selector\(\s*([\w:]+)\s*\)', t) + re.findall(r'dlsym\([^;"]*"([A-Za-z_]\w+)"', t):
                    want.setdefault(x.encode(), set()).add(os.path.relpath(os.path.join(r, f), TOP))
    have = []
    for v in (new, old):
        got, keys = set(), set(want)
        for n, at, d in v.chunks():
            got |= keys & set(d.split(b'\0'))
        for p in ('System/Library/CoreServices/SpringBoard.app/SpringBoard', 'usr/libexec/backboardd', 'usr/sbin/wifid', 'usr/libexec/installd'):
            if v.has(p) and v.at[p][1] is not None:
                got |= keys & set(v.read(p).split(b'\0'))
        have.append(got)
    gone = sorted(have[1] - have[0])
    result(not gone and len(have[1]) > 20, 'classes, methods and functions (%d)' % len(have[1]))
    for g in gone:
        say('       gone: %s   (%s)' % (g.decode(), ', '.join(sorted(want[g])[:3])))


def main():
    if len(sys.argv) not in (2, 3) or sys.argv[1].startswith('-'):
        sys.exit(__doc__)
    old = sys.argv[2] if len(sys.argv) == 3 else os.environ.get('IOS27_RESEARCH') or TOP.parent / 'ios-sweet-latest/research/ios27.2'
    print('reading the lists of files...', flush=True)
    new, old = Version(sys.argv[1]), Version(old)
    say('%s, compared with %s' % (new.name, old.name))
    with tempfile.TemporaryDirectory() as t:
        patches(new, Path(t))
    clock(new)
    modem(new, old)
    frames(new)
    places(new, old)
    syscalls(new, old)
    names(new, old)
    say()
    say('Everything fits.' if not BAD else '%d thing%s to look at: %s' % (len(BAD), '' if len(BAD) == 1 else 's', '; '.join(BAD)))
    (new.folder / 'patch-check.txt').write_text('\n'.join(OUT) + '\n')
    return 1 if BAD else 0


if __name__ == '__main__':
    sys.exit(main())
