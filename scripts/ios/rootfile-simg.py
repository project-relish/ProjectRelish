#!/usr/bin/env python3
"""Android sparse image for the userdata partition that writes a container image INTO the root file.

  rootfile-simg.py apple.img.map CONTAINER.apfs OUT.simg

apple.img.map is the SWRFEXT1 extent map tools/sweet-rootfile/rootfile.sh made for /data/apple/apple.img
(logical 4 KiB block -> userdata-relative physical block). The output covers the whole userdata partition: RAW
chunks at the physical blocks of apple.img where CONTAINER has non-zero data, FILL (zero) chunks where its blocks
are all zero, DONT_CARE everywhere else, so `fastboot flash userdata OUT.simg` writes nothing outside apple.img.
(2026-12-07, APFS iOS root in a file on userdata.)
2026-12-07: the zero blocks are written too (FILL chunks cost 16 bytes each). Leaving them out was only exact on a
freshly zero-filled apple.img: on a reflash the previous root's data stayed in them, and launchd crashed in dyld
(cs_invalid_page) on file pages that should have been zeros.
2026-12-28: an HFS+ volume too (mkios27root-mac.sh with ROOTFILE_MAP). Its bitmap says which blocks it uses; the free ones are left alone.
"""
import struct, sys

BS = 4096
mp, img, out = sys.argv[1], sys.argv[2], sys.argv[3]
m = open(mp, 'rb').read()
magic, ver, hdr, tot, n, bsz, rsv, fbytes, base, ublocks, csum = struct.unpack_from('<8sIIIIIIQQQQ', m, 0)
assert magic == b'SWRFEXT1' and ver == 1 and bsz == BS and base == 0, (magic, ver, bsz, base)
ext = [struct.unpack_from('<QQQ', m, hdr + 24 * i) for i in range(n)]
ext.sort()
cont = open(img, 'rb')
cont.seek(0, 2)
csize = cont.tell()
assert csize % BS == 0 and csize <= fbytes, f'container {csize} bytes does not fit the {fbytes}-byte root file'
# physical runs to write: (phys_block, count, logical_block), only non-zero data
runs = []
ZB = bytes(BS)
bitmap = None
cont.seek(1024)
vh = cont.read(512)
if vh[:2] in (b'H+', b'HX'):
    assert struct.unpack_from('>I', vh, 40)[0] == BS and struct.unpack_from('>I', vh, 44)[0] * BS == csize, 'the HFS+ volume and its image differ in size'
    assert csize == fbytes, f'the HFS+ volume has {csize} bytes, the root file {fbytes}: they must be the same'
    bitmap = b''
    for i in range(8):
        st, n_ = struct.unpack_from('>II', vh, 128 + 8 * i)
        cont.seek(st * BS)
        bitmap += cont.read(n_ * BS)
for lg, ph, cnt in ext:
    k = 0
    while k < cnt and (lg + k) * BS < csize:
        step = min(cnt - k, 256, (csize // BS) - (lg + k))
        cont.seek((lg + k) * BS)
        buf = cont.read(step * BS)
        for j in range(step):
            kind = 'fill' if buf[j * BS:(j + 1) * BS] == ZB else 'raw'
            lb, pb = lg + k + j, ph + k + j
            if bitmap is not None and not bitmap[lb // 8] & 0x80 >> (lb % 8):
                continue
            if runs and runs[-1][3] == kind and runs[-1][0] + runs[-1][1] == pb and runs[-1][2] + runs[-1][1] == lb:
                runs[-1][1] += 1
            else:
                runs.append([pb, 1, lb, kind])
        k += step
runs.sort()
chunks = []
pos = 0
for ph, cnt, lb, kind in runs:
    if ph > pos:
        chunks.append(('skip', ph - pos, None))
    chunks.append((kind, cnt, lb))
    pos = ph + cnt
if ublocks > pos:
    chunks.append(('skip', ublocks - pos, None))
with open(out, 'wb') as o:
    o.write(struct.pack('<IHHHHIIII', 0xED26FF3A, 1, 0, 28, 12, BS, ublocks, len(chunks), 0))
    data = zero = 0
    for kind, cnt, lb in chunks:
        if kind == 'skip':
            o.write(struct.pack('<HHII', 0xCAC3, 0, cnt, 12))
        elif kind == 'fill':
            o.write(struct.pack('<HHIII', 0xCAC2, 0, cnt, 16, 0))
            zero += cnt * BS
        else:
            o.write(struct.pack('<HHII', 0xCAC1, 0, cnt, 12 + cnt * BS))
            cont.seek(lb * BS)
            left = cnt * BS
            while left:
                b = cont.read(min(left, 64 << 20)); o.write(b); left -= len(b)
            data += cnt * BS
print(f'{out}: {len(runs)} runs, {data >> 20} MiB of data and {zero >> 20} MiB of zeros into {len(ext)} file extents; userdata {ublocks} blocks')
