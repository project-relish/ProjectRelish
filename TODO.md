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
  2026-12-24: the fallback above is what was done, see the next item.
- **Liquid Glass flicker (iOS, reported 2026-12-24 on relish65; paused 2026-12-28):** 2026-12-28: after Minecraft the glass loses its frosted fill (the outline stays, plain blur works), for good: sleep and time do not
  bring it back, a respring does, so it is kept in backboardd or SpringBoard. Worse at larger sizes. Recorded 1228-0648: the blurred background
  the App Library's glass reads is right, no reused texture is read before it is cleared (3,688 checked), no NaN, no GPU reset. The same draws give the same picture on the Mac's GPU and the phone (`glass-replay.sh`), frosted. Load alone makes the glass clear, and it was
  back when the recording stopped. 397's log (log-1228-0719): in the App Library, while it looked wrong, every frame had the fill drawn over the folders, on both screen buffers: so
  the fill draws but reads or gives the wrong thing. 398 (texture numbers never reused) did not fix it. 399 (textures marked aliasable for ever by address) did not either. 399's log: the fill's blurred background is drawn anew, 1-3 encoders before. 400 logs the fill's uniforms and the colours it leaves (`scripts/ios/glass-log.sh`).
  **2026-12-28: the trigger is landscape**, not Minecraft or load: Safari turned sideways once is enough. backboardd then draws into 2868x1320 images of its own (`rotatedTextureOnSurface`,
  the frontend) and turns them onto the screen; back upright it draws into the screen's surfaces again, with the same passes, and the glass stays clear. 400's log (log-1228-0824): the fills that read the shape from an image (`glass_background_cr`) come out 8-9 levels darker after landscape, those that compute it (`glass_background_sdf_cr`) stay
  right. The recorded inputs replay right in a fresh process.
  **Evening of 2026-12-28 (relish-gpu/GLASS.md):** what is missing is the glass's tint: `face_opacity` 0 instead of 1 gives exactly the wrong colours (replayed on the Mac's GPU, one input at a time);
  the shape picture and the blurred background are not it. Whether iOS asks for 0 or the driver reads 0 is **not known**: 400's log had stopped recording settings (1,500) before the first wrong fill, so "the same
  settings before and after" was never shown. `glass-log.sh` answers it now, with 401 or later.
  `scripts/ios/glass-probe.sh` (probe-1228-0829): not the culling, skipped
  re-binds, passes overlapping, GMEM, the texture pool or the parked heap textures. Two fills with identical settings came out one wrong, one right. Next: 401, the pictures themselves.
- **Memory with Minecraft (2026-12-28, 10 GB):** free memory went from 61 % to 21 % in about a minute, and the processes `ps` lists do not add up to it. relish-gpu 398's log: backboardd 3336 MB of GPU buffers 17 s after a respring. 399 limits both places that kept them: 1.0-1.3 GB, 44 % free with Minecraft open.
  Before: open; whether it is older than relish65 is not known.
  Intermittent; not seen in the first minutes on driver 367 (its GPU resets, now fixed, dropped backboardd's frames). When it
  comes back: `ssh guac sysctl -n kern.sweet_gpu_stuck` right away (resets went up or not).
- **YouTube app opens slowly** (always has, 2026-12-24): its own requests end within 3 s and it already decodes a video behind the
  splash screen. Not now.
- **Sound and a fast clock together:** 24 MHz and no traps, relish65 + `tb24-install.sh` (iOS works, 2026-12-24; see CHANGELOG).
  Then macOS: `tb24-patch.py` on its `dyld_shared_cache_arm64e.01` (checked: it matches), installed as `macos27-dsc-ls-install.sh`
  does, and its sound (HakiosAudio + adspd, `relish-userland/macos/macos/audio-install.sh`; adspd there lacks iOS's newer locks).
  Known 19.2 MHz trap from redfin (CMCapture's capture-audio gap check) should be gone with 24 MHz.
- **iOS Control Center:** 7.5 ms of GPU a frame in the middle, 12.6 at the 90th and 15.2 at the 95th percentile (2026-12-24,
  research/control/1224-1149); 90 Hz needs 11.1. Tile memory for the frame is slower (driver 368, off in 369). Every glass module
  makes about 7 small passes of its own and draws into the frame twice; ~44 passes a frame in the middle, over 100 in the
  worst ones. Next: `scripts/ios/hitch.sh` while opening it (is the rest the CPU?), then fewer or merged glass passes.
- **Stocks works (2026-12-25)** with relish-signd (relish-userland/ios/signd, `scripts/ios/signd-install.sh`): Apple accepts the name Relish.
  App Store pages load too (browsing only). 429s from Apple: 11 of 17 requests, 2 of 7 with one store token kept, then 1 with real
  retries (1, 2, 4 s), and that page loaded. "Get" asks for an Apple Account: downloads stay out of scope (FairPlay). Also there: its pictures are
  HEIC and all black (as every HEIC): our VideoToolbox plug-in has no tile functions. The decoder part is written and tested, parked in
  research/heic (NOTE.md says what is left). mediaplaybackd dies at streamed videos (app previews): it waits for ever for a FairPlay service's
  answer (PKDGetSystemCPC); find out which one, then let it fail at once. amsengagementd is not
  running (harmless so far). Weather widget: to confirm by eye. amsaccountsd is left out on purpose (it signs people in).
- **Online Siri works (2026-12-25)** with relish-signd: Apple's server takes a login that names no hardware ID and signs nothing
  (InvalidFingerprint with ours, from zerotistic.blog's write-up). By voice too (2026-12-26). Open: Siri's voice files; does the
  login renew by itself after its three days; the 7 Pro. Before a push: does this part belong in the public repo (the write-up's author kept his
  code back because of Apple)?
- **Microphone:** relish-userland/ios/adsp/mic.h; captures on the 7T Pro 5G (analog 1, 3, 4). Voice Memos and Siri work (2026-12-26). Open: sound in videos, calls in apps; the gain (12 dB, OnePlus's is 18) is not judged with speech yet: the test recordings were taps on the back of the phone, which clip at either; the first 0.2 to 0.35 s of a recording are silent while it starts; a new root has to get `/var/local/mic.enable` (it holds the input: 8 on the 7T Pro 5G);
  the 7 Pro (same codec, which input is its main microphone is not checked); the roots' daemon and plug-in; macOS; more than one microphone (analog 1 and 4 are there too).
- **Flashlight:** works on the 7T Pro 5G (2026-12-26, brightness fine as it is). Open: the 7 Pro, and flash with photos (the strobe).
- **Cameras:** main and front work on the 7T Pro 5G; preview on the GPU at 30 frames a second (GPU driver 374); relish70: is the stabilizer what blurs the main camera (the log's "stabilizer:" lines)? relish69 moves the real focus motor (LC898217XC on this phone), to confirm by eye (tap, hold, by itself) and on the 7 Pro; make the search faster (75 to 123 frames, 2.5 to 4 s; Android's uses the phase-detection pixels), then faster focus from the sensor's phase-detection pixels. Then exposure where one taps (AEWindowParams is not taken yet), and the 7 Pro's roots without the camera job.
  GPU driver: gather offsets, more storage formats and more than 16 textures a shader, which Apple's photo processing asks for
  (metal/src/lib.rs); cameracaptured built about 1400 pipelines at each start for nothing, 1.3 GB in the end: stopped 2026-12-26 (capture_hooks.c, file_exists), 310 MB now. Then HEIC photos; video recording.
- **Ultra-wide and telephoto (2026-12-26):** both work on relish78 in `camera-lens-test.sh` (colours, focus, the same way up).
  To test: the telephoto by zoom in Camera (how long the picture stands still at the change, how well the two views line up: TELE_ZOOM 2.19),
  both as cameras of their own in other apps. The Camera app's 0.5x (2026-12-26, lenses ran, a freeze at the change fixed and to test): "Back Triple Camera" as a second
  name for our back stream (`capture_hooks.c`, combined_sources). To test: 0.5x, 1x and 3x show up and change lenses, how long the picture stands still at each, how well the ultra-wide
  lines up with the main camera at 1x (ULTRA_ZOOM 1.63), photos at each, the front camera. Portrait still wants "Back Dual Camera", which is not offered.
  Back to the main camera took 705 ms (the others 134 and 187), 309 of it its stabilizer's program: relish79 leaves that running meanwhile (to test: "still running" in the kernel's
  lines). Most of what is left is the sensor's 2800 start-up writes, 286 ms: many are in a row and could go together.
  The telephoto's own stabilizer gets power but no program.
- **Focus pixels (2026-12-26, relish80):** they work (a line of 0.975, 0.030 pixels a step). To test: focuses of 10 to 25 frames, and the log's "usually N off" (steps
  between where they sent the lens and the sharpest place: under 6 and the fine check is left out). What is learned is in `/var/tmp/sweetcam.pd` on the phone. After that: the telephoto and the front camera (their module files say whether
  they have such pixels), the 7 Pro (the same sensor), macOS (its ISP.mediacapture does not read them yet).
- **OnePlus 7 Pro (guacamole):** relish68 runs iOS with the sensors, rotation, video, wake and GPU driver (2026-12-24). To test: an APFS root,
  macOS from Relish's build, and everything since relish68 (2026-12-28): the driver (396 or newer) goes in first without a respring, then the kernel with
  `--unified`, then the helpers, camera, flashlight, microphone, signd and the Relish app (`scripts/ios/*-install.sh`).
- **OnePlus 7T Pro (hotdog):** find a tester (relish-device-hotdog/tools/hotdog-info.sh).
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
   2026-12-21 re-scope: bigger than first said. Every vertex shader needs a rotation transform (a driver uniform,
   so no per-target pipeline variants), fragment [[position]] / dFdx / dFdy too, the pass's attachment swapped for the
   portrait surface, viewport/scissor rotated, and a per-drawable fallback once anything reads the drawable. Gain is
   ~1 ms of GPU a frame while Minecraft is CPU/lock bound: after video.
3. **Venus kernel driver** (ios-redfin `sweet_venus.c` + `sweet_vmmu.c` + iokit SweetVenus/SweetVideoMMU, MIT): SM8150
   values (see the Venus section below); first test = power-up and firmware start only.
   relish29: stage 1 written (bsd/dev/sweet_venus.c, kern.sweet_venus_step 1/2/3): power, clocks (PLL 480 MHz,
   iris 240 MHz), GDSCs, GCC AXI clocks, SF TBU vote, firmware through PAS 9 into pil_video_region 0x90e00000.
   Stage 2: SMMU context bank for SIDs 0x2300/mask 0x60 (XNU's RAM is all above 4 GB, the 32-bit firmware needs
   IOVAs), HFI queues in low memory, SYS_INIT; the same SMMU code serves the writeback scaler (4).
   relish29 test: all three steps work. Step 1: PLL locked (mode 0xd0800005), GDSCs on, codec hardware version
   0x5010002f (Venus 5.1: the v4/v5 register layout, CPU_CS at +0xd2000, wrapper at +0xe0000, as used). Step 2:
   INIT_IMAGE, MEM_SETUP (0x90e00000 + 0x500000), AUTH_AND_RESET all status 0: TrustZone accepts and starts the
   firmware; ctrl status 0 (it waits for the host's CTRL_INIT, stage 2). Step 3: SHUTDOWN 0, GDSCs collapse.
   relish32 test: stage 2 WORKS: CB21 (SMR26..29), queue block 0xc4000000, MEM_PROTECT_VIDEO_VAR 0, CTRL_INIT
   0x40000001, SYS_INIT done, firmware "14:VIDEO.IR.1.2-00031-PROD-1.261943.2" (relish30/31: the 1 KiB packet buffer
   rejected SYS_INIT_DONE; 12 KiB like ios-redfin).
   relish33: stage 3 written (step 5): an in-kernel H.264 decode of /var/tmp/venus-test.264 into a 1:1-mapped window,
   first picture to /var/tmp/venus-frame0.nv12 (tools/venus/nv12-to-ppm.py). Proves sessions, buffers and decode
   before the user client. Next once it decodes: sweet_vmmu-style 4 KiB page tables in CB21 for IOSurfaces/user
   buffers, the SweetVenus user client (sweet_venus_abi.h), then VideoToolbox. Not yet: interconnect bandwidth
   vote (ios-redfin votes 6.5 GB/s), clock above 240 MHz.
   relish33 test: DECODE WORKS: 3 internal + 4 input + 16 DPB + 16 OPB buffers (59 MiB), 30 pictures in 158 ms
   (~190 fps at 720p, 240 MHz, no bandwidth vote), session closed. Step 3 panicked: ml_io_map is KMA_PERMANENT, so
   ml_io_unmap of the window panics; relish34 uses ml_io_map_unmappable. Picture not yet checked (/var/tmp is cleared
   at boot).
   relish34 test: the first picture is correct (testsrc2 frame 0, colours and timecode right): Venus decodes H.264.
   relish35: user client written (bsd/dev/sweet_venus_abi.h + iokit SweetVenus.cpp from ios-redfin; session code in
   sweet_venus.c on the caller's thread under sv_lock, pictures copied out of the write-combined window by copyout).
   Test tool tools/venus/venus-uc-test. Then: VideoToolbox decode plug-in (ios-redfin vtvenus) on it; HEVC; zero-copy
   into IOSurfaces (4 KiB page tables in CB21) once copy-out is the limit (4K); bandwidth vote; power-up kept warm.
   relish35 test: WORKS. 60/60 pictures of the 720p clip in 552 ms (108.7 fps through the user client), power-up
   460 ms, picture correct. Copy-out 2.7 ms per 720p picture (~520 MB/s from the write-combined window: 30% of the
   time; 4K would be ~23 ms) -> zero-copy into IOSurfaces matters before 4K60.
   relish36: VideoToolbox plug-in (ProjectRelish/video/vtvenus = ios-redfin vtvenus + vtdecode probe, MIT) in the
   ExampleIPB slot; kernel: kern.sweet_venus_kernel, errors as messages (ERROR -E2BIG per frame), SPS crop (ios-redfin's
   parser), RECV/SEND wait with sv_lock dropped, CREDIT answered UNCREDIT -ENOTSUP. Env: VTVENUS_HEVC=0, SURF=0.
   Unknown: whether iOS 27.2's VideoToolbox still loads /System/Library/VideoDecoders/ExampleIPB.videodecoder.
   relish36 test: the slot works (VTIsHardwareDecodeSupported(avc1) 1, "using hardware decoder: yes", remote session
   in mediaserverd), then Qualcomm crashdump, right after venus-uc-test had powered Venus down: power-up #2 in one boot.
   relish37: Venus stays up after a client closes (window released + TLBI); "power-up N this boot" in the state.
   To understand: why a second PAS start in one boot crashes (the firmware carve-out or the content-protection
   ranges still locked after SHUTDOWN? SMMU bank restore?). Later: firmware power collapse for idle power.
   relish37 test: VIDEOTOOLBOX HARDWARE DECODE WORKS: vtdecode --hw require, 60/60, 0 errors, all 60 luma CRC32s equal
   ffmpeg's decode; 56 fps wall incl. session start. Next: real apps (Photos/Safari/AVPlayer), 1080p/4K clips,
   HEVC, zero-copy, encode (vtvenc).
   relish37 open issue: after the VideoToolbox test (Venus up, plug-in used via videocodecd) the phone looped on
   unlock (instant respring after the passcode, no crash report; SpringBoard killed every 5-30 s), then rebooted by
   itself; after that reboot the home screen works. Not the plug-in (looped with it moved out), not Venus being up
   (looped after step 3), not GPU pool memory (2.3 GB free), relish-metal log clean. The only SpringBoard report,
   ExcUserFault 20:13, is a simulated (non-fatal) "Failed to get the icon cache path" fault, also seen Dec 13/19.
   Next time: kdmesg | grep -a (plain grep stops at binary data) right after a failed unlock.
   Retest on a fresh relish37 boot: venus-uc-test + vtdecode, then lock/unlock: unlocks fine. Not reproduced; most
   likely fallout of the relish36 crashdump in that boot. Watch for it.
   relish38: HEVC 8-bit (ios-redfin SPS parser), cacheable window + cache upkeep (FlushPoC before CPU reads, CleanPoC
   after CPU writes), windows sized from the buffer requirements (up to 3 low regions, 1 GiB each, L2/L2B/L2C tables),
   credits: CREDIT/UNCREDIT, pictures placed into lent IOSurfaces by SweetVenus.cpp sweet_venus_surf_place (rows
   copied, CleanPoC). Plug-in: VTVENUS_HEVC=1, HEVC10=0 (also the compiled default now), SURF=1. Still a copy (kernel,
   cached): true zero-copy = Venus writing into the surface pages needs 4 KiB page tables + matching layout.
   GPU offload candidates after video: MDP overlay planes for video (NV12 scanout, no GPU compositing of video
   layers), the writeback scaler (M2Scaler), both need display-side SMMU mappings (same page-table code as above).
   relish38 test: 1080p H.264 + HEVC bit-exact through the kernel (60/60, 107 fps, copy-out 0.56 ms/picture). 4K
   H.264: the phone rebooted during the session setup (suspect: mapping ~500 MiB of windows into the kernel, pmap_map
   panics when pmap_enter fails). relish39: per-buffer CPU mappings for inputs/OPBs only; kern.sweet_log_prev
   (sweet_ufs.c) for the panic text; sweet_log_sync before the window allocation.
   Decision (user, 2026-12-21): 4K not needed, 1440p max. Kernel refuses > 2560x1440 (ENOTSUP), plug-in limit raised
   from ios-redfin's 1920x1088 area to 2560x1440 either way round. Clips c1440.*; the c2160 ones are in
   research/video/_to_delete.
   relish39 test: kern.sweet_log_prev worked (after ksysctl got a sized buffer): 1440p H.264 decoded 60/60, then
   "pmap_remove_options_internal: invalid address range ...3000" in win_release: 4 KiB-aligned buffer mappings on a
   16 KiB-page kernel. relish40: buffers round_page()d, unmap trunc/round_page.
   relish40 test: ALL PASS. Kernel 1440p H.264 78 fps / HEVC 71 fps bit-exact; VT H.264 1080p/1440p bit-exact;
   AVFoundation HEVC MP4 in hardware but 18 fps (1080p) / 11 fps (1440p) to BGRA: the 420v->BGRA pixel transfer is
   the limit (M2Scaler CPU stand-in or software), next to fix (hardware scaler / GPU path). Venus core clock still
   240 MHz (rcg_240): raise toward the SM8150 maximum for 1440p60 headroom. AVAssetReader returned 58 of 60 frames
   (check whether that is the reader's edit list or dropped frames).
   relish41: clock 444 MHz in sessions (venus_speed: mmcx.lvl ARC vote TURBO via sweet_rpmh_write, RCG /2 of the 888 MHz
   PLL; idle /4 + SVS vote). Encoder: enc_open/enc_pkt/enc_frame/enc_eos (ios-redfin sv_enc_*), SweetVenus.cpp
   sweet_venus_surf_read (surface -> Venus NV12, FlushPoC first), ENC_OPEN/ENC_FRAME/ENC_QP/EOS/ENC_DATA through the
   user client; plug-in video/vtvenus/vtvenc.c in /System/Library/VideoEncoders/ExampleIPB.videoencoder (+
   /var/local/lib/vtvenc.dylib for vtenc_test). Not yet: zero-copy encode input, firmware rate control.
   Hardware scaler (the BGRA conversion and GPU offload), the plan: kern.sweet_scaler_stats first (does the
   AVFoundation BGRA conversion go through the M2Scaler stand-in, and on the GPU 2D engine or the CPU?). Then MDP
   writeback (WB2 + CDM + a VIG pipe on a spare CTL/LM, as ios-redfin's lito version): the MDP reads physical addresses
   today (VIG SRC0_ADDR = PA, SMMU bypass for its stream), so app IOSurfaces above 4 GB need an SMMU bank for the MDP
   stream with the scanout memory identity-mapped first (switching a live display's stream to translation), then
   per-request 4 KiB mappings. Several test builds: bank bring-up with the display running, then WB of a known
   buffer, then IOSurfaceAccelerator requests.
   relish41 test: clock works (1440p decode 94/88 fps); H.264 encode works (VT picks it, also via the system slot
   without vtenc_test registering it); HEVC 1440p encode REFUSED (-EIO at setup; notes were overwritten); encoded 1080p
   file decodes to only 93 of 120 pictures (vtenc_test's AVCC parse broke on some samples: kernel stream or vtvenc's
   conversion?). Scaler: AVFoundation's BGRA conversion = M2Scaler stand-in CPU path ("format" refused by its GPU path),
   60 ms per 1440p frame.
   relish42: fast same-size 420->BGRA loop; soft encoder properties + HEVC level; encdump sysctl; vtenc_test reports bad
   NAL lengths; g_msg keeps history. Next if needed: multithread the conversion (8 cores), MDP writeback.
   relish42 test: HEVC 1440p ENCODE WORKS (120/120, 182 fps); H.264 1080p encode file decodes 120/120 (the earlier 93
   was a short file). Raw encdump decode gave EIO (not looked at: the plug-in's file is right). Conversion still 68 ms:
   fast loop not taken (rect path?). Decoding the encoded HEVC failed: errors 0x1004 that arrived during SESSION_INIT,
   i.e. late messages of the encoder session that just closed (same session id).
   relish43: fast loop in convert_rect too + kern.sweet_scaler_fast counters/miss reason; pump+clear ds.err before
   SESSION_INIT.
   relish43 test: fast rect loop used (58/58), conversion ~40 ms (from ~68); encode->decode both codecs 120/120.
   relish44: SweetSurface::kernelAddressCached + FlushPoC/CleanPoC around the CPU conversions (sweet_scaler_cached).
   relish44 skipped: going to the hardware path instead. Step 1 is the `mdpwb` phone tool (SMMU bank for the display
   stream + WB2 tests, no reboot per try). Then: the same in the kernel (bank at boot, window slots per IOSurface,
   SweetM2Scaler requests to VIG2 -> WB2, the CPU loop kept as fallback for formats/rects WB2 refuses).
   relish45: written (sweet_mdpwb.c + SweetM2Scaler hook, YUV -> 32-bit only). Next: RGB -> RGB scaling (GPU refuses
   > 2x down), CDP / QoS. relish45 tested: 1440p AVFoundation 15.8 -> 32.8 fps; the hardware time is the MDP core
   clock (345 MHz, 1 px/clock): 460 MHz needs MMCX TURBO, so a shared MMCX vote count with Venus first.
   relish46: YUV out through CDM0 + backboardd's requests through the writeback (YouTube black). What the writeback
   can't do is still refused for backboardd: next, the request fields not decoded yet (+020 flags 0x3000, +024
   0x200000) and whatever formats show up in kern.sweet_scaler_last.
   relish47: 10-bit ('x420'/'xf20') in and out (out self-checked), CPU 10-bit copy. Then: MMCX shared vote + 460 MHz.
   relish30: stage 2 written (step 4). Next after it answers SYS_INIT: sweet_vmmu-style 4 KiB page mappings of
   IOSurfaces in the same bank, decode sessions (H.264, HEVC), the user client, then VideoToolbox.
4. **Hardware 2D scaler / colour converter** (AppleM2ScalerCSCDriver) on the display's writeback path (ios-redfin's
   VIG1 -> LM2 -> PP2 -> CTL1 -> WB2 + CDM0; ~0.3-1.5 ms vs 5-19 ms for today's CPU stand-in, and it takes the video
   formats the stand-in refuses). Needed to show decoded video; also Core Animation snapshots and VTPixelTransfer.
   Needs display-side SMMU mappings first: IOSurfaces live in XNU RAM above 4 GB, which the MDP's 32-bit
   addresses cannot reach (ios-redfin used sweet_vmmu dynamic slots for it); after Venus stage 2's SMMU code.
5. **VideoToolbox decode plug-in, then encode** (ios-redfin vtvenus / vtvenc).
6. **Display offloads**: hardware layers (video NV12 on a VIG pipe with its CSC, keyboard, overlays: no GPU redraw),
   check the QSEED3 display scaler is on for hotdogg's panel layout (`dmesg | grep "SWEET FB: hardware scaling"`),
   destination scalers, hardware rounded corners (ios-redfin display.md has SM7250 register notes).
   2026-12-23: the display scaler is on (every boot log kept says "hardware scaling on"). A hardware layer for the
   keyboard does not look possible: Core Animation picks the layers, only takes a single IOSurface out of a frame, and
   not under a blur (ios-redfin DSP-01, read in iOS 16.7). Video layers are still open.
   2026-12-23 video layer, started. iOS already hands video over as its own '420v' layer; the kernel converts, scales and
   blends it on the CPU every frame (sweet_fb_draw_nv12). Plan: VIG3 (free; VIG0/1 are the UI's halves, VIG2 the
   writeback scaler's) on both mixers under the UI, the UI blended by its alpha. One pipe over 1440 columns at 90 Hz
   needs ~404 Mpixel/s: MDP clock 460 MHz with MMCX at NOM. Step 1: `tools/mdp/mdplayer.c`
   (scripts/ios/mdplayer-build.sh), from userland, no reboot per try. Step 2: the kernel: the video surface mapped through
   sweet_mdpwb.c's SMMU bank, the UI layer blitted with its alpha, one flush for both, the CPU path as the fallback;
   one shared MMCX vote with Venus (Venus drops the rail to SVS after a session, below what even 345 MHz should have).
   mdplayer run 1: glitches at 345 MHz, clean at 460, over and under the UI. relish56: step 2 done and tested (SweetFramebuffer.cpp
   fbvid_*, sweet_mdpwb.c sweet_mdpvid_*). relish57: the decoded picture itself is scanned instead of the 828-wide copy
   (sweet_video_link, SweetTurn.h): runs, every frame at full size, no underruns; landscape the other way not seen yet. Then: do not make the copy when nothing shows it; turn landscape pictures with
   the chip's own rotator block instead of the CPU; no UI blit when only the video changed; 10-bit video; more than one
   layer over the video. Slight stutter in YouTube: maybe the modified app itself, to look at later (frame timing).
   Keyboard lag is its own problem (every app, not drawing): scripts/ios/keyboard-lag.sh,
   run while it lags (fine on a fresh relish50 boot, 2026-12-23; not the dictation-status loop).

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
3. guacamole's files moved to relish-device-guacamole (2026-12-24); left there: the camera and root build notes in NOTES.md
4. Merge relish-userland `ios/` + `macos/` on testing
5. Dock after every reboot (until hot-plug): scp dpaux to /tmp, then `/tmp/dpaux dock nopause notpg`

## Bugs
- **iOS: Geometry Dash is black, Minecraft's title screen does not show, both flicker** (since relish-gpu 384). Cause found 2026-12-26: vertex
  shaders whose position is not their first output lost it when the GPU sorts triangles into tiles. Fixed in relish-gpu 390; both games work (2026-12-26).
- **relish-gpu 406 to 421, to be tested after 405** (built 2026-12-28; `relish-gpu/TONIGHT.md` lines 7 and 8): argument buffers and other missing Metal functions, less CPU time a draw. Measure 401 against 421 with `hitch.sh` and `app-slow.sh`.
- **Tessellation** (relish-gpu 416) is built, and nothing on the phone is known to use it: look at a SceneKit or game scene with it for holes, inside-out surfaces and wrong shapes. Open gaps: tile shaders (hardly used), a cube read texel by texel in
  a fragment function, bicubic samplers (the camera's).
- **Glass tint**: the shaders are cleared (GLASS.md, last section). Next on the phone: what they are given, against `glass-log.sh`.
- **metal2vulkan is out, to be tested** (relish-gpu 402 to 405, built 2026-12-28, none of them on a phone; `relish-gpu/TONIGHT.md` has the order). Look at: the camera (its third odd kernel uses an argument buffer nobody can fill; its dispatches
  fail, before 404 as well; two others shuffle within SIMD groups, and how the Adreno numbers the lanes is a guess), shadows in games (403), custom effects, a day's log for "pipeline refused". 405 last.
  Fetch `/var/local/relish-shader-cache/air-recipes/bc` once: 1,051 of the recorded kernels cannot be compiled offline without it.
- **GPU clock** (relish103, 2026-12-28, not tested): `sysctl kern.sweet_gpufreq_frame_us=5500` against 0, no reboot between: `app-slow.sh IP minecraftpe` and `hitch.sh IP 60` with each, and the battery's draw. If it gains, make it the default.
- Old scripts to throw out (they build or swap Turnip bundles): `scripts/ios/` swap-metal-bundle, turnip-bocache-bundle, rotation-bocache-bundle, rotfix-bundle, build-turnip-ios.
- **iOS: a little stutter in the interface itself** (not video; reported 2026-12-24, relish57). Cause not known. 60 against
  90 Hz, 25 s of use each (panel-60.txt, panel-90.txt): gaps over 50 ms 54 and 44, 34-50 ms 30 and 34, frames 962 and 1550: the long
  stalls do not depend on the refresh rate, so 60 Hz is not the fix (idle pauses are in these counts too). In order:
  1. Slow-frame recorder: works (relish58, `bsd/dev/sweet_hitch.c`, `scripts/ios/hitch.sh IP`). First run, 3 minutes after a
     boot (1224-071450): 169 late frames of 1774: SpringBoard's main thread 74 (5.6 s, partly the boot's own work), backboardd's
     render thread 69 (2.8 s), the GPU 17; no shader compiles; 3 waited for a CPU. GPU driver 365 takes kernel wakes,
     mid-frame waits and symbol lookups off the render thread (tested: compositor-late frames 70 -> 43, feels a bit better).
     SpringBoard: sbkeep fixed the widget page, the home pages behind an app and the App Library (1224-074451). Left from
     that recording: Control Center's first opening (worst 124 ms); ReportCrash ran in both recordings, so something crashes:
     in 1224-074451 audiomxd was replaced mid-run (pid 3094, then 3242) and spent 2.6 s of CPU starting again. Same run: one 1.0 s
     freeze with three threads (backboardd, SpringBoard) let go in the same instant by one kernel thread, all in a
     wait with an inheritor: probably no free memory (vm_page_wait), not proven; relish59's recorder names it.
     health-pull 1224-0749: audiomxd fixed in relish59 (to test: rotation, no new audiomxd report). Also there: locationd 1.3 GB
     after 33 min; AegirPoster (astronomy wallpaper) aborts in -[CAMetalLayer setPixelFormat:]; gpsd asserts in
     CommSpi::createIoPlugin (no GPS chip); terminusd, IDSBlastDoorService; chronod at a respring.
     Run 1226-113938 (driver 384): 307 late of 3722 (8.2 %), 15.5 s in them: SpringBoard's main thread 7.9 s, the render thread 4.0 s, the
     GPU 0.9 s. The render thread ran 58 % of its CPU time on the A55s, SpringBoard's 17 %: relish75 (sched_prim.c): 33 % and
     26 %, 277 late of 3994 (6.9 %; 1226-115612). relish76 (the shared queue's race, the 10 ms
     quantum): 8 % and 8 %, 167 late of 4362 (3.8 %), kept 390,665 lost 8. Left: SpringBoard's own work (4.7 of 7.5 s). Next in the list: the render thread waiting for the encode thread (0.3 s) and the driver lock (0.2 s).
  2. Fix what it names. Candidates: shaders compiled on the frame (build the system interface's pipelines ahead of time, see
     "Pipeline pre-warming" and "Shader cache"), clocks rising too late (sweet_cpufreq, the GPU governor), a busy process.
  3. Less work a frame: no UI blit when only the video changed, no small video copy when nothing shows it.
     388 (1226-130900, with App Store, Photos and wallpaper changes, so not comparable with 3.8 % before): no more shader freezes. Ours in it:
     the render thread waited for the replay thread and the driver lock (389, to test). Not the driver's: dasd, searchd and relish-signd
     using the CPU while nothing was drawn, Photos stuck 725 ms in CAImageQueue.
- **Sensors:** Level, Compass and the wallpaper's parallax work (relish61 + slpid, 2026-12-24). To test: gyro in games, the
  start after the radio, itself sooner (`slpid-install.sh IP --log`; sensors were on 102 s after the kernel start on relish61).
  Raise to wake works (relish62 + slpid). Tap to wake works (`tapwake.sh IP` + relish63); watch for wakes in a pocket. Not done: significant
  motion (slower sensors at rest). Steps: not wanted (2026-12-24). FF0C/20 still gets orientation events iOS cannot read (CMEclipseReport).
  No barometer in this phone.
- **Boot time:** slpid runs 52 to 55 s after the kernel start, wland once at 30 s and once after 52; load average 48 three minutes
  in. Find out where the time goes.
- **Video cadence at 90 Hz** (by arithmetic; the 24 fps pattern is in relish45-test.txt: 120 frames in 5 s, 90 held < 50 ms,
  30 held < 34 ms). 30 fps is even; 60 fps alternates 1 and 2 refreshes, 24 fps 3 and 4. The panel's command is
  known (DCS 53 20 / 53 30); `scripts/ios/panel-hz.sh IP 60|90` switches at run time with a respring (works: 59.75 / 89.46 Hz). To do: 60 Hz during
  60 fps video without a respring (does not help 24 fps).
- **iOS typing still feels a bit late** (on hold since 2026-12-23, relish53). The usual key is ~10 ms from finger down to
  the panel (was 29), but the slowest 10% are still ~55 ms and the worst ~126 (`kern.sweet_touch_lag`). Not the display,
  GPU or Wi-Fi; Notes' slow stretches have no single cause (text insert 27%, CA commit 14%, RunningBoard calls 12%,
  autocorrect wait 4%). Next: have the kernel record what each core ran during every key over 40 ms; ask whether the key
  pop-up or the letter is late, and in which apps. Also not installed yet: slpid's slower polling (adspd.c, idle_nap).
- **macOS 10-bit surface fix: written, parked** (2026-12-23). The same 'l10r' bug as the iOS lock screen clock (relish54);
  the code is in the kernel tree (SweetSurface.cpp, sweet_scaler.c), so the next macOS build carries it; not compiled or
  tested. To check then: glass (lock screen clock, Control Center, Dock), nothing blank or wrongly coloured, and
  `sudo dmesg | grep "SWEET SURF: .l10r"` soon after login. `kern.sweet_surface_l10r=0` turns it off.
- **iOS root full: respring loop after the passcode, then a reboot** (relish36/37, relish56; cause found 2026-12-24). At
  ~28,000 free blocks (110 MB) APFS answers ENOSPC, SpringBoard cannot create MappedImageCache and traps in
  -[BSUIMappedImageCache initWithUniqueIdentifier:options:]; three crashes and launchd reboots; the next boot has cleared
  enough. Not the image or a driver. `scripts/ios/disk-space.sh IP [clean]` reports / clears (system logs alone were
  2.1 GB). Cleaned 2026-12-24: 2.2 -> 8.1 GiB free, 115 replaced GPU drivers removed; the installers keep only the last now.
  To do: a log cap (grows ~0.1-0.3 GB a day), a low-space warning. A bigger root (~39 GiB, fixed) is not needed for now.
- iOS: panic at the end of that reboot, while unmounting: vnode_rele_ext "writecount -ve : -1" (vfs_subr.c:2865). Look for a
  vnode opened for write without its count (our file readers/writers in the kernel, the root swap).
- Kernel scaler: no 'l10r' (10-bit) support. Surfaces keep that format since relish54 (iOS, the lock screen clock fix) and relish56 (macOS, to test), so a
  scaler request with one is refused. None seen so far (`sysctl kern.sweet_scaler_last`).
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
  2026-12-24: possibly the false RPMh timeout fixed in relish64 (see CHANGELOG); try mode 2 from boot again on that kernel.
  The same may hold for hotdogg's `mss.lvl` vote that "never completes" (skipped in wland.c; works without it).
- Shutdown panic at the very end of a reboot, after iOSRoot27 is unmounted (iOS, seen 2026-12-24): `vnode_rele_ext ... writecount -ve`,
  vfs_subr.c:2865. Nothing noticed from it so far.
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
- Written 2026-12-28 (relish105, `dpaux.c`), to test: fast modes up to 1440p120, and 3840x1080 at 60 to 120 Hz (two mixers). 120 Hz fills 99.7 % of HBR3 x2: if the picture breaks up or stays black there,
  compression is next. The dock (Parade PCON) decodes DSC 1.2 (DPCD 0x060 = 01 21) and has two lanes whatever the pins (DPCD 0x002 = 2, also with pin assignment C). 5120x1440: not wanted, the dock cannot
- Trackpad gestures: written 2026-12-28 as ready-made HID events (relish103, `SweetPad.h`), not tested on a phone. If WindowServer does not take the zoom or swipe events from our service: present touch as an Apple multitouch device (Snapintosh SnapI2CHID approach)
- Rotation of the internal display: sensor-DSP accelerometer (from iOS), sweet-rotated daemon (debounce/hysteresis),
  SweetFramebuffer 0/90/180/270 + Rotation menu, SweetHID rotates touch, off while docked
- Faster Wi-Fi: 802.11n and ac written 2026-12-28, not tested on a phone. Left out: beamforming, 160 MHz, 40 MHz at 2.4 GHz, A-MSDUs over 3895 bytes, voice and video classes (everything goes as best effort).
- **GPS**: works on the 7 Pro since 2026-11-19. 7T Pro 5G: written 2026-12-28 (relish105, `wland/gps5g.c`), to test: `ssh guac /var/local/bin/wland gps5g look`, then `gps5g 120` outdoors, then Maps. The same way can bring the
  IMEI and mobile data there.
- **Wireless CarPlay** (iOS): a CarPlay screen for the desk is there; pairing with it does nothing so far. First `scripts/ios/carplay-log.sh`. Needs iAP2 over our Bluetooth, the join of the screen's 5 GHz network when it hands
  over its credentials, CarPlay's session with our video encoder, sound and microphone. Seen in an old log: accessoryd asks Apple for a device identity certificate and gets none; whether CarPlay insists on one is not
  known. If it does, CarPlay stays out (no made-up identity).
- Charging through the dock: relish101 (2026-12-28), to test on the phone: brick into the dock while docked, with the dock's plug both ways round; brick first, then dock; brick out while docked (the picture may go for a
  moment); does the monitor stay on during the change; the current in `sysctl kern.sweet_pd`. Later: 9 V, if 15 W is not enough. iOS has no PD yet.
- Audio and Bluetooth on macOS: written 2026-12-28 (`scripts/macos/macos27-helpers-install.sh`), to test. The old copies in relish-userland/macos/{wland,bt,adsp,audio} can go once it works (dpaux and usbhost still use wland/pmem.c). Headset jack: none. HDMI/DP audio low priority (phone speaker works)
- Cellular data on macOS (no calls/SMS): boot modem + rmtfs (reuse wland QMI), QMI data call, kernel network interface
  (kext), keep-alive daemon; later a menu-bar icon. LTE first, McLaren 5G later
- Pop-up camera as a macOS webcam (reuse sweet_camhw, kext)
- VideoToolbox on Venus: hardware decode (to 4K60) / encode (~4K30): smooth video, FCP H.264/HEVC export
- Device identity: the phone's own serial (androidboot.serialno; fallback socinfo) into the device tree; model name from the
  device profile; stable UUID from the serial; keep the internal model ID Apple-compatible ("iPhone 14 Pro" from D73 is
  cosmetic, leave it)
- IPA installer (iOS): built 2026-12-28 (`relish-userland/ios/settings`: apps.m, relish-ipa.m, machosign.c), **not tested on a phone**. To test: `app-install.sh PHONE_IP`; an open-source IPA from Files and
  by sharing; update over it; both switches (relish100); an emulator with JIT; remove; does it show on the Home Screen without a respring; extensions and widgets of installed apps.
  - Apps are in /Applications (installd wants an APFS /private/var), so iOS takes them for system apps: remove them in Relish, not by holding the icon.
  - Later: icons in the lists, removing an app's data too, ideviceinstaller, IPAs from the update server.
  - More memory: no limit per app exists here (`kern.max_task_pmem` is not in the device tree). Do not set `kern.entitled_max_task_pmem`: it would bring one in. The switch is for apps that look for the entitlements.
  - JIT: write+execute without MAP_JIT, and MAP_JIT without all three rights, stay refused as on an iPhone with a debugger. Look at them only if an emulator needs them.
  - OpenGL apps: iOS's own OpenGL ES (GL on Metal, AppleMetalGLRenderer) on our Metal driver, instead of ANGLE per app (scripts/ios/angle-app.sh):
    works 2026-12-26 (relish-gpu 382 with kernel relish73): all 19 test pictures right, Balatro and Geometry Dash World without ANGLE, Cut the Rope
    has its levels. Left: the kernel scaler's turned copy takes 1.7 ms a frame, 1.1 of it the cache flush, row by row. Test: `scripts/ios/gl-test.sh PHONE_IP` compares 19 drawings with an Apple
    GPU's (`gl-reference.sh` makes those on the Mac). Then real games; the patched ones go back with `angle-app.sh ... --undo`, or `--no-angle` when they
    need the other fixes (Balatro: iCloud entitlements, and EXTRA_DYLIBS=/usr/lib/libsweet-skquiet.dylib).
    Not done: gl_FragCoord.y and dFdy are upside down in a target drawn bottom up (a game's window; offscreen is right), ES 1's glDrawTex,
    glSampleCoverage, smooth points, sample alpha to coverage, gl_VertexID of client-memory vertices drawn out of order.
  - iCloud/Game Center apps (Minecraft): cloud daemons report "no account" cleanly
  - Experiment: unencrypted iOS apps on macOS via iOSSupport
- Sileo and tweaks (iOS; idea 2026-12-28, not tried). Liter8 (github.com/Xplo8E/Liter8, MIT, iPhone 11) has Sileo and ElleKit's hooks working on 27.2.1: study it. Rootless packages only
  (`/var/jb`, iphoneos-arm64), and only tweaks with arm64 code (arm64e-only ones cannot load).
  - Have: the Procursus rootless bootstrap in `/var/jb` (SSH comes from it), and dyld accepts DYLD_INSERT_LIBRARIES (used for single services).
  - Written 2026-12-28 (`settings/relish-tweaks.m`, `tweaks.c`): install, switch, SpringBoard, safe mode. To test: does Sileo open and get root (setuid `giveMeRoot`), does a small tweak load. Left: tweaks in apps, a switch per app.
  - Was needed: Sileo and ElleKit installed; a loader that adds ElleKit to every app and SpringBoard as they start; the kernel allowing changes to loaded code (C function hooks) in processes that get
    tweaks: `kern.sweet_tweaks=1` in relish100 does that for processes started afterwards (not tried).
  - Not installed by default: the Relish app has an "Install Sileo" button (laid out, says "Not ready yet").
  - Safe mode from the first version: after a few SpringBoard crashes in a row the loader starts it without tweaks. In the Relish app: one switch for all tweaks and one per app.
  - Order: JIT switch, ElleKit in one app, SpringBoard, Sileo. Many Home Screen tweaks for older iOS versions will not work on 27.
- Local SEP features in software (keychain/Local Items, data-protection keys, LocalAuthentication): extend SweetKeyStore

### Update server and the Relish app's updates (written 2026-12-28, not tested on a phone)
`server/relish-server` and `settings/relish-update.c`, `updates.m`: boot images, driver, helpers, IPAs. Tests: `python3 server/tests/server-test.py`, `python3 ../relish-userland/ios/settings/tests/update-test.py server/relish-server`.
Left: changing the iOS version (below); building on Linux; the app itself through the server; "might work" for a new iOS version by trying the patches on it. The design:
- **Only the phone starts anything.** The server waits; it builds, downloads and checks only when a paired phone asks.
- Pairing once by QR code; the phone then trusts only that server's signature, and the server only that phone. Requests are a fixed list with fixed options, never a command to run.
- A request gives a job number; the phone asks for its progress, so it can be locked meanwhile. No server: the app says it cannot reach it.
- Boot image: the phone sends its model, installed systems (iOS, macOS, Android), versions and options (default system, -v). The server builds that, or gives the one it has. The app checks hash and
  model, writes boot_b, reads it back, asks to restart. Needs a way to write boot_b from iOS that the kernel limits to boot_b.
- iOS version: "I have 27.2, what can I have?" Answers: **supported** (tested on this model), **might work** (all patches fit, never booted), **not yet** (with the patches that do not fit: also our
  porting list). Checking a new version means downloading it: ask first. Build on the server; the phone gets only changed files, writes them to a second system volume and switches at the restart.
  Send files with owners and modes, not a disk image: Linux cannot reliably write APFS.
- GPU driver, helpers and the app itself the same way, no flashing. IPAs from a folder on the server.
- Linux: kernel and boot image build there (branch linux-test, not booted) and HFS+ roots (docs/hfs-roots.md, 2026-12-28; to test: a whole IPSW, a phone); driver and helpers still need Apple's tools, so a server on Linux
  needs them ready made. An HFS+ root goes over as a whole image.
- Order: server with driver and helpers, IPAs, boot images, iOS versions.

## GPU and memory (shared iOS/macOS)
- Unified memory, replacing the sweet_gpu.c pool (docs/gpu-memory-and-display.md):
  - 2026-12-27: relish-gpu 396 does it in the driver (imports of its own memory). When it works: give the pool's 2 GB high range to iOS
    and macOS (mkadt `--gpuum` has the layout, but must not turn on the kernel's own `sweet_gpu_um`): `--unified`, on for hotdogg's iOS in relish98, for guacamole's since 2026-12-28 (not tested); macOS after its driver has 396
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
- **GPU memory pool too small at 3x sizes (2026-12-27):** 3 GB fixed; why does backboardd hold 1.1 GB at 1125x2436, and cameracaptured 362 MB while idle? Let buffers come from ordinary memory when the pool is
  short (`sweetgpuum=1`, written, never proven).
- **Relish app (relish96, 2026-12-27), to test:** 1320x2868 (relish97: is the Pro Max artwork there, graphics memory, speed), the other sizes (scaling at odd widths: a seam in the middle of the screen?), 60 / 90 Hz, the switches, the way back from a size that
  does not work. Then: the app and `relish-settingsd` in new roots (mkios27root-mac.sh), boot options and the next OS from the app
  (the boot menu's memory block at the end of LUN 0: needs a safe way to write it from iOS).
- **System sleep (started 2026-12-27).**
  1. relish81: slower polls, no panel refresh, cores powered off when idle: work (673 -> 598 mA). relish82 works: core 0
     rests, the helpers wait for interrupts, core 0 powers off too (next kernel: `sweet_idle_cpus` 0xff by default). Not the processor, then: 579 mA with the display off. Measured:
     sound path 26 mA, memory's top speed 29 ; cx/mx at nominal 28, the panel's sleep 69: all by themselves in relish83, with PCIe1
     off on our side: to test (does the screen wake as fast, does the first sound come whole?). The SDX55 108 (Wi-Fi dies with it; its own firmware has to run for it to
     sleep: Sahara, mdm.c stage 2b). relish84: 319-328 mA, the GPU sleeps (`kern.sweet_gpu_sleep`, wakes in 11 ms since relish88, on by default from the next kernel on). The link to the SDX55 is ~80 of the 108 mA: off by itself. The SDX55's own firmware runs (`wland mdm-fw`, 2026-12-27); and stays up since relish90 (its event rings set up as OnePlus does: 15 and 10, not 2 and 0). Android talks to it (IPCR, SSCTL) 0.2 s after its start; we do not at all. It sleeps with its link in M3 and L2/L3 (relish92), by itself at every start (`wland mdm-rest`): 282 mA in a quiet minute, 2026-12-27. Then: bring the link back when it is wanted, and its channels (QMI) for cellular. The display controller rests too since relish93 (`kern.sweet_mdss`). It saves nothing measurable. Wi-Fi power save (79 mA) and the storage's link asleep (92 mA), relish95: 106 mA. To do: the storage's sleep by default in the kernel. Next: what iOS does by itself with the display off (locationd 21 % CPU, akd 9 %, in a minute at 489 mA). relish83: 375 mA. Kernel threads that still poll: the keys (25 a second with the display off; the PMIC has an interrupt).
  - **GPU at rest (after relish82):** it drops to its lowest clock (257 MHz) when idle but its power (GX) is never taken away: the request that turns it on (GMU "OOB GPU_SET")
    is left set from the boot on. With the display off: let the GMU power GX down, and up again before the first submit; and give back its memory speed vote.
  2. The processes that still wake the phone (the test lists them), and who holds off iOS's own sleep.
  3. The whole chip (state 0xC24: last-level cache off, power chips' sleep votes): wake-ups through the always-on interrupt controller (PDC 0xb220000: power key by the
     PMIC's interrupt, pin 1; touch), the wake time in the RPMh control TCS, sleep and wake votes, then XNU's own sleep (IOCPUSleepKernel; SweetCPU quiesce/halt).
  4. The panel really off (DCS sleep) instead of black, Wi-Fi's wake-up packets, raise and tap to wake from sleep.
- **Fingerprint (looked at 2026-12-27, not started).** Goodix optical sensor under the screen (device tree `goodix_fp`: interrupt GPIO 118, reset 131, power 101). It hangs on no bus
  that Android's kernel can see: its picture goes straight to a Goodix program in TrustZone, which does the matching. Needs: a client for TrustZone programs (load the phone's own from its
  firmware partition, its file storage requests), the program's commands (to be recorded on Android), a bright spot under the finger from the display, and iOS's side
  (it believes it is a Face ID phone; the match has to end in the passcode store's unlock).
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
- `devices/<codename>/STATUS.md` is the source of truth for each phone; STATUS.md lists them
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
- Out of scope: FairPlay bypass, Apple identity/attestation spoofing, server-facing SEP emulation, iOS App Store apps. Exception (Corey, 2026-12-25):
  request signatures for public data (Stocks, News, Weather, later App Store browsing) by relish-signd, under its own name, no sign-in, no
  decryption; if Apple refuses the name, stop and ask, never call it a Mac. The line for identity (Corey, 2026-12-25): what a hackintosh did
  is acceptable (a made-up ID or Mac serial, never one of a real device), faking attestation is not. So Siri's login is in (it needs no ID in the end). Mac App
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
