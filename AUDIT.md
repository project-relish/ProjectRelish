# Before going public

The repos stay private until every item here is cleared.

- [ ] `relish-xnu-sm8150/EXTERNAL_HEADERS/TrustCache` and `EXTERNAL_HEADERS/CoreEntitlements/V2`: where did they come
      from (Apple open source, or the KDK/SDK)? Remove or replace if not open source.
- [ ] Licence header for our own kernel files (`sweet_*`, `redwood_*`, `flame_*`): MIT or APSL.
- [ ] `bsd/sweet_hfs`, `bsd/pthread/sweet_libpthread`, `iokit/IOStorageFamily`: confirm they are Apple open source and
      keep their APSL headers.
- [ ] `relish-device-hotdogg/macos/kexts/patches.txt`: check the patches carry no Apple code bytes beyond what a
      patch needs.
- [ ] `scripts/*/ios27root` and other `.plist` files: no copies of Apple's own files.
- [ ] Every "WARN binary" from relish-import.sh: remove built binaries and anything from Apple.
- [ ] `relish-shim/shim/art`: boot-menu pictures (`ios27.png`, `macos27.png`, `android.png` and the `.bin` made from
      them). No Apple or Google logos in a public repo: replace with our own art.
- [ ] `relish-device-hotdogg/macos/kexts/SweetUSBPCI/iopcifamily-726.0.5`: Apple IOPCIFamily headers (open source,
      APSL-2.0): keep the licence headers, credit them.
- [ ] userland Mesa/Turnip: keep their licence files.
- [ ] Rename `sweet` → `relish` (on testing).
- [ ] Old `xnu/ios27/*.diff`, `xnu/macos27/*.diff`: confirm each is in the kernel tree.
