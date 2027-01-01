#!/usr/bin/env python3
"""sbkeep-springboard.py INPUT OUTPUT [LIBRARY]: SpringBoard's executable with /usr/lib/sbkeep.dylib among the libraries it loads (sbkeep.m: a Home Screen that stays built).

For a root that is being made (mkios27root-mac.sh) and for a phone (prebuilt-install.sh), on a Mac or Linux: no codesign needed. Only the load commands at the
start change (insert-dylib.py), and the CodeDirectory's page hashes are refreshed as for the other patched programs, so its entitlements stay. INPUT is Apple's
file on your own computer; it is never part of a release. The boot option "Home Screen without sbkeep" leaves the library idle.
A phone from November may have sbquiet.dylib there (it refused every notification request); there is room for one library only, and sbkeep takes its place.
With LIBRARY the same for another program of Apple's (prefs-install.sh: Settings); that one is weak, the program starts without it too. MIT.
"""
import importlib.util, os, struct, sys
from pathlib import Path

HERE = Path(__file__).resolve().parent
LIB = '/usr/lib/sbkeep.dylib'
OLD = '/usr/lib/sbquiet.dylib'


def load(name, file):
    spec = importlib.util.spec_from_file_location(name, HERE / file)
    m = importlib.util.module_from_spec(spec)
    spec.loader.exec_module(m)
    return m


def added(data):
    """(offset of the name, room for it, name) of each library loaded from /usr/lib that is not one of Apple's"""
    off, out = 32, []
    for _ in range(struct.unpack_from('<I', data, 16)[0]):
        cmd, size = struct.unpack_from('<II', data, off)
        if cmd in (0xc, 0x80000018):
            at = off + struct.unpack_from('<I', data, off + 8)[0]
            name = bytes(data[at:off + size]).split(b'\0')[0].decode()
            if name.startswith(('/usr/lib/sb', '/usr/lib/libsweet')):
                out.append((at, off + size - at, name))
        off += size
    return out


def main():
    global LIB
    if len(sys.argv) not in (3, 4):
        sys.exit(__doc__)
    other = len(sys.argv) == 4
    if other:
        LIB = sys.argv[3]
    ins, bt = load('ins', 'insert-dylib.py'), load('bt', 'patch-bluetool27-profile.py')
    src, dst = map(Path, sys.argv[1:3])
    if src.resolve() == dst.resolve():
        sys.exit('INPUT and OUTPUT are the same file')
    old = src.read_bytes()
    if not old.startswith(bt.MACHO64_MAGIC):
        sys.exit('not a 64-bit Mach-O program: nothing written')
    new = bytearray(old)
    there = added(new)
    print('added libraries so far:', ', '.join(n for _, _, n in there) or 'none')
    quiet = [x for x in there if x[2] == OLD and not other]
    if quiet and LIB not in [n for _, _, n in there]:
        at, room, _ = quiet[0]
        assert len(LIB) < room
        new[at:at + room] = LIB.encode().ljust(room, b'\0')
        print('sbkeep takes the place of sbquiet; page hashes refreshed:', bt.refresh_page_hashes(new))
    elif ins.patch_slice(new, 0, LIB, other, False, True):
        if len(new) != len(old):
            sys.exit('the size changed: nothing written')
        print('page hashes refreshed:', bt.refresh_page_hashes(new))
    tmp = dst.with_name(dst.name + '.part')
    tmp.write_bytes(new)
    os.chmod(tmp, 0o755)
    tmp.replace(dst)


if __name__ == '__main__':
    main()
