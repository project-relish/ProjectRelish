# Project Relish: to do

Updated 2026-12-10. Phone notes and this file are the same list; this file wins.

## Done (2026-12-11)
- `rebootbl` on macOS: `ssh guacmac rebootbl` lands in fastboot (installed on the phone; in macos27-extras.sh for new roots)
- Public: 6 repos + project-relish.github.io (porting page, CONTRIBUTING.md), licences and credits audited

## Done (2026-12-10)
- Five-finger trackpad/touchscreen switch, trackpad by default (in vkeychain-sentinel1)
- Keychain: `security.mac.sandbox.sentinel` sysctl; login keychain created for corey, pop-ups gone
- Phone panel blanks while docked
- project-relish org + 6 private repos (main + testing), first snapshot pushed; kernel tree in git for the first time

## Pending tests and ideas (notes from 2026-12-13..15; nothing here built or run yet)
- **relish20 (display modes), built and flashed by nobody yet.** Kernel (SweetFramebuffer.cpp) + dpaux + relish-dockd +
  boot-args `sweetfb_rot=0 sweetfb_div=1`. Undocked: panel native 1440x3120 1:1 (pick "looks like 720x1560" in
  Displays); docked: monitor's preferred resolution at its highest drivable refresh, monitor modes in Displays,
  live dock/undock, `dpaux retime` on a mode change. Also carries the DP present thread (relish19, the ~20 fps fix),
  the USB mouse/keyboard CPU boost and the scroll wheel (`kern.sweet_scroll_lines`/`_accel`). Steps and checks:
  relish-userland/macos/usb/DP-HANDOFF.md "Display modes". Unknown until tested: whether WindowServer re-reads the
  mode list on the hotplug notification (`kern.sweet_fb_hotplug="A0 A1"` to try other values live).
- **Clock traps (sweet_tb24).** The kernel presents 24 MHz over the 19.2 MHz counter, so every userland
  `mach_absolute_time()` traps into the kernel (fast path `kern.sweet_fast_abstime`, still an exception per call; top
  self function in a WindowServer profile). It exists for CoreAudio (audio ran 25 % slow at 19.2 MHz), but audio is
  off in the hotdogg macOS boot-args (`sweetaudio=0`). Plan: boot-arg `sweettb24=0` (userland reads the counter
  directly, no trap; macOS uses mach_timebase_info); when audio returns, scale the audio driver's timestamps instead.
  Fallback if something hardcodes 24 MHz: patch mach_absolute_time in the shared cache to scale in userland. Could
  ride along with relish20 (boot-args only, no kernel code).
  2026-12-19: done for iOS in relish22 (off by default when sweetaudio=0); macOS still to test.
- **Sound and a fast clock together (iOS): mostly a non-issue** (2026-12-19). The 24 MHz timebase was for the
  kernel's IOAudio2 stand-in (SweetAudio, `sweetaudio=1`), whose clock CoreAudio's IOAudio2 path read as 24 MHz. iOS
  audio goes through the HakiosAudio HAL plug-in (relish-userland/ios/audio), which paces itself by
  mach_timebase_info, as ios-redfin's RedwoodAudio does at 19.2 MHz (iOS 16, speaker and mics working). So with
  `sweetaudio=0` (hotdogg) the plug-in keeps sound and the fast clock together. To check on hotdogg: the plug-in
  loaded, a tone at the right pitch/length. Known 19.2 MHz trap from redfin: CMCapture's capture-audio gap check
  overflows (mediaserverd grows 1.5 GB/s with Live Photo); their fix sets the node's _silenceFramesFillingDisabled
  (phone/audio/inject_media.c there) -- needed once the camera works.
- **iOS Control Center is GPU-bound** (2026-12-19): ~10 ms GPU median, 18 ms p95 at the top clock (675 MHz), 64 render
  passes a frame; sysmem doubled it (bandwidth-bound: GMEM stays). Next: GPU timestamps per pass to find the costly
  passes. Also: make `kern.sweet_gpu_spin_us` default 0 in the next kernel (tested live: fence wait 9.9% -> 2.8%).
- **Safari takes ~10 s to open.** Not the display path (that costs ms per frame). Suspects, in order: UFS read speed
  (unmeasured; UFS 3.0 should do 1000+ MB/s), the clock traps above, launch work landing on the saturated A55s
  (`kern.sweet_sched_qos`), first-launch shader compiles (WebKit.GPU 100-500 ms commits; cached from the second launch
  on). First test: cold read of the largest dyld cache file after `purge` (MB/s), plus a relish frametimes log while
  Safari opens.
- **Desktop smoothness (macOS docked).** WindowServer ~20 fps while dragging: the kernel display path (frames wait for
  the timer / SwapWait; fixed by the present thread in relish19/20), not relish (~10 % of WindowServer CPU; GPU ~5 ms
  a frame with sysmem). The CPU governor boosts only on touch: fixed by the USB input boost (relish18+).
- **SweetACM at boot breaks Wi-Fi** (see the macOS section below): mode 2 only live after Wi-Fi is up.
- **Native GPU driver, how far (opinion, 2026-12-15).** Worth it: AIR -> NIR directly (drops AIR -> SPIR-V and
  SPIR-V -> NIR: faster compiles, fewer Metal-vs-Vulkan semantic bugs; metal2vulkan's AIR reader may be reusable).
  Worth it in part: a Turnip-style direct command path for render encoders (pre-baked pipeline state, bindless
  descriptors for argument buffers, encode as recorded), gallium kept for blits/rare paths. Not worth it: a full
  Apple-identical native encoder, replacing ir3 (already the native compiler), exact emulation of features Adreno
  lacks. Pays off in app launch, rendering bugs and games, not desktop smoothness; after the display work settles.

## Display, storage and video plan (decided 2026-12-21; GPU speed work paused)
Order: UFS first (testing), then the rest below. Reasoning is in the 2026-12-21 notes.
1. **UFS** (relish-xnu-sm8150 `bsd/dev/sweet_ufs.c`, `iokit/Kernel/arm/SweetAPFSTest.cpp`): fast path built 2026-12-21
   (zero-copy PRDT from the request's pages, 15 commands in flight on the even slots 2..30, completion thread woken by
   INTID 297, link readout). relish23 test: reads 286 -> 445 MB/s, CPU 0.76 -> 0.15 s per 308 MB, 0 errors;
   link HS-G3 rate B x1 lane. relish24: writes default on, completion thread split from the slot thread, bounce for
   unaligned requests, reasons, two-lane switch by sysctl (relish25: kern.sweet_ufs_lanes=2; relish24 showed both sides connect 2 lanes, device max gear 3, "not taken" 0). Next after the test: writes on by default; the UFS gear/rate change if the readout shows
   the bootloader left the link below HS-G3 rate B x2 lanes (careful: a failed power-mode change means no root); the
   BSD strategy path (HFS roots, raw devices) on the same engine; IOBlockStorageDevice max transfer properties.
2. **Landscape apps: rotated drawing** (frontend + metal2vulkan, no kernel): a pass whose colour attachment is a rotated
   drawable shadow draws straight into the portrait surface (vertex position x/y swapped with a sign, viewport /
   scissor / render area rotated, fragment [[position]] and derivatives swapped in the lowering). The current turn
   pass stays as the fallback (blits, compute writes, sampling the drawable, MSAA resolve). 180 degrees: the display
   pipes' H+V flip at scanout. The SM8150 display cannot rotate 90 degrees at scanout (inline rotation is DPU 6.x+);
   its offline rotator (mdss_rotator@ae00000) was considered and rejected: same memory traffic as the turn plus a frame
   of latency and a new driver.
3. **Venus kernel driver** (ios-redfin `sweet_venus.c` + `sweet_vmmu.c` + iokit SweetVenus/SweetVideoMMU, MIT): SM8150
   values (see the Venus section below); first test = power-up and firmware start only.
4. **Hardware 2D scaler / colour converter** (AppleM2ScalerCSCDriver) on the display's writeback path (ios-redfin's
   VIG1 -> LM2 -> PP2 -> CTL1 -> WB2 + CDM0; ~0.3-1.5 ms vs 5-19 ms for today's CPU stand-in, and it takes the video
   formats the stand-in refuses). Needed to show decoded video; also Core Animation snapshots and VTPixelTransfer.
5. **VideoToolbox decode plug-in, then encode** (ios-redfin vtvenus / vtvenc).
6. **Display offloads**: hardware layers (video NV12 on a VIG pipe with its CSC, keyboard, overlays: no GPU redraw),
   check the QSEED3 display scaler is on for hotdogg's panel layout (`dmesg | grep "SWEET FB: hardware scaling"`),
   destination scalers, hardware rounded corners (ios-redfin display.md has SM7250 register notes).

## Next up
1. **build.sh on `testing`**: drive the real build from the new repo layout (sibling clones, no `$H`/`$WT`/`ios-sweet-latest`
   paths). Done when `-bootonly` rebuilds vkeychain-sentinel1 with the same result.
   - `./build.sh -device hotdogg|guacamole -os macOS,iOS|auto [-ram NNg] [-console] [-name vN]`
   - `-bootonly` (kernels + payloads + boot image, no roots; warns if a listed OS has no root), `-rootonly`,
     `-nokernel` (reuse the last kernel: boot-args/ADT/shim changes)
   - `-os auto`: ask the phone over SSH which roots exist (`/data/apple/macos.img`, iOS root), else the last record
   - Output `device-os-ram-vN.img` + printed flash commands (`ssh guacmac rebootbl`, `fastboot flash boot_b ...`)
   - Manifests: `manifests/<device>.conf` today; decide whether to move to `<device>.xml` / `<device>-testing.xml`
2. **iOS + macOS in one boot image**: LZ4-compress each payload (macOS payload 32 MB → ~10 MB deflate, ~7 MB xz), shim
   decompresses into RAM (payload header flag; uncompressed payloads still boot). Pack with mkmenuboot (menu shows only
   the OSes in the image + Android). Keep the 46 MiB check. Fallback if it ever doesn't fit: second payload on boot_a
   (96 MiB) via a small UFS read routine, or payload files on userdata via extent map.
   - **Status 2026-12-11:** relish-shim (uncommitted): `inflate.c` (raw DEFLATE, from Python's zlib: no extra
     tools), RELISHZ1 payloads (OS tag + RAM window) in `loader.c`, menu by OS tag in `shim.c`,
     `tools/mkrelishboot.py` packer. hotdogg-boot_b-relish-multi1.img (iOS v33 + macOS sentinel1, 35 MB, ramdisk
     18.7 MiB): menu + iOS boot OK, but inflate with caches off took ~1 min. multi2: caches on for the inflate
     (`mmu_enable_ranges`): kernel on screen ~3 s. relish4 (build.sh -os macOS,iOS,Android): menu, touch, Options
     and the console fix tested OK 2026-12-11. Options tested: No Metal on macOS and Single user do not boot (macOS
     needs Metal for WindowServer): No Metal is iOS-only now, Single user removed. Not tested yet (assumed fine,
     check when convenient): wland DHCP, no dock, fake battery, 4 CPUs, Android from the new menu
   - Android as a build option: `-os macOS,iOS,Android`; packer adds a marker, the shim shows Android only with it
     (old images keep it); manifest says where that phone's Android lives (hotdogg: recovery_b, chosen at shim build)
   - Menu pictures per OS from `local.conf` (`MENU_ART_IOS/MACOS/ANDROID`, via mkmenuart.py, like android-icon.bin);
     neutral built-in art (name on a colour, no logos) in the public repo; menu titles from the manifest/OS version
   - **Boot Options screen in the shim menu** (toggles add/swap boot-args for that boot; remembered in the menu
     memory block, "Reset" restores the image's defaults; per-OS list in an options file; 607-byte check with a
     message): verbose boot, no Metal (`sweetmtl=0`), safe mode (no extra kexts/daemons), single user (`-s`),
     no Wi-Fi (`sweetwifid=0`), no dock/DP (`sweetfb_dp=0`), real/fake battery (`sweetbattery=`), CPU count
   - Build GUI later: a front-end over build.sh (device, OSes, options, menu pictures → runs build.sh, shows the
     flash commands); build.sh stays the engine
3. Move guacamole's files from ios-guacamole into relish-device-guacamole
4. Merge relish-userland `ios/` + `macos/` on testing
5. Dock after every reboot (until hot-plug): scp dpaux to /tmp, then `/tmp/dpaux dock nopause notpg`

## Bugs
- WindowServer abort in NativeAdrenoMetal (`nmb_texture_new`), triggered by the App Store. Likely GPU pool or address-space
  limit (see unified memory). Driver must fail gracefully, not abort()
  (2026-12-11: the driver already returns nil; WindowServer aborts on it. Test `sweetgpuum=1`, docs/gpu-memory-and-display.md)
- After WindowServer dies: only a cursor until reboot (stale IOMobileFramebufferUserClient)
- WindowServer vsync delivery can stall ("vsyncs sent 0"; the boot stuck on the Apple logo)
- Wi-Fi didn't come up once after `ssh guacmac reboot`; fine after another reboot
- TTS voice extensions crash: libxpc checks the sandbox via Sandbox op 4 (container path). Needs the secinit/container path.
  axassetsd disabled meanwhile
- kernel_task CPU (149% on 4 CPUs, ~1,200 timer interrupts/s per CPU, 2026-12-11 profile): top kernel work is
  sweet_spmi_read spinning, from the USB-PD loop (sweet_pd.c) running every 1 ms while a charger/dock is attached;
  then touch I2C (polled every 4 ms without sweettouchirq) and UFS polled I/O. relish7 (tested): PD loop 10 ms when settled
  or waiting on a non-PD charger: 275 -> 70 passes/s, kernel_task 88% -> 32% idle (8 CPUs, charger attached).
  Touch IRQ mode is a boot option (untested). Next: wland ~15-30% CPU at idle. Next: UFS completion interrupt,
  GPU fence waits (50 us naps). sweet_usb.c ud_thread is not it (100 ms unless USB networking, stops when docked).
- WindowServer ~90% CPU when busy
- lskdd and prngseedd restart ~9 times a minute
- macOS SweetACM from boot (`kern.sweet_passcode` mode 2 before wland, relish17, 2026-12-14): Wi-Fi never came up;
  wland's RPMh cx.lvl vote timed out (ETIMEDOUT, TCS quarantined). Set live after Wi-Fi is up it is fine. Find what
  the keystore/ACM path at boot changes before wland's vote, then make mode 2 the macOS default again.
- Crash loops: mobileactivationd and apsd disabled 2026-12-11 (each restarted ~26 times / 10 min; also in
  macos27-extras.sh). mobileactivationd: no IOPMUPrimary, exits by design. apsd: aborts creating
  /Library/Keychains/apsd.keychain (CSSMERR_DL_DATASTORE_DOESNOT_EXIST, then UNIX error 22): trace the EINVAL before the
  App Store sign-in test. 2026-12-13 (parked): apsd's first run finds no apsd.keychain (SecKeychainUnlock -25294,
  errSecNoSuchKeychain), calls SecKeychainDelete on it and is gone ~10 s later; same as the `security delete-keychain`
  on a missing keychain abort below. No new crash report since Dec 10. Not the credential manager (mode 2 changed nothing). securityd: occasional SIGBUS (2 at 22:15), no frames in the report. Still to check:
  IOMFB_bics_daemon, locationd, Core-Audio-Driver-Service helper
- Bluetooth audio plugin parked in /var/local/disabled-audio-plugins (Bluetooth daemon missing; it loops on
  `com.apple.BTAudioHALPlugin.xpc`, ~50 % coreaudiod + ~70 % launchd). Put back when Bluetooth works or make it back off
- Disabled for now: campo (Siri AI), axassetsd, siriactionsd, xprotectd, endpointsecurityd, Kerberos digest-service,
  storagekitd (disk loop), PerfPowerServices
- Minor: `security delete-keychain` on a missing keychain aborts; phone clock 3 h behind Eastern (time zone)

## Features
- Clamshell: DP hot-plug, auto dock/undock (sweetfb_dp=1 + dpaux for now); dock plugged in before boot; FAT/exFAT USB drives
- EDID modes: 1080p120, 1440p120, 3840x1080@120 (CVT-RB2), 5120x1440@60. Dock is HBR3 x2 (~13 Gb/s); over 2560 wide needs
  the dual mixer LM2+LM3 → MERGE_3D_1 → INTF0; pixel clock, MDP vote, TU/MSA and timing from the selected mode
- Real trackpad gestures: present touch as an Apple multitouch device (Snapintosh SnapI2CHID approach)
- Rotation of the internal display: sensor-DSP accelerometer (from iOS), sweet-rotated daemon (debounce/hysteresis),
  SweetFramebuffer 0/90/180/270 + Rotation menu, SweetHID rotates touch, off while docked
- Charging: dock gives only 500 mA; negotiate more over PD
- Audio: speakers, earpiece, mics, headset through the ADSP (reuse iOS). HDMI/DP audio low priority (phone speaker works)
- Cellular data on macOS (no calls/SMS): boot modem + rmtfs (reuse wland QMI), QMI data call, kernel network interface
  (kext), keep-alive daemon; later a menu-bar icon. LTE first, McLaren 5G later
- Pop-up camera as a macOS webcam (reuse sweet_camhw, kext)
- VideoToolbox on Venus: hardware decode (to 4K60) / encode (~4K30): smooth video, FCP H.264/HEVC export
- Device identity: the phone's own serial (androidboot.serialno; fallback socinfo) into the device tree; model name from the
  device profile; stable UUID from the serial; keep the internal model ID Apple-compatible ("iPhone 14 Pro" from D73 is
  cosmetic, leave it)
- IPA installer (iOS): unencrypted IPAs only; refuse App Store-encrypted ones. relish-install: ldid ad-hoc sign keeping the
  app's entitlements, then installd (sweetcsoff / AMFI op 96). Later an "Open in → Install" app, then ideviceinstaller
  - OpenGL apps: first test Apple's GL-on-Metal (AppleMetalGLRenderer) unmodified; if it fails, detect OpenGLES in the
    Mach-O and inject libsweet-gl
  - iCloud/Game Center apps (Minecraft): cloud daemons report "no account" cleanly
  - Experiment: unencrypted iOS apps on macOS via iOSSupport
- Local SEP features in software (keychain/Local Items, data-protection keys, LocalAuthentication): extend SweetKeyStore

## GPU and memory (shared iOS/macOS)
- Unified memory, replacing the sweet_gpu.c pool (docs/gpu-memory-and-display.md):
  - Checked 2026-12-11: real GPU page tables (4 KiB), BoMap maps any descriptor. Step 1 written: BoAlloc falls back to
    XNU pages (`sweetgpuum=1`, default off). Steps 2+3 tested 2026-12-11 (`build.sh -gpuum`, 10 GiB): runs, but black
    wallpaper; parked, back on 8 GiB (docs/gpu-memory-and-display.md)
  - Gains: ~11 GB usable, no pool size limit, fewer iOS app kills
  - Keep the per-process caps (256 MiB default, `sweetgpucap=`); add a global ceiling; count GPU memory in app footprints
  - Leave firmware memory alone (maybe reclaim unused subsystems later, ~100–300 MB)
- Goal: system UI at a solid 90 Hz on both OSes (11.3 ms/frame); games at 60 fine. Check with the SWEET FB swap-gap
  counters. In order:
  1. Stop the CPU copy/compose of every frame (~3.7 ms): scan out the GPU surface or blit on the GPU
  2. Hardware layers: macOS cursor; iOS video, keyboard, overlays
  3. UBWC + GPU clock governor (iOS first; it was GPU-bound at ~16 ms)
  4. Pipeline pre-warming for the system UI (record WindowServer/backboardd/SpringBoard pipelines, build at image time)
  5. Frame overlap; profile and cache pipelines/descriptors/command buffers
- Shader cache: compile off the frame (async / helper process); per-app cache in the app container; one cache layer, keyed
  with the driver version
- Long term: AIR→NIR front end (like Snapintosh air2ir3) + Mesa ir3 + Turnip's a6xx command code without Vulkan = a native
  Metal driver from Mesa parts. Fewer translation bugs; biggest win for iOS games
- Snapintosh (MIT) lessons: split big GPU copies into ≤1 MiB chunks, size-classed pools, cursor in the display driver.
  Their command buffers are a8xx (we're a6xx)

## Power and thermal
- Deep CPU idle states (beyond WFI), then sleep/wake
- OS-side gentle throttling from skin, battery and CPU/GPU sensors into sweet_cpufreq and the GPU governor; slow charging
  when hot. Hardware only has LMh clamps and a ~110–120 °C emergency reset

## Architecture
- Kexts:
  1. Harden prelink (no fixed-address kernel patches, clear failures, load report at boot)
  2. Auxiliary kext collection file on the root FS (update drivers by copying a file + reboot, no reflash)
  3. Runtime load/unload tool for development
  - Move SweetHID first, then backlight, battery, haptics, audio, camera, PD/DP, new drivers
  - Keep early boot, root disk path, emulation, memory/timers and the AMFI/Sandbox stand-ins in the kernel
- One kernel per OS for both phones: hard-coded addresses (GPU pool, ZAP_META_PA, memory layouts, display buffers) and
  board constants into the ADT; per-phone drivers as kexts. First check the tree still builds for the 7 Pro
- Sandbox sentinel patch: applied by `mkmacos27kernel.sh` in the old layout; it's in the relish kernel source now, drop the
  script step when build.sh takes over

## Workflow
- Git: commit and tag every flashed image; image carries its commit hash (manifest + uname)
- Every commit that changes build or boot behaviour updates build.sh and README in the same commit; pre-commit reminder
- README: generated sections (working/not working from STATUS.md, recent changes from CHANGELOG.md) via
  `tools/update-readme.sh` in the pre-commit hook; optional badges
- STATUS.md is the one-page source of truth (fill in the iOS rows)
- Phone doctor script: crash loops, CPU, kexts, display/DP, touch, Wi-Fi, keychain; pass/fail
- Unattended setup: command runner (launchd runs scripts from outputs/claude-queue/); rebootbl on the phone; panic →
  restart reason bootloader, panic text saved; watchdog (wait for SSH, else flash last-good to boot_b and report); screen
  dumps via /dev/pmem (DP 0x9d200000 1920×1080, panel 0x9c000000) to PNG
- Codex: specific tasks only. Exact files; back up first (.before-<task>); log every change + undo in NOTES.md; new version
  names; never flash or reboot the phone; stop and report when unsure

## Repos, branches, versions
- Org `project-relish` (private until AUDIT.md is clear): ProjectRelish (main repo), relish-xnu-sm8150, relish-shim, relish-userland,
  relish-device-hotdogg, relish-device-guacamole. Later maybe relish-gpu (NativeAdrenoMetal, metal2vulkan, Mesa fork, MIT)
- Branches (every repo): main = stable (built, flashed, phone-doctor passed; release tags); testing = in progress; optional
  short-lived feature/* off testing. Promote by merging testing → main and tagging. The OS is a build option (`-os`), not a
  branch
- OS versions: branches, not repos. main/testing = newest (28); previous = release/27. Branch only the repos that differ
  (mainly the kernel). `build.sh ... -version 28`, default newest
- Retire old repos: keep as they are; tag `final-before-relish`, add a "moved to Project Relish" notice, archive. New README
  "History" links each old repo, its final tag and commit hash
- Website: https://project-relish.github.io (repo project-relish/project-relish.github.io, plain HTML, written for
  Relish 2026-12-11). The old `site/` here was a copy of hackiosx.dev (ios-sweet's site, not ours): removed
- Adding devices: same SoC = manifest + device-tree data + kexts (no kernel changes); new SoC = also SoC support in the kernel
  repo, SoC kexts, GPU support. Device template + PORTING.md (staged bring-up), a maintainer per device, a STATUS column each

## Naming
- Tagline: "macOS and iOS on Android phones. Bring your own device."
- Remove "sweet" (the Redmi Note 10 Pro codename) → Relish/RELISH/relish everywhere (board config, drivers, logs, boot-args,
  tools, kext IDs `org.relish.driver.*`); SoC folders relish/soc/sm8150; devices keep vendor codenames
  - mapping table + rename script; old boot-arg/sysctl names accepted during the transition
  - order: docs → logs → userland/root → boot-args/sysctls → kernel files → IOKit classes/kext IDs; on its own branch

## Credits and legal
- CREDITS.md + LICENSES/ + SPDX headers. Known: ios-sweet, HackiOS, ios-topaz, XNU (APSL), Apple hfs/libpthread/
  IOStorageFamily/IOPCIFamily (APSL), BearSSL (MIT), Mesa (MIT), Linux drm/msm (reference, GPL), OnePlus kernel (dbgbus
  table, GPL), Snapintosh (ideas). Audit for others: metal2vulkan, UniXNU, OneiOS, shim origin (see AUDIT.md)
- Licensing: MIT → GPL OK (keep notices); GPL → MIT not. APSL is GPL-incompatible: no GPL code in the kernel or kexts.
  Userland: MIT or GPL
- Publish only our own code, never Apple files or pre-built images; users download from Apple and build locally (KDK under
  their own account); never sell; README says it's unofficial and Apple's licence terms apply
- Out of scope: FairPlay bypass, Apple identity/attestation spoofing, server-facing SEP emulation, iOS App Store apps. Mac App
  Store: one honest sign-in test with the phone's own identity; stop if refused

## Remember
- `sb=2` was the battery setting (now `sweetbattery=2`); the kernel security mode is `sweetsecurity`
- The real security kexts (AMFI, Sandbox, Image4) are commented out in usb-host.txt on purpose
- `ssh guacmac` logs in as root; per-user things (keychain) need `launchctl asuser 501 sudo -H -u corey ...`

## Hardware video decode/encode (Venus), from ios-redfin (MIT) — started 2026-12-19
- Source: DenialOfGravity/ios-redfin `xnu/src/bsd/dev/sweet_venus.c` (+ sweet_venus_abi.h, sweet_vmmu.c, sweet_flags.c,
  sweet_stall.h, iokit SweetVenus.cpp, SweetVideoMMU.cpp) and `phone/video/` (VideoToolbox decode plug-in vtvenus,
  encoder vtvenc, test tools). Their code is MIT (from Yofuness/ios-flame); register values only from Qualcomm's
  downstream sources, no GPL code. Credit both in CHANGELOG/README when it lands.
- hotdogg device tree (build/hotdogg.dtb, decompiled build/hotdogg.dts): vidc@aa00000 size 0x200000, IRQ SPI 174
  (same as redfin's SM7250), PAS id 9, GDSCs mvsc/mvs0/mvs1 at videocc 0xab00814/874/8b4 (same offsets), videocc
  "qcom,videocc-sm8150-v2" at 0xab00000, firmware carve-out pil_video 0x90e00000 + 0x500000 (redfin 0x86a00000),
  apps SMMU SIDs venus_ns 0x2300 mask 0x60 (redfin 0x1380), sec non-pixel 0x2304/0x60, IOVA pool 0x25800000 +
  0xba800000 (same), gcc clocks video_axic/axi0/axi1 (gcc phandle ids 0xc3/0xc1/0xc2, ahb 0xc0), LLCC slices 2 and 3.
- To change for SM8150 in sweet_venus.c's table: GCC video clock offsets (AXI0/AXI1/AXIC instead of lito's one AXI),
  video_pll0 (SM8150: Trion PLL, lito: Lucid), the TBU for SIDs 0x2300 and its vote GDSC, efuse bits, firmware PA,
  the low-RAM window for queues/buffers (the 32-bit firmware needs IOVAs/PAs below 4 GB: pick free low RAM on this
  phone), cmd-db/RPMh (our sweet_rpmh.c has write only: add vote/find), sweet_smc (ours is inline in sweet_gpu.c).
- Firmware: venus.mdt + venus.b00..b04 from One UI's /vendor/firmware_mnt/image/ (2023-07-29), to the iOS root's
  /usr/standalone/firmware/sweet/ like a640_zap; never in a repo.
