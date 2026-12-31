# Project Relish: to do

Updated 2026-12-28. Phone notes and this file are the same list; this file wins. What was found and measured on the way is in [docs/history.md](docs/history.md) ("history" below), what changed in CHANGELOG.md.
Order: to test, bugs, features, later ideas; in each, iOS before macOS, then what both share. "Step N" is a step of `relish-gpu/TONIGHT.md`. "Built" means it has not run on a phone. **not sure**: the files do not say whether it is done.
IP = the phone.

## To test

### iOS
- **Driver 442** (built 2026-12-30, not installed): not urgent, the glass is fine on iOS as it is (the owner, 12-30). The same fix as on macOS (`patches/mesa/0056`); it comes along with the next driver for iOS.
- **Driver: less CPU time for everything that draws** (`../PROMPT-DRIVER.md`, 2026-12-29). Control Center is still rough (82.6 %), the GPU is busy in 17 % of the samples there and our driver is on the stack in 48 % of the render thread's busy ones. General work, nothing aimed at Control Center alone.
- **Steady 90 Hz (`../PROMPT-SMOOTH-90HZ.md`)**: the owner, 2026-12-29 08:41: "home screen stutter seems completely gone". Works on the phone since 08:40 with relish114, driver 433 and sbkeep 10 to 12, also after a full restart. The first session ended at 07:17: a probe in sbkeep crashed SpringBoard at every start (two crash reports, "PROBE on" in gl.log)
  and iOS no longer came up. Got back with the boot option "Home Screen without sbkeep". "No Metal" on that boot was the driver's crash guard after boots that were cut short; no backboardd crash report.
  - **98 % cannot be reached on `pages` with the score as it is**: 1.2 to 1.5 of the misses a swipe are no hitches. The Clock icon on page 1 moves its hand every 8 refreshes, and its idle frames count when the page already stands (0.6 to 1.0 a swipe, "back to page 1 from 2"); an idle frame just
    after the finger comes down makes the wait for the first movement count (0.5). Without both: pages 96.4 to 96.9 % before, 97.7 at best; widgets 95.4, now 97.8 (`build/native/smooth/real.py`). The owner decides whether the score leaves them out.
  - Next for pages: idle buffers live 12 s, so the first swipe after a pause makes them anew (195 ms in the bad run of 433): 60 s for backboardd, still 512 MB at most. The App Library's first frame (1.8 misses, always): its appearance after the page stands, including the last call, not only the steps.
  - Next for Control Center: two status bars made anew at each opening (40 ms), the keyboard asked again when its window becomes key (10 ms), changed traits through the whole view tree (80 ms; which trait is what the probe is for); then every second frame is lost while it slides, most of it
    `CCUIOverlayStatusBarPresentationProvider _updateForScrollPositionChange`.
  - Look at with the eye: widgets are current after a swipe and take taps; nothing blank or old; no flicker with driver 433 in Control Center, the app switcher and Safari; memory after an hour (`mem-look.sh`).
- **Wi-Fi joins fall back to 802.11a** (2026-12-29, `wifi-events.log`): every join with 802.11ac at 80 MHz ends with "refused, reason 8 (station is leaving)", then 802.11a works, 54 Mbit/s at most. Seen at each of the last joins; worked with ac the evening before. Next: the lines before it in `wland.log`.
- **relish112, played swipes** (2026-12-29): `swipe-test.sh IP` for pages, widgets and cc: do the swipes land where they should (page 1, widget page, page 2, App Library)? The first scores are the base for all further work on a steady 90 Hz (`../PROMPT-SMOOTH-90HZ.md`).
- **Widgets stay made** (sbkeep, 2026-12-29): to the widget page and back with `hitch.sh IP 30 16`: no 100-135 ms frames with _createViewControllerForWidgetIfNecessary any more (1229-052339 had ten). Look for: a widget that stays blank or old, widgets that do not take taps, a stack that does not turn, adding and removing a widget, memory after a while (`mem-look.sh`).
- **relish111** (2026-12-29): page swipes with `hitch.sh IP 30 16` against 1229-052339 (128 short late frames, 26 of them only waiting for the panel): those should be gone; `kern.sweet_fb_promise_stats` should say 3 panel buffers. Also look at: video in an app (its layer still uses the two-buffer way), the display off and on, a respring, tearing or old frames flashing up. Next for a steady 90 Hz: SpringBoard's main thread and WidgetRenderer in the same frame, Core Animation's kernel calls for each surface (IOSurfaceQueryTransactionList, 6 % of the render thread), buffers made on that thread.
- **Driver 432 and relish109** (2026-12-29): swipe between widgets, page 1, page 2 and App Library: smoother, no flicker anywhere (Control Center, app switcher, turning, video, a screenshot, a screen recording)? `sysctl kern.sweet_fb_promise_stats`: "held" is many, "shown without" stays 0.
- **Memory in no process** (2026-12-29): 3 to 5 GB of anonymous memory that no process is charged for, 14 minutes after a start; a respring gives it back. Next: `mem-look.sh IP` after a few minutes of use (memwho -m names the process and the sizes). Not what the page swipes stutter from: no difference by feel after a respring.
- **Installing or moving an app has iOS read every app and framework, often twice** (installd, over a minute of one core each): relish-ipa.m tell_ios_user. Next: register the one app (MILaunchServicesDatabaseGatherer entryForBundle:..., then LSApplicationWorkspace registerContainerizedApplicationWithInfoDictionaries:...).
- **Driver 431 and relish108** (2026-12-29): Dune loads and plays; other games with much loading; App Library, Photos and Safari look as before (copies share a batch now).
- **relish107 and driver 424**: built, never run. Next: `relish-gpu/TONIGHT.md` from top to bottom (one flash, two reboots, one macOS restart).
- **Driver 402 to 424** (steps 1, 3, 4): metal2vulkan and Turnip are out (402 to 405), argument buffers and other missing Metal functions, less CPU time a draw (406 to 421), wrong results fixed (422 to 424).
  - Look at: camera photos; shadows in games (403); custom effects; the camera's third odd kernel (its argument buffer can be filled by nobody, its dispatches fail, before 404 as well); two others shuffle within SIMD groups, and how the Adreno numbers the lanes is a guess.
  - Compare 401 with 424 by `hitch.sh` and `app-slow.sh`. After a day: look for "pipeline refused" in the driver's log.
  - Fetch `/var/local/relish-shader-cache/air-recipes/bc` once: 1,051 of the recorded kernels cannot be compiled offline without it.
- **Tessellation** (416): nothing on the phone is known to use it. Next: a SceneKit or game scene with it; look for holes, inside-out surfaces, wrong shapes.
- **Glass over video** (2026-12-29, relish116): a minor flicker reported with driver 441. Look at with relish116: Control Center and the player's own buttons over a playing video, portrait and landscape; a paused video; Photos; Safari. If it still flickers:
  does the picture switch between the display's video layer and the GPU (`sysctl kern.sweet_fb_video`, before and after)?
- **Minecraft and other games** (2026-12-29): Minecraft 24 -> 66-73 frames a second with drivers 437 to 440 and relish115; with 441 all the owner's games seem to work and heat seems ok. Left: Balatro (OpenGL) on 441; battery over a longer time; frame times of the other games (`app-slow.sh`) if one feels slow.
- **Subway Surfers did not end when asked** (2026-12-29 09:10, driver 436): Unity's thread waited in our waitUntilCompleted for work that never came back (crash/1229-0951). **Safari** was ended three times for not answering, 09:01-09:02: its main thread waited for another process. AegirPoster (astronomy wallpaper) aborts: `-[CAMetalLayer setPixelFormat:]` refuses a format (our device says it has fewer).
  Then the kernel: an app's own low priorities are no background work either (the server thread stays on the A55s); the render thread on the prime core.
- **Fast Wi-Fi, 802.11n and ac** (step 10), with the private address, the phone's own address and the 2.4 or 5 GHz choice in Settings.
- **Screen recording** (step 11): `kern.sweet_capture`. If it is still slow, look at the picture's size (over 2560x1440 the encoder refuses) and at vtvenc's 12 frames in flight.
- MTLAssetUpgraderD aborts after an app with precompiled Metal shaders is installed: the driver's device answers nothing to `targetDeviceArchitecture`. Harmless: it only makes shaders for Apple's GPUs anew.
- **GPS on the 7T Pro 5G** (step 12, `wland/gps5g.c`): `wland gps5g look`, `gps5g 120` outdoors or at a window, then Maps. Works on the 7 Pro since 2026-11-19. The same way can bring the IMEI and mobile data there.
- **HEIC pictures** (step 9b, `video/heic`, `heic-install.sh`): App Store icons, a photo from an iPhone, one with alpha; a page of many; does video play as before.
- **Logs and free space** (step 13b, `relish-clean`): the Storage part of the Relish app, the warning on the screen, and after a day the size of iOS's log store.
- **Wi-Fi with slow or broadcast-only DHCP** (step 10): "no answer with 802.11n/ac" should no longer be in `wifi-events.log` for a network that works.
- **IPA installer**: installing an open-source app and opening it works (Delta, 2026-12-29). Left to test (step 13, `relish-userland/ios/settings`: apps.m, relish-ipa.m, machosign.c; `app-install.sh PHONE_IP`): an open-source IPA from Files and by sharing; an update over it; both switches; an emulator with JIT; remove; does it show on
  the Home Screen without a respring; extensions and widgets of installed apps.
- **Boot image and updates from the app** (steps 14, 15; `server/relish-server`, `settings/relish-update.c`, `updates.m`): is `/dev/sweetbootb` really boot_b, then helpers, driver, and a boot image last. Its tests on the Mac: `python3 server/tests/server-test.py`,
  `python3 ../relish-userland/ios/settings/tests/update-test.py server/relish-server`. Rules of the design: history, "Update server".
- **Sileo and tweaks** (step 16; `settings/relish-tweaks.m`, `tweaks.c`): does Sileo open and get root (setuid `giveMeRoot`), does a small tweak load, does safe mode catch a bad one (`kern.sweet_tweaks=1`, never tried).
- **Relish app** (relish96): the sizes work (1179x2556, 1320x2868). Left to look at: the Pro Max artwork at 1320x2868, a seam in the middle of the screen at odd widths, 60 / 90 Hz, the switches, the way back from a size that does not work (**not sure** which of these were looked at).
- **Sleep with the display off** (relish83 and later; 106 mA): does the screen wake as fast, does the first sound come whole (measured: panel about 40 ms, sound 121 ms; **not sure** if judged by eye and ear); less from iOS's motion requests (`sleep-test.sh`).
- **Main camera's focus on the 7T Pro 5G** (relish69 moves the real motor, LC898217XC; relish80 uses the focus pixels), by eye: tap, hold, by itself. Good: focuses of 10 to 25 frames, and the log's "usually N off" under 6 (then the fine check is left out). Learned values: `/var/tmp/sweetcam.pd`.
- **Zoom in Camera**: 0.5x, 1x and 3x change lenses. Left: how long the picture stands still at each change ("still running" in the kernel's lines: the stabilizer stays on since relish79), how well the views line up (ULTRA_ZOOM 1.63, TELE_ZOOM 2.19),
  photos at each, both lenses as cameras of their own in other apps.
- **Sensors**: gyro in games; the start after the radio by itself, sooner (`slpid-install.sh IP --log`; sensors were on 102 s after the kernel start on relish61); wakes in a pocket from tap to wake (`tapwake.sh IP`).
- **audiomxd's crash**, fixed in relish59: rotation, and no new audiomxd report in `health-pull.sh` (**not sure** if checked since).
- **Weather widget**: does it show real data (needs relish-signd)? By eye.
- **OnePlus 7 Pro (guacamole)**: runs relish130, driver 442 and release package 1.0 (2026-12-31: unified memory, Wi-Fi with its own address, sound, Bluetooth, the Relish app, sbkeep). Left: camera, flashlight, microphone, signd
  (`scripts/ios/*-install.sh`); an APFS root. **Release 1.0 on the 7T Pro 5G**: not tried; look if someone opens an issue. 17 compute shaders are refused (`kernelRec709Downsample...`, `stfGainAdjustedAccumulation`, `artifactNetworkPreprocess`).
- **HFS+ iOS root made on Linux** (docs/hfs-roots.md): a whole IPSW, then a phone.

### macOS
- **GPU resets on macOS** (Maps twice with relish123; ControlCenter once with relish124 and driver 442, 12-30 07:57:02 phone time, 725 s after the start, about when test sounds played): the screen stayed whole, only the bad job was dropped. The address was 0x16e30e76f793 (FSR 0x400, FSYNR0 0x70c5b): never an address of ours, so
  **not** memory given back too early but a value nobody set (research/gpu/reset-1230). ControlCenter draws with SwiftUI's shaders (uber, accumulator_color, path_exterior, mask_accumulate, spill) and leaves textures 0, 1 and 3 unbound. **Not** the unbound textures: 960 draws reading one gave black and no reset (build/native/unbound).
  Next: the kernel should keep which part of the GPU asked (the SMMU's FSYNR1 / CBFRSYNRA) and the job's last state beside the address; then `uber_vertex`/`uber_fragment`, where both sides of a `select` between two buffers are read, also the one left unbound.
- **Killing WindowServer on macOS leaves a blank screen with a cursor** (12-30): the login window does not come back; a reboot helps. Not looked into.
- **Glass on macOS**: fixed with driver 442 (12-30, 41 of 41 redraws). By eye only: menus, the Dock while windows move under it, windows such as the shutdown question.
- **The monitor beside the phone's screen** (relish123, works at 3840x1080 at 120 Hz): not tried: 60 Hz there, 2560x1440 at 120, mirroring, `relish-screens phone off` and on again after unplugging, the pointer from one to the other. Then faster: both screens are drawn by the CPU (7 ms a frame on the monitor); the GPU's copies need the monitor's second buffer mapped for it (`sweet_fbdp.own`).
- **Maps on macOS**: Core Image does not find functions in the driver (`_maskedVariableBlur`, `_linearGradient`, `_lanczosUpH/V`, `_blendWithMask`, `_betterDown2`), as iconservicesagent. What is missing in the picture: not seen yet. **Photos** did not end when macOS restarted (12-30, driver 441).
- **Speed on macOS, measuring**: `kern.sweet_touch_play` moves only the pointer there, a swipe does not take hold of a window. Next: a played press-and-drag, or measure while the owner drags; `kern.sweet_profile="WindowServer 7"` works.
- **Without Bluetooth's daemon coreaudiod asks for it without end** (2026-12-30: 280000 log lines in 7 minutes, `com.apple.BTAudioHALPlugin.xpc`): costs CPU and log. Next: leave out the Bluetooth sound plug-in when the daemon is off (`sweet-bt` does it with the daemon). On 12-30 at 08:00 with bluetoothd running: none in 5 minutes.
- **Sound from the speaker on macOS**: fixed 12-30 (`audio-stop-fix.c`). By ear only: does the end of a sound come whole, music over several minutes, the volume keys. The driver says at its start that the volume could not be given to the kernel ("No such process"): not looked into.
- **macOS landscape on the phone** (relish118; works): touch where the finger is? Then faster: the panel by the GPU (`fbpan_*`, resets the phone, below).
- **macOS: 90 frames a second in use** (2026-12-30, relish129 on the phone): what WindowServer moves itself runs at 90; a window its own program moves at about 80 (each move also costs WindowManager 11 to 16 ms of a big core per two refreshes; the program's change comes after the refresh, **guess**). Priority of the program: no difference. By hand (20 s in Safari and System Settings, 12-30): looks fine to the owner; many frames of the scrolling come after two refreshes (20 to 24 ms), in System Settings about half. Next: what those wait for (`research/move/by-hand.txt` has the records). Measure unlocked (`move-prof.sh` refuses otherwise). relish128 has the shared display code changed too: look at iOS once on it.
- **macOS docked: as smooth as undocked** (relish130, on the phone; before: about 35 frames a second). **Not shown to work**: the one test (12-30, started 16:23) gave no line of result and the phone stopped answering; its state was not looked at again (the owner stopped there). Keep it out of the dock until this is clear. Next, undocked: `sysctl -n kern.sweet_log_prev` and `kern.boottime` first (before another restart writes over the log), what the owner saw on both screens, then the cause. Suspects, **guesses**: the monitor's GPU copies into ordinary memory, the panel's second buffer in the display's window from slot 4 on, two present threads at once. Only then `bash scripts/macos/dock-speed.sh IP` and the dock. It sets `kern.sweet_fb_dp_gpu=0` before the dock; after a restart it is 1 again.
- **State at the end of 2026-12-30** (macOS on hotdogg). Done: driver 442 (Liquid Glass; on macOS, built for iOS), the speaker, `securityd` and the login loop (password seen to work at the lock screen, not a full log out and in), the display's `eor3` resets (relish127), the phone's own screen by the GPU with the hardware pointer (relish128: 90 frames a second for what WindowServer moves, about 80 for a window its program moves), the late-frame recorder for macOS (relish129), the measuring scripts. Open: the dock (above), scrolling, the GPU resets with Maps and Control Center, iOS not started since relish124 on the changed shared display code. The old library files are on the phone as `.pre-cbz`, in `/System/Library/dyld` and in the Preboot cryptex. All flashes: `relish/FLASHES.md`. **Nothing is committed.**
- **macOS: the login keychain** (2026-12-30): with the automatic login macOS has no password for it ("password is NULL" in loginwindow's log) and finds no default keychain; the dialog 'Keychain "login" cannot be found to store "registeredProviders"' is **probably** that. Next: see whether it is there after a login with the password.
- **Driver 441 on macOS** (2026-12-29; `relish-gpu/TONIGHT.md`, part D): the macOS build is from before 425. Look at: desktop, Safari, glass, flicker in apps' windows (early hand-over; `/var/local/relish-late-present` turns it off for one started after), video, the App Store (WindowServer used to abort).
- **On the phone's own screen by the GPU, with a hardware cursor** (relish107, step 17): `kern.sweet_fb_panel_frames`. All sizes, the turned one too.
- **Display modes** (relish20; `relish-userland/macos/usb/DP-HANDOFF.md`, "Display modes"): the panel at 1440x3120 1:1 ("looks like 720x1560"), monitor modes in Displays, live dock and undock. **not sure**: whether WindowServer reads the mode list again after the hotplug notification
  (`kern.sweet_fb_hotplug="A0 A1"` tries other values live). Goes with steps 17, 21 and 22.
- **Helpers built from iOS's sources** (installed 2026-12-29: Wi-Fi joins, sound's DSP plays, 0 clock traps). Left: listen, microphone, brightness; Bluetooth with relish118 (the daemon's next complaint, if any: `macos27-helpers-install.sh IP --log`); keyboards and mice over Bluetooth. Once all work, the old copies in relish-userland/macos/{wland,bt,adsp,audio} can go (dpaux and usbhost still use wland/pmem.c).
- **Trackpad gestures** (relish103, step 20, `SweetPad.h`). If WindowServer does not take the zoom or swipe events from our service: present touch as an Apple multitouch device (as Snapintosh's SnapI2CHID).
- **Dock: the monitor shows the desktop for a second, then blue** (relish117, 2026-12-29). Blue is INTF0's underflow colour: the link is good, the pixels stop. 2560x1440@60 came up (365 flips); docking again in the same boot failed at once, LM2 never ended a frame, so something jams it (research/dock/1229-1424.txt).
  Nothing above 1080p was ever seen before relish117 either. Next: `bash scripts/macos/dock-try.sh IP` (docks with the cursor pipe and the GPU's copies off, adds one at a time).
- **Docked desktop copied by the GPU, cursor on DMA2/DMA3** (relish106, step 21, SweetFramebuffer.cpp `fbdp_gpu_frame`, `fbdpc_*`). If `kern.sweet_fb_dp_frames` counts few "cursor only" frames while just the mouse moves, WindowServer swaps another desktop surface or draws
  on the GPU for it: see which condition in `fbdp_gpu_frame` fails.
- **Fast monitors** (relish105, step 21, `dpaux.c`): up to 1440p120, and 3840x1080 at 60 to 120 Hz. 120 Hz there fills 99.7 % of HBR3 x2: if the picture breaks up or stays black, compression (DSC) is next. Docks with four lanes: nobody has one here.
- **Charging through the dock** (relish101, step 22): brick into the dock while docked, with the dock's plug both ways round; brick first, then dock; brick out while docked; does the monitor stay on; the current in `sysctl kern.sweet_pd`.
- **10-bit surfaces** (the 'l10r' fix, in every macOS kernel built since 2026-12-23): glass (lock screen clock, Control Center, Dock), nothing blank or wrongly coloured, `sudo dmesg | grep "SWEET SURF: .l10r"` soon after login. `kern.sweet_surface_l10r=0` turns it off.
- **SweetACM from boot**: see the bug below; try `kern.sweet_passcode` mode 2 before wland again on relish64 or later.
- **OnePlus 7 Pro**: macOS from Relish's build.

### Both
- **Boot menu options never tried**: wland DHCP, no dock, fake battery, 4 CPUs, Android from the new menu, touch on its interrupt line (`sweettouchirq=1`). When convenient.

## Bugs

### iOS
- **GPS on the 7T Pro 5G crashes the phone** (relish107, 2026-12-28, twice, no panic text): the first wake of the SDX55's link works, the second (60 s after `wland gps5g` ended) seems to stop the whole chip; the log ends within seconds of it. Off by `/var/local/gps5g.off`. Off for everybody since 2026-12-29: sweet-gnssfeed starts it only when /var/local/gps5g.on is there (helpers of before: gps5g.off stops it).
  And no position: it answers with QRTR version 3 headers (qrtr says "version 1027" = 0x0403: version 3, type 4, new server), which wland drops as unknown. Next: read those headers; then find what the second wake does differently
  (pcie1_resume_locked, pcie1_sbl_relink read MHISTATUS before BAR0 is set again), or never let the link rest again once it was woken.
- **Wi-Fi doubts** (wland, found by reading; none seen on a phone). Fixed 2026-12-28, see CHANGELOG. Left, each with why:
  - The pauses while the station changes its address are fixed (0.22 s): the firmware's own "done" messages have never been seen here. Next: their numbers from a `wland.log` with a private address (step 10).
  - A late answer to the start of an earlier join could be taken for the new one's: only the firmware can tell them apart, and whether it repeats our request number is not known. Next: the "vdev start resp" bytes in `wland.log`.
  - The address could get lost if wland reported a link before en0 is there: by reading, the "hello" that makes en0 always goes first. No next step unless it is seen.
- **iOS root full**: at about 28,000 free blocks (110 MB) iOS gets into a respring loop after the passcode, then reboots (cause: history, "Storage"). A cleaner, limits and a warning are built, to test (step 13b). `scripts/ios/disk-space.sh IP [clean]` still reports everything and clears more (old drivers, GPU traces).
  Left: iOS's log service has no limit of its own that we know how to set, so its files are cleaned from outside. Files of other programs are only named (`relish-clean status`, "big="). A bigger root (~39 GiB, fixed) is not needed for now.
- **HEIC pictures**: built, to test (step 9b). Left: 12-bit and 4:0:0 with 12 bits are refused (no such file seen); a picture is decoded by the CPU, so a page full of big photos may be slow. Next: time it on the phone; if slow, let the Venus decoder do 8-bit tiles.
- **Look again with driver 436** (it fixed the glass during landscape; the same sideways reads may have caused this): **Liquid Glass loses its frosted fill** after any app was in landscape once, until a respring. The tint is missing (`face_opacity` 0 gives exactly the wrong colours); whether iOS asks for 0 or the driver reads 0 is not known. The shaders are cleared (relish-gpu/GLASS.md).
  Next: `bash scripts/ios/glass-log.sh IP` (step 1); it says which. If the picture flickers instead: `ssh guac sysctl -n kern.sweet_gpu_stuck` right away (did the resets go up?).
- **Stutter in the interface**: 3.8 % of frames late on relish76. Left: SpringBoard's own work (4.7 of 7.5 s), the render thread waiting for the encode thread (0.3 s) and the driver lock (0.2 s), the first opening of Control Center (124 ms).
  Next: `hitch.sh IP 60` with 424 (step 4), then fix what it names. Candidates: no copy of the small video picture when nothing shows it, no UI blit when only the video changed, clocks that rise too late, a busy process. Numbers: history, "Interface".
- **Control Center** (feels fine to the owner with driver 436, 2026-12-29; low priority) was slow: 12.6 ms of GPU a frame at the 90th percentile, 90 Hz needs 11.1. Next: `hitch.sh` while opening it (is the rest the CPU?), then fewer or merged glass passes.
- **Typing feels a bit late** (on hold since 2026-12-23): the usual key is ~10 ms, the slowest 10 % ~55 ms, the worst ~126 (`kern.sweet_touch_lag`). Next: let the kernel record what each core ran during every key over 40 ms; ask whether the key pop-up or the letter is late, and in which apps;
  `scripts/ios/keyboard-lag.sh` while it lags.
- **Boot time**: slpid runs 52 to 55 s after the kernel start, wland once at 30 s and once after 52; load average 48 three minutes in (the busy ones are iOS's own: WeatherWidget, duetexpertd, runningboardd, PosterBoard). Next: find out where the time goes.
- **Video cadence at 90 Hz**: 30 fps is even, 60 fps alternates 1 and 2 refreshes, 24 fps 3 and 4. Next: 60 Hz during 60 fps video without a respring (does not help 24 fps). `panel-hz.sh IP 60|90` does it with one.
- **Slight stutter in YouTube**: maybe the modified app itself. Next: frame timing. **The YouTube app opens slowly**, always has; its requests end within 3 s. Not now.
- **Safari takes ~10 s to open** (noted 2026-12-15). Storage, the clock and macOS's 7.6 s wait at each app's start were fixed since: **not sure** if it is still so. Next: time it once on each system; if slow, history "Slow app starts" has the suspects.
- **Panic at the very end of a reboot**, while unmounting iOSRoot27: `vnode_rele_ext ... writecount -ve : -1` (vfs_subr.c:2865). Nothing noticed from it so far. Next: look for a vnode opened for write without its count (our file readers/writers in the kernel, the root swap).
- **locationd crashes at the start** (2026-12-29: 01:42:28 to :35 and 01:46:38 to :46, three times each, 0.3 to 4 s after its launch; then it stays up): an app that asks for the location meanwhile hangs and iOS ends it after 10 s (YouTube). All six the same: a serial queue ("Cohort:0") finds a work item that is garbage, in `_dispatch_lane_serial_drain`, while other threads wait in `dispatch_sync` on it. Such a waiter's item lies on its stack. **not sure**: a wait that comes back too early (`kevent_id`, `__ulock_wait`) would do exactly this, and in any program; that would be the kernel. None of our libraries is in it. Reports: research/notif/1229-0149. Next: read the kernel's workloop sync wait and ulock paths; a test that hammers dispatch_sync from many threads under load.
- **Notifications**: YouTube asked again and again while it was a system app in /Applications; as a user app it asked once (2026-12-29). To check: does it still remember after a restart, and is it in Settings > Notifications. Minecraft's answer was saved although it is in /Applications, so what differs is not known; `scripts/ios/notif-log.sh` if another app does it. `sbquiet` (answers no for every app) is not needed for it. Push: apsd runs but has no token; next: how far it gets without an activation. No made-up identity.
- **Moving an app from the system to the user apps takes 90 to 100 s**; a new install only a few. LaunchServices' sync does not bring a moved one, only the rebuild of all lists. Next: `registerContainerizedApplicationWithInfoDictionaries:...` (iOS 27.2) from lsreg.
- **Memory of single processes**: backboardd holds 1.0 to 1.3 GB of graphics buffers (3.3 before 399), cameracaptured 362 MB while idle, locationd 1.3 GB after 33 minutes (2026-12-24). Next: `health-pull.sh`, then ask why.
- **Crashes seen in `health-pull` 1224-0749**: AegirPoster (astronomy wallpaper) aborts in -[CAMetalLayer setPixelFormat:]; gpsd asserts in CommSpi::createIoPlugin (no GPS chip); terminusd, IDSBlastDoorService; chronod at a respring. **not sure** if they still happen. Next: a new `health-pull.sh`.
- **mediaplaybackd dies at streamed videos** (app previews): it waits for ever for a FairPlay service's answer (PKDGetSystemCPC). Next: find out which one, then let it fail at once.
- **Kernel scaler: no 'l10r' (10-bit)**, so a request with one is refused, on macOS as well. None seen so far (`sysctl kern.sweet_scaler_last`). Next: only if one shows up.
- **OpenGL ES**: gl_FragCoord.y and dFdy are upside down in a target drawn bottom up (a game's window; offscreen is right); not done: ES 1's glDrawTex, glSampleCoverage, smooth points, sample alpha to coverage, gl_VertexID of client-memory vertices drawn out of order.
  The kernel scaler's turned copy takes 1.7 ms a frame, 1.1 of it the cache flush, row by row. Next: more real games; patched ones go back with `angle-app.sh ... --undo` or `--no-angle` (Balatro: history).
- **FF0C/20** still gets orientation events iOS cannot read (CMEclipseReport). Harmless so far. **amsengagementd** does not run, harmless so far.
- **Relish app, doubts from the review**: "more memory" off leaves the permission in apps that ask for it themselves; private permissions of an IPA are kept; the driver swap is two renames; /var/local/tweaks belongs to mobile. Next: decide for each whether to change it.

### macOS
- **WindowServer aborts in NativeAdrenoMetal** (`nmb_texture_new`), triggered by the App Store. The driver already returned nil on 2026-12-11; WindowServer aborts on it. Likely the GPU pool or address-space limit. Next: driver 424 (unified memory since 396, a clean failure since 417), then the App Store again.
- After WindowServer dies: only a cursor until reboot (stale IOMobileFramebufferUserClient). Next: let the kernel drop the old client.
- WindowServer's vsync delivery can stall ("vsyncs sent 0"; the boot stuck on the Apple logo). One such hang was fixed with driver 364; **not sure** if it was this one. Next: watch for it in steps 17 and 18.
- **SweetACM at boot breaks Wi-Fi** (relish17, 2026-12-14): with `kern.sweet_passcode` mode 2 before wland, its RPMh cx.lvl vote timed out (ETIMEDOUT, TCS quarantined). Set live after Wi-Fi is up it is fine. Possibly the false RPMh timeout fixed in relish64. Next: mode 2 from boot on relish107; if good, make it
  the macOS default. The same may hold for hotdogg's `mss.lvl` vote that "never completes" (skipped in wland.c; works without it).
- Wi-Fi did not come up once after `ssh guacmac reboot`; fine after another reboot. Next: watch for it with the new helpers.
- TTS voice extensions crash: libxpc checks the sandbox via Sandbox op 4 (container path). Next: the secinit/container path. axassetsd was disabled meanwhile.
- **kernel_task and WindowServer use much CPU**: kernel_task was at 32 % with nothing going on after relish7 (149 % on 4 CPUs before); storage, the GPU's fence, touch and wland wait for interrupts since. WindowServer ~90 % when busy. Next: measure both again on relish107 (history, "macOS").
- lskdd and prngseedd restart ~9 times a minute. Next: find out why, or switch them off.
- **apsd** aborts creating /Library/Keychains/apsd.keychain (history has the trace); disabled, as is mobileactivationd (no IOPMUPrimary, exits by design). Next: trace the EINVAL before the App Store sign-in test. securityd's SIGBUS is found (2026-12-30, our patch); apsd may work now, try it again. Still to check: IOMFB_bics_daemon, locationd, Core-Audio-Driver-Service helper.
- **Bluetooth audio plug-in** parked in /var/local/disabled-audio-plugins (it loops without a Bluetooth daemon). Next: put it back when step 19 shows that Bluetooth works, or make it back off.
- **Disabled for now**: campo (Siri AI), axassetsd, siriactionsd, xprotectd, endpointsecurityd, Kerberos digest-service, storagekitd (disk loop), PerfPowerServices. `macos27-extras.sh` leaves axassetsd, siriactionsd and storagekitd on in new roots: **not sure** which holds on the phone. Next: look at its disabled.plist.
- **Dock, doubts from the review**: three-lane monitors, EDID blocks that are deferred, the mode after a four-lane dock, 32 or 24 modes, the skip file does not name the monitor. Modes whose rows are no multiple of 64 bytes (1366x768) stay with the CPU ("pitch"). Next: after step 21, fix what shows.
- **Kernel, doubts from the review**: `sweet_mdp_hold` without its lock; the input limit stays at 3 A after a contract ends on a plain charger; the pointer may jump when the clamshell state changes; USB-C hard reset (data role, power after it). Next: with the next kernel, after steps 20 to 22.
- Minor: `security delete-keychain` on a missing keychain aborts; phone clock 3 h behind Eastern (time zone).

### Both, build, server
- **Kernel, doubts from the review**: the SDX55's resume and busy waits; the partition table's checksum is not checked. Next: with the next kernel.
- **relish-server, doubts from the review**: an old request is taken again after the server restarts; it listens on every network; no limit of connections. Next: fix before others use it.
- **Driver gaps**: tile shaders (hardly used), a cube read texel by texel in a fragment function (kernels have it since 417 to 421), bicubic samplers (the camera's), ray tracing, 8x8 SIMD-group matrices. Next: only when an app needs one.
- **Old scripts that build or swap Turnip bundles** are still there, `scripts/ios/`: swap-metal-bundle, turnip-bocache-bundle, rotation-bocache-bundle, rotfix-bundle, build-turnip-ios. Next: move them to `_to_delete/` once 424 is good.
- **Sentinel patch step** in `mkmacos27kernel.sh`: the patch is in the kernel source now, the step only checks for it. Next: drop it when build.sh takes over.

## Features

### iOS
- **Focus**: faster by the sensor's phase-detection pixels on the telephoto and front camera too (their module files say whether they have them) and on the 7 Pro (same sensor). Is the stabilizer what blurs the main camera (the log's "stabilizer:" lines)? **not sure**: relish80 may have settled it.
- **Camera, left**: exposure where one taps (AEWindowParams is not taken yet); video recording; flash with photos (the strobe); HEIC photos (reading them: step 9b; whether the Camera app can write them: **not sure**); Portrait ("Back Dual Camera" is not offered); the telephoto's own stabilizer gets power but no program; the sensor's 2800 start-up writes take 286 ms, many could go together.
- **Microphone, left**: sound in videos, calls in apps; judge the gain with speech (12 dB, OnePlus's is 18); the first 0.2 to 0.35 s of a recording are silent; more than one microphone (analog 1 and 4).
- **7 Pro, left**: flashlight, microphone (which input is its main one is not checked), focus, Siri.
- **New roots lack things** that installers add today: `/var/local/mic.enable` (holds the input: 8 on the 7T Pro 5G), the sound daemon and plug-in, the camera job (7 Pro) (mkios27root-mac.sh). Next: put them into the root scripts.
- **System sleep**, further: the storage link's sleep on by default in the kernel (`kern.sweet_ufs_h8`; relish-settingsd sets it today); the keys by the PMIC's interrupt instead of 25 looks a second; what iOS does by itself with the display off (locationd 21 % CPU, akd 9 %) and who holds off its sleep;
  Wi-Fi's wake-up packets; raise and tap to wake from sleep; then the whole chip (state 0xC24, PDC 0xb220000, RPMh, XNU's own sleep). Details: history, "Power".
- **Mobile data and calls**: the SDX55 runs its own firmware and sleeps. Next: its QMI channels, and bring its link back when it is wanted.
- **Wireless CarPlay**: pairing with the desk's CarPlay screen does nothing so far. Next: `scripts/ios/carplay-log.sh`. Needs iAP2 over our Bluetooth, the join of the screen's 5 GHz network, CarPlay's session with our video encoder, sound and microphone. If CarPlay insists on an Apple device certificate it stays out (no made-up identity).
- **Wi-Fi, left out of 802.11n/ac**: beamforming, 160 MHz, 40 MHz at 2.4 GHz, A-MSDUs over 3895 bytes, voice and video classes (everything goes as best effort).
- **Video layer, left**: turn landscape pictures with the chip's own rotator block instead of the CPU; 10-bit video; more than one layer over the video; landscape the other way was not seen yet (**not sure**). A hardware layer for the keyboard does not look possible (history).
- **Video decode and encode, left**: zero-copy (4 KiB page tables), firmware rate control, power collapse when idle; why a second power-up in one boot crashes. Limit stays 2560x1440 (decided 2026-12-21).
- **IPA installer, later**: icons in the lists, removing an app's data too, ideviceinstaller. JIT: write+execute without MAP_JIT, and MAP_JIT without all three rights, stay refused as on an iPhone with a debugger; look at them only if an emulator needs them.
  - Apps become user apps (container service, 2026-12-29): installing and the Home Screen's Delete App work. Left to test: does the app keep its data when moved from /Applications; are they still there after a restart and after `lsreg -r`; an update over one. The "System app" switch: moving to a user app works; install with it on, move back.
  - More memory: no limit per app exists here (`kern.max_task_pmem` is not in the device tree). Do not set `kern.entitled_max_task_pmem`: it would bring one in.
- **iCloud/Game Center apps** (Minecraft): the cloud daemons should report "no account" cleanly.
- **Tweaks, left**: in apps, with a switch per app. Rootless packages only (`/var/jb`, iphoneos-arm64), only arm64 code; Sileo is not installed by default. Study Liter8 (github.com/Xplo8E/Liter8, MIT, iPhone 11; 27.2.1).
- **Siri, left**: its voice files; does the login renew by itself after its three days; the 7 Pro. Before a push: does this part belong in the public repo (the write-up's author kept his code back because of Apple)?
- **iOS version from the server**: say what fits, build on the server, send changed files, write them to a second system volume, switch at the restart; "might work" for a new version by trying the patches on it. Also: the app itself through the server; boot options from the app
  (the boot menu's memory block at the end of LUN 0: needs a safe way to write it from iOS).
- **Fingerprint** (looked at, not started): the Goodix sensor only talks to TrustZone. Next: a client for TrustZone programs; the rest is in history.
- **Charging by USB-C PD on iOS**: only macOS has it. Next: start `sweet_pd.c` on iOS after step 22 is good.

### macOS
- **Clamshell**: relish-dockd docks by itself (with `sweetfb_dp=1`); is a dock plugged in before the boot taken (it waits for WindowServer and 20 s of uptime)? FAT/exFAT USB drives: the kexts are in usb-host.txt since 2026-12-09, **not sure** if they mount.
- **Rotation of the internal display**: accelerometer from the sensor DSP (as iOS), a sweet-rotated daemon (debounce/hysteresis), SweetFramebuffer 0/90/180/270 + Rotation menu, SweetHID rotates touch, off while docked.
- **Hardware video in VideoToolbox**: decode and encode on Venus as on iOS (FCP H.264/HEVC export). The first plan said 4K60 / ~4K30; the kernel stops at 1440p.
- **Monitors, later**: 5120x1440@60 (11.1 Gb/s, fits two lanes) needs DP buffers of 30 MB instead of 18; DSC (the Parade PCON decodes 1.2); 9 V charging if 15 W is not enough.
- **Cellular data** (no calls/SMS): boot modem + rmtfs (reuse wland QMI), QMI data call, kernel network interface (kext), keep-alive daemon; later a menu-bar icon. LTE first, McLaren 5G later.
- **Pop-up camera as a webcam** (reuse sweet_camhw, kext); macOS's ISP.mediacapture does not read the focus pixels yet.
- **Unified memory**: give the pool's 2 GB high range to macOS once its driver is 396 or newer (424 in step 18).
- Sound over HDMI/DP: low priority (the phone's speaker works). Headset jack: none.

### Both
- **A solid 90 Hz for the system interface** (11.3 ms a frame); games at 60 are fine. Left: UBWC, building the interface's pipelines ahead of time, frame overlap, hardware overlays. Check with the SWEET FB swap-gap counters.
- **Memory**: count GPU memory in the apps' footprints, a global ceiling, keep the per-process caps (256 MiB default, `sweetgpucap=`). Leave firmware memory alone (maybe reclaim unused subsystems later, ~100–300 MB).
- **Shader cache**: compile off the frame (async / helper process); per-app cache in the app container; one cache layer, keyed with the driver version.
- **Gentle throttling** from skin, battery and CPU/GPU sensors into sweet_cpufreq and the GPU governor; slow charging when hot. Hardware only has LMh clamps and a ~110–120 °C emergency reset.
- **Device identity**: the phone's own serial (androidboot.serialno; fallback socinfo) into the device tree; model name from the device profile; stable UUID from the serial; keep the internal model ID Apple-compatible ("iPhone 14 Pro" from D73 is cosmetic, leave it).
- **Local SEP features in software** (keychain/Local Items, data-protection keys, LocalAuthentication): extend SweetKeyStore.
- **Kexts**: 1. harden prelink (no fixed-address kernel patches, clear failures, load report at boot); 2. an auxiliary kext collection file on the root FS (update drivers by copying a file + reboot, no reflash); 3. a runtime load/unload tool for development.
  Move SweetHID first, then backlight, battery, haptics, audio, camera, PD/DP, new drivers. Keep early boot, root disk path, emulation, memory/timers and the AMFI/Sandbox stand-ins in the kernel.
- **One kernel per OS for both phones**: hard-coded addresses (GPU pool, ZAP_META_PA, memory layouts, display buffers) and board constants into the ADT; per-phone drivers as kexts. The tree builds for the 7 Pro (relish107).
- **UFS, left**: the BSD strategy path (HFS roots, raw devices) on the fast engine; IOBlockStorageDevice's max transfer properties. Matters for the 7 Pro, whose iOS root is HFS+.
- **OnePlus 7T Pro (hotdog)**: find a tester (relish-device-hotdog/tools/hotdog-info.sh).

### Build and public repo
- **build.sh**: roots and `-os auto` (ask the phone which roots exist, else the last record) are not wired yet; decide on `<device>.xml` manifests.
- **Building on Linux (2026-12-28; the same scripts as on a Mac since 12-31):** `build.sh` makes kernels and boot images on Linux. To do: boot the first one (hotdogg-boot_b-ios-macos-android-linux1.img); look for zone or kalloc panics
  first, since types count as "pointers and data" there and Apple's kexts were built with the real thing. Then the GPU driver and the userland tools (they need the iOS SDK's headers and
  stubs, which Apple licenses for Macs only), then the roots (hdiutil and APFS images).
- **Linux**: kernel, boot image and HFS+ roots are made there and started on a 7 Pro (issue 2). Open: the battery level is about 10 % off on that 7 Pro. The helpers build there too (`scripts/linux/userland.sh`, not tried on a phone); driver, Relish app and sbkeep need Apple's tools: `scripts/release-prebuilt.sh` packs them for a GitHub release and the Linux root script downloads them. Left: try driver 442 on iOS, then the first release, then a root from Linux with it; a server on Linux could use the same file; macOS's programs are not in it.
- Merge relish-userland `ios/` + `macos/`: both folders still exist; macOS's helpers build from iOS's sources since relish105. Next: after step 19.
- **Phone doctor script**: crash loops, CPU, kexts, display/DP, touch, Wi-Fi, keychain; pass/fail.
- **README** with generated sections (working/not working from STATUS.md, recent changes from CHANGELOG.md) via `tools/update-readme.sh` in the pre-commit hook; optional badges.
- **Commits**: tag every flashed image; the image carries its commit hash (manifest + uname); a pre-commit reminder.
- **Unattended setup**: command runner (launchd runs scripts from outputs/claude-queue/); panic → restart reason bootloader, panic text saved; watchdog (wait for SSH, else flash last-good to boot_b and report); screen dumps via /dev/pmem (DP 0x9d200000 1920×1080, panel 0x9c000000) to PNG.
- **Credits**: CREDITS.md is there; LICENSES/ + SPDX headers are not. Known: ios-sweet, HackiOS, ios-topaz, XNU (APSL), Apple hfs/libpthread/IOStorageFamily/IOPCIFamily (APSL), BearSSL (MIT), Mesa (MIT), Linux drm/msm (reference, GPL), OnePlus kernel (dbgbus table, GPL), Snapintosh (ideas).
  Audit for others: metal2vulkan, UniXNU, OneiOS, shim origin (see AUDIT.md; **not sure** if all are covered). relish-gpu has no licence file.
- **Retire the old repos**: keep them as they are; tag `final-before-relish`, add a "moved to Project Relish" notice, archive (**not sure** if done). README "History" links ios-guacamole; the others, their final tags and commit hashes are missing.
- **More devices**: a device template + PORTING.md (staged bring-up; the website has a porting page), a maintainer per device, a STATUS column each. Same SoC = manifest + device-tree data + kexts (no kernel changes); new SoC = also SoC support in the kernel repo, SoC kexts, GPU support.
- **Remove "sweet"** (the Redmi Note 10 Pro codename) → Relish/RELISH/relish everywhere (board config, drivers, logs, boot-args, tools, kext IDs `org.relish.driver.*`); SoC folders relish/soc/sm8150; devices keep vendor codenames.
  A mapping table + rename script; old boot-arg/sysctl names accepted during the transition; order: docs → logs → userland/root → boot-args/sysctls → kernel files → IOKit classes/kext IDs; on its own branch.

## Later ideas

### iOS
- **Landscape apps drawn straight into the portrait surface**: ~1 ms of GPU a frame, and bigger than first said (history, "Landscape apps").
- Significant motion (slower sensors at rest).

### macOS
- Unencrypted iOS apps on macOS via iOSSupport (experiment).

### Both
- What is left of a fully native Metal driver: relish-gpu/PLAN-NATIVE.md. Snapintosh (MIT): split big GPU copies into ≤1 MiB chunks, size-classed pools.
- Destination scalers and hardware rounded corners in the display controller (ios-redfin display.md has SM7250 register notes).
- A build GUI over build.sh (device, OSes, options, menu pictures; shows the flash commands). build.sh stays the engine.
- If a boot image ever gets over 46 MiB: a second payload on boot_a (96 MiB), or payload files on userdata.

## Rules and decisions (not tasks)
- **Open question for the owner**: gps5g asks for the IMEI and keeps it in /var/local/cell. Is that wanted? Not decided; leave it as it is.
- No rollbacks, not as a fix and not as a test. 4K video is not needed, 1440p is the most. Steps (pedometer) are not wanted. No barometer in this phone.
- **Out of scope**: FairPlay bypass (so App Store downloads), Apple identity/attestation spoofing, server-facing SEP emulation, iOS App Store apps. Exception (Corey, 2026-12-25): request signatures for public data (Stocks, News, Weather, later App Store browsing) by relish-signd, under its own name,
  no sign-in, no decryption; if Apple refuses the name, stop and ask, never call it a Mac. amsaccountsd is left out on purpose (it signs people in).
- The line for identity (Corey, 2026-12-25): what a hackintosh did is acceptable (a made-up ID or Mac serial, never one of a real device), faking attestation is not. So Siri's login is in (it needs no ID in the end). Mac App Store: one honest sign-in test with the phone's own identity; stop if refused.
- Publish only our own code, never Apple files or pre-built images; users download from Apple and build locally (KDK under their own account); never sell; README says it's unofficial and Apple's licence terms apply.
- Licensing: MIT → GPL OK (keep notices); GPL → MIT not. APSL is GPL-incompatible: no GPL code in the kernel or kexts. Userland: MIT or GPL. Venus: register values only from Qualcomm's downstream sources; its firmware never in a repo.
- Repos: org `project-relish`: ProjectRelish (main repo), relish-xnu-sm8150, relish-shim, relish-userland, relish-gpu, relish-device-hotdogg, relish-device-guacamole, relish-device-hotdog. Website: https://project-relish.github.io (repo project-relish/project-relish.github.io, plain HTML; the old `site/` was a copy of hackiosx.dev and is removed).
- Branches (every repo): main = stable (built, flashed, phone-doctor passed; release tags); testing = in progress; optional short-lived feature/* off testing. Promote by merging testing → main and tagging. The OS is a build option (`-os`), not a branch. Today relish-gpu and relish-device-hotdog have only `main`, and relish-xnu-sm8150 has `main` checked out.
- OS versions: branches, not repos. main/testing = newest (28); previous = release/27. Branch only the repos that differ (mainly the kernel). `build.sh ... -version 28`, default newest.
- Every commit that changes build or boot behaviour updates build.sh and README in the same commit. `devices/<codename>/STATUS.md` is the source of truth for each phone; STATUS.md lists them.
- Codex: specific tasks only. Exact files; back up first (.before-<task>); log every change + undo in NOTES.md; new version names; never flash or reboot the phone; stop and report when unsure.
- Tagline: "macOS and iOS on Android phones. Bring your own device."
- `sb=2` was the battery setting (now `sweetbattery=2`); the kernel security mode is `sweetsecurity`.
- The real security kexts (AMFI, Sandbox, Image4) are commented out in usb-host.txt on purpose.
- `ssh guacmac` logs in as root; per-user things (keychain) need `launchctl asuser 501 sudo -H -u corey ...`.
