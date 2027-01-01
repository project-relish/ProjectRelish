#!/usr/bin/env python3
"""ios-update.py PHONE_IP NEW [--old OLD] [--again PATH]... [--theirs PATH]... [--mine PATH]... [--look]

Another iOS version for a phone that runs Relish's iOS; apps, data and what Relish changed stay. NEW and OLD (what the phone runs now; default ios27.2) are research
folders: ios27-source-tars.sh IPSW, then IOS27_RESEARCH=FOLDER ios27-overlays.sh. While iOS runs, only the files that differ go to the phone and are checked there;
nothing in use is touched. Then the phone restarts into Relish Recovery (relish134 or newer in boot_b), "Update iOS" puts them in place, and can undo it.

Every file is compared three ways: OLD, NEW and the phone.
  the phone's is OLD's             -> NEW's
  we changed it on the phone       -> NEW's with the same change: our patches, and property lists (boot jobs) entry by entry
  changed by us and by Apple, else -> a conflict: nothing is sent until --theirs PATH (NEW's) or --mine PATH (the phone's) says which
  only on the phone                -> stays;     gone from the phone -> stays away;     /private/var is never touched
--again PATH  files under PATH are put in place anew even when they are right (a test: --again usr/lib --again System/Library/CoreServices, with NEW = OLD)
--look        only says what would happen (a list in NEW/update-plan.txt). MIT; nothing of Apple's is in it."""
import contextlib, hashlib, importlib.util, io, json, os, plistlib, re, struct, subprocess, sys, tarfile, tempfile
from pathlib import Path

HERE = Path(__file__).resolve().parent
TOP = HERE.parents[2]
OS, APP = 'private/preboot/Cryptexes/OS', 'private/preboot/Cryptexes/App'
DSC = 'System/Library/Caches/com.apple.dyld'
TOOL = '/var/local/bin/relish-osupdate'


class Thing:
    """one file, link or folder; several names may share it"""
    __slots__ = 'kind mode uid gid mtime size tar at data to sha'.split()

    def __init__(self, kind, mode=0, uid=0, gid=0, mtime=0, size=0, tar=None, at=0, data=None, to=None, sha=None):
        self.kind, self.mode, self.uid, self.gid, self.mtime, self.size = kind, mode, uid, gid, mtime, size
        self.tar, self.at, self.data, self.to, self.sha = tar, at, data, to, sha

    def pieces(self, step=1 << 22):
        if self.data is not None:
            yield self.data
            return
        with open(self.tar, 'rb') as f:
            f.seek(self.at)
            left = self.size
            while left:
                b = f.read(min(step, left))
                if not b:
                    sys.exit('%s is cut short' % self.tar)
                left -= len(b)
                yield b

    def read(self):
        return b''.join(self.pieces())

    def hash(self):
        if self.sha is None:
            h = hashlib.sha256()
            for b in self.pieces():
                h.update(b)
            self.sha = h.hexdigest()
        return self.sha

    def like(self, data):
        return Thing('f', self.mode, self.uid, self.gid, self.mtime, len(data), data=data)


def root_of(folder):
    """the files mkios27root-mac.sh starts from, laid out as it does, without unpacking anything"""
    R, t = Path(folder), {}

    def lay(tar, top):
        p = R / tar
        if not p.is_file():
            sys.exit('missing %s (ios27-source-tars.sh, ios27-overlays.sh)' % p)
        with tarfile.open(p, 'r:') as a:
            for m in a:
                a.members = []
                n = m.name[2:] if m.name.startswith('./') else m.name
                if n in ('', '.') or any(x.startswith('._') for x in n.split('/')):
                    continue
                n = (top + '/' if top else '') + n.rstrip('/')
                if m.isdir():
                    t[n] = Thing('d', m.mode & 0o7777, m.uid, m.gid)
                elif m.issym():
                    t[n] = Thing('l', 0o755, m.uid, m.gid, to=m.linkname)
                elif m.islnk():
                    k = m.linkname[2:] if m.linkname.startswith('./') else m.linkname
                    k = (top + '/' if top else '') + k
                    if k in t:
                        t[n] = t[k]
                elif m.isreg():
                    t[n] = Thing('f', m.mode & 0o7777, m.uid, m.gid, int(m.mtime), m.size, tar=str(p), at=m.offset_data)
    lay('os-root.tar', '')
    lay('overlay/os-root-lowered.tar', '')
    lay('systemos-cryptex.tar', OS)
    lay('overlay/systemos-cryptex-lowered.tar', OS)
    lay('overlay/driverkit-dsc-lowered.tar', OS)
    for p in sorted((R / 'overlay').glob('dsc-lowered-*.tar')):
        lay('overlay/' + p.name, OS)
    lay('appos-cryptex.tar', APP)
    lay('overlay/appos-cryptex-lowered.tar', APP)

    def folder_of(n):                               # is the folder there, and not through a link
        while '/' in n:
            n = n.rsplit('/', 1)[0]
            if n in t and t[n].kind != 'd':
                return False
        return True
    for c in (OS, APP):
        for n in [n for n in t if n.startswith(c + '/')]:
            f = n[len(c) + 1:]
            if t[n].kind == 'd':
                continue
            if f.startswith(DSC + '/') or (f not in t and folder_of(f)):
                t[f] = t[n]
                while '/' in f:
                    f = f.rsplit('/', 1)[0]
                    t.setdefault(f, Thing('d', 0o755))
    st = 'private/var/staged_system_apps/'
    apps = {n[len(st):].split('/')[0] for n in t if n.startswith(st)}
    move = {a for a in apps if a.endswith('.app') and 'Applications/' + a not in t}
    for n in [n for n in t if n.startswith(st)]:
        if n[len(st):].split('/')[0] in move:
            t['Applications/' + n[len(st):]] = t[n]
    return {n: x for n, x in t.items() if n != 'private/var' and not n.startswith(('private/var/', 'dev/', '.fseventsd'))}


def hashes(t, folder, names):
    """sha256 of these files of a version; kept in FOLDER/hashes.json, by tar and place"""
    p = Path(folder) / 'hashes.json'
    try:
        kept = json.loads(p.read_text())
    except (OSError, ValueError):
        kept = {}
    stamp, todo = {}, {}
    for n in names:
        x = t[n]
        if x.kind != 'f' or x.sha or not x.tar:
            continue
        s = stamp.setdefault(x.tar, '%s %d %d' % (os.path.basename(x.tar), os.stat(x.tar).st_size, os.stat(x.tar).st_mtime))
        k = '%s %d' % (s, x.at)
        if k in kept:
            x.sha = kept[k]
        else:
            todo[k] = x
    done = 0
    for i, (k, x) in enumerate(sorted(todo.items(), key=lambda a: (a[1].tar, a[1].at))):
        kept[k] = x.hash()
        done += x.size
        if i % 20000 == 19999:
            print('  %d of %d' % (i + 1, len(todo)), flush=True)
    if todo:
        p.write_text(json.dumps(kept))


# ---------------------------------------------------------------- what we change in Apple's files
def by_script(script, *more):
    def run(x):
        with tempfile.TemporaryDirectory() as d:
            a, b = Path(d, 'in'), Path(d, 'out')
            a.write_bytes(x.read())
            r = subprocess.run([sys.executable, str(HERE / script), str(a), str(b), *more], capture_output=True, text=True)
            if r.returncode or not b.is_file():
                sys.exit('%s does not fit this version: %s' % (script, (r.stderr + r.stdout).strip()[-300:]))
            return x.like(b.read_bytes())
    return run


def clock(x):
    with tempfile.TemporaryDirectory() as d:
        a = Path(d, 'cache')
        a.write_bytes(x.read())
        r = subprocess.run([sys.executable, str(HERE / 'tb24-patch.py'), str(a)], capture_output=True, text=True)
        if r.returncode:
            sys.exit('tb24-patch.py does not fit this version: ' + (r.stderr + r.stdout).strip()[-300:])
        return x.like(a.read_bytes())


PATCHES = {
    'sbin/launchd': by_script('launchd-fips-noverify.py', '--no-reboot-task', 'sysstatuscheck'),
    'usr/sbin/BlueTool': by_script('patch-bluetool27-profile.py'),
    'System/Library/CoreServices/powerd.bundle/powerd': by_script('patch-powerd-battauth.py'),
    'System/Library/PreferenceBundles/BatteryUsageUI.bundle/BatteryUsageUI': by_script('patch-bui-battauth.py'),
    'usr/sbin/wifid': by_script('patch-wifid-ajrssi.py'),
    'System/Library/CoreServices/SpringBoard.app/SpringBoard': by_script('sbkeep-springboard.py'),
}


def with_signer(x):
    """signd-install.sh's change without codesign: the program loads relishsign.dylib if it is there; its page hashes are made anew, identity and entitlements stay"""
    mods = []
    for f in ('insert-dylib.py', 'patch-bluetool27-profile.py'):
        spec = importlib.util.spec_from_file_location(f[:6], HERE / f)
        m = importlib.util.module_from_spec(spec)
        spec.loader.exec_module(m)
        mods.append(m)
    b = bytearray(x.read())
    n = len(b)
    with contextlib.redirect_stdout(io.StringIO()):
        done = mods[0].patch_slice(b, 0, SIGNER, True, False, True)
    if not done or len(b) != n or not mods[1].refresh_page_hashes(b):
        sys.exit('relishsign.dylib could not be added')
    return x.like(bytes(b))


SIGNER = '/usr/lib/relishsign.dylib'
_F = 'System/Library/PrivateFrameworks/'
SIGNED = {'Applications/Stocks.app/Stocks', 'Applications/Stocks.app/PlugIns/StocksWidget.appex/StocksWidget', 'Applications/Weather.app/PlugIns/WeatherWidget.appex/WeatherWidget',
          'Applications/AppStore.app/AppStore', _F + 'NewsDaemon.framework/newsd', _F + 'AppStoreDaemon.framework/Support/appstored',
          _F + 'AppStoreComponents.framework/Support/appstorecomponentsd', _F + 'JetCore.framework/Support/jetpackassetd', _F + 'AssistantServices.framework/assistantd',
          'System/Library/ExtensionKit/Extensions/ProductPageExtension.appex/ProductPageExtension'}


def clock_file(t):
    """the shared cache's part with libsystem_kernel's clock (tb24-patch.py)"""
    spec = importlib.util.spec_from_file_location('tb24', HERE / 'tb24-patch.py')
    m = importlib.util.module_from_spec(spec)
    spec.loader.exec_module(m)
    hit = []
    for n, x in t.items():
        if n.startswith(OS + '/' + DSC + '/dyld_shared_cache_arm64e.') and x.kind == 'f' and not n.endswith(('.symbols', '.atlas', '.map', '.01')):
            last = b''
            for b in x.pieces(1 << 25):
                if m.OLD in last + b:
                    hit.append(n)
                    break
                last = b[-len(m.OLD):]
    if len(hit) != 1:
        sys.exit('the clock of the shared cache: %s' % (hit or 'not found'))
    return hit[0]


MISSING = object()


def merge(old, new, mine, where, clash):
    """a property list three ways; an entry that both sides changed differently goes into clash"""
    if mine == old or mine == new:
        return new
    if new == old:
        return mine
    if isinstance(new, dict) and isinstance(mine, dict) and isinstance(old, dict):
        r = {}
        for k in [*new, *(k for k in mine if k not in new)]:
            v = merge(old.get(k, MISSING), new.get(k, MISSING), mine.get(k, MISSING), where + '/' + str(k), clash)
            if v is not MISSING:
                r[k] = v
        return r
    if mine is MISSING:                             # we took it out: it stays out, whatever Apple changed in it
        return MISSING
    clash.append(where)
    return new


# Two of the steps iOS runs by itself after a change of version, not for this phone: SystemAppMigrator takes the apps in /Applications for missing and puts empty
# stand-ins over them (apps-back.py), BuddyMigrator opens the Setup Assistant again. They are in no comparison; the phone's are put aside before the restart,
# outside of the update's plan, so that undoing it, which is a change of version too, does not bring them back.
OFF = ['System/Library/DataClassMigrators/' + n for n in ('SystemAppMigrator.migrator', 'BuddyMigrator.migrator')]


def without_off(t):
    return {n: x for n, x in t.items() if not any(n == o or n.startswith(o + '/') for o in OFF)}


def put_aside():
    """for the phone's shell"""
    return 'D=/var/local/migrators-off/$(date +%%s); for m in %s; do [ ! -d /$m ] || { mkdir -p $D && mv /$m $D/; } || exit 1; done; sync' % ' '.join(OFF)


# ---------------------------------------------------------------- the comparison
class Plan:
    def __init__(self):
        self.lines, self.send, self.n, self.said = [], {}, 0, []
        self.count = dict.fromkeys('new changed ours removed kept away again links'.split(), 0)

    def number(self):
        self.n += 1
        return self.n - 1


def compare(old, new, phone, fetch, theirs, mine, again, old_dir, new_dir):
    """phone: path -> (kind, mode, uid, gid, size, inode, links, sha, to)"""
    plan, conflicts = Plan(), []
    under = lambda n: any(n == a or n.startswith(a.rstrip('/') + '/') for a in again)
    # only what is worth reading: a file with another size is another file
    print('comparing (the first time every file is read once: some minutes)...', flush=True)
    both = [n for n in new if n in phone and new[n].kind == 'f' == phone[n][0]]
    hashes(new, new_dir, both)
    hashes(old, old_dir, [n for n in old if n in phone and old[n].kind == 'f' == phone[n][0] and (n not in new or new[n].hash() != phone[n][7])])

    def same(x, p):
        if x.kind != p[0]:
            return False
        return True if x.kind == 'd' else x.to == p[8] if x.kind == 'l' else x.size == p[4] and x.hash() == p[7]
    clocks = {n for n in (clock_file(new),)} if any(n.startswith(OS + '/' + DSC) for n in new) else set()
    want = {}                                       # path -> Thing
    made = {}                                       # a changed Thing for a Thing, so that its other names share it
    kept_away = set()
    for n, x in new.items():
        p, o = phone.get(n), old.get(n)
        if x.kind == 'd':
            if p is None:
                (want.__setitem__(n, x) if o is None else kept_away.add(n))
            elif p[0] != 'd':
                conflicts.append((n, 'a folder now, a file or link on the phone'))
            continue
        if p is None:
            if o is None:
                want[n] = x
                plan.count['new'] += 1
            else:
                plan.count['away'] += 1
                plan.said.append('stays away  ' + n)
            continue
        if p[0] == 'd':
            conflicts.append((n, 'a file or link now, a folder on the phone'))
            continue
        if same(x, p):
            if under(n):
                want[n] = x
                plan.count['again'] += 1
            continue
        if n in theirs or (o is not None and same(o, p)):
            want[n] = x
            plan.count['changed'] += 1
            continue
        if n in mine or (o is not None and x.kind == o.kind and (x.to == o.to if x.kind == 'l' else x.kind == 'f' and x.size == o.size and x.hash() == o.hash())):
            y = None                                # Apple did not change it (or we are told): the phone's stays
            plan.count['kept'] += 1
            plan.said.append('ours stays  ' + n)
        else:
            y = made.get(id(x))
            base = n[len(OS) + 1:] if n.startswith(OS + '/') else n
            is_clock = any(new[c] is x for c in clocks)
            if y is None and (base in PATCHES or is_clock):
                y = (clock if is_clock else PATCHES[base])(x)
            if y is None and base in SIGNED and SIGNER.encode() in fetch(n):
                y = with_signer(x)
            if y is None and x.kind == 'f' and p[0] == 'f' and o is not None and n.endswith('.plist'):
                try:
                    clash = []
                    m = merge(plistlib.loads(o.read()), plistlib.loads(x.read()), plistlib.loads(fetch(n)), '', clash)
                    if clash:
                        conflicts.append((n, 'both changed ' + ', '.join(clash[:4])))
                        continue
                    y = x.like(plistlib.dumps(m, fmt=plistlib.FMT_BINARY))
                except (plistlib.InvalidFileException, ValueError) as e:
                    conflicts.append((n, 'not a property list: %s' % e))
                    continue
            if y is None:
                conflicts.append((n, 'changed on the phone and by Apple' if o is not None else 'new in this version, but already on the phone'))
                continue
            made[id(x)] = y
            if y.hash() == p[7]:
                plan.count['kept'] += 1
                if not under(n):
                    continue
            else:
                plan.count['ours'] += 1
                plan.said.append('our change  ' + n)
            want[n] = y
    # a new file inside something that was taken off the phone (an app) stays away with it
    for n in sorted(want):
        up = n
        while '/' in up:
            up = up.rsplit('/', 1)[0]
            if up in phone:
                if phone[up][0] != 'd':
                    if want.pop(n, None):
                        plan.said.append('left out    %s (%s is a link on the phone)' % (n, up))
                    break
                break
            if up in kept_away or (up in old and up not in want):
                if want.pop(n, None):
                    plan.said.append('stays away  ' + n)
                break
    # what this version no longer has: only if the phone's is what OLD had
    gone = []
    for n, o in old.items():
        if n in new or n not in phone or o.kind == 'd':
            continue
        if same(o, phone[n]):
            gone.append(n)
            plan.count['removed'] += 1
        else:
            plan.count['kept'] += 1
            plan.said.append('ours stays  %s (gone from this version)' % n)
    # folders first, from the top; then the files. A name that was a folder's place and is now a file: the folder's files go first
    for n in sorted(n for n, x in want.items() if x.kind == 'd'):
        up = n
        while '/' in up:
            up = up.rsplit('/', 1)[0]
            if up not in phone and up not in want:
                sys.exit('no folder for ' + n)
        plan.lines.append('D %o %d %d\t%s' % (want[n].mode, want[n].uid, want[n].gid, n))
    for n in sorted(gone):
        plan.lines.append('R %d\t%s' % (plan.number(), n))
    first = {}
    for n in sorted(n for n, x in want.items() if x.kind != 'd'):
        x, k = want[n], plan.number()
        if '\t' in n or '\n' in n:
            sys.exit('a name with a tab: ' + repr(n))
        if x.kind == 'l':
            plan.lines.append('S %d\t%s\t%s' % (k, n, x.to))
        elif id(x) in first:
            plan.lines.append('H %d %d\t%s' % (k, first[id(x)], n))
            plan.count['links'] += 1
        else:
            first[id(x)] = k
            plan.send[k] = x
            plan.lines.append('F %d %o %d %d %d %d %s\t%s' % (k, x.mode, x.uid, x.gid, x.mtime, x.size, x.hash(), n))
    # names of one file must stay one file: a name that is right already, of a file that is sent for another name, is sent too
    return plan, conflicts, want


def with_links(new, phone, plan_args):
    """all names of a file change together, or they would be two files afterwards"""
    plan, conflicts, want = compare(new=new, phone=phone, **plan_args)
    ids = {id(new[n]) for n in want if n in new and want[n] is new[n] and new[n].kind == 'f'}
    more = [n for n, x in new.items() if x.kind == 'f' and id(x) in ids and n not in want and n in phone and phone[n][7] == x.hash()]
    if more:
        a = dict(plan_args, again=[*plan_args['again'], *more])
        plan, conflicts, want = compare(new=new, phone=phone, **a)
    return plan, conflicts


def text_of(plan):
    return ('\n'.join(plan.lines) + '\nEND %d\n' % len(plan.lines)).encode()


def stream(plan, numbers, to):
    for k in numbers:
        x = plan.send[k]
        to.write(struct.pack('<IQ', k, x.size))
        for b in x.pieces():
            to.write(b)
    to.write(struct.pack('<I', 0xffffffff))
    to.flush()


def phone_list(b):
    t, whole = {}, False
    for l in b.decode('utf-8', 'surrogateescape').split('\n'):
        if l == 'END':
            whole = True
            break
        a = l.split('\t')
        k, mode, uid, gid, size, ino, links, sha = a[0].split(' ')
        if a[1].startswith('.fseventsd'):
            continue
        t[a[1]] = (k, int(mode, 8), int(uid), int(gid), int(size), int(ino), int(links), sha, a[2] if len(a) > 2 else None)
    if not whole:
        sys.exit("the phone's list broke off")
    return t


def main():
    a, opt = sys.argv[1:], {'--old': [], '--again': [], '--theirs': [], '--mine': []}
    look = '--look' in a
    a = [x for x in a if x != '--look']
    args = []
    while a:
        x = a.pop(0)
        if x in opt and a:
            opt[x].append(a.pop(0).strip('/') if x != '--old' else a.pop(0))
        elif x.startswith('-'):
            sys.exit(__doc__)
        else:
            args.append(x)
    if len(args) != 2:
        sys.exit(__doc__)
    ip, new_dir = args[0], Path(args[1]).resolve()
    old_dir = Path(opt['--old'][0] if opt['--old'] else TOP.parent / 'ios-sweet-latest/research/ios27.2').resolve()
    ssh = ['ssh', '-o', 'LogLevel=ERROR', '-o', 'ConnectTimeout=8', '-o', 'ServerAliveInterval=15', '-o', 'HostName=' + ip, 'guac']

    def phone(cmd, data=None, check=True, **k):
        r = subprocess.run(ssh + [cmd], input=data, stdout=subprocess.PIPE, stderr=subprocess.PIPE, **k)
        err = '\n'.join(l for l in r.stderr.decode(errors='replace').splitlines() if not l.startswith('debug1:'))
        if check and r.returncode:
            sys.exit('the phone: %s\n%s' % (cmd[:80], err or 'exit %d' % r.returncode))
        return r.stdout

    print('the phone at %s: %s' % (ip, phone('sysctl -n kern.sweet_board; uname -v').decode().split('\n')[0]))
    src = TOP / 'relish-userland/ios/osupdate/relish-osupdate.c'
    with tempfile.TemporaryDirectory() as d:
        t = d + '/relish-osupdate'
        sdk = subprocess.run(['xcrun', '--sdk', 'iphoneos', '--show-sdk-path'], capture_output=True, text=True, check=True).stdout.strip()
        subprocess.run(['xcrun', '--sdk', 'iphoneos', 'clang', '-arch', 'arm64', '-mios-version-min=16.0', '-isysroot', sdk, '-O2', '-Wall', '-Wextra', '-o', t, str(src)], check=True)
        subprocess.run(['codesign', '-f', '-s', '-', t], check=True, capture_output=True)
        phone('cat > %s.new && chmod 755 %s.new && mv %s.new %s' % (TOOL, TOOL, TOOL, TOOL), Path(t).read_bytes())
    st = phone(TOOL + ' status').decode().strip()
    if st == 'done':
        sys.exit('the last update is still there to be undone. If iOS works: ssh -o HostName=%s guac %s finish' % (ip, TOOL))
    if st in ('applying', 'undoing'):
        sys.exit('an update stands half-way (%s): start Relish Recovery' % st)
    print('reading the phone\'s system files (a minute or two)...', flush=True)
    have = phone_list(phone(TOOL + ' list'))
    print('reading the two versions...', flush=True)
    old = root_of(old_dir)
    new = old if new_dir == old_dir else root_of(new_dir)
    old, new, have = without_off(old), without_off(new), without_off(have)
    v = 'System/Library/CoreServices/SystemVersion.plist'
    name = ['%(ProductVersion)s (%(ProductBuildVersion)s)' % plistlib.loads(b) for b in (phone('cat /' + v), old[v].read(), new[v].read())]
    print('the phone has iOS %s; OLD is %s, NEW is %s' % tuple(name))
    if name[0] != name[1]:
        sys.exit('OLD must be what the phone runs: --old FOLDER')
    print('system files on the phone: %d' % len(have))
    away = sum(n not in have for n in old)
    if len(have) < 1000 or v not in have or away > len(old) // 10:
        sys.exit("the phone's list cannot be right (%d of this version's %d files are not in it): nothing was done" % (away, len(old)))
    fetch = lambda n: phone("cat '/%s'" % n.replace("'", "'\\''"))
    plan, conflicts = with_links(new, have, dict(old=old, fetch=fetch, theirs=set(opt['--theirs']), mine=set(opt['--mine']), again=opt['--again'], old_dir=old_dir, new_dir=new_dir))
    total = sum(x.size for x in plan.send.values())
    c = plan.count
    (new_dir / 'update-plan.txt').write_text('\n'.join(['conflict    %s: %s' % x for x in conflicts] + plan.said + [''] + plan.lines) + '\n', errors='surrogateescape')
    print('%d changed by Apple, %d new, %d gone, %d with our change made again, %d of ours kept, %d not on the phone and left so%s' %
          (c['changed'], c['new'], c['removed'], c['ours'], c['kept'], c['away'], ', %d put anew' % c['again'] if c['again'] else ''))
    print('to send: %d files, %.1f GB    (all of it: %s)' % (len(plan.send), total / 1e9, new_dir / 'update-plan.txt'))
    for n, why in conflicts[:40]:
        print('  CONFLICT  %s: %s' % (n, why))
    if conflicts:
        sys.exit('%d conflicts: nothing was sent' % len(conflicts))
    if not plan.lines:
        print('nothing to do: the phone has all of it')
        return
    free = int(phone('df -k /').decode().strip().split('\n')[-1].split()[3]) * 1024
    if free < total + (4 << 30):
        sys.exit('the phone has %.1f GB free, this needs %.1f' % (free / 1e9, total / 1e9 + 4.3))
    if look:
        return
    if input('Send it? Nothing in use is touched. [y/N] ').strip().lower() != 'y':
        sys.exit('nothing was sent')
    need = [int(x) for x in phone(TOOL + ' begin', text_of(plan)).split()]
    print('sending %d files, %.1f GB; if it breaks off, run this again' % (len(need), sum(plan.send[k].size for k in need) / 1e9), flush=True)
    p = subprocess.Popen(ssh + [TOOL + ' receive 2>&1'], stdin=subprocess.PIPE, stdout=subprocess.PIPE)
    import threading
    threading.Thread(target=lambda: [print(l.decode(errors='replace').rstrip(), flush=True) for l in p.stdout if not l.startswith(b'debug1:')], daemon=True).start()
    try:
        stream(plan, need, p.stdin)
        p.stdin.close()
    except BrokenPipeError:
        pass
    if p.wait():
        sys.exit('the transfer broke off: run this again, it goes on where it was')
    print(phone(TOOL + ' ready').decode().strip())
    phone(put_aside())
    print("""
EVERYTHING IS ON THE PHONE. Into recovery, then choose "Update iOS" there:
  ssh -o HostName=%s guac 'sysctl kern.sweet_next_start=1 && /var/jb/usr/sbin/reboot'
When the new iOS works, make room again (the old files; undoing is over then):
  ssh -o HostName=%s guac %s finish""" % (ip, ip, TOOL))


if __name__ == '__main__':
    main()
