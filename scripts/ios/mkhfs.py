#!/usr/bin/env python3
"""mkhfs.py DIR SIZE OUT.img [--name iOSRoot27] [--no-journal]: a case-sensitive HFS+ volume (HFSX) with everything in DIR, as a raw image.

For Linux (scripts/ios/mkios27root-mac.sh), where nothing else writes a volume the phone can start from: no mounting, no driver, no hfsprogs. Run it as root so that
it can read every file; owners, modes, times, symbolic and hard links are kept. SIZE as 30g, 40960m or bytes. The free space is a hole in OUT.

Written from Apple's TN1150 and the names in xnu's hfs_format.h. Every file lies in one piece. The journal is only asked for: the kernel makes it at the first mount
(kJIJournalNeedInit), as with newfs_hfs. Extended attributes and file flags are not copied: the roots are built without them. MIT, Project Relish.
"""
import os, stat, struct, sys, time, unicodedata

BS = 4096
EPOCH = 2082844800                                  # 1904 to 1970
CAT_NODE, EXT_NODE, ATTR_NODE = 8192, 4096, 8192
ROOT, FIRST_ID = 2, 16
PRIVATE = '\0\0\0\0HFS+ Private Data'


def die(m):
    sys.exit('mkhfs.py: ' + m)


def hfs_time(t):
    return max(0, min(0xffffffff, int(t) + EPOCH))


def hfs_name(raw):
    """a file name's bytes as the catalog holds them: decomposed UTF-16, ':' and '/' changed over. What Apple does not decompose stays"""
    try:
        s = raw.decode('utf-8')
    except UnicodeDecodeError:
        die('not a UTF-8 name: %r' % raw)
    if not raw.isascii():
        out, run = [], ''
        for c in s:
            if 0x2000 <= ord(c) <= 0x2fff or 0xf900 <= ord(c) <= 0xfaff or 0x2f800 <= ord(c) <= 0x2faff:
                out.append(unicodedata.normalize('NFD', run) + c)
                run = ''
            else:
                run += c
        s = ''.join(out) + unicodedata.normalize('NFD', run)
    u = s.replace(':', '/').encode('utf-16-be')
    if len(u) > 510:
        die('name longer than 255 characters: %r' % raw)
    return u


def fork(size=0, start=0, blocks=0, clump=0):
    return struct.pack('>QII', size, clump, blocks) + struct.pack('>II', start, blocks) + bytes(56) if blocks else struct.pack('>QII', size, clump, 0) + bytes(64)


class Tree:
    """a B-tree of sorted (key, data) records; key without its length word"""

    def __init__(self, node, maxkey, attrs, compare):
        self.node, self.maxkey, self.attrs, self.compare = node, maxkey, attrs, compare
        self.nodes, self.depth, self.root, self.leaves, self.records = {}, 0, 0, (0, 0), 0

    def pack(self, kind, height, recs, no, prev, nxt):
        b = bytearray(self.node)
        struct.pack_into('>IIbBHH', b, 0, nxt, prev, kind, height, len(recs), 0)
        at = 14
        for i, r in enumerate(recs):
            struct.pack_into('>H', b, self.node - 2 * (i + 1), at)
            b[at:at + len(r)] = r
            at += len(r)
        struct.pack_into('>H', b, self.node - 2 * (len(recs) + 1), at)
        assert at <= self.node - 2 * (len(recs) + 1)
        self.nodes[no] = bytes(b)

    def level(self, recs, kind, height, first, fill):
        """RECS [(key, bytes)] into nodes from FIRST on; the records of the level above"""
        groups, room, cur = [], int((self.node - 14 - 2) * fill), []
        used = 0
        for k, r in recs:
            if cur and used + len(r) + 2 > room:
                groups.append(cur)
                cur, used = [], 0
            cur.append((k, r))
            used += len(r) + 2
        groups.append(cur)
        for i, g in enumerate(groups):
            self.pack(kind, height, [r for _, r in g], first + i, first + i - 1 if i else 0, first + i + 1 if i + 1 < len(groups) else 0)
        return [(g[0][0], struct.pack('>H', len(g[0][0])) + g[0][0] + struct.pack('>I', first + i)) for i, g in enumerate(groups)]

    def build(self, recs):
        self.records, no = len(recs), 1
        if not recs:
            return self
        up = self.level([(k, struct.pack('>H', len(k)) + k + d) for k, d in recs], -1, 1, no, 0.9)
        self.leaves, self.depth = (no, no + len(up) - 1), 1
        no += len(up)
        while len(up) > 1:
            self.depth += 1
            n = self.level(up, 0, self.depth, no, 0.95)
            no += len(n)
            up = n
        self.root = no - 1
        return self

    def write(self, out, start, total):
        used = 1 + len(self.nodes)
        room = (self.node - 256) * 8
        assert used <= total <= room, 'too many nodes for the header map'
        h = bytearray(self.node)
        struct.pack_into('>IIbBHH', h, 0, 0, 0, 1, 0, 3, 0)
        struct.pack_into('>HIIIIHHIIHIBBI', h, 14, self.depth, self.root, self.records, self.leaves[0], self.leaves[1], self.node, self.maxkey, total, total - used, 0,
                         max(1 << 20, self.node), 0, self.compare, self.attrs)
        for i in range(used):
            h[248 + i // 8] |= 0x80 >> (i % 8)
        for i, o in enumerate((14, 120, 248, self.node - 8)):
            struct.pack_into('>H', h, self.node - 2 * (i + 1), o)
        out.seek(start * BS)
        out.write(h)
        for no in range(1, used):
            out.write(self.nodes[no])


class Item:
    __slots__ = ('id', 'parent', 'name', 'kind', 'st', 'path', 'valence', 'folders', 'start', 'blocks', 'size', 'type', 'finder', 'link', 'chain', 'count', 'data', 'flags', 'dates')

    def __init__(self, id_, parent, name, kind, st, path=None):
        self.id, self.parent, self.name, self.kind, self.st, self.path = id_, parent, name, kind, st, path
        self.valence = self.folders = self.start = self.blocks = self.size = self.link = self.count = 0
        self.type, self.finder, self.chain, self.data, self.flags, self.dates = b'', 0, (0, 0, 0), None, 0, None


def own(uid=0, gid=0, mode=0, t=0):
    return (uid, gid, mode, t, t, t, 0)


def of(s):
    return (s.st_uid, s.st_gid, s.st_mode, s.st_mtime, s.st_ctime, s.st_atime, s.st_rdev)


def key(parent, name):
    return struct.pack('>IH', parent, len(name) // 2) + name


def order(parent, name):
    return parent, name                             # big-endian units: bytes compare as the units do, and a shorter name comes first


def scan(top, now):
    """every item of the tree, hard links apart"""
    items, inodes, nid = [], {}, FIRST_ID
    top = os.fsencode(os.path.abspath(top))
    root = Item(ROOT, 1, b'', 'dir', of(os.lstat(top)), top)
    todo = [root]
    items.append(root)
    while todo:
        d = todo.pop()
        with os.scandir(d.path) as it:
            for e in sorted(it, key=lambda e: e.name):
                s = e.stat(follow_symlinks=False)
                m, i = s.st_mode, Item(nid, d.id, hfs_name(e.name), 'file', of(s), e.path)
                nid += 1
                if stat.S_ISDIR(m):
                    i.kind = 'dir'
                    d.folders += 1
                    todo.append(i)
                elif stat.S_ISLNK(m):
                    i.data, i.type = os.readlink(e.path), b'slnkrhap'
                    i.size = len(i.data)
                elif stat.S_ISREG(m):
                    i.size = s.st_size
                    if s.st_nlink > 1:
                        inodes.setdefault((s.st_dev, s.st_ino), []).append(i)
                elif stat.S_ISSOCK(m):
                    print('left out, a socket:', os.fsdecode(e.path))
                    continue
                d.valence += 1
                items.append(i)
    linked = [v for v in inodes.values() if len(v) > 1]
    if linked:
        p = Item(nid, ROOT, PRIVATE.encode('utf-16-be'), 'dir', own(0, 0, stat.S_IFDIR, now))
        p.finder, nid = 0x5000, nid + 1
        items.append(p)
        root.valence, root.folders = root.valence + 1, root.folders + 1
        for v in linked:
            n = Item(nid, p.id, ('iNode%d' % nid).encode('utf-16-be'), 'file', v[0].st, v[0].path)
            nid += 1
            n.size, n.count, n.flags, n.chain = v[0].size, len(v), 0x20, (v[0].id, 0, 0)
            p.valence += 1
            items.append(n)
            for k, l in enumerate(v):
                l.chain = (0, v[k - 1].id if k else 0, v[k + 1].id if k + 1 < len(v) else 0)
                l.link, l.size, l.path, l.type, l.flags, l.finder = n.id, 0, None, b'hlnkhfs+', 0x20, 0x100
    return items, nid


def record(i, made, volname):
    """the item's two catalog records"""
    uid, gid, mode, mt, ct, at, rdev = i.st
    name = volname if i.id == ROOT else i.name
    born = made if i.link else hfs_time(mt)
    dates = struct.pack('>5I', born, hfs_time(mt), hfs_time(ct), hfs_time(at), 0)
    if i.kind == 'dir':
        r = struct.pack('>HHII', 1, 0x10, i.valence, i.id) + dates + struct.pack('>IIBBHI', uid, gid, 0, 0, mode, 0)
        r += struct.pack('>8sH6s', bytes(8), i.finder, struct.pack('>HHH', 0x4000, 0x4000, 0) if i.finder else bytes(6)) + bytes(16) + struct.pack('>II', 0, i.folders)
        assert len(r) == 88
    else:
        special, flags = 0, 0
        if i.link:
            uid, gid, mode, special, flags = i.chain[1], i.chain[2], stat.S_IFREG | 0o444, i.link, 2     # UF_IMMUTABLE, as xnu's own links
        elif i.count:
            special = i.count
        elif stat.S_ISBLK(mode) or stat.S_ISCHR(mode):
            special = os.major(rdev) << 24 | os.minor(rdev)
        r = struct.pack('>HHII', 2, 2 | i.flags, i.chain[0], i.id) + dates + struct.pack('>IIBBHI', uid, gid, 0, flags, mode, special)
        r += struct.pack('>8sH6s', i.type or bytes(8), i.finder, bytes(6)) + bytes(16) + struct.pack('>II', 0, 0)
        r += fork(i.size, i.start, i.blocks) + fork()
        assert len(r) == 248
    t = struct.pack('>HHI', 3 if i.kind == 'dir' else 4, 0, i.parent) + struct.pack('>H', len(name) // 2) + name
    return [(order(i.parent, name), key(i.parent, name), r), (order(i.id, b''), key(i.id, b''), t)]


def main():
    a, name, journal = sys.argv[1:], 'iOSRoot27', True
    if '--no-journal' in a:
        a.remove('--no-journal')
        journal = False
    if '--name' in a:
        k = a.index('--name')
        name = a[k + 1]
        del a[k:k + 2]
    if len(a) != 3 or a[0].startswith('-'):
        print(__doc__)
        return 2
    top, size, dest = a
    if not os.path.isdir(top):
        die('no folder ' + top)
    try:
        size = int(size[:-1]) << {'g': 30, 'm': 20, 'k': 10}[size[-1].lower()] if size[-1].isalpha() else int(size)
    except (ValueError, KeyError):
        die('SIZE is like 30g, 40960m or a number of bytes')
    size = size // BS * BS
    now, total = time.time(), size // BS
    volname = name.encode('utf-16-be')
    items, nid = scan(top, now)
    if journal:
        jsize = 8 << 20 if size < 8 << 30 else 32 << 20
        for n, s in ((b'.journal', jsize), (b'.journal_info_block', BS)):
            j = Item(nid, ROOT, hfs_name(n), 'file', own(0, 0, stat.S_IFREG, now))
            j.size, j.type, j.finder, nid = s, b'jrnlhfs+', 0x5000, nid + 1
            items.append(j)
        items[0].valence += 2
    # block 0 has the volume header, the last one its copy
    nxt = 1
    def take(n):
        nonlocal nxt
        s, nxt = nxt, nxt + n
        return s
    bitmap = -(-total // (8 * BS))
    bitmap_at = take(bitmap)
    ext_blocks, attr_blocks = 256, 1024
    ext_at, attr_at = take(ext_blocks), take(attr_blocks)
    if journal:
        jinfo, jfile = items[-1], items[-2]
        for j in (jinfo, jfile):
            j.blocks = j.size // BS
            j.start = take(j.blocks)
    # the catalog: its size depends on the records only. A third more than it takes, for the phone's own files
    rec = [r for i in items for r in record(i, hfs_time(now), volname)]
    need = sum(len(k) + 2 + len(d) + 2 for _, k, d in rec)
    nodes = min((CAT_NODE - 256) * 8, max(1024, int(need / (CAT_NODE * 0.8) * 1.35) + 64))
    cat_at = take(nodes * (CAT_NODE // BS))
    for i in items:
        if i.size and not i.blocks:
            i.blocks = -(-i.size // BS)
            i.start = take(i.blocks)
    if nxt + 1 > total:
        die('%.1f GB of files do not fit %.1f GB' % (nxt * BS / 1e9, size / 1e9))
    rec = sorted((r for i in items for r in record(i, hfs_time(now), volname)), key=lambda r: r[0])
    for x, y in zip(rec, rec[1:]):
        if x[0] == y[0]:
            die('the same name twice: %r' % y[1])
    cat = Tree(CAT_NODE, 516, 6, 0xBC).build([(k, d) for _, k, d in rec])
    with open(dest, 'wb') as o:
        o.truncate(size)
        Tree(EXT_NODE, 10, 2, 0).build([]).write(o, ext_at, ext_blocks * BS // EXT_NODE)
        Tree(ATTR_NODE, 266, 6, 0).build([]).write(o, attr_at, attr_blocks * BS // ATTR_NODE)
        cat.write(o, cat_at, nodes)
        if journal:
            o.seek(jinfo.start * BS)
            o.write(struct.pack('>I32sQQ', 1 | 4, bytes(32), jfile.start * BS, jfile.size))      # in the volume, to be made
        zero, done = bytes(1 << 20), 0
        for i in items:
            if i.data is not None:
                o.seek(i.start * BS)
                o.write(i.data)
            elif i.kind == 'file' and i.path and i.size:
                with open(i.path, 'rb') as f:
                    o.seek(i.start * BS)
                    left = i.size
                    while left:
                        b = f.read(min(left, 1 << 20))
                        if not b:
                            die('%s became shorter while it was read' % os.fsdecode(i.path))
                        if b == zero[:len(b)]:
                            o.seek(len(b), 1)
                        else:
                            o.write(b)
                        left -= len(b)
                        done += len(b)
        used = bytearray(bitmap * BS)
        used[:nxt // 8] = b'\xff' * (nxt // 8)
        for b in range(nxt // 8 * 8, nxt):
            used[b // 8] |= 0x80 >> (b % 8)
        used[(total - 1) // 8] |= 0x80 >> ((total - 1) % 8)
        o.seek(bitmap_at * BS)
        o.write(used)
        files, folders = sum(i.kind == 'file' for i in items), sum(i.kind == 'dir' for i in items) - 1
        t = hfs_time(now)
        vh = struct.pack('>2sHI4sI', b'HX', 5, 0x100 | (0x2000 if journal else 0), b'HFSJ' if journal else b'10.0', jinfo.start if journal else 0)
        vh += struct.pack('>IIII', t, t, 0, t) + struct.pack('>IIIII', files, folders, BS, total, total - nxt - 1) + struct.pack('>IIIIIQ', nxt, 65536, 65536, nid, 1, 1)
        vh += bytes(24) + os.urandom(8)
        vh += fork(bitmap * BS, bitmap_at, bitmap, bitmap * BS) + fork(ext_blocks * BS, ext_at, ext_blocks, ext_blocks * BS)
        vh += fork(nodes * CAT_NODE, cat_at, nodes * (CAT_NODE // BS), 4 << 20) + fork(attr_blocks * BS, attr_at, attr_blocks, 4 << 20) + fork()
        assert len(vh) == 512
        o.seek(1024)
        o.write(vh)
        o.seek(size - 1024)
        o.write(vh)
    print('%s: %d files, %d folders, %d hard links, %.1f of %.1f GB used%s' % (dest, files, folders, sum(i.link != 0 for i in items), nxt * BS / 1e9, size / 1e9, ', journaled' if journal else ''))
    return 0


if __name__ == '__main__':
    sys.exit(main())
