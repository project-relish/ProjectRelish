# Before going public

Checked 2026-12-11. The repos hold only our own code and open-source code under its own licence; no Apple binaries,
firmware or IPSW content.

- [x] `EXTERNAL_HEADERS/TrustCache`: Apple's own open-source headers (xnu-8796.101.5), APSL-2.0.
      `EXTERNAL_HEADERS/CoreEntitlements/V2`: our own stand-ins.
- [x] Our kernel files without an Apple header: MIT (`LICENSE-RELISH.txt`); Apple's files and changes inside them:
      APSL-2.0. Written down in relish-xnu-sm8150 `RELISH.md`.
- [x] `bsd/sweet_hfs`, `bsd/pthread/sweet_libpthread`, `iokit/IOStorageFamily`: Apple open source, APSL headers kept.
- [x] No GPL code in the kernel: hardware facts only (RELISH.md). GPL in userland is marked: `dbgbus_sm8150.h`
      (GPL-2.0, with a note for dpaux binaries), metal2vulkan patches (GPL-2.0+ OR LGPL-3.0+).
- [x] `scripts/*/ios27root`: preference files we wrote (settings), and a list of file paths; no Apple files.
- [x] No built binaries (the import skips them; `sweetrootmap` was the only one).
- [x] Menu pictures: plain ones of our own (relish-shim `shim/art`); the old pictures with Apple's and Android's
      logos are removed from the repo **and its history**. Your own pictures go in `local.conf` (`MENU_ART_*`).
- [x] Third-party credits and licence files: CREDITS.md; MIT licence files of HakiOS, ios-flame, OOSEX GANG,
      NativeMetal and BearSSL are next to their code.
- [x] `site/` (a copy of hackiosx.dev, ios-sweet's website: not ours to publish) removed; our own site is
      project-relish/project-relish.github.io.
- [ ] Rename `sweet` → `relish` (not a legal item; on testing, later).
- [ ] Old `xnu/ios27/*.diff`, `xnu/macos27/*.diff` (old repos): confirm each is in the kernel tree.

Not legal advice: this is a good-faith check by the project, not a lawyer's review.
