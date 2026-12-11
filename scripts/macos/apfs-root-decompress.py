#!/usr/bin/env python3
"""Rewrite every decmpfs-compressed file under ROOT as a plain file (macOS, run as root).

2026-12-07: the iOS 27.2 APFS root came out with ~230k compressed files (UF_COMPRESSED); the iOS kernel has no
decompressor kexts, so each of them fails to open on the phone with EINVAL (/etc/master.passwd: every xpcproxy
exited 78). Each file is read (the Mac kernel decompresses) and written back into the same inode with O_TRUNC,
which stores it uncompressed and clears the flag; owner, mode, hard links and times stay as they were.
    sudo python3 tools/apfs-root-decompress.py /tmp/ios27-root
"""
import os, stat, sys

UF_COMPRESSED = 0x20
root = sys.argv[1]
dev = os.lstat(root).st_dev
done = failed = 0
seen = set()
for top, dirs, files in os.walk(root):
    dirs[:] = [d for d in dirs if os.lstat(os.path.join(top, d)).st_dev == dev]
    for name in files:
        p = os.path.join(top, name)
        try:
            st = os.lstat(p)
        except OSError:
            continue
        if not stat.S_ISREG(st.st_mode) or not (st.st_flags & UF_COMPRESSED):
            continue
        if st.st_ino in seen:
            continue
        seen.add(st.st_ino)
        try:
            with open(p, 'rb') as f:
                data = f.read()
            if len(data) != st.st_size:
                raise OSError(f"read {len(data)} of {st.st_size} bytes")
            if not st.st_mode & stat.S_IWUSR:
                os.chmod(p, st.st_mode | stat.S_IWUSR)
            fd = os.open(p, os.O_WRONLY | os.O_TRUNC)
            try:
                mv = memoryview(data); off = 0
                while off < len(data):
                    off += os.write(fd, mv[off:off + (64 << 20)])
            finally:
                os.close(fd)
            os.chmod(p, stat.S_IMODE(st.st_mode))
            os.utime(p, ns=(st.st_atime_ns, st.st_mtime_ns))
            if os.lstat(p).st_flags & UF_COMPRESSED:
                os.chflags(p, os.lstat(p).st_flags & ~UF_COMPRESSED)
            if os.lstat(p).st_flags & UF_COMPRESSED:
                raise OSError("still compressed")
            done += 1
            if done % 20000 == 0:
                print(f"  {done} files rewritten", flush=True)
        except OSError as e:
            failed += 1
            print(f"FAILED {p}: {e}", flush=True)
print(f"decompressed {done} files, {failed} failed")
sys.exit(1 if failed else 0)
