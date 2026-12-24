# Contributing to Project Relish

## Branches
Every repo has `main` (tested on a phone, tagged releases) and `testing` (work in progress). Pull requests go to
`testing`; maintainers merge `testing` into `main` after a test on the phones it affects.

## Adding a phone
1. **Open an issue** in ProjectRelish with the phone's codename, chip and RAM, so nobody does it twice.
2. **Your device repo** `relish-device-<codename>` starts in your own GitHub account: boot-args for each OS
   (`ios/boot-args.txt`, `macos/boot-args.txt`), kext lists and patches (`macos/kexts/`), docs. Copy the layout of
   relish-device-hotdogg.
3. **Pull requests to the shared repos** (to `testing`):
   - relish-shim: the board in `shim/board.h` (board id, model string, screen, reboot method) and the device-tree
     flag in `tools/mkadt.py`;
   - ProjectRelish: `manifests/<codename>.conf`;
   - a new chip: talk to us first; it gets its own `relish-xnu-<soc>` repo.
   Say which phones you tested. Changes to shared code must keep the existing phones booting.
4. **Proof it boots**: a photo or log of the boot menu and the first OS that comes up.
5. **Into the project**: transfer your device repo to the `project-relish` organisation (Settings → Transfer; GitHub
   keeps redirects from the old address). You stay its maintainer with write access to that repo. The phone gets a
   row on the website's Devices page, a row in STATUS.md and its own `devices/<codename>/STATUS.md`.

## Rules for every contribution
- Only your own code, or open-source code with its licence kept (add it to CREDITS.md).
- No Apple software, firmware, IPSW content, dumps or built images; no phone firmware or calibration data.
- No GPL code in a kernel repo (the APSL cannot be combined with it). Hardware facts from Linux are fine, written as
  your own code. GPL code in userland is fine, marked as such.
- Nothing that bypasses FairPlay, spoofs Apple identity or attestation, or emulates the Secure Enclave towards Apple.
- Update the README, CHANGELOG and build.sh in the same pull request when you change how things build or boot.
