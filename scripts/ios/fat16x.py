#!/usr/bin/env python3
"""fat16x.py IMG OUTDIR [SUBDIR]: extract a FAT16 image (with long names) to OUTDIR; read-only on IMG."""
import os, struct, sys

img, outdir = sys.argv[1], sys.argv[2]
sub = sys.argv[3].lower() if len(sys.argv) > 3 else None
f = open(img, 'rb')
bs = f.read(512)
bps, spc, rsv, nfat, nroot, tot16, _, spf = struct.unpack_from('<HBHBHHBH', bs, 11)
tot = tot16 or struct.unpack_from('<I', bs, 32)[0]
fat_off = rsv * bps
root_off = fat_off + nfat * spf * bps
data_off = root_off + ((nroot * 32 + bps - 1) // bps) * bps
csize = spc * bps
f.seek(fat_off)
fat = f.read(spf * bps)


def chain(c):
    while 2 <= c < 0xfff8:
        yield c
        c = struct.unpack_from('<H', fat, c * 2)[0]


def read_clusters(c, size=None):
    out = bytearray()
    for cl in chain(c):
        f.seek(data_off + (cl - 2) * csize)
        out += f.read(csize)
    return bytes(out[:size]) if size is not None else bytes(out)


def entries(raw):
    lfn = []
    for i in range(0, len(raw), 32):
        e = raw[i:i + 32]
        if e[0] == 0:
            break
        if e[0] == 0xe5:
            lfn = []
            continue
        if e[11] == 0x0f:
            part = e[1:11] + e[14:26] + e[28:32]
            lfn.insert(0, part.decode('utf-16le', 'ignore').split('\0')[0].replace('￿', ''))
            continue
        name = ''.join(lfn) if lfn else (e[0:8].decode('latin1').rstrip() +
                                          ('.' + e[8:11].decode('latin1').rstrip() if e[8:11].strip() else ''))
        lfn = []
        if e[11] & 0x08:
            continue
        clus = struct.unpack_from('<H', e, 26)[0]
        size = struct.unpack_from('<I', e, 28)[0]
        yield name, bool(e[11] & 0x10), clus, size


def walk(raw, path):
    for name, isdir, clus, size in entries(raw):
        if name in ('.', '..'):
            continue
        p = os.path.join(path, name)
        if isdir:
            walk(read_clusters(clus), p)
        else:
            if sub and not p.lower().startswith(sub):
                continue
            dst = os.path.join(outdir, p)
            os.makedirs(os.path.dirname(dst), exist_ok=True)
            open(dst, 'wb').write(read_clusters(clus, size) if size else b'')


f.seek(root_off)
walk(f.read(nroot * 32), '')
print('done')
