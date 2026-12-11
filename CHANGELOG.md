# Changelog

## 2026-12-11 (testing): less kernel_task CPU
- USB-PD loop (relish-xnu-sm8150 `sweet_pd.c`): 10 ms between passes when a contract is settled and nothing is
  pending, 5 ms detach checks (both were 1 ms); fast passes unchanged during negotiation, DP alt mode and for 30 ms
  after any message. Tunable live: `kern.sweet_pd_idle_ms`, `kern.sweet_pd_detach_ms`; `kern.sweet_pd_passes`.
  Also while waiting on a charger that does not speak PD (it waited forever at full speed). Tested on hotdogg
  (relish7, charger attached): 275 -> 70 passes/s, kernel_task 88% -> 32% at idle.
- Boot option "Touch: idle on its IRQ line" (`sweettouchirq=1`).
- `scripts/macos/kprof-symbolize.py`: names for the kernel_task interrupt-PC profile (`kern.sweet_profile`).

## 2026-12-11: rebootbl on macOS, public release
- `rebootbl` works on macOS (PMIC restart reason "bootloader" over /dev/pmem, then /sbin/reboot): `ssh guacmac rebootbl`
  goes straight to fastboot. Built by relish-userland `macos/build-macos.sh`, installed by `macos27-extras.sh`.
- The repos are public, with a website (https://project-relish.github.io), CONTRIBUTING.md and a licence audit.

## 2026-12-11 (testing): iOS + macOS + Android in one boot image; boot Options screen
- `build.sh -os macOS,iOS,Android`: iOS path (kernel, APFS prelink, device tree, boot-args from the device repo) and
  one image with all the listed OSes. Payloads are compressed (relish-shim RELISHZ1, raw DEFLATE; the shim inflates
  with caches on: kernel on screen ~3 s after the menu). iOS 27.2 + macOS 27.2: 35 MB image, 18.7 MiB ramdisk.
- Boot menu: OS entries from what the image holds; Android only with `-os ...,Android`; titles from the manifest; an
  **Options** screen (boot-options.conf: verbose, text over the GUI, no Metal, single user, wland DHCP, no dock,
  fake battery, 4 CPUs), remembered between boots, applied to the chosen OS's boot-args (607-byte check).
- Kernel: the video console stops at the first GUI frame on iOS too (verbose text no longer paints over the UI);
  `sweetconsole_gui=1` keeps the old behaviour.
- iOS boots verbose by default.
- Shim: touch stays on across the menu screens (it could only start once, so it died after Options).
- Tested on hotdogg (relish4): menu with iOS 27.2 / macOS 27.2 / Android, touch on every screen, Options,
  verbose iOS text stopping at the GUI.

## 2026-12-11 (testing): build.sh builds macOS boot images
- `./build.sh -device hotdogg -os macOS -bootonly [-nokernel] [-console] [-ram] [-name]`: the old
  tools/hotdogg-macos-boot.sh steps on the new layout; inputs from `local.conf` (git-ignored, see local.conf.example).
- hotdogg's macOS boot-args, ADT flags and kext list moved into the device repo and manifest.
- relish-shim: mkadt.py takes RELISH_RESEARCH / RELISH_DTB; new adt-set-socname.py. relish-device-hotdogg:
  SweetUSBPCI/build.sh takes XNU_EXPORT_HDRS.

## 2026-12-10: first Relish snapshot (vkeychain-sentinel1)
- Code moved from ios-guacamole / ios-hotdogg into the project-relish repos. The kernel tree is in git for the first
  time (before this, only diff snapshots were).
- Keychain: `security.mac.sandbox.sentinel` sysctl, so Security can create its temporary files; login keychains work.
- Touch: trackpad mode by default, five-finger toggle to touchscreen and back.
- Docked: phone panel blanks; touch bounds follow the external display.
- Kernel: guard against reloading a kext whose earlier load failed; Image4 stubs so APFS loads; trust-cache fallback
  in source instead of a fixed-address patch.
- Boot-args: `sweetbattery=2` (was `sb=2`), `sweetfb_dp=1`.
