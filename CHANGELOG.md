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
  kernel trap, 31% of backboardd's CPU samples. iOS then ran at the counter's own 19.2 MHz. (Wrong about sound: the plug-in is fine with that, but
  Apple's audio libraries are not. Back to 24 MHz without the traps in relish65.)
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
- Video (relish29, testing): Venus stage 1 in the kernel, started by hand with `sysctl kern.sweet_venus_step`
  (1 = power and clocks on, 2 = + firmware boot through TrustZone, 3 = shut down); `sysctl kern.sweet_venus_state`
  shows what each step did. No video yet: that needs stage 2 (memory mapping and the firmware's message queues). Tested:
  power, clocks and the firmware boot through TrustZone all work (codec hardware version 0x5010002f).
- Video (relish30, testing): Venus stage 2, `sysctl kern.sweet_venus_step=4`: from scratch, an apps-SMMU context bank
  for the codec's streams mapping 4 MiB of low memory 1:1, the firmware, TrustZone's content-protection ranges, the
  HFI queues, CTRL_INIT, SYS_INIT and the firmware's version string. Step 3 shuts it down and gives the SMMU back. Tested
  (relish32): the firmware starts and answers (VIDEO.IR.1.2-00031).
- Video (relish33, testing): Venus stage 3, a first H.264 decode in the kernel, `sysctl kern.sweet_venus_step=5`
  after step 4: decodes `/var/tmp/venus-test.264` (Annex B; up to 30 pictures) in a decode session (ios-redfin's
  session sequence, MIT) with its buffers in a 48-96 MiB low-memory window mapped 1:1 in the codec's SMMU bank, and
  writes the first picture to `/var/tmp/venus-frame0.nv12`. `tools/venus/nv12-to-ppm.py` turns it into a picture.
  Tested: the hardware decodes, 30 pictures (1280x720) in 158 ms and the session closes cleanly; step 3 then
  panicked unmapping the buffer window (a permanent kernel mapping). relish34 maps it so it can be given back.
  relish34: the decoded picture is correct.
- Video (relish35, testing): the SweetVenus IOKit service and user client (ios-redfin's message layout, MIT), the path
  the VideoToolbox plug-in will use. A program opens it, sends OPEN (the codec powers up), FRAME per access unit, EOS
  and CLOSE, and receives each decoded picture (NV12) in its own buffer; closing, or the program dying, powers the
  codec down. One program at a time; H.264 only so far. `tools/venus/venus-uc-test.c`
  (`scripts/ios/venus-uc-test-build.sh`) decodes a clip through it and reports pictures, time and copy cost.
  Tested: 60 of 60 pictures of a 720p clip in 552 ms (109 fps) with the picture correct; the codec powers up in
  0.46 s and down again when the program exits.
- Video (relish36, testing): VideoToolbox H.264 decoding on Venus. ios-redfin's VideoToolbox decoder (`video/vtvenus`,
  MIT) goes in VideoToolbox's ExampleIPB decoder slot and talks to the kernel's SweetVenus (`kern.sweet_venus_kernel`);
  `scripts/ios/vtvenus-build.sh` / `vtvenus-install.sh` (`remove` turns it off). The kernel side now answers the way
  the plug-in expects: failures come back as messages (a frame too big is dropped, not the connection), the visible
  size and crop come from the stream's SPS, and a thread waiting for pictures no longer blocks the one sending frames.
  Tested: VideoToolbox picks the plug-in as its hardware H.264 decoder; the phone then went to Qualcomm crashdump
  (Venus powered up a second time in that boot).
- Video (relish37, testing): Venus stays powered after its client closes (only the session and its buffers are given
  back), so it starts once per boot; the state line counts power-ups. Tested: VideoToolbox decodes the 720p clip on
  Venus through the plug-in (mediaserverd), 60 of 60 frames, 0 errors, every frame bit-exact against ffmpeg (luma
  CRC32), 56 fps wall time including session start; no crash with one power-up.
- Video (relish38, testing): HEVC (8-bit 4:2:0) on Venus, in the kernel and the VideoToolbox plug-in (10-bit stays
  with the software decoder). Decoded pictures go straight into the app's IOSurfaces: the plug-in lends buffers of
  VideoToolbox's pool and the kernel places each picture in one (one cached copy instead of an uncached copy-out plus
  the plug-in's own copy). The codec's buffers are now sized from the firmware's requirements and may span up to three
  low-memory regions, so 4K sessions fit. Test clips (1080p/4K, H.264/HEVC, generated) with per-frame CRCs:
  `scripts/ios/venus-clips.sh`; `venus-uc-test` (HEVC, CRC check) and `vtdecode --crc`.
  Tested: 1080p H.264 and HEVC decode bit-exact (60/60 frames each, ~107 fps), copy-out 0.56 ms per 1080p picture
  (was 2.7 ms for 720p); the phone rebooted while the first 4K session was being set up.
- relish39 (testing): the previous boot's console log is kept: `sysctl kern.sweet_log_prev` shows its last 256 KiB,
  so a panic's text can be read on the phone after the reboot (no TWRP / Android pull). Venus maps only the buffers the
  CPU touches (inputs and pictures, ~220 MiB at 4K instead of ~500 MiB of whole windows). Hardware decoding is capped
  at 1440p (2560x1440 either way round) in the kernel and the plug-in (was 1080p in the plug-in); bigger video stays
  with the software decoder. Test clips: 1080p and 1440p.
  Tested: 1440p H.264 decoded (60 pictures), then a panic unmapping a buffer at the session's end (kernel pages are
  16 KiB; the buffers were 4 KiB-aligned). The phone's `sysctl` now reads large values (it had an 8 KiB buffer), and
  `scripts/ios/ksysctl-install.sh PHONE_IP` builds and installs it again.
- relish40: Venus buffers on 16 KiB kernel-page boundaries; mappings unmapped in whole pages. Tested, no panic:
  1440p H.264 and HEVC bit-exact through the kernel (78 / 71 fps); VideoToolbox H.264 1080p and 1440p bit-exact
  (60/60, 57 / 44 fps wall incl. start); HEVC MP4s through AVFoundation decode in hardware (1080p 18 fps, 1440p 11
  fps: the reader asks for BGRA, so most of that time is the 420v -> BGRA conversion, not the decode); pictures go
  into the pool's IOSurfaces (45 of 60 in the last session, the rest copied while credits were topped up).
- relish41 (testing): Venus runs at 444 MHz during a session (MMCX rail voted to TURBO first; 222 MHz idle, the PLL
  at 888 MHz; was a fixed 240 MHz); `kern.sweet_venus_mhz=222` keeps sessions at the idle clock. Hardware video
  ENCODING: H.264 and HEVC encoder sessions in the kernel (after ios-redfin, MIT; frames copied into Venus's layout,
  constant QP steered by the plug-in) and ios-redfin's VideoToolbox encoder plug-in in VideoToolbox's encoder slot
  (`/System/Library/VideoEncoders/ExampleIPB.videoencoder`), with the `vtenc_test` probe. Up to 1440p like decoding.
  Tested: decode 1440p H.264 94 fps / HEVC 88 fps (was 78 / 71), bit-exact; H.264 1080p encode in hardware, 120/120
  frames at ~153 fps, and VideoToolbox finds the encoder through the system slot on its own; HEVC 1440p encode refused
  at setup; the BGRA conversion behind AVFoundation's 11 fps is the M2Scaler stand-in on the CPU (60 ms a frame).
- relish42 (testing): the stand-in's same-size YUV -> BGRA conversion rewritten (no divides per pixel, row pointers,
  32-bit stores; same maths, same output). Encoder: properties this older firmware refuses no longer stop a session,
  HEVC gets a real level instead of 0. `kern.sweet_venus_encdump=1` writes the encoder's raw output for checking;
  `kern.sweet_venus_state` keeps earlier sessions' lines.
  Tested: HEVC 1440p encode now works (120/120 frames, ~180 fps) and H.264 1080p encode decodes back to all 120
  frames; the conversion stayed at ~68 ms (the new loop was not the one used).
- relish43 (testing): the fast same-size YUV -> BGRA loop for rectangle requests too, `kern.sweet_scaler_fast` says
  which loop ran and why one was missed. A decode right after an encode no longer fails on the encoder's late messages.
  Tested: the rectangle loop is the one used (58 of 58 frames) and a decode right after an encode works (encoded 1440p
  HEVC decodes back to 120/120 at 134 fps, 1080p H.264 to 120/120); the conversion still takes ~40 ms a frame.
- relish44 (testing): the stand-in's CPU conversions read and write through cacheable kernel views of the surfaces
  (with the caches flushed before and cleaned after) instead of write-combined ones, whose every read went to memory.
  Not tested: superseded by the hardware path below.
- Hardware scaler, step 1 (testing, no kernel change): `tools/mdp/mdpwb` (built by `scripts/ios/mdpwb-build.sh`) runs
  the display controller's writeback from userland over /dev/pmem. `mdpwb on` gives the display's SMMU stream
  (SID 0x800/0x420) a translating bank: identity for 2-4 GiB, so the running screen keeps its buffers, plus a 1 GiB
  window area for memory anywhere. It undoes itself if the bank faults or the panel stops. `mdpwb test` converts
  through VIG2 -> LM2 -> WB2 on CTL2 (XRGB copy, NV12 -> BGRA BT.709 1:1 and scaled, timings) and checks against CPU
  references; `mdpwb off` puts everything back. Register values follow ios-redfin's SweetM2Scaler (SM7250, same
  writeback block).
  Run 1: the display ran through its new bank (SMR3 -> CB23, panel refreshing), but `on` took FSR bit 10 for a fault
  and put it back; that bit reads set with no fault (ABL's CB2 too). Only the real fault bits (0xc00001fe) count now.
  Run 2: the hardware path works. The display runs through CB24 with no faults; the XRGB copy is bit-exact;
  NV12 -> BGRA is within 2 levels of the BT.709 reference at 512x256, 1080p, and 1440p -> 1080p (correct channel
  order); 1080p -> 640x360 is within 4. 1080p and 1440p -> 1080p take 6.0 ms each (165 fps, against ~40 ms on the
  CPU), the thumbnail 0.68 ms. The 1440p 1:1 case was not run: the tool's 16 MB contiguous test buffer could not be
  allocated (a limit of the test, not of the hardware).
- relish45 (testing): the hardware scaler in the kernel (bsd/dev/sweet_mdpwb.c). At the first scaler request the
  display's SMMU stream gets its own translating bank, as `mdpwb on` did, and each request maps both surfaces' pages
  (4 KiB) into its 1 GiB window. YUV 4:2:0 ('420v'/'420f') -> BGRA/RGBA requests, whole-surface and rectangle, go
  through VIG2 -> LM2 -> WB2 (BT.709 for HD video range, BT.601 for SD and full range); other formats, odd
  rectangles, more than 4x down or wider than 2560 go to the GPU/CPU paths as before. After 4 failures in a row it
  switches itself off. `kern.sweet_mdpwb` has its state and counters, `kern.sweet_mdpwb_on` / boot-arg
  `sweetmdpwb=0` turn it off.
  Tested: AVFoundation's BGRA reads now go through the writeback: 1440p HEVC 32.8 fps (15.8 with the CPU stand-in),
  1080p H.264 65 fps; 117 frames, no failures or SMMU faults, 9.1 ms average in hardware (max 11.7 ms, 1440p).
  The hardware time is the MDP core clock: one pixel per clock at 345 MHz (dispcc PLL0 / 4).
- relish46 (testing): YouTube was black: backboardd scales each decoded frame (854x480 or 1280x720 '420v') into the
  828x466 '420v' surface it shows through the scaler, and the rectangle policy refused every backboardd request
  (3497 in one session). The writeback now also writes YUV 4:2:0 through CDM0 (YUV -> YUV keeping the source's
  matrix, and 32-bit -> YUV, register values from ios-redfin), and backboardd's requests (whole surfaces or rectangles) are taken
  when the writeback does them (refused as before when it can't; no CPU guess). `kern.sweet_mdpwb` counts YUV-out
  and RGB-in frames.
  Tested: YouTube's frames go through the writeback (1386 frames, 1325 written as YUV, 3.1 ms average, no failures);
  refusals fell from 3497 to 144, all chronod (widgets) 'xf20' -> 'xf20' thumbnails.
- relish47 (testing): 10-bit 4:2:0 ('x420' video range, 'xf20' full range; P010 layout). The writeback reads it
  (ios-redfin's format value) and writes it (Linux dpu_hw_wb.c: MSB-aligned, DX at bit 21, CDM 10-bit output); the
  first 8 10-bit outputs are checked (low 6 bits of every sample zero, values following the source) and a failure
  sends 10-bit output to the CPU from then on. The CPU path gained a 10-bit -> 10-bit copy as the fallback, so
  widget thumbnails are no longer refused. 10-bit pictures use BT.2020.
  Also: YouTube and screen recording work (relish46). Landscape video came out squished and upright: backboardd
  asks for each frame turned 90 degrees (the panel is portrait), and the pipes cannot turn on DPU 5. Turned YUV 4:2:0
  requests are now turned and scaled on the CPU (nearest, cached views), direction from kern.sweet_scaler_rot as the
  turned 32-bit copies (1 clockwise). Turned requests and backboardd requests with unusual +020/+024 values are
  logged (SWEET SCALER TURN) to decode those fields.
  Tested: the first four 10-bit frames (chronod 'xf20' 56x56 -> 128x64) timed out on the writeback and its
  4-in-a-row rule switched the whole writeback off, so backboardd's requests were refused again.
- relish48 (testing): 10-bit output stays on the CPU (Linux's WB P010 value hangs the writeback here); 10-bit input
  (ios-redfin's value) stays on the writeback until a 10-bit frame fails, and a 10-bit failure only stops 10-bit:
  the 4-in-a-row switch-off counts 8-bit frames alone. Failure messages name P010 frames.
  Tested: 660 writeback frames, no failures; 8 refusals left (backboardd '420f' into rows 1..1789: odd for 4:2:0).
  Landscape video turned but upside down; the turned requests carry +020 = 0x3007 (upright: 0x3000).
- relish49 (testing): the request's transform is used: +020 low 3 bits, bit 2 = turn 90 degrees clockwise, then
  bit 0 / bit 1 mirror left-right / top-bottom (7 = counter-clockwise). 4:2:0 rectangles on odd rows or columns are
  widened to even edges for the writeback. Every distinct kind of scaler request is logged once with the path taken
  (SWEET SCALER KIND), for the lock screen clock's lines.
  Tested: both landscape transforms seen (+020 low bits 4 and 7); 3 refusals left, all backboardd BGRA 828x1792 ->
  414x896 (a half-size screen picture, likely the backdrop the lock screen clock's glass samples).
- relish50 (testing): backboardd's 32-bit -> 32-bit requests go to the writeback (alpha written ff: screen pictures);
  the older turned 32-bit path (backboardd's landscape screen copies) turns the other way for transform 7 (it always
  turned by kern.sweet_scaler_rot); kern.sweet_scaler_kinds keeps the request kinds (dmesg had rotated them out).
- relish51 (testing): scaler copies of 512x512 or less no longer use the GPU's 2D engine (one waited 5 s for its fence
  and timed out in relish50, long enough for the GPU to be reset under the screen; cause of the stuck job still open);
  32-bit pictures made more than 2x smaller are averaged instead of picking single pixels (the lock screen
  poster's 828x1792 -> 207x448, a candidate for the clock's lines).
  `kern.sweet_gpu_stuck` keeps the last 24 waits for the GPU over 250 ms (who waited, whose job was in the way) and the
  number of GPU resets; relish50's log lines about the 5 s one had rotated out of dmesg.
  `kern.sweet_touch_lag` times each finger down and up until the next frame and until the panel flip (median, 90%,
  worst, the last 64), for the keyboard lag (a few ms to 1 s a key).
- iOS keyboard lag (open). Measured on relish51 (Notes, 211 taps): finger down to the panel 29 ms median, 59 ms at 90%,
  79 ms worst; up 20 / 47 / 111 ms; the display part is 1-4 ms. Notes' main thread was busy 37% of the recording, once
  ~1.5 s without a break (keys queued up), and once waited ~150 ms for autocorrect; ~110 short RunningBoard calls. `scripts/ios/keyboard-lag.sh PHONE_IP`
  records it. Not the dictation-status loop OneiOS found, not the GPU.
  Every core on its top row (`kern.sweet_cpufreq_gov=0`, no recorder running): down 12 / 36 / 75 ms, up 15 / 42 / 74 ms.
- relish52: down 10 / 20 / 144 ms, up 10 / 31 / 126 ms (while the boot log was still recording);
  relish53, no boot log: down 10 / 55 / 126 ms, up 21 / 53 / 73 ms. So the usual key is ~3x faster, the slow ones (32
  touches a run, they vary a lot) are not reliably better; open. The touch boost puts every CPU domain on its top row (`kern.sweet_boost_all`, default 1). slpid
  (sensors) looks every ~20 ms once streaming instead of every 1-3 ms (it took 20% of a core); not installed yet.
- Video as a hardware layer, step 1 (testing, no kernel change): `tools/mdp/mdplayer` shows a test video on the display
  controller's free pipe (VIG3), over and under the interface, at 345 and 460 MHz, and puts everything back.
  Tested: glitches at 345 MHz, clean over and under the interface at 460 MHz, 89.5 Hz throughout.
- relish56 (iOS, tested): video is a hardware display layer. iOS already hands decoded video over as a layer of its own;
  the kernel converted, scaled and blended it on the CPU, every pixel of every frame. Now the display controller scans
  the '420v'/'420f' surface out itself (VIG3: colour conversion and scaling) under the interface, which it blends by
  its alpha; both change with the same page flip. The MDP clock is 460 MHz while a video layer is up, 345 otherwise.
  Anything the pipe does not take goes to the CPU path as before. `kern.sweet_fb_video` shows state, counters and why a
  frame went to the CPU; `kern.sweet_fb_video_hw=0` turns it off. Venus and the display now share one MMCX rail vote
  (Venus dropped the rail below what the display needs after each session).
  Tested: YouTube, portrait and landscape: right colours, slight stutter at times. 3460 frames in hardware, none on the CPU,
  no display underruns, no SMMU faults.
- relish57 (iOS, tested: looks right, no tearing): sharper video. backboardd scales each decoded picture into a surface as wide as the UI's logical
  screen (828 pixels) and shows that; the display then scaled it up again to 1440. The kernel now remembers which picture a
  copy came from and the display scans the picture itself (held until it has left the screen). Landscape: the display's
  pipes cannot turn, so the CPU turns the picture once at its own size (8x8 blocks, `SweetTurn.h`, instead of pixel by
  pixel), and the display writeback makes backboardd's copy from it. Small players (over 2x down) still use the copy.
  `kern.sweet_fb_video` counts the pictures shown at full size and times the turn; `kern.sweet_fb_video_full=0` is off.
  First run (YouTube, 480p and 1080p, portrait, landscape one way, mini player): all 4217 frames from the full picture, none
  on the CPU path, no underruns, no SMMU faults; a 1080p turn takes 2.0 ms on average (once 15.9).
- GPU driver (365, testing): less waiting on the compositor's own thread, found with the slow-frame recorder: no kernel
  wake after most texture creations, no wait for command buffers it ends in the middle of a frame, no symbol lookups.
  First run (1224-072944 against 1224-071450, 30 s each, not the same actions): compositor-late frames 70 -> 43 (2.8 -> 1.9 s),
  texture wake-ups 44 -> 0 samples, mid-frame waits 46 -> 16, symbol lookups 4 -> 0.
- GPU driver (367, works): locking with a video playing broke the lock screen into blocks. The Now Playing player's blurred
  background runs eight compute steps, each reading the one before's picture, and the driver never made the GPU wait between
  steps: reading a compressed picture still being written hung the GPU, and each reset dropped the other apps' drawing.
  Every compute step now waits for the ones before it. Found with `scripts/ios/player-capture.sh` (captures the player's GPU
  work) and `scripts/ios/player-replay.sh` (replays it with the driver's switches, counting hangs): the replayed
  frame hung within 3 frames before, 14 runs of 60 frames without a GPU reset after.
- GPU driver (369): iOS's own frame goes straight to main memory again. 368 had let it use the GPU's tile memory, on the guess
  that a wrong guard kept it out; measured in Control Center (`scripts/ios/control-center.sh IP`) that cost 30 to 56% more GPU
  time. The same recording puts Control Center at 7.5 ms of GPU a frame (15.2 at the 95th percentile; 11.1 is the 90 Hz budget).
- OnePlus 7 Pro (guacamole) in the Relish build (relish67: iOS boots): `build.sh -device guacamole`, with an iOS root on its own partition
  (`IOS_ROOT=partition`) and its own `local.guacamole.conf`; its device tree comes out identical to the last image that ran on it.
  The kernel tells the phones apart (`bsd/dev/sweet_board.h`, `sysctl kern.sweet_board`): the video decoder's and the sensor
  processor's memory were the 7T Pro 5G's addresses, which on the 7 Pro lie in the running modem's memory.
  `relish-device-guacamole/ios/guacamole-setup.sh IP` installs the rest (to test): sensors with the phone's own calibration, hardware
  video, raise and tap to wake, Wi-Fi, sound clock, GPU driver. macOS from its own partition builds too (`MACOS_ROOT=partition`, to test).
- OnePlus 7 Pro on relish68: the sensors, hardware video, raise and tap to wake, and the GPU driver work as on the 7T Pro 5G. Rotation
  works too: its older root had no `/var/local/NativeAdrenoMetal.rotation` / `sweet-rotate-ccw`; the setup now makes them.
- wland (to test): every phone has its own Wi-Fi address, made from its chip's serial number (`wland/wifimac.h`). All had the same one, so
  two phones on one network got the same IP address. `/var/local/wifi-mac` overrides it. The Bluetooth address differs per model.
- OnePlus 7T Pro without 5G (hotdog): first support files, on the 7 Pro's settings; not tested, looking for a tester.
- relish58 (works): slow-frame recorder (`bsd/dev/sweet_hitch.c`, `sysctl kern.sweet_hitch`, off by default). While on, every
  thread switch and wakeup goes into a ring per CPU; when a frame comes 25 ms or more after the one before, the kernel works
  out what ran, what waited for a CPU, a lock or a message, and who woke it, with the stacks of SpringBoard, backboardd and
  the busiest app taken while the frame was late. `scripts/ios/hitch.sh IP [SECONDS]` records a session and names the causes.
- iOS home screen (sbkeep, works): the widget page no longer counts every grid cell and lays out again on each scroll step
  (our own hook caused that), and its widgets stay built when it is swiped away; the home pages stay built behind an app
  instead of being emptied and rebuilt; the App Library's icons stay built. In the 1224-072944 recording the widget page cost
  412 ms of late frames and the home pages 1171 ms; in the first run with it (1224-074451) frames with that code on the stack fell
  to 127 and 142 ms, the App Library from 495 to 145 ms (not the same actions). `scripts/ios/sbkeep-install.sh IP` works from this repo layout again.
- wland (works, 2026-12-24: Wi-Fi 11 s after the lock screen, about 2 minutes before): Wi-Fi sooner after a boot. Of the 40 s from wland's start to the radio, 15 went into handing the modem the
  3.8 MB WLAN firmware (a 20 ms nap for each of 378 pieces) and 11.5 into the SDX55's 4 s of waits, stretched by the busy boot. It
  polls at 1 ms while an answer is due and runs at a fixed priority until the radio is up (`ios/wland/bootprio.h`).
- Video in Safari, relish66 (works, 2026-12-24): YouTube in Safari stayed black. WebKit gives the hardware decoder one frame and waits for its
  picture before the next; Venus returned pictures in display order and held them back for more frames, so both waited until
  leaving the page flushed the decoder (seen in the log of 2026-12-24 09:42: 52 s to the first picture). The kernel now asks the
  firmware for decode order, each picture at once, as Apple's decoders do. `kern.sweet_venus_order=0` brings display order back
  for the CRC test clips (`venus-uc-test`, `vtdecode --crc`), whose references are in that order.
- Clock and sound on iOS, relish65 + `scripts/ios/tb24-install.sh` (works, 2026-12-24): 24 MHz again, without the kernel traps. iOS ran at
  19.2 MHz from relish22 to relish64; Apple's audio libraries assume 24 MHz in ~90 places, so audio cycles ran 25% slow, with
  cut-outs. The patched `mach_absolute_time` scales the counter by 5/4 itself when commpage byte 0x97 says so.
  Code that reads the counter inline (JavaScriptCore) divides by its frequency register, so it gets both raw, without a trap. Any mix of old and new kernel and cache keeps correct time. `scripts/ios/audio-check.sh IP` measures the rate.
  macOS uses 24 MHz already; the same patch fits its cache file `.01` (not installed there yet).
- Kernel, relish64 (works, 2026-12-24: Wi-Fi 11 s after the lock screen): a finished power-rail vote (RPMh) no longer counts as timed out. The driver took "done" only if it had
  seen the hardware busy first; a thread paused for microseconds after the trigger missed that, waited 100 ms, reported a
  timeout and then refused every later vote until a reboot. On 2026-12-24 slpid's `mx.lvl` vote timed out, after which wland
  (`ldoa1`, no Wi-Fi) and adspd (`cx.lvl`, no sound) were refused for the whole boot. Now 1 ms after the trigger "idle, all complete" is
  enough, a real timeout costs one of the two command sets instead of all votes and that set is taken back when it finishes,
  and a second caller waits its turn instead of getting EBUSY. `sysctl kern.sweet_rpmh_diag` counts all of it (`unseen-start` = votes
  that the old kernel would have called timeouts).
- slpid (to test): starts the sensor DSP when the radio is up, not before. The first relish63 boot ended in Qualcomm crashdump
  about when slpid claimed its SMMU stream registers and context bank, with wland on its SDX55 step beside it; both search for a
  free pair and then write it, so two at once can take the same (not proven for that boot). `ios/wland/smmulock.h` allows one
  claim at a time. wland waits for nobody now,
  and `ios/wland/dsplock.h` is between adspd and slpid only.
- relish62 + slpid (works, 2026-12-24): raise to wake. iOS leaves the gesture to Apple's sensor coprocessor and takes a "detected" report
  from the service at FF0C/3; slpid now finds it itself (`ios/adsp/raise.h`, tested by `raise-test.c`): display off
  (`kern.sweet_display_off`, new), brought into the viewing pose from another one and held still, nothing over the proximity
  sensor.
- Tap to wake (works with relish63, 2026-12-24; relish62 alone was not enough): with the backlight off backboardd ignores all touches except
  those whose event mask has the Tap bit, which Apple's touch controller sets; the kernel sets it now on a single finger that
  comes down with the display off and nothing over the proximity sensor. Also, iOS asks the touch controller's device tree node whether it can; `scripts/ios/tapwake.sh IP` answers yes
  (`DeviceSupportsTapToWake`). The touch driver never stopped reading with the display off. `--log` records both wakes.
- relish61 (works, 2026-12-24): Compass. iOS says the phone has a compass only when a service has the property `name = compass`, as Apple's
  sensor coprocessor does; ours now has it (`SweetHID.cpp`, slot 8). `scripts/ios/motion-pull.sh IP` records why Compass or the
  parallax does nothing.
- relish61 + slpid (works, 2026-12-24: Compass and the wallpaper's parallax), from that script's first recording:
  - Lock screen parallax: it reads a third device-motion service (FF0C/26, "6AxisAlwaysOnSPU"), where we sent plain samples;
    CoreMotion refused each one ("Bad device motion report"). It gets the six-axis report now.
  - Compass: no heading was ever sent, because the calibration wanted the phone seen from every side. An ordinary turn or
    wave is enough for a first heading now (`fusion.h`, `fus_soft`), and it gets better from there.
  - The sensors ran at 100 Hz all the time: probably the services' default interval of 10 ms, which counts as somebody asking.
    Now 50 ms; `sysctl kern.sweet_hid_motion_asked` lists slot:interval.
  - Start: relish60's early start works (sensor DSP up before the modem, Wi-Fi fine), but the DSP then read its registry through
    us for 28 s, a wait of a millisecond or more per call. slpid no longer waits between calls: 8 s (sensors 101.8 s after the kernel start, DSP at 93.8).
- relish60 + slpid (Level in Measure works; Compass and parallax do not): Level, Compass and game motion. iOS 27.2 on this model does not compute device motion itself: it
  takes finished six- and nine-axis reports from Apple's sensor coprocessor, which nothing sent. slpid now makes them from the
  accelerometer, gyro and magnetometer (`ios/adsp/fusion.h`, tested by `fusion-test.c`), calibrates the compass while the
  phone is moved about (kept in `/var/local/sensors-mag.cal`), and samples at 50 or 100 Hz while an app asks, 20 Hz otherwise.
  The gyro is also where CoreMotion opens it (page FF00 usage 9, degrees a second).
- slpid (testing): the sensors start with the phone. Each is turned on as soon as the DSP names it (one that never came held back
  all of them for 4 minutes), and the DSP starts in the first seconds of the boot, before the modem, instead of 15 s after
  Wi-Fi. Two early starts in a row without sensors and Wi-Fi, and it goes back to waiting (`/var/local/slpid.early`).
  `scripts/ios/slpid-install.sh IP`, then `--log` for the times.
- relish59 (testing): audiomxd's crash. The kernel offered the accelerometer a second time at page FF0C usage 3, which is iOS
  27.2's wake-gesture service: CoreMotion could not decode the samples, logged each one, then acted on a gesture made from
  uninitialized memory and aborted (5 crash reports of 5, the same address); every restart compiled the audio models again (2.6 s of CPU).
  Four services at such wrong usages stay registered and send nothing (`kern.sweet_hid_motion_mute`, a bit per slot).
- relish59 (testing): the slow-frame recorder also writes free memory, kernel threads' names, and what the main and the
  drawing thread are blocked on in the kernel, for the 1 s freeze of 1224-074451.
- `scripts/ios/health-pull.sh IP`: today's crash and memory reports and the memory and storage counters, from the running phone.
- `scripts/ios/panel-hz.sh IP 60|90` (tested, 59.75 / 89.46 Hz): the panel at 60 or 90 Hz without a reboot, and frame counts while you use it.
- iOS "cannot unlock, resprings, then reboots" on some boots: the root volume was full. `scripts/ios/disk-space.sh` reports
  what fills it and clears old logs, replaced GPU drivers (53 MB each, one kept per install until now; the installers
  now keep only the last) and our test files; `scripts/ios/boot-fail-pull.sh` fetches a failed boot's logs.
- iOS lock screen clock lines, fixed in relish54 (tested: the digits are clean): the clock digits' distance map is a 10-bit surface ('l10r') that the
  kernel relabelled 'BGRA'. SpringBoard drew it as 10-bit, backboardd read it as 8-bit: one-pixel lines 4 px apart, with
  every GPU driver. iOS now keeps 'l10r' (`kern.sweet_surface_l10r`, default 1; iokit/Kernel/arm/SweetSurface.cpp).
  From relish56 (testing): the same on macOS, except screen-sized surfaces of WindowServer's own (the display code is 8-bit).
- iOS Wi-Fi dropped 60 s after every automatic join, fixed in relish53 (joined at 27 s, no leave after it): the kernel refused Apple80211 request 564
  (FILTER_MONITOR_EVENTS), so wifid stopped setting itself up before it began listening for en0's address, took en0 for
  "not routable" and left. The request is now accepted (bsd/dev/redwood_apple80211.c); all events are still posted.
- macOS app launches (relish27): every app waited ~7.6 s at start. AppKit asks MobileGestalt for the hardware
  accent colour, MobileGestalt waits for the syscfg service AppleDiagnosticDataAccessReadOnly, which the port never
  had, and only went on at its timeout (found with DTrace). The kernel now publishes a stand-in for it that answers
  every syscfg key as absent, so the wait ends at once (iokit/Kernel/arm/SweetSysCfg.cpp). macOS only (relish28): on iOS the
  lock screen looped on unlock with it.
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
