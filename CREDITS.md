# Credits

Project Relish builds on the work of others. This list is being completed by the licence audit (AUDIT.md);
anything missing is an oversight, please open an issue.

| Project | Used for | Licence |
|---|---|---|
| Apple XNU (apple-oss-distributions/xnu, xnu-12377.121.6) | Kernel base | APSL-2.0 |
| Apple hfs (open source) | `bsd/sweet_hfs` | APSL-2.0 |
| Apple libpthread (open source) | `bsd/pthread/sweet_libpthread` | APSL-2.0 |
| Apple IOStorageFamily (open source) | `iokit/IOStorageFamily` | APSL-2.0 |
| Apple IOPCIFamily 726.0.5 (open source) | Headers for `SweetUSBPCI` | APSL-2.0 |
| UniXNU (zeta) | PAC lowering for arm64e code (`relish-shim/tools/pac/zeta_userland_pauth.py`) | BSD-2-Clause-Patent |
| BearSSL (Thomas Pornin) | Kernel AES (`libkern/crypto/sweet_bearssl`) | MIT |
| Mesa / Turnip | Adreno Vulkan driver (`userland/*/mesa`, `turnip`) | MIT |
| Linux kernel, Qualcomm msm downstream | Hardware reference for the SM8150 drivers | GPL-2.0 (reference only) |
| ios-sweet | The original port this grew from | to be confirmed |
