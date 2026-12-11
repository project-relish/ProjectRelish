# Changelog

## 2026-12-10: first Relish snapshot (vkeychain-sentinel1)
- Code moved from ios-guacamole / ios-hotdogg into the project-relish repos. The kernel tree is in git for the first
  time (before this, only diff snapshots were).
- Keychain: `security.mac.sandbox.sentinel` sysctl, so Security can create its temporary files; login keychains work.
- Touch: trackpad mode by default, five-finger toggle to touchscreen and back.
- Docked: phone panel blanks; touch bounds follow the external display.
- Kernel: guard against reloading a kext whose earlier load failed; Image4 stubs so APFS loads; trust-cache fallback
  in source instead of a fixed-address patch.
- Boot-args: `sweetbattery=2` (was `sb=2`), `sweetfb_dp=1`.
