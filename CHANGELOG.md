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
- iOS speed: clock reads no longer trap into the kernel without the kernel's IOAudio2 stand-in (`sweetaudio=0`, as on
  hotdogg): the 24 MHz timebase (`sweet_tb24`, which only that stand-in needed) made every user-space clock read a
  kernel trap, 31% of backboardd's CPU samples. iOS now runs at the counter's own 19.2 MHz; the HakiosAudio HAL
  plug-in paces itself by mach_timebase_info, so its sound is unaffected. `sweettb24=1` forces 24 MHz. macOS
  unchanged for now.
- Storage speed (kernel, iOS and macOS APFS roots): the root's reads no longer go one command at a time through a
  bounce buffer with the CPU spinning (286 MB/s, a core busy for 70% of a read; the UFS 3.0 chip does ~1.5 GB/s).
  The request's own pages are the DMA target, up to 15 commands are in flight, the caller does not wait on the
  disk, and completions come by the storage interrupt. Reads only by default for the first test; writes too with
  `sysctl kern.sweet_ufs_fast=3` (0 = the old path). `sysctl kern.sweet_ufs_stats` shows counters and the UFS link
  (gear, lanes, mode), read once at boot.
- Storage (relish24): writes take the fast path by default too (tested live on relish23). Completions run on their own
  thread, so APFS's follow-up reads are no longer sent down the slow path (40% of requests were). Unaligned or very
  fragmented requests up to 1 MiB go through a contiguous bounce buffer on the fast path instead of the slow one.
  The stats now say why a request was not taken, and the link line shows connected lanes and the storage chip's own
  maximum gear. `sysctl kern.sweet_ufs_lanes=2` (relish25; relish24's
  string switch refused the value) switches the link from one lane (as the bootloader leaves it) to two;
  `sysctl kern.sweet_ufs_link` shows the link and the result. Tested on relish25: two lanes in 90 us, reads
  438 -> 725 MB/s. From the next kernel the switch happens at boot.
- macOS app launches (relish27): every app waited ~7.6 s at start. AppKit asks MobileGestalt for the hardware
  accent colour, MobileGestalt waits for the syscfg service AppleDiagnosticDataAccessReadOnly, which the port never
  had, and only went on at its timeout (found with DTrace). The kernel now publishes a stand-in for it that answers
  every syscfg key as absent, so the wait ends at once (iokit/Kernel/arm/SweetSysCfg.cpp).
- macOS (hotdogg): stuck at the Apple logo with the 12-13 GPU driver on the new kernels (WindowServer's main thread
  waited forever in MetalContext::Finish for its window-effects work). The current driver (relish-gpu 364, built for
  macOS) boots to the desktop. The macOS frontend build was broken since the shader-priming change: the Shader Cache
  app's worker shares PrimeShaders.h but has no frontend; on macOS the cache-clearing call is now looked up at run time.
- GPU driver (364): depth bias is supported (games that use it, such as Minecraft, had whole frames refused).
- GPU driver (363): landscape game frames are turned onto the screen even when the game presents after finishing
  its command buffer (Minecraft stayed black until the phone was rotated).
- GPU driver (362): every presented landscape game frame is now turned onto the screen, whichever way the game drew it.
- GPU driver (361): landscape games that copy their finished frame into the screen image (Minecraft) now update
  the screen every frame, not only after the phone is rotated.
- GPU driver (360): timed drawable presents (at a time, after a minimum duration) are shown right away instead of
  waiting for display feedback the port does not give; apps that stop drawing now log where their threads wait.
- GPU driver (359): render pipelines whose vertex shader reads some vertex attributes itself are no longer refused
  (Minecraft drew black because of it).
- GPU driver (358): games: cube textures, pipeline reflection, occlusion-query buffers (answered as visible),
  RG11B10 float render targets, stencil views and render targets made without the render-target flag (Minecraft and
  Cut the Rope were refused on these). UI: the render server's replay thread is no longer woken by the kernel for
  each render pass.
- GPU driver speed (357): GPU memory the render server frees is kept for reuse longer and matched more loosely,
  so new textures need fewer kernel allocations on Core Animation's thread.
- GPU driver speed (356): the render server's GPU-command handoff thread stays awake through a frame instead of
  being woken by the kernel for every batch, which cost Core Animation's render thread time on each handoff.
- GPU driver speed (355): the render server's new textures get their GPU memory without holding the driver lock,
  so frame replay no longer pauses for those kernel allocations.
- GPU driver speed (354): less fixed work per draw and per render pass in the render server's replay (no
  allocations per draw, no clock reads per pass outside measurement, lock-free counters).
- GPU driver speed (353): a frame's GPU work goes to the kernel in a few merged submits instead of one per render
  pass into a surface (each one woke the submit thread).
- GPU driver speed (352): cheaper cache maintenance of Core Animation's shared memory at each commit (a clean
  instead of a clean and invalidate, without a kernel call per buffer).
- GPU driver speed (351): the replay thread takes the driver lock once for all the work waiting instead of once per
  render pass, and the commit's handler registration no longer waits for the lock.
- GPU driver speed (350): in the render server, recording Core Animation's GPU calls and replaying them into the
  GPU driver run on two threads at once (the recording no longer needs the driver lock), so each frame's replay
  overlaps its recording instead of following it.
- GPU driver speed (349): the render server's Core Animation no longer waits for the driver to finish replaying a
  frame before starting the next one (2-3 ms a frame); the display's copy of a frame waits for it instead.
- GPU driver speed (348): GPU work goes to the kernel from a submit thread of its own, as soon as each render pass is
  done: the GPU works during the frame again (345-347 made it wait for the whole frame), and the thread replaying Core
  Animation's work never waits for the kernel.
- GPU driver speed (347): fewer kernel memory allocations for Core Animation's animated textures (a slightly larger
  free block is reused), and fewer kernel clock reads while the driver lock is lent out.
- GPU driver speed (346): fixes 345's flicker: a frame's work reaches the kernel before the app is told it is
  scheduled, in one submit per frame.
- GPU driver speed (345): render passes into shared surfaces no longer go to the kernel one by one in the middle of
  the frame (they go with the rest of the frame's work, after its commit), and freed GPU memory is kept for reuse a
  few seconds longer.
- GPU driver speed (344): threads waiting on the driver lock while a replay lends it out now sleep instead of spinning
  (that spinning was ~6% of the render server's CPU, part of it on Core Animation's thread), and GPU memory is reused
  instead of allocated from the kernel for most of the remaining allocations.
- GPU driver speed (343): less timing overhead on the thread that replays Core Animation's work (kernel clock reads
  per command and per draw were left on by the frame statistics).
- GPU driver speed (342): Core Animation's texture creation no longer waits for a whole encoder's replay (the replay
  lends it the driver lock between commands), the lock is spun on briefly before sleeping, and pipelines made before
  an install are found again after it (the first minute after an install no longer recompiles every pipeline).
- GPU driver speed (341): Core Animation no longer waits for the driver lock when it waits for its frame to be
  scheduled (up to 29 ms each), less repeated bookkeeping in each encoder's replay, a larger texture pool, and
  measurements of where the render server's frame time goes (lock holders, pipeline creation, Core Animation's waits
  for the encode thread).
- GPU driver speed (332-340): the wallpaper's GPU passes render in tile memory again (they froze every app for up to
  300 ms), no shader compiles at a draw after an install (the precompile runs with every install), pipeline creation
  outside the driver lock, fewer kernel allocations (texture pool, BO cache matching), freedreno's texture-state cache
  bounded, and (340, opt-in per process) the replay of Core Animation's work on a thread of relish's own.
- GPU driver speed (331): surfaces the GPU drew into are no longer cache-flushed again by the next frame that reads
  them; after a render pass that redrew only part of a surface, only the rows it drew are flushed; and a render
  pipeline made before (in any process) is looked up by a cheap key instead of decoding its shaders again (~20 ms per
  new pipeline on Core Animation's thread).
- GPU driver CPU: bindings go only to the shader stage that reads them (switch `relish-nmb-bind-both-stages`). The cache
  flush's cheaper surface check (292-304) was taken out again: it crashed backboardd when a surface spanned a guard region.
- GPU driver: first step toward compiling Metal shaders without metal2vulkan. Darwin on redwood's AIR frontend (MIT,
  ported to Mesa 26.2) is built into relish; with `/var/local/relish-nmb-air-shadow` naming a process, each pipeline's
  functions are also translated straight from AIR and compiled by ir3, logged ("air shadow ...: ok" or "refused") and
  thrown away. metal2vulkan's shaders still draw. First run: every function of backboardd and the wallpaper poster was
  taken, and the poster's heavy shader came out 40% shorter with double the parallel waves. The shadow work now runs on
  a background thread, so it no longer stalls the compositor.
- GPU driver: Metal shaders can now be drawn straight from AIR (`/var/local/relish-nmb-air-draw`, per process): built in
  the background and cached, used as soon as they are ready, metal2vulkan's shaders otherwise and for anything the AIR
  path cannot take. Fixes for Mesa 26: fused multiply-add and point coordinates.
- GPU driver speed: Metal shaders drawn from AIR bind their buffers, textures and samplers directly, without the
  per-draw binding plan that was about a third of the compositor's draw time. The wallpaper poster now goes through
  AIR too. Correct colours for Core Animation's layers (16-bit vertex colours, vertex attribute order) and for the
  Control Center blur (buffer offsets).
- GPU driver: fixes for the lock-screen wallpaper's coarse film grain (a sampler setting and 16-bit derivatives).
- GPU driver: shader precompile. After an install, `relish-air-warm` builds every shader the phone has used into the
  new build's caches before the respring, so nothing compiles on first use (and processes iOS restarts, like the icon
  renderer behind the App Library, find their shaders ready).
- GPU driver: Control Center's edge highlight shaders (brim) run on the new shader compiler too; a flicker fix for
  the glass.
- GPU driver: much less CPU cache cleaning of shared memory per frame (app switcher, App Library, Control Center).
- GPU driver: an experimental 16-bit path for Metal `half` maths (`/var/local/relish-nmb-half16`, off by default: it
  made the shaders longer, not shorter). Also: per-process GMEM switch (`relish-nmb-gmem-for`), replay step timing in frametimes.
- GPU driver: the kernel submits of a frame now happen on relish's submit thread after commit, not in the middle of
  replaying the next pass (Mesa patch 0029; `/var/local/relish-nmb-defer-128` restores Mesa's rule).
- GPU driver: draw culling, Core Animation draws hidden under a later opaque rectangle are skipped (after ios-redfin,
  MIT; `/var/local/relish-nmb-no-cull` turns it off); unchanged viewports/scissors are not re-sent.
- GPU driver: eager replay, each Metal encoder turned into GPU commands as soon as it ends instead of all at commit
  (`/var/local/relish-nmb-no-eager` turns it off); frametimes now reports the replay's running time and the GPU
  kernel calls.
- GPU frontend: the encode thread polls briefly for the next batch instead of sleeping between every encoder
  (`/var/local/relish-nmb-encode-spin-us`, default 60, 0 off).
- GPU speed: Metal `half` maths no longer rounded back to 16 bits after every operation (metal2vulkan's emulation
  without shaderFloat16): iOS 27's Liquid Glass and blur shaders are half throughout, and the glass background alone
  was half of Control Center's GPU time. `/var/local/relish-nmb-exact-half` keeps the rounding. GPU trace per render
  pass (`relish-nmb-gputrace`) and shader statistics (`relish-nmb-shaderstats`) to find such costs.
- GPU: relish's completion thread runs at the user-interactive QoS (as ios-redfin's GPU waiter); the kernel's fence
  wait no longer spins by default (`kern.sweet_gpu_spin_us` 0). GPU trace per render pass: `/var/local/relish-nmb-gputrace`.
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
