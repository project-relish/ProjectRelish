#!/usr/bin/env python3
"""tb24-patch.py FILE            patch mach_absolute_time in a dyld subcache (libsystem_kernel's), in place
tb24-patch.py FILE --check    say whether it is patched, unpatched or not the right file

The phone's counter runs at 19.2 MHz; Apple's audio code assumes 24 MHz (host time * 125 / 3). The kernel presents
24 MHz, for which the stock function has to trap into the kernel at every clock read. This makes it compute
floor(CNTVCT_EL0 * 5 / 4) + the commpage's offset itself while commpage byte 0x97 is 1 (kernel relish65 and later);
with any other kernel the byte is 0 and it traps as before, so the patched file is safe with every kernel.

The code goes into the function's two branches for counters this chip does not have (CNTVCTSS_EL0, Apple's ACNTVCT_EL0).
Matched by the function's own bytes, not by address or build: works on the iOS and the macOS 27 cache. The page
hashes of the ad hoc signature are redone. MIT, Project Relish; holds no Apple code beyond the instructions it matches."""
import hashlib, mmap, struct, sys

def words(*w):
    return b''.join(struct.pack('<I', x) for x in w)

def body(mrs):      # the retry loop: ldr x1,[x3]; mrs x0,CNT; ldr x2,[x3]; cmp x1,x2; b.ne; add x0,x0,x1; ret
    return [0xf9400061, mrs, 0xf9400062, 0xeb02003f, 0x54ffff81, 0x8b010000, 0xd65f03c0]

HEAD = [0xf2e00003, 0xf2c001e3, 0xf2bfffe3, 0xf2981103,        # x3 = the commpage's timebase offset (0xfffffc088)
        0x39402062, 0xf100005f, 0x54000360, 0xf100085f, 0x54000160, 0xf1000c5f, 0x54000200, 0xd5033fdf]
TAIL = [0x12800050, 0xd4001001, 0xd65f03c0]                    # _mach_absolute_time_kernel: mov w16,#-3; svc; ret
OLD = words(*HEAD, *body(0xd53be040), *body(0xd53be0c0), *body(0xd53cfac0), *TAIL)

NHEAD = list(HEAD)
NHEAD[6] = 0x540001a0       # type 0 (the kernel's answer with the 24 MHz clock): to the new code instead of the trap
NHEAD[10] = 0x540002e0      # type 3 (never here): the trap
NEW14 = [0x39403c62,        # ldrb w2, [x3, #15]        commpage 0x97
         0x340001a2,        # cbz  w2, the trap
         0xd5033fdf,        # isb
         0xf9400061,        # 1: ldr x1, [x3]
         0xd53be040,        # mrs  x0, CNTVCT_EL0
         0xf9400062,        # ldr  x2, [x3]
         0xeb02003f,        # cmp  x1, x2
         0x54ffff81,        # b.ne 1b
         0x8b400800,        # add  x0, x0, x0, lsr #2
         0x8b010000,        # add  x0, x0, x1
         0xd65f03c0,        # ret
         0xd4200020, 0xd4200020, 0xd4200020]
NEW = words(*NHEAD, *body(0xd53be040), *NEW14, *TAIL)
assert len(NEW) == len(OLD)

def find(mm, pat):
    r, i = [], mm.find(pat)
    while i >= 0:
        r.append(i)
        i = mm.find(pat, i + 4)
    return r

def rehash(mm, lo, hi):
    so, ss = struct.unpack_from('<QQ', mm, 0x28)
    magic, ln, cnt = struct.unpack_from('>III', mm, so)
    if magic != 0xfade0cc0 or ln > ss:
        raise SystemExit('no code signature where the header says')
    done = 0
    for k in range(cnt):
        _, rel = struct.unpack_from('>II', mm, so + 12 + k * 8)
        cd = so + rel
        if struct.unpack_from('>I', mm, cd)[0] != 0xfade0c02:
            continue
        hoff, _, _, n, limit = struct.unpack_from('>IIIII', mm, cd + 16)
        hs, ht, _, ps = mm[cd + 36:cd + 40]
        alg = {1: 'sha1', 2: 'sha256', 3: 'sha256', 4: 'sha384'}[ht]
        for pg in range(lo >> ps, ((hi - 1) >> ps) + 1):
            a = pg << ps
            if pg >= n:
                raise SystemExit('the function lies outside the signed pages')
            mm[cd + hoff + pg * hs:cd + hoff + (pg + 1) * hs] = hashlib.new(alg, mm[a:min(a + (1 << ps), limit)]).digest()[:hs]
            done += 1
    if not done:
        raise SystemExit('no page hashes found')
    return done

def main():
    if len(sys.argv) < 2:
        raise SystemExit(__doc__)
    check = '--check' in sys.argv
    with open(sys.argv[1], 'rb' if check else 'r+b') as f:
        mm = mmap.mmap(f.fileno(), 0, access=mmap.ACCESS_READ if check else mmap.ACCESS_WRITE)
        if mm[:5] != b'dyld_':
            raise SystemExit('not a dyld cache file')
        old, new = find(mm, OLD), find(mm, NEW)
        if check:
            print('patched' if new and not old else 'unpatched' if old else 'not here')
            return
        if not old:
            raise SystemExit('already patched' if new else 'mach_absolute_time not found in this file')
        for o in old:
            mm[o:o + len(NEW)] = NEW
            print('patched at file offset %#x, %d page hashes redone' % (o, rehash(mm, o, o + len(NEW))))
        mm.flush()

if __name__ == '__main__':
    main()
