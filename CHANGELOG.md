# Changelog

## 2026-12-13 (testing): relish-gpu for iOS 27
- relish-gpu: iOS 27's backboardd on relish-metal crashed 20 s into every start (a compute kernel ir3 could not compile;
  freedreno used the missing shader) and the watchdog rebooted the phone. Kernels now compile when their pipeline is
  made and a failure is logged with the kernel's name; R32Float and RGBA32Float blend (the iOS compositor needs it).
  A `?NAME` client entry gives a process a crash guard (three short-lived starts: stock path, logged).
- relish-gpu on iOS: backboardd and SpringBoard run on relish-metal. Compute kernels that read the local invocation
  index compile; ASTC and ETC2 compressed textures are supported.
- relish-gpu speed: the completion thread sleeps until the GPU's fence interrupt instead of spinning in 1 ms kernel
  waits (a fifth of backboardd's CPU in a profile).
- relish-gpu speed: compiled Metal pipelines are cached (in memory and on disk, shared by every process), so shaders
  load instead of being translated again on every launch and restart.
- relish-gpu speed: linked shaders are cached on disk too (no SPIR-V compile and linking at every launch), and the
  compiled-shader cache no longer empties with every relish-gpu build.
- Display 90 Hz (hotdogg): the panel already ran at 89.7 Hz, but the kernel's boot-time measurement of it failed, so
  iOS was told 60 Hz and drew on an unlocked 60 Hz timer (frames shown for one or two panel refreshes unevenly: small
  hitches everywhere). The measurement is retried and takes the shortest frame interval that several agree with (an
  average over missed frames had locked to 41 Hz), `kern.sweet_fb_refresh` shows the lock and why it failed, and
  `kern.sweet_fb_relock` measures again at run time (1) or takes a period in microseconds (e.g. 11148); respring after.
- iOS speed: clock reads no longer trap into the kernel when audio is off (`sweetaudio=0`, as on hotdogg): the
  24 MHz timebase (`sweet_tb24`, for CoreAudio) made every user-space clock read a kernel trap, 31% of backboardd's
  CPU samples. iOS now runs at the counter's own 19.2 MHz unless audio is on; `sweettb24=1` forces 24 MHz. macOS
  unchanged for now.
- GPU fence waits: the 2 ms spin before sleeping on the fence interrupt is settable at run time
  (`kern.sweet_gpu_spin_us`, default 2000); it was 9.6% of backboardd's CPU samples.
- macOS: a USB mouse wheel scrolls 4 lines per notch instead of 1, further when turned fast (`kern.sweet_scroll_lines`,
  `kern.sweet_scroll_accel`); System Settings' scrolling speed does not reach the port's HID stand-in.
- macOS display modes: undocked, macOS runs at the panel's native 1440x3120 (drawn 1:1; System Settings > Displays
  offers the sharp "looks like 720x1560"). Docked, the monitor runs at its own preferred resolution at the highest
  refresh the link can carry, the phone screen stays off, and the monitor's modes show up in System Settings >
  Displays and can be switched there; dock and undock change the desktop live, no reboot.
- macOS docked: frames reach the DisplayPort monitor as soon as their drawing is done, from a kernel present thread,
  instead of at the next tick of a 60 Hz timer that had slipped to ~48 Hz (only ~43 of ~63 frames a second were shown
  while dragging a window); the timer now keeps a true 60 Hz. `kern.sweet_fb_dp_at_swap=0`: the timer only.
- macOS docked: USB mouse movement and key presses boost the big CPU cores the way a touch does, so dragging and
  typing no longer run on whatever clock the load-based governor had reached.
- macOS admin password sheets work (System Settings > Sharing > Screen Sharing rejected the right password): macOS 27's
  sheets go through LocalAuthentication, which needs a credential manager (ACM) context before it hands the password
  to authd, and there was none ("ACMContextCreate failed: -5"). `sysctl kern.sweet_passcode=2` once Wi-Fi is up
  publishes SweetACM (no lock, nothing encrypted; the password is still checked by opendirectoryd). Not a boot
  default: published from boot, macOS no longer joined Wi-Fi. iOS unchanged.
- relish-gpu builds for iOS 27 too (`TARGET=ios27` on build-m4.sh and build-m5-plugin.sh; `tools/m5/install-plugin-ios.sh`
  installs it on the running iOS root). Same driver, dispatch and switches as macOS; backboardd is the compositor.
- `scripts/ios/mkios27root-mac.sh`: a relish-gpu bundle (`METAL_BUNDLE`) gets its client list (`RELISH_CLIENTS`),
  shared shader cache and log in the image.

## 2026-12-13 (testing): WindowServer is the compositor for the GPU pool; Settings, Dock and Apps icons
- Kernel (relish-xnu-sm8150 `SweetAccelerator.cpp`): WindowServer counts as the compositor, like backboardd and
  SpringBoard on iOS: no per-process GPU-pool cap, the 256 MB reserve is its own, a 4 GB GPU window. Before, it was
  held like an app; when the Dock, Spotlight and iconservicesagent redrew at once its next 4 MB command-ring block was
  refused and it crashed (black screen).
- relish-gpu: a refused GPU buffer no longer crashes (Mesa `fd_bo_heap_alloc`, patch 0023) and is logged to
  `/var/local/relish-metal.log` ("darwin: ... refused"). 16-bit storage-buffer reads fixed (Settings icons, battery,
  the Wi-Fi icon after clearing the icon cache).
- relish-gpu: indexed strip draws restart at 0xffff / 0xffffffff, as Metal always does. RenderBox draws its vector
  paths as strips split by restart indices; without it each strip ran into the next and the app icons in the Dock
  and Apps were streaked. Found with whole-pass capture/replay (`relish-replay --draws N`, `tools/m5/raw2png.py`).
- relish-gpu: Metal programmable blending (framebuffer fetch) keeps raster order in GMEM rendering too; it was only
  ordered in sysmem, so overlapping fragments in one draw read stale values (striped gradients in the Apps, Safari and
  Finder icons; likely also the antialiased window-corner pixels in WindowServer).
- relish-gpu speed: fewer kernel calls per frame on WindowServer's commit path (small descriptor buffers from Mesa's
  sub-allocation heap; no per-free fence check; render-target-only surfaces such as the framebuffers are not cleaned
  from the CPU caches at every commit). `tools/m5/sample-sym.py` names relish's frames in a `sample` report.
- macOS 27.2 Spotlight / Apps: `IntelligenceFlow/Campo` is on but needs a disclosure the phone never gets, so neither
  Spotlight nor its replacement (Siri AI) loads; a local feature-flag override
  (`/Library/Preferences/FeatureFlags/Domain/IntelligenceFlow.plist`, `Campo` -> `Enabled` false) brings Spotlight
  and Apps back.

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
