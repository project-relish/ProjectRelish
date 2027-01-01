# HFS+ roots, and building a root on Linux

iOS's root can be in three places (`./build.sh -iosroot KIND`; default: the manifest's `IOS_ROOT`):

| KIND | Where | Made on | Notes |
|---|---|---|---|
| `partition` | HFS+ on a partition of its own (`ufsroot=`, default `ios27`) | Mac or Linux | the 7 Pro and the 7T Pro without 5G |
| `file` | APFS in `/data/apple/apple.img` on userdata | Mac | the 7T Pro 5G; the kernel gets Apple's APFS prelinked |
| `hfsfile` | HFS+ in the same file | Mac or Linux | no partition to make, no APFS; started on a 7 Pro, made on Fedora (2026-12-30, issue 2) |

iOS's own app installer wants APFS, so with HFS+ apps are in `/Applications`, where the Relish app puts them anyway.

## Steps (Mac or Linux)

Linux needs `bash python3 sudo ssh-keygen curl`, bsdtar (`libarchive-tools`), [ipsw](https://github.com/blacktop/ipsw), and something that reads APFS: the kernel module
linux-apfs-rw, or apfs-fuse. About 70 GB free. Nothing is mounted for writing: `scripts/ios/mkhfs.py` writes the volume itself. In the ProjectRelish folder:

1. `bash scripts/ios/ios27-source-tars.sh`: downloads iOS 27.2 from Apple and unpacks it into tars.
2. `bash scripts/ios/ios27-overlays.sh`: the programs and shared caches without pointer authentication.
3. Your phone's own firmware (Wi-Fi, sound, Bluetooth, graphics): Android on the phone, rooted (or LineageOS, crDroid and the like with Developer options > Rooted debugging), USB debugging on, connected by USB: `bash scripts/ios/mkwlanfw.sh` (needs adb). It is Qualcomm's
   and OnePlus's and holds the phone's IMEI, so everybody copies their own; never share it. Without it step 4 stops and asks: look again, continue without Wi-Fi, or quit.
4. The root. The graphics driver, the helper programs, the Relish app and sbkeep (the smooth Home Screen) need Apple's SDK to build, so on Linux the script downloads ours, ready made, from this project's releases and checks them
   (`scripts/fetch-prebuilt.sh`; `scripts/prebuilt.conf` says which). `USERLAND_OUT=` (relish-userland's `ios/out`) and `METAL_BUNDLE=` (relish-gpu's `NativeAdrenoMetal.bundle`) name your own from a Mac instead.
   The helpers can be built on Linux as well: `bash scripts/linux/setup.sh` (once), `bash scripts/linux/userland.sh`, then `USERLAND_OUT=../relish-userland/ios/out`; that folder has no Relish app and no sbkeep, the release does.
   - partition: `bash scripts/ios/mkios27root-mac.sh 30g`, then `fastboot flash ios27 ios27-root.simg`
   - file: make `/data/apple/apple.img` and its map once on the phone (`scripts/ios/sweet-rootfile/README.md`; userdata must be unencrypted ext4), then
     `ROOTFILE_MAP=apple.img.map bash scripts/ios/mkios27root-mac.sh`, then `fastboot -S 512M flash userdata ios27-root-userdata.simg`. That writes only inside the file; Android's data stays. (`-S 512M`: the 7 Pro's
     bootloader takes 768 MB at a time.)
5. `local.conf` in the ProjectRelish folder. For a 7 Pro with iOS only, on Linux, these lines are all (`local.conf.example` explains the others):

   ```
   STOCK_BOOT=/path/to/boot_a.img                  # the phone's own boot image
   SHIM_BUILD=1                                    # builds the boot menu (aarch64-linux-gnu-gcc)
   RELISH_RESEARCH=/path/to/ProjectRelish/research/ios27.2     # steps 1 and 3 put the device tree and the graphics firmware there
   RELISH_DTB=/path/to/ProjectRelish/research      # the vibration motor's data, if you have it
   IOS_MAP=/path/to/apple.img.map                  # only for a file
   ```
6. The boot image: `./build.sh -device guacamole -os iOS,Android -bootonly -iosroot hfsfile` (or `partition`). It prints the two fastboot commands. Slot B must be the active one: `fastboot --set-active=b`.

**Android in the boot menu**: on the 7 Pro the menu starts Android from slot **A** (`boot_a`, `system_a` ...), because Relish's boot image takes slot B's place. Android installed in slot B cannot start from it (its `init` fails); flash that Android's own
`boot_b` back to use it, or install Android into slot A.

## iOS does not come up

The kernel keeps its log on the phone's storage, outside every partition, also when the screen shows only the Apple logo. Leave iOS alone for five minutes, start Android (root on USB, as in step 3) and run

`bash scripts/ios/sweet-log-pull.sh ios-log.txt`

It only reads. It holds the last start's 4 MB, so fetch it before you start iOS again. The first start of a new root takes longer than later ones. To send it with an issue: the file, your boot options, and what step 4 printed (its lines with WARNING above all).
With relish133 or newer the boot menu's Recovery shows the same log on the phone and checks the disk.

Whenever `apple.img` is made anew or grown its map changes: build both images again.

Checked: `scripts/ios/tests/mkhfs-test.py` (Apple's fsck_hfs, and every file read back) and `scripts/linux/tests/linux-root-test.sh` (the whole root script on Linux with stand-in files, both kinds,
flashed into a pretend phone). A root made on Linux has started on a 7 Pro (2026-12-30, issue 2), without firmware and driver, so without Wi-Fi and slowly drawn.
