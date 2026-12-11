#!/usr/bin/env python3
"""Compare the regular files of a tar with the same paths under a mounted root (run as root on the Mac).

2026-12-07: after the APFS root was decompressed (tools/apfs-root-decompress.py), launchd crashed in dyld with
cs_invalid_page on dyld's pages. This checks file contents against their source tar.
    sudo python3 tools/apfs-root-verify.py /tmp/apfsroot-ro TAR [SUBDIR]   (SUBDIR: where the tar was extracted)
"""
import hashlib, os, sys, tarfile

root, tarpath = sys.argv[1], sys.argv[2]
sub = sys.argv[3] if len(sys.argv) > 3 else ""
ok = bad = missing = 0
with tarfile.open(tarpath) as t:
    for m in t:
        if not m.isreg():
            continue
        name = m.name[2:] if m.name.startswith("./") else m.name
        p = os.path.join(root, sub, name)
        h1 = hashlib.sha256()
        f = t.extractfile(m)
        while True:
            b = f.read(1 << 20)
            if not b:
                break
            h1.update(b)
        try:
            h2 = hashlib.sha256()
            with open(p, "rb") as g:
                while True:
                    b = g.read(1 << 20)
                    if not b:
                        break
                    h2.update(b)
        except OSError as e:
            missing += 1
            print(f"MISSING {name}: {e}")
            continue
        if h1.digest() == h2.digest():
            ok += 1
        else:
            bad += 1
            st = os.lstat(p)
            print(f"DIFFERS {name}: tar {m.size} bytes, image {st.st_size} bytes, flags {st.st_flags:#x}")
print(f"{tarpath}: {ok} same, {bad} differ, {missing} missing")
