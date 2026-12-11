#!/usr/bin/env python3
"""Treat a missing keychain database as success during Security's delete-before-create.

Target: macOS 27.2 (26B123), dyld_shared_cache_arm64e.01, loaded on Hotdogg.
AppleDatabase::dbDelete currently turns unlink(ENOENT) into
CSSMERR_DL_DATASTORE_DOES_NOT_EXIST while SecKeychainCreate is preparing a
brand-new database. The patch changes only the CSSM throw call to branch into
the existing lock cleanup and normal return. The preceding comparison keeps
all other errno values on the original UnixError throw path.

Usage:
  patch-macos27-keychain-enoent.py CACHE.01
  patch-macos27-keychain-enoent.py CACHE.01 --restore

The existing CMS patcher's CodeDirectory updater is reused so this patch works
on the live cache with its current, already-applied modifications intact.
"""

from __future__ import annotations

import argparse
import importlib.util
import mmap
import os
import struct
import sys
from pathlib import Path

CACHE_BASE = 0x180400000
CACHE_MAGIC = b"dyld_v1  arm64e"
THROW_CALL = 0x1851D4DCC  # CSSMERR_DL_DATASTORE_DOES_NOT_EXIST throw call
CLEANUP_RETURN = 0x1851D4D10  # unlock both resources; return normally
ORIGINAL_THROW = bytes.fromhex("95f6f697")
PATCHED_THROW = struct.pack("<I", 0x17FFFFD1)  # b CLEANUP_RETURN


class PatchError(Exception):
    pass


def branch(pc: int, target: int) -> int:
    delta = target - pc
    if delta & 3 or not -(1 << 27) <= delta < (1 << 27):
        raise PatchError(f"branch out of range/alignment: {pc:#x} -> {target:#x}")
    return 0x14000000 | ((delta >> 2) & 0x03FFFFFF)


def plans() -> list[tuple[int, bytes, str]]:
    if branch(THROW_CALL, CLEANUP_RETURN) != 0x17FFFFD1:
        raise PatchError("unexpected branch encoding for cleanup return")
    return [(THROW_CALL, PATCHED_THROW, "treat missing keychain as successful cleanup")]


def main() -> int:
    parser = argparse.ArgumentParser(description=__doc__)
    parser.add_argument("file", type=Path, help="loaded or lowered .01 shared-cache subcache")
    parser.add_argument("--restore", action="store_true", help="restore checked original instructions")
    args = parser.parse_args()
    if not args.file.is_file():
        parser.error(f"file not found: {args.file}")

    helper_path = Path(__file__).with_name("patch-macos27-security-cms.py")
    spec = importlib.util.spec_from_file_location("security_cms_patcher", helper_path)
    if spec is None or spec.loader is None:
        raise PatchError(f"cannot load CodeDirectory helper {helper_path}")
    helper = importlib.util.module_from_spec(spec)
    spec.loader.exec_module(helper)

    f = args.file.open("r+b")
    try:
        with mmap.mmap(f.fileno(), 0, access=mmap.ACCESS_WRITE) as mm:
            if mm[:len(CACHE_MAGIC)] != CACHE_MAGIC:
                raise PatchError(f"wrong cache magic: {mm[:len(CACHE_MAGIC)]!r}")
            patch_list = plans()
            if args.restore:
                writes = [
                    (THROW_CALL, ORIGINAL_THROW, "restore original CSSM throw"),
                ]
                expected = {THROW_CALL: PATCHED_THROW}
            else:
                writes = patch_list
                expected = {THROW_CALL: ORIGINAL_THROW}

            for va, _new, description in writes:
                offset = va - CACHE_BASE
                if offset < 0 or offset >= len(mm):
                    raise PatchError(f"{description}: address {va:#x} is outside .01")
                actual = bytes(mm[offset:offset + len(_new)])
                if actual != expected[va]:
                    state = "patched" if args.restore else "original"
                    raise PatchError(
                        f"{description}: at {va:#x}, got {actual.hex()}, expected {state} bytes "
                        f"{expected[va].hex()}; NOT writing"
                    )

            hash_updates = helper.affected_hash_updates(mm, writes, len(mm))
            for va, new, _description in writes:
                offset = va - CACHE_BASE
                mm[offset:offset + len(new)] = new
            for _slot, updates in hash_updates:
                for slot, digest, _page, _page_size, _alg, _start, _end in updates:
                    mm[slot:slot + len(digest)] = digest
            mm.flush()
        f.flush()
        os.fsync(f.fileno())
    finally:
        f.close()

    action = "restored" if args.restore else "patched"
    print(f"{action}: {args.file}")
    for va, data, description in writes:
        print(f"  VA {va:#x} / file offset {va - CACHE_BASE:#x}: {description} ({data.hex()})")
    for slot_type, updates in hash_updates:
        print(f"  CodeDirectory slot {slot_type:#x}: refreshed {len(updates)} page hash(es)")
    return 0


if __name__ == "__main__":
    try:
        raise SystemExit(main())
    except (OSError, ValueError, struct.error, PatchError) as exc:
        print(f"patch-macos27-keychain-enoent: {exc}", file=sys.stderr)
        raise SystemExit(1)
