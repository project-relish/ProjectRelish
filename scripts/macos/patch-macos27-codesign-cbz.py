#!/usr/bin/env python3
"""Mend our own codesign patch in macOS 27.2's dyld subcache .01 (26B123).

patch-macos27-codesign-{public,off}.py wrote "cbz x3" with a distance of 0x80000 instead of 8 bytes into SecCodeCheckValidityWithErrors and
SecStaticCodeCheckValidityWithErrors: a caller without an error pointer (securityd, at every client it checks) went on 512 KB further, in some other function,
and came back with a wrong stack. securityd died, and with it loginwindow ("logging in goes back to the login window", 2026-12-30).

Works on whatever else is patched in the file: only these two words change, with their CodeDirectory page hashes, which must be right before.
    patch-macos27-codesign-cbz.py IN OUT
"""
import hashlib, struct, sys

BASE = 0x180400000
SITES = (0x185163434, 0x18515DD64)
REST = bytes.fromhex("7f0000f900008052c0035fd6")
BAD, GOOD = bytes.fromhex("430040b4"), bytes.fromhex("430000b4")
HASHES = {1: "sha1", 2: "sha256", 3: "sha256", 4: "sha384"}

def main():
    src, dst = sys.argv[1:3]
    b = bytearray(open(src, "rb").read())
    was = bytes(b)
    assert b[:15] == b"dyld_v1  arm64e", "not a dyld subcache"
    for va in SITES:
        o = va - BASE
        assert b[o:o + 16] == BAD + REST, f"{va:#x}: {b[o:o+16].hex()}, not our patch: nothing written"
        b[o:o + 4] = GOOD
    sig, _ = struct.unpack_from("<QQ", b, 0x28)
    magic, _, count = struct.unpack_from(">III", b, sig)
    assert magic == 0xFADE0CC0, "no signature"
    done = 0
    for i in range(count):
        cd = sig + struct.unpack_from(">II", b, sig + 12 + i * 8)[1]
        if struct.unpack_from(">I", b, cd)[0] != 0xFADE0C02:
            continue
        hash_off, _, _, n, limit = struct.unpack_from(">IIIII", b, cd + 16)
        size, kind, _, shift = b[cd + 36:cd + 40]
        for page in sorted({(va - BASE) >> shift for va in SITES}):
            a, e = page << shift, min((page + 1) << shift, limit)
            slot = cd + hash_off + page * size
            h = lambda d: hashlib.new(HASHES[kind], d[a:e]).digest()[:size]
            assert page < n and h(was) == was[slot:slot + size], f"page {page}: its hash was not right before: nothing written"
            b[slot:slot + size] = h(b)
            done += 1
    assert done, "no page hashes"
    open(dst, "wb").write(b)
    print(f"{sum(x != y for x, y in zip(was, b))} bytes changed, {done} page hashes, sha256 {hashlib.sha256(was).hexdigest()[:16]} -> {hashlib.sha256(b).hexdigest()}")

main()
