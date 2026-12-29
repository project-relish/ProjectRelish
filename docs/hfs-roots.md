# HFS+ roots, and building a root on Linux

iOS's root can be in three places (`./build.sh -iosroot KIND`; default: the manifest's `IOS_ROOT`):

| KIND | Where | Made on | Notes |
|---|---|---|---|
| `partition` | HFS+ on a partition of its own (`ufsroot=`, default `ios27`) | Mac or Linux | the 7 Pro and the 7T Pro without 5G |
| `file` | APFS in `/data/apple/apple.img` on userdata | Mac | the 7T Pro 5G; the kernel gets Apple's APFS prelinked |
| `hfsfile` | HFS+ in the same file | Mac or Linux | no partition to make, no APFS; **not started on a phone yet** (the kernel's file layer was first written for it) |

iOS's own app installer wants APFS, so with HFS+ apps are in `/Applications`, where the Relish app puts them anyway.

## Steps (Mac or Linux)

Linux needs `bash python3 sudo ssh-keygen`, bsdtar (`libarchive-tools`), [ipsw](https://github.com/blacktop/ipsw), and something that reads APFS: the kernel module
linux-apfs-rw, or apfs-fuse. About 70 GB free. Nothing is mounted for writing: `scripts/ios/mkhfs.py` writes the volume itself. In the ProjectRelish folder:

1. `bash scripts/ios/ios27-source-tars.sh`: downloads iOS 27.2 from Apple and unpacks it into tars.
2. `bash scripts/ios/ios27-overlays.sh`: the programs and shared caches without pointer authentication.
3. The root. On Linux also set `USERLAND_OUT=` and `METAL_BUNDLE=`: relish-userland's `ios/out`, which
   `bash scripts/linux/setup.sh` (once) and `bash scripts/linux/userland.sh` make, and relish-gpu's `NativeAdrenoMetal.bundle`, which still has to come from a Mac.
   - partition: `bash scripts/ios/mkios27root-mac.sh 30g`, then `fastboot flash ios27 ios27-root.simg`
   - file: make `/data/apple/apple.img` and its map once on the phone (`scripts/ios/sweet-rootfile/README.md`), then
     `ROOTFILE_MAP=apple.img.map bash scripts/ios/mkios27root-mac.sh`, then `fastboot flash userdata ios27-root-userdata.simg`. That writes only inside the file; Android's data stays.
4. The boot image: `./build.sh -device NAME -os iOS,Android -bootonly -iosroot hfsfile` (or `partition`), with `IOS_MAP` in `local.conf` for a file.

Whenever `apple.img` is made anew or grown its map changes: build both images again.

Checked: `scripts/ios/tests/mkhfs-test.py` (Apple's fsck_hfs, and every file read back) and `scripts/linux/tests/linux-root-test.sh` (the whole root script on Linux with stand-in files, both kinds,
flashed into a pretend phone). Not tried: a whole IPSW on Linux, and a root from Linux on a phone.
