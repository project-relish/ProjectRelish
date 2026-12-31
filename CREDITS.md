# Credits

Project Relish builds on other people's work. Each piece keeps its own licence and copyright notices; the licence
files sit next to the code. Anything missing here is an oversight: please open an issue.

## Code in these repositories

| Project | Where | Used for | Licence |
|---|---|---|---|
| [Apple XNU](https://github.com/apple-oss-distributions/xnu) xnu-12377.121.6 | relish-xnu-sm8150 (commit 1) | Kernel base | APSL-2.0 |
| Apple hfs (open source) | relish-xnu-sm8150 `bsd/sweet_hfs` | HFS+ | APSL-2.0 |
| Apple libpthread (open source) | relish-xnu-sm8150 `bsd/pthread/sweet_libpthread` | pthread kext code | APSL-2.0 |
| Apple IOStorageFamily (open source) | relish-xnu-sm8150 `iokit/IOStorageFamily` | Storage stack | APSL-2.0 |
| Apple libTrustCache headers (from xnu-8796.101.5) | relish-xnu-sm8150 `EXTERNAL_HEADERS/TrustCache` | Trust cache interface | APSL-2.0 |
| Apple IOPCIFamily 726.0.5 headers (open source) | relish-device-hotdogg `SweetUSBPCI/iopcifamily-726.0.5` | PCI headers for SweetUSBPCI | APSL-2.0 |
| [BearSSL](https://bearssl.org) (Thomas Pornin) | relish-xnu-sm8150 `libkern/crypto/sweet_bearssl` | Kernel AES | MIT |
| [UniXNU](https://github.com/UniXNU) (zeta) | relish-shim `tools/pac/zeta_userland_pauth.py` | arm64e → arm64 PAC lowering | BSD-2-Clause-Patent |
| HakiOS (the HakiOS authors) | relish-userland `*/camera`, `*/audio` | Camera and audio services | MIT |
| [HakiOS kernel](https://github.com/oosexgang/hakios-xnu-kernel) | ProjectRelish `scripts/linux/include/xnu-type-builtins.h` (idea, no file copied) | Building XNU without Apple's type built-ins | MIT / APSL-2.0 |
| [bootstrap_cmds](https://github.com/apple-oss-distributions/bootstrap_cmds) (Apple) | ProjectRelish `scripts/linux/setup.sh` (fetched at setup) | mig on Linux | APSL-2.0 |
| [libdispatch](https://github.com/apple-oss-distributions/libdispatch) (Apple) | ProjectRelish `scripts/linux/setup.sh` (fetched at setup) | The kernel's firehose library on Linux | Apache-2.0 |
| [cctools / ld64](https://github.com/tpoechtrager/cctools-port) (Apple, ported by Thomas Poechtrager), by conda-forge | ProjectRelish `scripts/linux/setup.sh` (fetched at setup) | Linker and object tools on Linux | APSL-2.0 |
| [ipatool](https://github.com/majd/ipatool) (Majd Alfhaily) | relish-userland `ios/signd` (fetched at build) | Engine for request signatures | MIT |
| [Unicorn](https://github.com/unicorn-engine/unicorn) 2.1.4 | relish-userland `ios/signd` (fetched at build) | Runs x86 code for that engine; userland only | GPL-2.0 |
| HakiOS and Scion (their authors) | relish-userland `ios/signd` (idea, no code copied) | A request signer on the phone | MIT |
| [ios-flame](https://github.com/NWylynko/ios-flame) (dipa-studio) | relish-userland `*/flame`, `*/wland` | iOS tools, Wi-Fi daemon base | MIT |
| ios-redfin `phone/hmetal/mesa/air` (Darwin on redwood contributors) | relish-gpu `src/compiler/air` | AIR (Metal bitcode) to NIR frontend, ported to Mesa 26.2 | MIT |
| ios-redfin `phone/video` and kernel Venus driver (dipa-studio, Darwin on redwood contributors) | ProjectRelish `video/vtvenus`, relish-xnu-sm8150 `bsd/dev/sweet_venus.c` | Hardware video decoding and encoding | MIT |
| [ios-topaz](https://github.com/MakrSas/ios-topaz), [hackios-xnu-kernel](https://github.com/oosexgang/hackios-xnu-kernel) (OOSEX GANG) | relish-userland `*/gpu`, `*/mesa` | EAGL on Mesa, Mesa build | MIT |
| NativeMetal contributors (UniXNU's bridge) | relish-userland `*/metal2/bridge` | Metal → Vulkan bridge | MIT |
| [metal2vulkan](https://github.com/steelbrain/metal2vulkan) | relish-userland `*/metal2/bridge/patches` (patches; fetched at build) | Metal on Vulkan | GPL-2.0-or-later OR LGPL-3.0-or-later |
| [Mesa](https://mesa3d.org) / Turnip / freedreno | fetched at build (`*/mesa`, `*/turnip` hold scripts and patches) | Adreno Vulkan / GL | MIT |
| [FFmpeg](https://ffmpeg.org) 8.1 | not in a repository: built apart, installed as shared libraries by `scripts/ios/heic-install.sh` | HEVC decoder for HEIC pictures | LGPL-2.1-or-later |
| Linux msm kernel (`sde_dbg.c`) | relish-userland `macos/usb/dbgbus_sm8150.h` (a table) | DP debug bus names | GPL-2.0-only |
| [Carlito](https://fonts.google.com/specimen/Carlito) font | relish-shim `shim/art` (rendered into the menu pictures) | Menu picture lettering | OFL-1.1 |

## Projects we learned from

- **ios-sweet**: the original port this grew from.
- **Linux kernel, Qualcomm msm downstream and the OnePlus kernels**: hardware reference (register addresses,
  clocks, pins, init sequences). Facts only in the kernel; no GPL source is in relish-xnu-sm8150.
- **Snapintosh** (MIT): ideas for the GPU, display and trackpad work.
- **postmarketOS / LineageOS device trees** and the people who documented the SM8150 phones.
