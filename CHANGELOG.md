# Changelog

## 2026-12-31 (testing): the fingerprint sensor, steps 1 and 2
- **Step 1 works on the 7T Pro 5G**: TrustZone loads the sensor's program for iOS and ends it again.
- **Step 2 works on the 7T Pro 5G**: `relish-fpd` runs the phone's own Android fingerprint library in iOS, with the sensor's power, reset and interrupt and the file service its TrustZone program needs. `scripts/ios/fp-start.sh PHONE_IP` puts it on the phone, starts the sensor and shows what it says; no restart between two runs. The sensor answers (chip 0x1211, 182 x 132 pixels) and takes the factory's calibration.
- **relish136, not tried on a phone yet: light and adding a finger.** `kern.sweet_fp`: a ring where the sensor is, and a finger there gets a bright spot and the panel's high brightness while the rest of the picture stays as bright as it was.
  `fp-start.sh PHONE_IP add` adds a finger and looks for it again. iOS itself does not use it yet.
- **relish142, works on the 7T Pro 5G (2027-01-01): the lock screen wallpaper's top is no longer too bright.** The wallpaper draws its back sheets with colour but no opacity, tells CoreAnimation that the picture is not premultiplied,
  and is shown twice: behind the clock, and in front of it where it is opaque. That "straight alpha" mark is kept by the kernel for each surface (`IOSurfaceSetBulkAttachments2`), and `SweetSurface.cpp` threw it away, so the back sheets
  were added a second time on top of themselves (about 2.5 times too bright, edges white). The alpha mode is stored now; the other values of that call (colour space, clean aperture) are still ignored.
- **relish142 + boot menu relish6, works on the 7T Pro 5G (2027-01-01): the phone's own model and serial number in iOS** (Settings > General > About, and every program that asks): `mkadt.py --model HD1925`, and the boot menu copies the serial from the
  OnePlus bootloader's command line at every start, so it is in no file (from boot menu relish7 in capitals). The internal name stays iPhone15,2. iOS on the 7T Pro 5G only.
- **relish141 + slpid: fewer wakes in a pocket** (double tap, the dark and raise to wake work on the 7T Pro 5G, 2027-01-01)**.** Tap to wake needs two short taps near each other (`kern.sweet_tap_wake`: 2, 1 or 0). Raise to wake needs
  a little more of a turn and a pose held still a little longer (27 degrees, 0.2 s; 25 and 0.14 was too easy, 35 and 0.35 too hard; `/var/local/raise.conf`, "TURN HOLD STILL", changes it at once). Neither wakes the phone while it is dark around it (under half a lux;
  `kern.sweet_wake_dark`, tenths of a lux, 0 turns that off); the power button always does.
- **sbkeep: the Home Screen's icons no longer move with the phone**, only the wallpaper does (works on the 7T Pro 5G, 2027-01-01; `touch /var/local/icon-motion` and a respring bring it back).
- **slpid: steadier parallax** (the icons still moved too much for the user, so see above): the attitude that iOS's parallax follows leaves out the sensors' noise and the hand's tremor
  (`fus_steady`; `fusion-test.c`: 6.6 degrees of movement a second in the hand become 0.1), without delay in a real turn.
- **relish140: Touch ID in apps** (locked notes, locked apps, passwords; `touchid-install.sh PHONE_IP`): Apple's `coreauthd` takes the sensor under the
  screen as its Touch ID device (`ios/settings/touchid.m`), `relish-fpd` shows the ring and looks, and the kernel's credential manager (`SweetACM.cpp`) notes the finger for that one request
  (`kern.sweet_acm_match`, root only) and names "a finger or the passcode" as what the owner must give. Without a finger all is as before.
- **relish139: a fingerprint in a bubble of Liquid Glass instead of the plain ring.** SpringBoard draws it (`ios/jb/sbglass.m`, in sbkeep.dylib) with
  iOS's own glass and symbol, on the lock screen and over Settings; the kernel keeps only the light (`kern.sweet_fp = "arm X Y R RRGGBB bare"`).
- **iOS's own "Touch ID & Passcode" in Settings works** (2027-01-01): Settings makes Apple's Touch ID page where it made the plain Passcode one, and there the sensor is BiometricKit's Touch ID
  device (`ios/settings/touchdev.m`). Apple's page then lists, renames and removes the fingers and adds new ones. `prefs-install.sh PHONE_IP --undo` takes it back.
  A first try told all of iOS that it has Touch ID: the screen stayed black, because SpringBoard asks Apple's Touch ID service at each wake and waits for ever. SpringBoard itself no longer waits for either service (`sbfinger.m`). Only Settings is told now.
  Adding a finger on Apple's screens works (2027-01-01, 15:40).
- The bubble on the lock screen is the flashlight's and the camera's own button now (`CSProminentButtonControl`, with their glass and its luminance). The bubble itself works on the 7T Pro 5G (2027-01-01).
- **Adding a finger on Apple's own Touch ID screens, not tried on a phone yet** (`ios/settings/enroll.m`, in Settings and the Relish app): the lines that fill, "Adjust Your Grip" and the rest are
  Apple's, fed by relish-fpd; "Home button" in Apple's words becomes "fingerprint". Our plain screen comes only if Apple's is not as expected.
- **Fingerprints in iOS's own Settings, not tried on a phone yet** (no new kernel): a section on Settings > Passcode with the switch, the fingers and
  "Add a Fingerprint" (`ios/settings/prefs.m`, `scripts/ios/prefs-install.sh PHONE_IP`, also part of `finger-install.sh`). That page has asked for the passcode already.
- **relish138 works on the 7T Pro 5G (2027-01-01, 15:07): unlocking with a finger; a wrong finger was refused.** `scripts/ios/finger-install.sh PHONE_IP`: `relish-fpd` starts with the phone and shows the
  ring on the lock screen (not over the passcode keypad or the camera); a finger it knows unlocks the kernel's passcode store (`kern.sweet_passcode_finger`),
  and SpringBoard opens its own Touch ID way (`sbfinger.m`, in sbkeep.dylib). The passcode comes first after a start and after five wrong fingers.
  Relish > Fingerprint adds and removes fingers, after the passcode. New touches within 300 pixels of the ring's middle no longer reach iOS while it waits
  (a long press there opened the wallpaper picker).
- **relish137 works on the 7T Pro 5G**: the ring, the light (ready 90 ms after the touch) and the pictures; no finger was added (6 of 32 pictures taken, then refused as poor or repeated). The light was 292 pixels too low: at 2436 a finger is added in 18 touches and found again in 10 of 10, also after the sensor's program was started anew. Another finger was refused at the lock screen (relish138). The gatekeeper, whose signature the sensor wants before it adds a finger, reaches the flash's protected memory (RPMB); without it, it refused on relish136. `fp-start.sh PHONE_IP add` now shows the ring and the light first, before anything that can fail.
- Calls into TrustZone have their own lock and may be preempted: a long one no longer holds up the Wi-Fi driver.
- `relish-userland/ios/fp`: programs in TrustZone from iOS (load, talk to, end), over `/dev/pmem`. `scripts/ios/fp-probe.sh PHONE_IP` loads the sensor's own from your firmware backup and ends it again. What is known and the plan: docs/fingerprint.md.

## 2026-12-31 (testing): relish135: iOS 27.3.1 on the 7T Pro 5G: the screen works
- **iOS 27.3.1 ran with a black screen after the update**: its IOMobileFramebuffer hands the kernel 0x830 bytes for a frame, 27.2's 0x6e0, with everything the display needs 0x40 and 0x60 further on. The kernel read every frame as having no layers. It knows both
  now, and for a length it has never seen it looks for the frame's number and goes on from there. `ios-patch-check.py` checks this length, which it did not before.
- **iOS's own apps showed as "to be downloaded" after the update**: iOS's SystemAppMigrator looks for them where a restore stages them, ours are in /Applications, and it put an empty stand-in over each. `scripts/ios/apps-back.py PHONE_IP` takes the stand-ins away and
  registers the real ones; what the apps keep is not touched (works on the 7T Pro 5G).
  **The next update does both by itself**: `ios-update.py` puts SystemAppMigrator and BuddyMigrator (which opens Setup again) aside on the phone before the restart and never sends them; tested on made-up files only.
- **Battery Health stayed empty**: the file with powerlogd's state was gone after the update and `perfstate` could only change it, not make it. It makes it now (`scripts/ios/battery-health.sh PHONE_IP`); on the 7T Pro 5G the page finds the state and builds its entries again, by its own log.
- App Store and Siri work on 27.3.1 with the signer as it was. The App Store's first page failed once: Apple answered 429 (too many requests) four times in a row, ten minutes later not. `signd-install.sh PHONE_IP --look` shows the signer's log and changes nothing.
- After a change of version iOS also opens its Setup Assistant again; `scripts/ios/setup-done.sh PHONE_IP` says what iOS noted for it and marks it done. `scripts/ios/ui-look.sh PHONE_IP` collects what there is to know when iOS runs and the screen is black.

## 2026-12-31 (testing): relish134: updating iOS with apps and data kept (27.2 over itself works on the 7T Pro 5G)
- **`scripts/ios/ios-update.py PHONE_IP NEW`**: compares the version on the phone, the new one and the phone itself file by file. Only files that differ are sent, while iOS runs, and checked there (`relish-osupdate`); nothing in use is touched, `/private/var` never.
  Our patches are made again on the new files, our boot jobs are merged into the new `launchd.plist`, what we or the user added stays, what was taken off stays off; anything both sides changed is a conflict and stops it before anything is sent. `--look` only says what would happen.
- **Update iOS in Relish Recovery** puts them in place by renaming only; the old files stay until `relish-osupdate finish`, and "Undo the update" brings them back. A phone that stops in the middle goes back into recovery by itself and finishes; an error puts everything back.
- Tests: `relish-userland/recovery/tests/update-test.py` runs all of it on made-up files, with the power cut after every single step in both directions.
- On the 7T Pro 5G (17:40): 27.2 over itself, 3328 files (1.5 GB) sent over Wi-Fi, 11605 changes made in recovery, iOS started; then undone again, iOS started; `kern.sweet_next_start=1` goes straight to recovery.
- Recovery on the 7T Pro 5G (relish133): touch, keys, iOS's own `fsck_apfs` from the RAM disk (no fault), restart into iOS: all work.

## 2026-12-31 (testing): iOS 27.3.1 checked; the Linux way made straight (issue 2)
- **iOS 27.3.1 (24C101)**: of everything we change, two things did not fit, both done now, not tried on a phone: `patch-powerd-battauth.py` (the same test in powerd, laid out differently) and the kernel's place for CommCenter without a baseband
  (`sweet_abp.c` knows several iOS versions now and still touches nothing it does not recognise). No new system calls.
- `mkios27root-mac.sh` looked in `scripts/research/ios27.2` by default; it is `research/ios27.2` now, as in the other scripts. `build.sh` finds the graphics firmware where `mkwlanfw.sh` puts it, and Apple's device tree where `ios27-source-tars.sh` now puts it.
- `sweet-log-pull.sh` gets the last start's kernel log from LineageOS and crDroid too (root over adb). docs/hfs-roots.md: `local.conf` for Linux, Android belongs in slot A on the 7 Pro, `fastboot -S 512M`, what to do at an Apple logo that stays.

## 2026-12-31 (testing): relish133: Relish Recovery, first version (starts on the 7T Pro 5G); checking a new iOS before installing it
- **Recovery in the boot menu**: iOS's kernel starts from a small RAM disk with one program of our own (`relish-userland/recovery`, nothing of Apple's in it) instead of iOS's root. It shows which iOS is on the phone and how full its disk is, checks the disk
  (iOS's own `fsck`, looking only, then every file is read once), shows the log from before this start, restarts and powers off. By touch or with the keys. HFS+ and APFS, both phones. It changes nothing on iOS's disk, except that an HFS+ journal left open
  is carried out, as at any start. It is not kept as the menu's choice; `ksysctl kern.sweet_next_start=1` in iOS goes there at the next start, once. The boot image grows by about 35 KB. Needs the new boot menu (`shim-...-relish5`).
- On the 7T Pro 5G (relish133, 16:20): starts, opens the APFS root, 437293 files, 38.1 GB read. App launch snapshots (`.ktx`) gave error 22: iOS stores them compressed, which this kernel cannot unpack; relish134's check counts those by themselves instead of calling them faults.
- The boot menu's selection is the website's green.
- **`scripts/ios/ios-patch-check.py`**: tries every patch of ours on another version of iOS and says what does not fit: programs, the clock, the modem's address in the kernel, files, boot jobs, new system calls, classes and methods we ask for. Finds all of 27.2's
  known places by itself. `ios27-source-tars.sh IPSW` takes a new version's files out of the IPSW you downloaded, into a folder of its own.
- Tests: `relish-userland/recovery/tests/recovery-test.py` runs the real program in an emulated processor with a pretend iOS disk; the iOS kernel with recovery was also started in QEMU (docs/QEMU_TESTING.md) up to its menu.

## 2026-12-31 (testing): iPhone Storage in Settings (works on the 7T Pro 5G)
- **The page counted for ever because nobody answered it**: launchd leaves Apple's `spaceattributiond` out on this phone (its job asks for `filesystems: e-apfs` in the device tree). `relish-storaged` answers in its place, over the same protocol, and
  measures by itself: Apple's takes iOS and the apps to be on volumes of their own and would have left out every app in /Applications. Works for APFS and HFS+ roots. No boot image; `scripts/ios/storage-install.sh IP`, then restart.
- Built and installed with the Relish app, in new roots, and in the next release. Checked on Linux against a pretend phone with known sizes.

## 2026-12-31 (testing): relish132: the 7T Pro 5G turns off instead of restarting (works)
- **A panic at the end of every shutdown on an APFS root** (`vnode_rele_ext ... writecount -ve`, seen 12-24): the root is mounted read-write from the start, which nobody counted, and APFS closes the root disk as open for writing. The volume is
  unmounted by then, so no files were at risk; the panic restarted the phone. The count is put right now, for iOS and macOS.
- **The power chip was never told to turn off**: the bootloader leaves the PM8150 at "warm reset" for when the processor lets go of it. A power off sets "shut down" first, as OnePlus's kernel does. This is for the 7 Pro as well.
- **A larger iOS root on the 7T Pro 5G, apps and data stay** (works, 40 to 80 GiB): `scripts/ios/root-grow.sh android 80` grows the root file from Android and fetches its new map; a new boot image; `root-grow.sh ios IP` has APFS take the room while iOS runs
  (Apple's own `APFSContainerResizeEx`). `kern.sweet_root_bytes` says how large the disk is.

## 2026-12-31 (testing): Mac and Linux from the same scripts; the branch linux-test is gone
- What was in `linux-test` (kernels, boot images and helpers built on Linux) is in `testing` and in the kernel's `main` now. `build.sh` sees by itself where it runs; on a Mac nothing changes. **iOS has started on a 7 Pro from a kernel, boot image and root made on Fedora 44** (TheKingKerellos, issue 2; root in a file on userdata, without firmware and driver).
- `mkwlanfw.sh` works without Magisk where adb itself can be root (LineageOS, crDroid; not tried on a phone yet); the root script also asks when the graphics firmware is missing.
- Both kernels build there again with relish130's source, and `check-cpu-insns.sh` found a real fault: the kernel's small firehose library, made only on Linux, had a `stlur`, which this chip does not know, in the macOS kernel. It is
  built without such instructions now (`kernel-sdk.sh`), and made anew where an older build is lying around.

## 2026-12-31 (testing): the iOS driver and helpers ready made, for building a root on Linux; nothing released yet
- `scripts/release-prebuilt.sh` (Mac): builds the helpers, takes the last iOS driver, packs only our own programs from a list with their licences, and prints the command that publishes them. Not in it: `dpaux` and the request signer (GPL parts), firmware, anything of Apple's, macOS's programs.
- `scripts/fetch-prebuilt.sh`: downloads that file and unpacks it only if its SHA-256 is the one in `scripts/prebuilt.conf`. On Linux `mkios27root-mac.sh` does this by itself. Tried on Linux with a made-up release: download, second run, wrong sum.
- `mkios27root-mac.sh` stops before anything long when the phone's firmware is missing (no Wi-Fi without it) and asks: look again, continue, or quit; `NO_WIFI=1` goes on without asking.
- **The Relish app and sbkeep (the smooth Home Screen) are in the release and in every new root**, built in, not added later (`mkios27root-mac.sh`; on a Mac it builds them when they are missing). SpringBoard is told to load sbkeep by
  `sbkeep-springboard.py` on your own computer, Mac or Linux, without codesign; Apple's file is in no release. It takes the place of the old `sbquiet` where a phone has that. Checked: iOS 27.2's own SpringBoard (every page hash, the entitlements unchanged) and the whole root script on Linux with stand-ins. **Works on the 7 Pro (2026-12-31, relish130, driver 442)**, installed with `prebuilt-install.sh`; this package not tried on the 7T Pro 5G, and no root made with it has been started yet.
- A release is tested before it goes out: `release-prebuilt.sh` packs, `scripts/ios/prebuilt-install.sh IP` puts that very file on a phone (`--check`: is it all there and running), `release-prebuilt.sh --publish 1.0` publishes it without
  building again. Releases have version numbers (1.0, 1.1, ...); the driver's own number (442) and the kernel's (relish130) stay as they are.
- `mkwlanfw.sh` copies that firmware from a rooted phone's Android, now also for sound, Bluetooth and graphics, from the slot Android runs from and into the right folder; not tried on a phone since the change.
- The 7T Pro 5G's `hotdogg-extras.sh` and `hotdogg-mkroot.sh` find the other repositories again (they still used the folders from before Relish).
- relish-gpu has a LICENSE.txt (MIT, as its files already said).

## 2026-12-30 (testing): relish130: macOS docked: the monitor and the phone's screen both copied by the GPU; on the phone, **not shown to work in the dock**
- Docked, everything went through the CPU: 6.2 ms a frame for the phone's screen and 10.9 for a 3840x1080 monitor, about 35 frames a second. The GPU's path (`fbdp_gpu_frame`) had one set of state for one of the two, the phone's second buffer lay where the monitor's is, and a monitor whose second buffer is ordinary memory (3840x1080, 2560x1440) was left out.
- Each screen has its own state, second buffer, GPU window and thread now, under its own lock (`sweet_fbouts[2]` and the like: [0] monitor, [1] phone). The phone's second buffer when docked: 18 MB of ordinary memory, in the display's window from slot 4 on. Undocked nothing changes (seen: 611 frames by the GPU, the picture whole).
- The monitor's GPU copies are on again (`kern.sweet_fb_dp_gpu`; off since relish118, when the picture stopped after a second, cause not found then); its cursor is blended in, the cursor pipe stays off.
- `scripts/macos/dock-speed.sh IP`: both screens with a moving window, the monitor by the CPU and by the GPU, and whether the monitor still gets pixels; it switches the GPU's copies off again if not.
- The one dock test (12-30, started 16:23) ended without a line, not even that a dock was found, and the phone did not answer afterwards. Whether it crashed, restarted or only lost Wi-Fi is **not known**; the new dock code is the first suspect (**guess**).

## 2026-12-30: macOS: logging in went back to the login window; fixed (the owner's password at the lock screen, 12:46: `SecKeychainLogin returned success`, the call loginwindow died in before; a full log out and in is not tried)
- `securityd` died at every program it had to check, and loginwindow with it when that fell into the login (09:55 and 09:56, twice in a row). Not relish128: the same crash is in reports since 12-29 20:07.
- Cause, our own: `patch-macos27-codesign-public.py` and `-off.py` wrote "skip the next instruction" (`cbz x3`) with a distance of 512 KB instead of 8 bytes into `SecCodeCheckValidityWithErrors` and its static twin. A caller that wants no error text ran into other code and came back with its stack 128 bytes off.
- `patch-macos27-codesign-cbz.py` mends the two instructions and their page hashes in a library file whatever else is patched in it; the two scripts, `macos27-extras.sh` and `macos27-dsc-ls-install.sh` have the right ones now. There are two copies on the phone; macOS loads the one in `/System/Library/dyld`. The old ones are beside them (`.pre-cbz`).
- Measured (`relish-userland/macos/tests/seccheck.c`): before, stack off by 128 and a crash; now 0 and it returns. After the first start with it one `securityd` process served all queries; before, three died within 20 s.
- `relish-userland/macos/tests/crash-chain.c` says which functions were on the stack of a crash whose report has only garbage (addresses of code only).

## 2026-12-30 (testing): relish125 to 128: macOS on the phone's screen: 25 -> about 80 frames a second with a window moved by its program, 90 for what WindowServer moves itself
- relish125: WindowServer's picture went through an extra copy and waited for a timer; now one turned copy, shown at once.
- **Why the GPU's frames reset the phone** (relish107 to 126): clang used `eor3`, an instruction this chip does not have, for a small loop in the display's code; in the kernel that is a reset without a word. relish127 takes away by name what the chip lacks (`MakeInc.def`; "+nosha3" does nothing there), and `build.sh` makes no image of a kernel with such instructions (`scripts/check-cpu-insns.sh`, 5 s). The iOS kernel had none.
- relish128: the GPU copies to the panel and the cursor is the display's own, from the start (`kern.sweet_try` 0). A copy may take a second before the path is given up (127 gave up once while macOS started).
- Measured in one session, three times each in turn, glass window: by the GPU 374, 382 and 383 frames in 6 s, by the CPU 272, 263 and 286. **These six ran at the lock screen**, as did all of relish127 and 128: macOS locks right after its automatic login, and with the lock screen's blinking text cursor WindowServer draws nothing for 235 ms of every second. They compare the two ways, but say nothing about the speed in use. relish125's CPU copy, unlocked: 408 to 454 in 6 s (68 to 76 a second).
- **Unlocked** (relish129, the same display code as 128 and the recorder for macOS), 5 s each: a glass window moved by its program 390 to 414 frames (78 to 83 a second, seven runs, nothing over 38 ms); a glass pane WindowServer moves by itself 448 and 450 (90 a second, 12 and 4 late). WindowServer needs about 7 ms from the refresh to the frame; in the refreshes missed it has nothing new yet. A drag by hand and scrolling are not measured yet. No GPU reset; the picture is whole.
- `scripts/macos/move-prof.sh IP "what changed"` measures it with a window that moves by itself (`relish-userland/macos/tests/macos-moves.m`).

## 2026-12-30: macOS: the speaker no longer goes away at the end of a sound; works
- relish122's fix was loaded and never called: there are two classes named Core_Audio_Driver, one in the CoreAudio library and one in the driver's own process, and `objc_getClass` gives the library's. It takes the process's own now (`relish-userland/macos/macos/audio-stop-fix.c`).
- Measured: before, the driver's process died after each of three sounds; now one process lives through three, and through twelve short and overlapping ones. No restart needed; `scripts/macos/sound-fix.sh IP` puts it on a phone.

## 2026-12-30 (testing): driver 442: Liquid Glass that is there in one redraw and gone in the next; works on macOS; built for iOS, not installed
- Seen on macOS 27 behind Maps' sidebar, search field and buttons, and in the Dock. Not "missing": over 51 redraws of the same screen with the same data the sidebar's glass was right in 9 (`scripts/macos/glass-odds.sh IP`).
- Cause, one word in Mesa's shader compiler (upstream's too): a texture the GPU fetches before a pixel shader starts got the texture's number as its sampler's number. The glass reads its shape as texture 4 with sampler 1; the GPU took sampler 4 of a list of two, that is whatever lay
  behind the list in memory, usually another draw's texture. With a width of 35 there it read the shape in pixels instead of 0 to 1: an empty corner, and no glass.
- Measured on the phone with recorded glass draws among fresh textures (`relish-gpu/tools/m5/relish_loop.m`): 352 of 880 draws empty with driver 441, none of 880 with 442.
- 139 of the 255 recorded pixel shaders with such a fetch had a wrong sampler: most of Liquid Glass and its blurs, and the camera's noise reduction. **Guess**: that iOS's "glass loses its frosted fill" (12-28, only the fills that read their shape from an image) was the same.
- After the restart, driver 442 in WindowServer: the sidebar's glass was right in 41 of 41 redraws, with the same numbers each time; search field, map buttons, Dock and menu bar are whole in the picture of the screen.
- `glass-sweep.sh` measured each switch once; with a fault that comes and goes that shows only that a switch does not cure it.

## 2026-12-30 (testing): relish124: a GPU reset no longer takes other programs' drawing with it; on the phone, no reset has come yet to try it
- Pieces of the picture without the Dock, strips older than the rest: opening Maps on macOS stalled the GPU twice for 505 ms (log of 14:07:40 and 14:07:41), the time after which the kernel resets it when a job reaches for memory that is not mapped. The reset dropped every job queued behind the bad one, some fifty, mostly WindowServer's, which took them for drawn.
- Only the bad job is dropped now; the others are queued again (`sweet_gpu.c`, as Linux's msm does it). A program that does it twice within 2 s loses its own queued jobs too.
- `sysctl kern.sweet_gpu_stuck` keeps the last 8 resets: whose job, which address, and who unmapped it when. What Maps does wrong is **not known yet**.
- The monitor's frame was copied after 50 ms even when the GPU had not finished it; the last picture stays now until it has, a second at most.
- A frame copied by the CPU is copied once more 100 ms after the last one (`kern.sweet_fb_again` counts how often that found another picture).
- Speckled Messages and Mail icons in the Dock, **guess**: macOS kept them from the driver before 379. `scripts/macos/icons-fresh.sh IP` has them drawn again.

## 2026-12-30: relish123: macOS on the phone's screen and on the dock's monitor at the same time; works
- Seen on hotdogg with the Odyssey G9: the desktop fills it at 3840x1080 at 120 Hz, the phone's screen is on beside it, and a size chosen in Displays takes (dark for 10 to 15 s while the link starts again).
- The phone's screen stayed dark at first: `sweet-displayd` blanked it whenever a monitor was on (since 2026-12-10). Now only if the monitor uses its memory or it was switched off; and its brightness is the phone display's, not the main display's.
- Only the left half showed at first: the right half's pipe lay in the mixer's lowest stage; it lies one higher now, as the panel's own right half does. `dpaux half` tries seven ways by the mixer's checksum, for a phone where this is not it.
- relish122: the smaller size works, macOS no longer takes the G9 for a television; but it had remembered it as one ("independent") and left it out again. `relish-screens join` puts it into the desktop and has macOS remember that.
- `scripts/macos/gpu-look.sh IP`: which GPU driver is on the phone and in each program, what it refused, and pictures of both screens.
- As on a real Mac both displays are on: arrange, mirror, main display, size and rate in System Settings > Displays. `relish-screens phone off` and `monitor off` (and `on`) switch one off, for which Settings has nothing; the phone's comes back by itself when the monitor goes.
- Kernel: at 3840x1080 and 2560x1440 the monitor's second buffer was the phone screen's own memory, which is why that went dark. It is 19 MB of ordinary memory now, taken at the start and mapped for the display by the bank the scaler uses. If that fails: as before, the phone dark, and `dmesg` says so.
- The display's scaler and the monitor use the same mixer: while a monitor is on, scaling goes to the CPU.
- The speaker still goes at the end of a sound with our stop in front of macOS's. `scripts/macos/sound-fix.sh IP --report` fetches macOS's two newest crash reports.

## 2026-12-30 (testing): relish122: the dock's monitor as part of the desktop; the speaker at the end of a sound; neither worked yet
- The hardware path is good: plain colours showed on the G9 at 2560x1440 at 60 Hz and 3840x1080 at 120 Hz (`scripts/macos/dock-frame.sh IP`). The frames macOS drew for it were empty (every pixel looked at was 0), and its list of displays had the phone's only.
- Cause (WindowServer's log and SkyLight 27.2's code): macOS goes by a monitor's size and takes a very large one for a television. A television is left out of the desktop ("independent output") until somebody says in a prompt what to show on it; the prompt is on the phone's screen, which is dark while docked.
  `dpaux` tells macOS a size of at most 31 inches across now, and `relish-screens dock` puts a display that was left out into the desktop. **Guess** until seen: that nothing else keeps it out.
- `dpaux`: a monitor starts in the mode it prefers itself (3840x1080 at 120 Hz on the G9), then 2560x1440 at 60 Hz if that fails. 3840x1080 at 60 Hz, which the G9 does not list, stays in Displays to choose (it may have stayed asleep there: **not sure**); 100 Hz is gone.
- macOS hands over a chosen mode as colour, timing; we read timing, colour, so a size or rate chosen in Displays did nothing.
- Sound: the switch relish121 set does nothing, also after a restart, and is taken out again. Our speaker driver now stops the event link's receiver itself before macOS's method looks for the semaphores' one (`relish-userland/macos/macos/audio-stop-fix.c`). `scripts/macos/sound-fix.sh IP` builds it, puts it on the phone and plays three sounds.
- `scripts/macos/dock-check.sh IP`: is the monitor in the desktop, in short lines.

## 2026-12-29 (testing): relish121: macOS keeps the dock's monitor; the speaker's crash; the monitor is kept but black, the sound still breaks
- relish120 on the phone: macOS shows on the phone's screen again, the dock links at 3840x1080 at 60 Hz, but the monitor is black: WindowServer switched it on and off again within 7 ms. Cause (read in QuartzCore and SkyLight): an external display's plain 8-bit modes count only if their colour entry has
  `EOTF` 0 (standard range); ours said 1, so none of the 9 modes was left. A built-in display is not checked, so the phone's screen never showed it. The monitor says 0 now.
- Sound: the speaker went and came back because the process our driver runs in died each time a sound ended (4 processes in one evening's log). Cause (read in CoreAudio 27.2): with its switch `Event_Link_OoP_IO` on, which it is when no file says otherwise, macOS starts the sound over event links and stops it as if over semaphores: a null pointer.
  `scripts/macos/sound-fix.sh IP` turns the switch off, from the next restart (macOS reads its switches into a table at start; without a restart all three test sounds still ended the process), then `--check` plays three sounds; new installs get it from `audio-install.sh`. **Guess** until tried: that macOS goes by the file.

## 2026-12-29 (testing): relish120: macOS on the phone's screen again; works, the monitor stays black
- relish119 left the phone dark: WindowServer opened the monitor's display only (unplugged) and drew for a virtual screen. Cause: macOS's IOMobileFramebuffer counts the display hardware in the device tree and stops looking after as many services as that; there was one node, and the monitor was found first.
  The kernel now adds a second node (`/arm-io/dispext0`, `device_type` `ext-display-subsystem`) when it makes the monitor's display.
- USB PD: a dock that stays silent through two Type-C recoveries gets a third with the port off for 3 s before PD gives up until it is unplugged (relish119: PD was off, no DP alt mode; why the dock was silent is not known).
- `scripts/macos/quick-look.sh IP`: a dark screen or a crash in macOS, short questions, one that hangs is named and left. `scripts/macos/sound-log.sh IP FROM TO`: the phone's log of the sound service for a given time.

## 2026-12-29 (testing): relish119: the dock's monitor is a display of its own; phone's screen dark
- Seen with relish118: landscape works and the monitor keeps its picture, but every size had black on all four sides, and Displays had no rates. Cause (`scripts/macos/dock-size.sh`, and QuartzCore's code): macOS hands a chosen size to the kernel only for a display that can be plugged in. For the
  built-in panel it goes on drawing 3120x1440 and puts the smaller desktop inside.
- So as on a Mac: a second framebuffer service with `external` set, plugged in and out as dpaux docks and undocks, with the monitor's name, UUID, sizes and rates. The panel is the built-in display again, with its one mode and macOS's own scaled sizes. The boot option "No dock / external display" leaves it out.
- While docked, `relish-dockd` switches the phone's screen off in macOS (`relish-screens`, new; `SLSConfigureDisplayEnabled`), as a closed lid does. **Guess** until seen: that this call works here.
- `dpaux`: a monitor starts in its own resolution, 3840x1080 at 60 Hz on the G9 (listed at 120 Hz only), 100 and 120 Hz beside it; 120 Hz over two lanes keeps the monitor's line and leaves out blank lines, where it had fewer blank pixels a line than HDMI allows. It docks straight in the mode chosen last
  (`kern.sweet_fb_desk`); one that fails is left out until the next restart, not for ever, and the other rates are tried before 2560x1440.
- relish118's size list for both screens is gone again. Charging from the dock (USB PD) is confirmed. `scripts/macos/sound-look.sh`: why sound from the speaker crashes.

## 2026-12-29 (testing): relish118: macOS in landscape, sizes to choose from, on the phone and on a monitor; not built yet
- macOS on the phone's own screen is landscape now, 3120x1440 (sharp as "looks like 1560x720"), touch with it. Upright, or landscape the other way round: in the boot menu's Options. Drawn by the CPU for now.
- Displays offers 3120x1440, 2560x1440, 1920x1080, 3840x1080 and 1280x720. Any of them is shown on the phone and on the monitor, as large as it fits, black around it. Before, a monitor got the phone's upright desktop: macOS reads the sizes once, when it starts, and does not ask to
  hear of a monitor (it registers for notification type 1, power, not 0, hotplug), so the list we changed on docking was never read. If the monitor has a mode of the chosen size, `relish-dockd` sets it. **Guess**: that macOS takes a size chosen from this list.
- The docked desktop's GPU copies and hardware cursor (relish106) are off until it is known what stopped the monitor's pixels after a second: `kern.sweet_fb_dp_gpu`, `kern.sweet_fb_dp_cursor`.

## 2026-12-29 (testing): relish118: Bluetooth's daemon on macOS, finer markers for macOS's reset; not built yet
- macOS's bluetoothd ended every 10 s: our stand-in for Apple's Bluetooth kext refused it a notification port and two shared memory areas (read in bluetoothd 27.2). It gets them now. Not there yet: Bluetooth keyboards and mice, which the kext turns into HID devices.
- `sweet-bt` did not see the daemon ending and starting again (it looks every 5 s, the daemon lived for less than one): it goes by launchd's count now, and takes the Bluetooth sound plug-in out again with the daemon.
- macOS on the phone with driver 441 and the new helpers: starts, Wi-Fi and sound are up, no more kernel traps for the clock.
- relish117 found it in two starts: macOS stays up without the GPU's copies for the phone's own screen (try 2). It goes down right after "looking at the display", before the first copy. relish118 marks every step from there on: `sysctl kern.sweet_try=1` in macOS, then restart; try 2 follows by itself.

## 2026-12-29 (testing): relish117: macOS looks for what resets the phone; works: it stays up at try 2
- relish116's macOS (the first one started since 2026-12-21 or so) resets the phone a second or two after WindowServer's first frame, without a panic (research/macos-boot/relish116.txt). New there: frames for the phone's own screen copied by the GPU, and a hardware cursor (relish107);
  at the same time the old Wi-Fi helper starts.
- A macOS boot that does not reach 90 s has failed, and the next one leaves something out: the hardware cursor, the GPU copies, /dev/pmem, both. What works stays. `sysctl kern.sweet_try` (iOS too) shows it with the last lines of each failed boot; `kern.sweet_try=0` turns it off.
- The steps in question are written to the disk before they are done, and an ordered restart says so in the log.

## 2026-12-29 (testing): relish116: Liquid Glass over a video gets the video's current picture; not tested on a phone yet
- Glass over a playing video flickered a little. iOS reads the video there through a colour picture our GPU driver makes from each video buffer, again only when the buffer's change counter has moved. The kernel's video decoder and scaler never moved it, so
  the glass could be drawn from old pictures. They do now. **Guess**: that this is all of the flicker.

## 2026-12-29 (testing): driver 441: games' frames reach the display sooner, for every app; works: all games tried run (Balatro not tried)
- Minecraft with the switch of 440: 66-73 frames a second (24 this morning), no frame over 32 ms, no flicker seen (minecraftpe-1229-0959). It is the default now; `/var/local/relish-late-present` goes back to handing a frame over when the GPU is done.
- Less bookkeeping for each buffer, texture and sampler an app sets.

## 2026-12-29 (testing): driver 440: a crash when a short piece of GPU work was done at once; works
- iOS could be told "queued" about work that was finished and gone already. Found with the early hand-over switch in Minecraft; any app could hit it. The switch (`/var/local/relish-early-present`, off) can be tried again.

## 2026-12-29 (testing): relish115: the GPU's clock follows the longest piece of work; works
- Minecraft, one run with both rules: 48-55 frames a second against 47, none over 50 ms, slow frames need 10 ms of the GPU instead of 19 (minecraftpe-1229-0954).
- In Minecraft the GPU was at 345 MHz of 675, 64-76 % busy, while the game waited for it: the rule goes by the average load. The better rule (relish103) never worked: it was only told of work that came in through an old call our driver does not use, so the
  longest piece was always 0 us. It is told now, the GPU's own interrupt ends the piece, and the rule is on (`kern.sweet_gpufreq_frame_us`: 5500, 0 as before). To watch: battery and warmth.
- `scripts/ios/crash-pull.sh PHONE_IP`: the crash reports of the last hour.

## 2026-12-29 (testing): driver 439: Minecraft's drawing thread no longer works for a log that is off; works: 44-57 frames a second
- 36 % of the time of the thread that draws Minecraft went into the inputs of a debug log line that was never written, one for each object drawn. Gone, for every app.
- `/var/local/relish-early-present` (off): an app's finished frame goes to iOS when the GPU has it in its queue, not when it is done. It crashes; left off.

## 2026-12-29 (testing): driver 438: less waiting in circles in games; works, no clear gain in frames
- Our driver's own thread spun 1-2 ms after every piece of a game's frame, on a fast core the game needed. ~0.1 ms now; the system's drawing keeps the long wait.
- `app-slow.sh` samples the drawing and the main thread by themselves (`swprof`, `app-prof.py`): how long each runs, in whose code, and what it waits for.

## 2026-12-29 (testing): driver 437: games draw on the big cores; works: Minecraft from 24 to 39-45 frames a second
- Minecraft: 24 frames a second in a world with the GPU only 20 % busy (minecraftpe-1229-0924). It gives its threads very low priorities, which our scheduler takes for background work: the thread that draws was on a slow core in 7 of 10 looks. The driver knows
  that thread (it presents) and now gives it a priority the kernel keeps on the fast cores. Apps that say they are games get it at the usual priority too.
- The other GPU clock rule (`kern.sweet_gpufreq_frame_us=5500`) gains nothing in Minecraft: the clock was at its top already. It also never measured anything ("longest work 0 us"). `app-slow.sh` shows the threads' priorities; its clock comparison only with `clock`.

## 2026-12-29 (testing): driver 436: glass in landscape apps; works on the 7T Pro 5G
- Liquid Glass showed sideways, sharp pieces of other places in every landscape app. iOS draws landscape through a Metal feature of Apple's GPUs (the picture is turned while it is stored) and reads it back upright; our driver gave it the landscape picture instead.
  iOS now draws landscape straight into the upright screen, as it does itself when it compresses its framebuffer. That also saves a full-screen pass in every landscape frame.
- 434 (landscape without the GPU's tile memory) changed nothing and is out again.

## 2026-12-29 (testing): relish114: "Home Screen without sbkeep" in the boot menu; works
- iOS no longer started after a respring with a trial version of sbkeep (a probe that was never part of it). With this boot option the kernel tells SpringBoard that `/var/local/sbkeep.off` is there, so sbkeep does nothing: a way back without SSH.

## 2026-12-29 (testing): smoother page swipes: sbkeep 10 to 12 and driver 433; measured on the 7T Pro 5G
| route (on time) | before, two tests | sbkeep 10 | + 11, 12 | + driver 433 |
|---|---|---|---|---|
| pages | 93.4, 94.2 % | 95.0 | 94.4 (with 13) | 93.8 (one bad run of three) |
| widgets | 94.6, 95.0 % | 96.3 | 96.9 (with 13) | 97.1 |
| Control Center | 76.7, 74.8 % | | | 82.6 |
- **Widgets hear of a page's movement when it stands** (sbkeep 10). Each widget got up to five messages while a page came, went and settled, 1-3 ms each on SpringBoard's main thread. They are kept while the page moves and handed over 130 ms after it stops, one batch a widget (Apple's own
  `performBatchUpdate:`), nothing left out. The stall as the widget page settles is gone (1.8 missed refreshes, now 0.2).
- **The page size and the scene's settings are worked out once a frame** instead of several times (sbkeep 11, 12): widgets 1.21 real misses a swipe, now 0.92, all three runs better.
- **Driver 433**: the cache of idle GPU buffers gives one of up to twice the size before a new one is made, and the compositor may keep 512 MB (384 before) on a phone with more than 8 GB. A new one cost Core Animation's thread 1.3 ms on average, up to 4.6 ms. In busy ten seconds: 171 made
  for 116 ms before, 95 for 56 ms now; on the widgets route about 5 ms.
- Tried and taken out: telling the App Library that it appears only when the page stands (the cost only moved; on the first visit it slid in with empty boxes).
- **Control Center's test closed nothing**: the closing swipe began at y 2900 and turned Control Center's page. It starts at the bottom edge now (3112); its scores before 2026-12-29 06:20 do not count.
- New tools: `scripts/ios/swipe-prof.sh` and `.py` (what a thread does in every millisecond of the played swipes), `swipe-causes.py` (only what counts in the score), `shot.sh` (pictures of the panel over SSH, from its own buffer).

## 2026-12-29 (testing): relish112: played swipes for measuring; not tested on a phone yet
- `kern.sweet_touch_play` (root only) plays swipes and taps the way the real ones go and notes when the panel got each frame. A real finger ends it.
- `scripts/ios/swipe-test.sh IP [pages|widgets|cc] [RUNS] [NOTE]`: the same swipes every time, a score (how many refreshes had a new frame, missed ones a swipe, worst gap), what made frames late, a table over time (`research/swipe/scores.tsv`).
- relish113 (source, not built): step `p` of `kern.sweet_touch_play` presses the power button if the display is off, so a test can start from a lock screen that went dark. `swipe-test.sh IP respring` resprings and unlocks (no passcode).
- relish111 on a phone: waiting for the panel is gone from the late frames but one (1229-054113; 26 before).
- sbkeep: the widget page's widgets still went when its list left the window (`-[SBIconListView willMoveToWindow:]`, 1229-054113: five freezes of 80-136 ms). They stay now.

## 2026-12-29 (testing): widgets stay made (sbkeep); not tested on a phone yet
- iOS threw the widgets away each time their page left the screen and made them again during the swipe back: SpringBoard froze for 100-135 ms each time the widget page came, ten times in 30 s, and home pages with widgets lost single frames. sbkeep kept their frames, not the widgets inside, and on the widget page the frames went too at times. Both stay now, also on pages built ahead; off screen they are hidden and do not draw. `bash scripts/ios/sbkeep-install.sh IP`.

## 2026-12-29 (testing): relish111: a third picture buffer for the panel; not tested on a phone yet
- A frame could not be copied for the panel before the one ahead of it was on the glass, so one that missed a refresh held up the next one too: Core Animation stood waiting for up to 17 ms with everything drawn in time, in 26 of 128 short late frames (1229-052339). With a third buffer (18 MB) the copy goes on meanwhile. Not with a video layer on screen.
- `kern.sweet_fb_promise_stats` says how many buffers there are and how often the third one helped.

## 2026-12-29 (testing): relish110: the Home Screen's work on the fast cores; works
- On a phone: 3 % of the Home Screen's main-thread work in late frames is on the small cores (19 % before).
- Driver 432 and relish109 on a phone: page swipes are better, not yet a steady 90 Hz.
- An interface thread that had to start on a small core (A55) stayed there for a while with fast cores idle: more than 2 ms in 100 of 186 late frames. A fast core with nothing to do takes it now (`kern.sweet_sched_pull`, counted in `kern.sweet_cpufreq_stats`).
- The fastest core (2.96 GHz) goes to main threads first (SpringBoard's, the app's). The drawing threads, which took it, use the other three fast ones first.

## 2026-12-29 (testing): driver 432 and relish109: fewer skipped frames in page swipes; not tested on a phone yet
- Core Animation waited before every frame until the driver had put the GPU's commands together. It goes on at once now, and the kernel's display shows the frame when the commands are there.
- `scripts/ios/hitch.sh IP SECONDS LIMIT`: LIMIT 16 also finds single skipped frames. `scripts/ios/mem-look.sh`: who holds the memory.

## 2026-12-29 (testing): driver 431 and relish108: Dune crashed while loading; not tested on a phone yet
- Dune (a Unity game) crashed about 20 s after its start: an app had 1 GB of GPU addresses for its buffers and textures, and they were used up.
- Driver 431: buffer copies that follow each other go to the GPU together. Each had 64 KB of its own and a submission of its own, which also cost time.
- relish108: 256 GB of GPU addresses instead of 64; 4 GB for each app (1 GB before, 2 GB for WebKit), 8 GB for the compositor (4 GB before).

## 2026-12-28 (testing): GPU drivers 425 to 430, first evening on relish107
- 424 was the first of 402 to 424 on a phone: black behind app names, at rounded corners and wherever else a shader blends over what is there. 419 read the target at a wrong place (patches/mesa/0053 in relish-gpu). Fixed in 425.
- No app icons and a frozen App Library: a bicubic sampler was refused, and the icon service crashed for it. 426 takes it as linear. Fixed.
- `scripts/ios/icons-look.sh` (every picture the driver draws icons with) and `icons-fresh.sh` (iOS draws all saved icons anew: spoiled ones stay after the driver is fixed).
- Drivers 429 and 430: app icons came out without their pictures (Photos, Health, App Store, Settings) when iOS drew them anew: the shader for an icon's layers was refused. Fixed in 430.
- Driver 428: Core Image's image resizing (app icons, photo analysis) was refused. Not tested on a phone yet.
- Photos quit when opened: a shader that copies a list of textures was refused. 427, works.
- Wi-Fi: 802.11n works on the phone (2.4 GHz). With a router that has both bands, 5 GHz is taken now unless its signal is under -70 dBm; not tested yet.
- Relish app: an icon of its own for dark mode, as bright as the light one (`Assets.xcassets`, built with Xcode's actool). Not tested yet.
- Apps from IPA files become **user apps**, which the Home Screen can delete; until now they were system apps in /Applications. The container service makes a folder for each, and LaunchServices takes it from installd. If a step fails the app stays in /Applications. `relish-ipa user BUNDLEID` does it for one installed before. Works: Delta installs, opens and is deleted from the Home Screen (2026-12-29). Registering is done once now instead of twice; what each step took is in the helper's log.
- YouTube asks about notifications once instead of at every start, now that it is a user app.
- Relish app: a **System app** switch for each app, off for a new one. For an installed app, also one put there by `resign-app.sh`, it moves it either way when "Apply" is tapped; the data stays. Moving an app to the user apps works (2026-12-29).
- Relish app, installing an IPA: the page froze at "Reading" although the app was installed (a progress bar as a table cell's accessory view: endless layout; now a spinner and the percentage as text), and it now says so when iOS does not accept the app. An app that iOS does not take by itself is registered by building the app lists anew. Works: Delta installs from its IPA and opens (2026-12-29).
- Works on the phone: 802.11ac at 80 MHz, screen recording (37 pictures a second, none lost, no flicker), Photos.
- **The whole phone crashed 4 to 5 minutes after the start (relish107, twice): the 5G modem's GPS**, when `wland gps5g` woke the modem's link for the second time. Off for now: `/var/local/gps5g.off` on the phone. Since 2026-12-29 the helpers leave it off by themselves; it runs only when `/var/local/gps5g.on` is there.

## 2026-12-28 (testing): logs kept short, HEIC pictures, Wi-Fi with broadcast-only DHCP (helpers and app, no new kernel); not tested on a phone yet
- **Logs no longer fill the iOS root.** `relish-clean` (relish-userland/ios/settings), run by relish-settingsd after the start and every hour, at once when little is free: iOS's log store down to 400 MB (120 when under 1.6 GB is free), crash reports older than 7 days, our own logs over 8 MB emptied
  with the last 512 KB kept in NAME.old. From a fixed list, never through a link, never a file somebody has open, except logs that every writer appends to. wland, adspd, slpid, btbridge, sweet-displayd and sweet-gnssfeed also keep their own log short (`wland/logcap.h`).
- **A warning well before the disk is full** (under 1.6 GB; again under 0.5 GB), once a day on the screen and at the top of the Relish app, which has a Storage part now: free space and "Clean up".
- **HEIC pictures** were all black. `video/heic`: a second HEVC decoder for VideoToolbox that only does picture tiles, with FFmpeg. `scripts/ios/heic-install.sh PHONE_IP`, undone with `remove`. The video decoder only got the lines that load it.
- **Wi-Fi: a DHCP server that answers by broadcast** made wland give up 802.11n/ac after 8 s. The cause was wland's own check, not the group key and not the reception: it asks "does anything come back?" and only counted frames to the phone's own address. An offer or lease to us now
  shows that what we send arrives; from then on it waits for an answer that must come to us alone (the router's), so a link that is really broken is still found. A network where nobody answers without n/ac either is no longer held at 802.11a/g for an hour.
- **Other Wi-Fi faults**: a handshake that fails only with n/ac is tried once without before iOS hears "wrong password"; joining or leaving while wland was on its way back by itself left iOS thinking the old link was up; marks among an access point's rates were sent back as rates;
  a scan whose end never came held up every join; two firmware messages were read past their end; `wland gps5g` ran on for good when sweet-gnssfeed died, and kept the next one out. `/var/local/wifi-legacy` works as before.
- **Measured** (on a Mac): the cleaner 28 checks, on a full disk too; Wi-Fi 37 checks and 200,000 made-up frames (`wland/tests/radio-sim.sh`), of which the old code fails nine and reads past a buffer; HEIC in this Mac's own VideoToolbox: 12 pictures (one tile, many, odd sizes, turned, alpha, 10-bit,
  24 megapixels) with every pixel as Apple's decoder makes it, 4,160 damaged files that all end, video unchanged. **Guesses**: that iOS uses the tile decoder as macOS does, that the warning shows on the phone, how fast big pictures are there.
- The test for broadcast-only DHCP was wrong too: it sent 20 broadcasts of nobody in particular, which prove nothing. It sends a real DHCP exchange now, and checks that such noise is not taken for an answer.
- TODO.md is sorted anew; what is finished is in docs/history.md.

## 2026-12-28 (testing): macOS undocked by the GPU, screen recording, a review of the day's code (relish107); not tested on a phone yet
- **macOS on the phone's own screen**: frames copied by the GPU and a hardware cursor, as docked since relish106. On by default; `kern.sweet_fb_panel_gpu=0` and `kern.sweet_fb_panel_cursor=0` switch each off at run time, `kern.sweet_fb_panel_frames`
  counts. It goes back to the CPU by itself when a flip is not taken in 100 ms, copies do not end or come out wrong (the first 30 are compared), or the display is set up in a way it does not know.
- **iOS screen recording** waits until the GPU has finished a picture before it is read (30 ms at most, 4 ms for drawing not handed to the GPU yet; not for pictures from the camera, the decoder or the CPU), reads it cached, and no longer holds the
  video chip's lock while copying. `kern.sweet_capture`: pictures, who made them, size, waits, timeouts, copy times, pictures a second. The encoder takes at most 2560x1440: larger recordings are not encoded by hardware.
- **Review, fixed** (found by reading and with pretend hardware):
  - Kernel: USB-C power: a wait for the dock that ended another way (its capabilities, a reset) was not ended properly, a refused request dropped the contract in force; the SDX55's link: a bad packet left its reader waiting, an answer could be taken for another command's, a register read with the link off could hang the phone; boot_b is looked for on every storage unit, not only the root's, and nothing but
    boot_b can be written; the root's size after that change; touching the trackpad while it coasts could hang; apps' JIT permission was undone by the way iOS starts apps, so it never worked; a failed Wi-Fi read is tried again.
  - Wi-Fi: one failed join kept a network at 54 Mbit/s; a forged first handshake message could end a working connection; send slots whose answer never came were lost; GPS on the 7T Pro switches its link off only when it is at rest.
  - Relish app: boot_b's header is written only after the rest has reached the storage; no restart while an update is written; incomplete images are refused; tweaks' crash counter covers 15 minutes and is on the disk before a tweak loads; the updater compiles for iPhone.
  - Dock tool: a failed change of mode lets go of the display; only real failures are remembered; impossible timings are refused. relish-server: incomplete images are not offered, the driver's archive is made once at a time.
- **Measured** (on a Mac): display 343 checks with 11 planted faults found, USB-C power 2054, recording with the thread and address checkers, 200,000 made-up Wi-Fi frames (one case fails: broadcast-only DHCP, see TODO), 1.2 million damaged apps. **Guesses**: all of it on real
  hardware; that boot_b is on unit 4; that the missing wait is what makes recordings flicker.
- `scripts` in relish-gpu: `tools/m5/macos-black.sh IP` says over SSH why macOS shows nothing. Built for the 7T Pro 5G and the 7 Pro.

## 2026-12-28 (testing): macOS docked, frames copied by the GPU, a hardware cursor (relish106); not tested on a phone yet
- A docked frame is copied by the GPU straight into the hidden DisplayPort buffer and shown when the copy is done. The CPU copied every frame twice. The desktop must fill the screen unscaled; over it one small layer is allowed (up to 256x256):
  macOS sends its cursor that way, so nearly every frame has two. Anything else (more layers, scaling, video, a copy that fails): by the CPU as before.
- **The cursor has display pipes of its own** (DMA2, and DMA3 for the right half when two mixers draw). When only the cursor moved or changed, nothing is copied. "Only the cursor" means: the same desktop surface at the same place, no CPU
  write to it, no GPU job of WindowServer's since, nothing from the scaler; else it is copied. Drawing that arrives late is caught by the vsync timer. No pipe free, or no room for its buffers: the CPU blends the cursor into the frame.
  At 1920x1200 there is only room for cursors up to 128x128; larger ones are blended.
- The wait for the last flip sleeps now, in the kernel's own thread; the vsync timer no longer takes a frame that thread is waiting with. After a change of refresh at the same size the desktop is drawn again at once.
- `sysctl kern.sweet_fb_dp_frames`: frames by the GPU, for the cursor alone, by the CPU and why, cursors blended, time from swap to flip; any write starts it again. `kern.sweet_fb_dp_cursor=0`: no hardware cursor. `kern.sweet_fb_dp_gpu=0`: CPU copies.
- **Measured** (on a Mac, the real functions with a pretend GPU and display controller, 266 checks; six planted faults are all found): the picture is right at 1920x1080, 1920x1200, 2560x1440 and 3840x1080, one and two mixers, the cursor anywhere,
  across the middle and over every edge; no buffer on screen is written; undocking and mode changes take the cursor off first. **Guesses**: that DMA2 and DMA3 work like DMA0 on the phone (register values from the working video layer and Linux),
  how long the GPU takes (1 to 2 ms at 2560x1440), and that WindowServer sends the same desktop surface when only the cursor moves. Older, measured on a phone: 3.4 ms a frame by the CPU at 1920x1080.
- iOS's code is unchanged (compared after the preprocessor's choice of system). Built for the 7T Pro 5G and the 7 Pro.

## 2026-12-28 (branch linux-test): Relish's own programs build on Linux; none of these builds has run on a phone yet
- **`bash scripts/linux/userland.sh`** builds the 20 programs an iOS root needs (Wi-Fi, sound, Bluetooth, sensors, brightness, GPS, ...), `userland.sh macos` macOS's helpers, and `userland.sh run COMMAND` runs another script with
  these tools, such as `helpers-install.sh PHONE_IP`. After pulling this, run `bash scripts/linux/setup.sh` again.
- Nothing of Apple's SDK is used: the C headers for Darwin come from the Zig compiler's package, the framework headers are our own (`scripts/linux/sdk`, only what our programs use), and `bin/codesign` signs with relish-userland's machosign.c.
- Compared with the copies a Mac built: every function they share is taken from the same system library, the audio driver's pointers are signed the same way, and all signatures check out.
- Still only on a Mac: the Relish app (UIKit), the camera, the GPU driver.

## 2026-12-28 (testing): iOS roots on Linux, HFS+ in a file on userdata; not tested on a phone yet
- **`scripts/ios/mkios27root-mac.sh` runs on Linux** and makes HFS+ roots there: `mkhfs.py` writes the volume itself (case-sensitive, journaled, hard links), so nothing is mounted and no driver is needed. APFS roots still need a Mac.
- **`./build.sh -iosroot partition|file|hfsfile`**: `hfsfile` is new, HFS+ in the root file on userdata (`ROOTFILE_MAP=` for the root script). `rootfile-simg.py` leaves an HFS+ volume's free space alone, so the flash is small.
- `ios27-source-tars.sh` also makes the AppOS tar and has a Linux way; `ios27-overlays.sh` and relish-shim's `tools/pac/lower-*.py`: the step without pointer authentication, which was in no repository until now.
- How to: `docs/hfs-roots.md`. Checked with Apple's fsck_hfs, a second reader, and a pretend phone.

## 2026-12-28 (testing): updates from your own computer, Sileo, GPS on the 7T Pro, macOS sound, Bluetooth and fast monitors (relish105); not tested on a phone yet
- **relish-server** (`server/relish-server`, Python, Mac or Linux) and the Relish app's Updates (app 1.2): boot images, the graphics driver, the helpers and IPA files from your own computer. It does nothing unless a paired
  phone asks; requests are a fixed list, answers and files are signed with the pairing code (HMAC-SHA256), not encrypted. No Apple files are handed out. "iOS version" only says what is new and whether it is known to work.
- **`/dev/sweetbootb`** (relish105, root): writes boot_b and nothing else. The app takes only an image that says it is for this phone, reads it all back and writes its header last.
- **Sileo and tweaks** (Relish app, not installed by default): Sileo 2.5.1 and ElleKit 1.2 from their makers' repositories, only the exact files known here. Tweaks load into SpringBoard; after three crashes in a row it starts
  without them. Not for single apps yet.
- **GPS on the 7T Pro 5G**: from its SDX55, whose link is woken for it (`/dev/sweetmhi_ipcr`, `wland gps5g`). On both phones the modem is asked for fixes only while something uses the location. `/var/local/gps5g.off` turns it off.
- **macOS**: Wi-Fi, sound, microphone and Bluetooth are built from iOS's sources, so it has everything iOS has (802.11n/ac, private addresses, the DSP locks, resting hardware). `scripts/macos/macos27-helpers-install.sh` installs
  them, with the 24 MHz clock read without a kernel trap in macOS's cache. Bluetooth is started only once its chip answers, and taken out again if its daemon keeps stopping.
- **macOS monitors**: modes up to 2560x1440 at 120 Hz are offered in Displays (460 MHz display clock, above 430 MHz of pixels two mixers; DisplayID blocks are read). A monitor starts with the mode it had before; a fast one that
  does not come up is left for the first and not offered again (`/var/local/dp/skip-modes`).
- **macOS ultrawide monitors**: 3840x1080 is offered too (any mode up to 4096 wide that fits the kernel's 18 MB buffer), drawn in two halves, up to 120 Hz (99.7 % of what the dock's two lanes carry, with CVT-RB2 timing); chosen in Displays, never the mode a monitor starts with.
  `dpaux dock mode=3840x1080@90` tries a rate the monitor does not list. Checked with a made-up monitor only. 3440x1440 and 5120x1440 do not go (buffer).
- **macOS docks with four video lanes** use all four (`dpaux`; two before, whatever the dock had), and two when four do not come up. Not tried: no such dock here.
- Checked off the phone: the server with a pretend phone (31 checks) and the phone's program with the real server (31, with files changed on the way), the Sileo installer with pretend repositories, the crash counter, the mode
  list with a made-up monitor; every changed kernel file compiles for iOS and macOS. The Objective-C programs were only checked against stand-in headers.

## 2026-12-28 (testing): 802.11n and ac (wland); not tested on a phone yet
- wland joined as a plain 802.11a/g station: 54 Mbit/s at most. Now 802.11ac at 5 GHz (two streams, 80 MHz: 866 Mbit/s on the air) and 802.11n at 2.4 GHz (20 MHz: 144). `wland/ht.h` has the choice and the elements,
  after Linux's ath10k (ISC); the firmware does the reordering and the block acknowledgements by itself.
- Should an access point or the firmware not take it, or nothing come back within 8 s of a join, the next try is simpler (80, 40, 20 MHz, then 802.11a/g as before), by itself, until wland starts again.
  `/var/local/wifi-legacy` keeps to 802.11a/g. `/var/local/wifi-events.log` says how each join went.
- Room for more: 1024 receive buffers (256), 256 frames on their way out (64); what does not fit waits in the kernel instead of being dropped. The kernel's own queue (256) and the Wi-Fi type in Settings come with the first
  kernel after relish104; wland works with relish104 as well.
- Checked off the phone: `ht-test.c` (and 300,000 damaged beacons), and whole joins of the real radio code with a pretend router that takes it, refuses it, or stays silent.

## 2026-12-28 (testing): Wi-Fi addresses and the band (relish104, wland); not tested on a phone yet
- **Private Wi-Fi Address** works: iOS sends one with each join, and the kernel dropped it, so Settings showed an address the network never saw. The radio's station is now made anew with that address before the
  join, and en0 takes it before DHCP asks. Off in Settings means the phone's own address.
- **The phone's own address** is the one Android has, read once a boot from OnePlus's file in the partition `persist` (`kern.sweet_wifi_mac`, root only, nothing is written). Before, it was made up from the chip's serial
  number. `/var/local/wifi-mac` still overrides it. The logs show the first half of an address only. **The router gives the phone another IP address after this.**
- **2.4 or 5 GHz in Settings > Wi-Fi > (i)**: Apple's own row, behind a switch that iOS 27.2 leaves off (`WiFiBand`); `helpers-install.sh` turns it on. The Wi-Fi type beside it is answered too, and says 802.11a or g: that is
  how wland joins (54 Mbit/s at most; see TODO.md).
- A network that no scan has heard yet gets one more scan before the join fails: for a hotspot or a CarPlay screen that has just been switched on.
- `scripts/ios/carplay-log.sh PHONE_IP`: records what iOS does while a CarPlay screen connects.
- Checked off the phone: the kernel files compile for iOS and macOS; the address reader finds the address in a copy of a 7 Pro's `persist`; the order of the station's steps in a small test.

## 2026-12-28 (testing): more Metal functions, less CPU work a draw (relish-gpu 406-424); not tested on a phone yet
- **406-409, 415**: argument buffers, several threadgroup buffers in one kernel, dispatches whose size the GPU reads, clip distances, compare-exchange, the viewport and layer in a fragment function, render passes without attachments,
  writes to cube textures. 21,566 of the 25,326 functions in this Mac's own libraries are translated (19,885 with 405), none lost.
- **416**: tessellation. Its shaders give the same results as this Mac's GPU; the picture has not been seen on a phone.
- **417-421**: running out of GPU memory fails cleanly instead of ending the process; about a fifth of the GPU's setup work for every draw; cube texels in kernels, the triangle's number in fragment functions.
- **422-424, wrong results fixed** (found by running Apple's shaders on a Mac's GPU and through our compiler): a function that returns a struct with arrays or matrices in it gave them back undefined (two camera kernels of iOS had lost most of their
  code; the raw picture's color smoothing); a number too large for 8 or 16 bits wrapped around (300 became 44, now 255; 82 of 1,067 recorded iOS pipelines contain such a conversion); atomic subtraction, byte swaps and rotations by a variable.
- 506 of iOS's own fragment shaders compared with this Mac's GPU: no fault found in our compiler.
- **410-414**: less work around every draw. On the Mac, with a pretend GPU, about 11% less CPU time a draw; not measured on a phone.
- Each change can be left out of a build (`relish-gpu/flags.sh`). Not there yet: ray tracing, 8x8 SIMD-group matrices.

## 2026-12-28 (testing): the graphics driver without metal2vulkan (relish-gpu 402-405), GPU clock (relish103); not tested on a phone yet
- **402**: what still went to metal2vulkan is translated by our own compiler: pipelines without a fragment function or without rasterization, linked functions, whole-number vertex formats read as fractions, indirect draws that start
  within the index buffer, colour formats 40 to 44, two of the camera's three odd kernels. **403**: our own reader of Metal libraries, reflection, tables and device answers; comparing with an app's own sampler (shadow maps) works by reading, it
  cannot have since 322. **404**: metal2vulkan deleted; what the compiler refuses is refused with a reason, as Metal does it. **405**: the bundle without Turnip and the old bridge, 43 -> 16 MB.
- Checked on the Mac only, with a new offline test (`relish-gpu/build-offline.sh`): 1,067 recorded pipelines and 25,326 functions of macOS's libraries through the real driver code on a pretend GPU. Nothing that built before is refused, and those shaders
  come out the same instruction for instruction. The results of the functions that were added were compared with Apple's GPU where a kernel can show them.
- 405's crash guard: after three starts of backboardd or SpringBoard that die within 30 s, iOS draws once without the GPU. Apps still patched with ANGLE need `angle-app.sh APP --no-angle` first: Turnip is gone.
- relish-xnu: the GPU's clock can follow the longest stretch of work instead of only the average (`sysctl kern.sweet_gpufreq_frame_us=5500`; **0, off, by default**). At 61 % busy the clock stayed at its lowest, 257 MHz, in Minecraft, by design:
  80 % was aimed at. Simulated, that load settles at 499 MHz and 5 ms a frame instead of 10. In every kernel built from the tree after 17:36 that day.
- Liquid Glass after landscape: what is missing is the tint (relish-gpu/GLASS.md). Whether iOS leaves it out or the driver is still open; `glass-log.sh` now says which.
- `compute-test.sh --log` and `glass-log.sh` read the new drivers' logs; the image scripts take relish-gpu's bundle by default.

## 2026-12-28 (testing): macOS trackpad gestures (relish103); not tested on a phone yet
- Two fingers scroll with the phases and the coasting of a Mac's trackpad, and zoom when they move apart or together. Four fingers swipe: sideways to the next space, up to Mission Control, down to the
  app's windows, together or apart for Apps and the desktop. As before: tap, tap and drag, two-finger tap for a right click, three fingers drag, five switch to the touchscreen.
- The pointer no longer jumps when a finger is added or lifted, and three fingers wait 70 ms for a fourth before they hold the button.
- `kern.sweet_pad_gestures` (1 zoom, 2 four-finger swipes, 4 scroll phases and coasting; 7 is all) and `kern.sweet_pad_flip` (1 sideways, 2 up and down, 4 together and apart: the other way round).
- `iokit/Kernel/arm/hid/SweetPad.h` decides what the fingers mean; `tests/sweetpad-test.c` runs it on any computer (28 checks pass, 400,000 random touches among them). Whether WindowServer takes the zoom and
  swipe events from our service only a phone can show.

## 2026-12-28 (testing): macOS charges through the dock (relish101); not tested on a phone yet
- A USB-C PD brick plugged into the dock while it is in use was not noticed, depending on which way round the dock's plug was in the phone. For the change of power direction the PD chip's line has to be pinned to the
  plug's side, as OnePlus's driver does; ours did not, so with the plug on CC2 it always failed and PD stayed off until the dock was unplugged.
- The dock gave 5 V 500 mA where One UI gets 3 A: we now speak PD 3.0 first (down to 2.0 when the partner does), and say so when an offer is too small.
- The charger's input limit follows the PD contract, up to 3 A; it went by the plug's resistor alone. The battery still takes 2 A at most.
- The phone asks the dock now and then whether it has power, and asks for the change itself when the dock does not. Failed changes start the connection anew, at most twice in two minutes.
- `sysctl kern.sweet_pd` shows the contract and the charger's limit (the line that begins with PD); `kern.sweet_pd_rev=2` begins with PD 2.0 from the next plug-in on.
- Checked against a simulated dock: the old code fails with the plug on CC2 and stays at 500 mA on CC1, as on the phone in December; the new code reaches 3 A in both.

## 2026-12-28 (testing): apps from IPA files (Relish app 1.1, relish100); not tested on a phone yet
- **Install an app** in the Relish app: choose an IPA file, or share one to Relish from Files or Safari. `relish-ipa` unpacks it, signs every program in it ad hoc on the phone (`machosign.c`, our own:
  no Mac, no ldid), keeps the app's own entitlements as `resign-app.sh` does, and puts it into /Applications whole or not at all. An update keeps the data. Refused, with the reason: App Store-encrypted copies, apps for
  iPad, the simulator or a newer iOS, anything that would replace a system app, damaged files.
- **Installed apps**: every app that is not Apple's, with the switches **More memory** (Apple's two memory entitlements; the kernel sets no limit per app here anyway) and **JIT**; remove, for those installed here.
- relish-xnu: an app signed with `org.relish.jit` starts as if a debugger were attached (CS_DEBUGGED), which emulators look for; no StikDebug. `kern.sweet_jit` says the kernel has it. `kern.sweet_tweaks` (0) does the same for every
  process started afterwards: the ground for tweaks, used by nothing yet.
- Laid out in the app, not made yet: boot image, iOS version and driver updates from a server on one's own computer, and Install Sileo.
- Checked off the phone: the signer's hashes page by page and its DER entitlements against rcodesign's (the same bytes), 1,500 damaged programs, the installer and helper on Linux with 20 bad IPA files; the kernel files compile for iOS and macOS.

## 2026-12-28 (branch linux-test): kernels and boot images build on Linux
- `./build.sh` runs on Linux (x86_64 and arm64) after `bash scripts/linux/setup.sh` once: no root, no Xcode, about 2 GB. It installs clang 21 and Apple's open source linker and object
  tools (ld64, cctools) from conda-forge and builds mig from Apple's source. `scripts/linux/bin` stands in for xcrun, ditto, plutil and the like. The kernel takes nothing from Xcode's SDK.
- `./build.sh -device hotdogg -os iOS,macOS -kernelonly` compiles both kernels with nothing but the repos: the kernel SDK (KERNEL_SDK_BOOTSTRAP on a Mac) is made from Apple's libdispatch source
  (`scripts/linux/kernel-sdk.sh`). A boot image still needs your own files in local.conf, as on a Mac: the KDK, the phone's stock boot image and firmware, the device tree, iOS's kernelcache. Checked against the Mac's relish99: the same 27,801 exported symbols, the same segments, the same exported headers, the same prelink. **Not booted yet.**
- What differs: only Apple's clang can describe a type's layout to the kernel's allocator and add its bounds checks, so a kernel from Linux has less hardening against memory bugs. Mac builds are as before.
- `iig` (DriverKit's interface generator) is not open source: what it makes of XNU's own .iig files is kept in the kernel repo (`iokit/DriverKit/iig`); after changing one, `scripts/linux/iig-save.sh` on a Mac.
- Kernel source: makesyscalls.sh, the SHA-256 code, OSData.h and OSKext.cpp no longer assume Apple's awk and clang.
- Not on Linux yet: the GPU driver. The userland tools and the OS roots: see above.

## 2026-12-28 (testing): graphics memory, and the glass looked into (relish-gpu 397-401)
- relish-gpu 399 (works): backboardd held 3.3 GB of graphics buffers soon after a respring, 1.0-1.3 now. Freedreno's store of idle buffers stops at 384 MB, idle heap textures at 128 MB a heap.
  With Minecraft open 44 % of the memory is free instead of 26.
- Liquid Glass losing its frosted fill (open, paused): turning any app to landscape once does it, until a respring. The fills that read their shape from an image come out darker, those that compute it stay
  right. It is the driver, the cause is not found: 398 and 399 did not fix it. 401 (not tested) records the pictures the glass reads. The log is off unless `scripts/ios/glass-log.sh` turns it on.
- OnePlus 7 Pro: `--unified` for iOS there too (6 of the 8 GB instead of 5). Not tested; nothing since relish68 has run on that phone yet. Install relish-gpu 396 or newer first, without a respring, then the kernel.

## 2026-12-27 (testing): the Relish app (relish96)
- **Relish**, an app on iOS's Home Screen for the port's own settings (`relish-userland/ios/settings`, `scripts/ios/app-install.sh PHONE_IP`): resolution (828x1792,
  1179x2556), 60 / 90 Hz, touch boost, full speed, the savings with the screen off, Wi-Fi sleep, reduce transparency and motion, live readings, restarts. The root half,
  `relish-settingsd`, takes only these settings, from the app or root, saves them and sets them again at every start.
- The resolution changes with a respring, no reboot: `kern.sweet_fb_size`. A new size is on trial: back to 828x1792 by itself if SpringBoard does not stay up, or the phone is
  restarted before the app was opened at it.
- MobileGestalt answers the screen's size from a record of its own (24 bytes, `@oBbtJ8x+s1q0OkaiocPuog`) and the scale from the binary part of its cache: `mgtool screen W H SCALE` changes both and
  asks MobileGestalt anew. Without it everything was drawn at the new size with the old size's layout; with half of it (828 wide at @3x) SpringBoard froze, so a size is set only if all was taken.
- The first start at 1125x2436 froze: the GPU's memory pool (3 GB) ran out (backboardd 1.1 GB, the icon service 0.5 drawing every icon anew, photo analysis 0.4, the idle camera service 0.36), the icon
  service hung and SpringBoard waited for it. `relish-settingsd` now ends the idle ones before a respring and whenever less than 450 MB is left. `scripts/ios/freeze-check.sh` finds such things.
- relish-gpu 396 (works): unified memory. The driver takes its buffers from ordinary memory, not from the 3 GB set aside for the GPU (314 MB of it free at 1320x2868, the longest piece
  13 MB). The first attempts (relish9-12, 2026-12-11) drew garbage: with the old driver, and before relish73's fix for pages that become write-combined. The pool stays as the fallback.
- relish99 (works: 10 GB, no surface refused): relish98 booted with 10 GB but the screen stayed dark: the memory compressor claims as much kernel address space as there is memory, and the range screen and picture
  buffers are made in shrank from 1570 MB to about 880. The compressor has 4 GB at most on iOS now, the buffers about 2.9. `kern.sweet_surface_bytes`, `kern.sweet_surface_refused`.
- relish98 (dark screen): iOS gets 10 GB of the 12 on the 7T Pro 5G, not 8: the 2 GB block of the GPU's old pool (`--unified` in the manifest). 1 GB of low memory stays for the
  kernel and hardware video. macOS keeps its split until its driver is 396 or newer.
- relish97 (works): 1320x2868, as iPhone 16 Pro Max, 92 % of the panel's own 1440x3120 each way, in the app; the kernel also takes 1290x2796 (`relish-settingsd set size 1290x2796`).
- 1125x2436 is out of the app: iOS 27 does not support the iPhone X, and its layout came out wrong.
- relish-gpu 395 (works at 1179x2556): SpringBoard froze at both larger sizes also with 2 GB of graphics memory free. The driver's submit thread waited for itself: a log line about a slow wait took a
  lock the thread held already, once the GPU had 8 jobs waiting for over 20 ms. Small buffers refused in a respring no longer crash backboardd at once.
- 1179x2556 starts from a clean boot (1956 of 3015 MB of graphics memory free after it). The helper asked for the size before the display was up and had to begin again: it waits now.
- Kernel: the display's own scaling takes odd widths (the halves meet in the middle of a column), so 1125 and 1179 do not need the GPU for it.

## 2026-12-27 (testing): core 0 rests, and our helpers wait for interrupts (relish82)
- On the phone: core 0 went from 45 % busy to about 2, the others from about 10 to 5, interrupts from about 6500 a second to 1200, wland from 30 % of a core to 1;
  Wi-Fi and tap to wake work with every core powered off. The battery's current hardly moved (583 mA): what is left is not the processor.
- `sleep-test.sh` turns one part off after another with the display off, without a new kernel or a reboot. First run: 579 mA as it is; the sound path (silence, the
  amps) 26, the memory's top speed 29, the 5G modem in reset 108, but Wi-Fi goes with it until the next boot. Second: the main supplies (cx, mx), which adspd, slpid
  and wland raised to the top to start their processors and never lowered again, 28; the panel's own sleep 69; Wi-Fi lives on with our end of the modem's link off.
- By themselves from relish83 on (to test): with the display off, the memory's speed goes low after 1 s, the panel sleeps after 2 (out of it in about 40 ms), the speaker's
  stream, amps and clock stop after 5 s without sound. With the display on too: cx and mx go to nominal 90 s after the start, and PCIe1 off on hotdogg once Wi-Fi is up
  (the kernel powers it again before it loads the modem). `kern.sweet_quiet` 15: 4 memory, 8 panel. `kern.sweet_kthreads` says where unnamed threads wait.
- relish83 on the phone: 598 mA with the display off at the start, 375 now; sound is back within 121 ms. The unnamed threads: the vibration motor's looked for work every
  4 ms and en0's every 10 ms although its link has no poll; both wait now (relish84).
- relish84 on the phone: 319-328 mA in a quiet minute; the GPU slept 11 minutes in one go with GX off, no failures (its wake is still to be confirmed). The modem's link
  came back as thought, but its firmware did not start: our MHI rings were wrong against Linux's (event rings' read and write pointers swapped, no room given to the
  modem for its events, doorbells 4 bytes apart instead of 8, contexts shared with it through a cache). Fixed in relish85, to test. Volume keys are read a quarter as often
  with the display off.
- relish85 on the phone: the modem goes to M0, takes a command and starts a channel. Two mistakes of ours left, fixed in relish86 (to test): 65536-byte descriptors (16 bits: 0 to
  the modem) and event rings read through a cache that was only cleaned, never invalidated. And our end of its link costs ~80 mA (424 with it, 346 without): off by itself again once
  Wi-Fi is up; `helpers-install.sh PHONE_IP --modem-test` keeps it on for one boot.
- relish86: the modem says HELLO (Sahara) and our answers reach it; it refused the first image because our answer's status was 0x400, and END_OF_IMAGE was not answered with DONE.
  Both fixed in wland: eleven images went over (memory set-up, TrustZone, hypervisor, AOP, EFS). Then it asks for number 99, OnePlus's own "OEM NVBK": the partition
  mdm1oemnvbktmp, now `oemnvbk.img` beside the others (`scripts/ios/modem-file.sh`; `hotdogg-extras.sh` for new roots).
  With that it went on to the main program (qdsp6sw, 84 MB), which it asks for in one piece: more than wland allowed at once. Now sent straight from the file, and the 5G modem starts its
  own firmware (mission mode, MHI M0, its status line up), then crashes within 2 s (its crash line, twice). Wi-Fi goes on. Nothing talks to it yet: no calls, no mobile data.
- relish88, to test: the modem's link goes to rest as in OnePlus's driver before our end is turned off (MHI M3, PME_Turn_Off, PERST; `kern.sweet_pcie1_rest`). Not reached: the modem had crashed long before.
- **The 5G modem sleeps** (relish92): its own firmware, M3, D3hot, its link in L2/L3 and our end off; alive a minute later and not asking for its link. By itself at every start from
  now on, once Wi-Fi is up (`wland mdm-rest`, about 10 s beside it; `/var/local/modem.off`: only its link off). Measured with the display off in a quiet minute: **282 mA** (319 to 328 before, 598 at
  the start of this work); 329 and 489 in minutes when iOS was busy (`sleep-test.sh`, now three looks at the same).
- **The display controller rests** with the display off (relish93; by default from relish94 on): its clocks, the DSI PLL, its own PLL, and its rail (MMCX) down to LOW_SVS; the
  registers are kept, as its power domain stays on. Four rests, no failures, all of it back in 20 ms. `kern.sweet_mdss` (1 clocks, 2 DSI PLL, 4 own PLL and rail; 0: none),
  `kern.sweet_mdss_stats`. It saves nothing that can be measured: 279 to 309 mA with it on, 281 to 401 at rest, in turns.
- **106 mA with the display off** (relish95; 280 before, 598 at the start of this work), measured in turns: Wi-Fi asleep between the AP's beacons saves 79 mA (280 to 201; until now
  power save was off for good, so the receiver never rested; `/var/local/wifi-awake`: never), the storage's link hibernating after 10 ms without a request 92 (203 to 111;
  `kern.sweet_ufs_h8`, no errors, no timeouts). The storage's is set at every start by relish-settingsd ("Storage sleep" in the Relish app).
- iOS gets no motion samples with the display off, only raise to wake (backboardd 6 % CPU, slpid 5: iOS asks for 50 to 100 Hz with the phone locked). To test.
- The busy core after a start is iOS itself: WeatherWidget 26 %, duetexpertd 17, runningboardd 16, PosterBoard 9 and others, for some minutes.
- relish94: 289 mA in a quiet look. `sleep-test.sh` names what uses the processor and compares the controller on and at rest in turns. With the display off, slpid looks at the sensors 12 times a second instead
  of 24 and has gyro and compass slower while no app wants them; adspd (sound at rest) and btbridge look 8 times.
- relish92: relish91 brought the modem into M3, but it went down as its link was cut: it has to be put into D3hot first, as Linux does.
- relish91: the modem's rest. relish88 to 90 asked it for state 3 (M1, which it only enters by itself) in place of M3, which is number 5.
- relish90: **the 5G modem stays up on its own firmware** (2026-12-27; over 7 minutes, its crash line quiet, it answers commands). relish89 showed that it crashes 0.2 s after its start, before we say anything to it. Its firmware takes the event rings of its data hardware to be "all less the
  hardware's" up to "all less one": with the 2 and 0 its loader was content with, 2 up to 1. It now finds what OnePlus's driver gives it: 15 rings, 10 of them the hardware's, all
  channels described, message interrupts on. After a crash its link is trained anew (relish89 waited for the old one in vain). `scripts/ios/modem-test.sh PHONE_IP`.
- relish89: why it crashes. As OnePlus's driver does, it is given a buffer to write its reason into (`kern.sweet_pcie1_sfr`), its first 20 s are looked at every 5 ms, and
  after a crash its loader is asked for its memory (`/var/local/modem-dump` on the phone: private). All by `wland mdm-fw`.
- The GPU slept but did not wake properly on relish85 (first try failed, 1.2 s): its GMU was started over what the last run had left in its memory. OnePlus's driver holds it in
  reset and loads its firmware again out of every slumber; so do we now (relish86). It now starts and takes commands, but GX's
  power switch stops at its first step: with the rail held and the switch turned by hand (relish87) it came on, but the GMU still did not answer. relish88, to test: one block of its
  firmware, the starting values of its variables, lies in ordinary memory and was not loaded again; now all of it is. **It works** (5 of 5 rounds, awake
  again in 11 ms, and at a real lock and wake): on by itself from the next kernel on. `kern.sweet_gpu_sleep=2` tests five rounds, a job after each;
  `kern.sweet_gpu_sleep_stats` says what went wrong.
- relish84, to test, each behind its own switch: the GPU's power off with the display (`kern.sweet_gpu_sleep` 1; GX and its rails, as Linux's a6xx slumber; any work or
  the display wakes it, `kern.sweet_gpu_sleep_stats`), and the 5G modem's own firmware (`wland mdm-fw`): it was given up on because the link reads 0xffffffff once its
  loader runs, but the link trains again by itself and only its address and command register are gone, so the kernel now gives it both again. PCIe1 stays on until that is known.
- Core 0 never rested: from every boot on it spun in the kernel's idle loop, with the display on too. A core may only rest after it has had a first signal
  from itself, and our start-up sent that to cores 1 to 7 only. For the same reason no other core could signal core 0.
- The Wi-Fi, sound and sensor programs asked their hardware for news up to 1000 times a second each. They now sleep until its interrupt comes
  (`/dev/pmem`: PMEM_IRQS, PMEM_WAIT), and go back to asking by themselves where one does not come. Bluetooth and brightness look less often with the display off.
- Idle cores 1 to 7 are powered off with the display off by default, from half a minute after the boot.
- "Verbose boot" in the boot menu works for iOS too: iOS's own boot settings had verbose in them, so it stayed on whatever the switch said.
- Results of relish81 with the display off: 673 mA before, 661 with slower polls, 598 with the panel left alone, 628 with cores 1 to 7 powered off (230,000
  times without a failure): no gain from the cores yet, because core 0 spun and the helpers woke the others about 1600 times a second.

## 2026-12-27 (testing): less work with the display off (relish81)
- First part of system sleep. With the display off the phone still asked the touch chip for news 250 times a second, the keys 50 times, and sent a black
  picture to the panel 90 times a second. Now touch waits for its interrupt (with the display on too), the other polls are slower, and the panel keeps the
  black picture by itself. `kern.sweet_quiet` (default 3; bit 0 the polls, bit 1 the panel).
- Idle cores can be powered off instead of only stopped, with the states and times of OnePlus's own files; the shared timer of the chip wakes them.
  `kern.sweet_idle`: 0 no (default for now), 1 while the display is off, 2 always.
- `scripts/ios/sleep-test.sh PHONE_IP` measures each of these with the battery's gauge while the phone is locked, and lists what still wakes it.

## 2026-12-26 (testing): the ultra-wide and telephoto cameras (7T Pro 5G)
- relish78: both work in `camera-lens-test.sh`: 30 frames a second, right colours, and both focus motors move (the ultra-wide started in 134 ms, the telephoto in 189).
  Still to test: the two in the camera service (zoom to 3x in Camera, other apps).
- relish77 on the phone: the telephoto works (4208x3120, right colours). The ultra-wide got no power, because the kernel's list of power chip pins it may
  write lacked its two; and the telephoto's focus motor has another address than the main camera's. relish78 has both, and the address of
  the main camera's motor on modules made by O-Film, which was wrong too.
- The kernel drives the other two back cameras, the ultra-wide (IMX481, 4656x3496) and the telephoto (S5K3M5, 4208x3120): power, start,
  exposure, gain and their focus motors. Their start-up writes are read from the phone's own Android files (`scripts/ios/sensormodule.py`);
  the same reading of the main and front cameras' files gives exactly what Android was recorded doing. The sensors' control bus runs at 400 kHz
  instead of 100, so every camera should start faster; one that does not start that way is started again at 100.
- The Camera app goes over to the telephoto by itself from 2.5x zoom up (not in the dark), and back below 2.3x. The ultra-wide is there for apps that let
  you pick a camera; the Camera app gets its own 0.5x (below).
- The Camera app's 0.5x (first try): the app asks for iOS's combined "Back Triple Camera" and took the main camera alone without it.
  Apple's combined camera is three pictures at once; here it is a second name for our back camera, which changes lenses behind the zoom: the ultra-wide from
  0.5x up to 1x, the main camera from there, the telephoto from 2.5x. The picture stands still for a moment at a change. No kernel change and no reboot.
  First run on the phone (2026-12-26): iOS takes the triple camera and all three lenses ran from it. But a change of lens could put
  the threads that read and hand out the frames out of step, and at a later one they waited for each other for ever: a frozen preview, and the camera
  service ended when Camera was closed. The same with 3x before this. Fixed: 0.5x, 1x, 3x and the front camera without a crash since.
- 0.5x works on the phone (2026-12-26): it looks right at every lens. What is left is the main camera's focus.
- The main camera's focus pixels (relish80). The sensor has pairs of pixels that see through the left and the right half of the lens, and has been sending
  them beside every frame all along; the kernel captures them now, the way Android was recorded doing it. How far the two halves' pictures lie apart says which
  way the lens has to go and how far, without the search. The camera learns the distance for a step of the lens from its first ordinary searches. In a simulation a focus
  takes about 20 frames instead of 50 to 75, and a change in the picture that is not one of focus no longer starts a search. In the dark it searches as before.
  First run on the phone: they come with every frame, and their shift lies on a line against the lens's position (0.975). A focus still took about 35 frames, because it
  finished its fine check around the last thing in view and searched blank walls. To test: it goes after what is in view now, leaves the lens alone on a blank picture, goes the last
  bit in one step, and leaves the fine check out once the focus pixels have been right to within 6 steps. In the simulation: 10 to 25 frames.
- The camera service no longer sets up iOS's own photo processors at every start (our photos do not use them). It kept a processor busy for
  minutes and the service grew to 1.3 GB; now it stays at 310 MB over a minute of preview and is idle after Camera is closed. relish79, its time still to be read: the main camera's stabilizer stays on while the ultra-wide or telephoto is in use, so going back to 1x
  should take about 0.35 s instead of 0.7.
- `scripts/ios/camera-lens-test.sh PHONE_IP` takes a picture with each of them without iOS's camera.

## 2026-12-26 (testing): the camera's image processing on our own shader compiler
- With relish-gpu 391, which took compute shaders off metal2vulkan, only the camera service still used it. relish-gpu 392 compiles the kind of
  shader it was refused for (imageblocks) and the ones for 10-bit video. `scripts/ios/compute-test.sh` has five new tests for them;
  `--log` groups what is left by reason and copies those shaders to the Mac.
- All 23 tests are right on the phone, and the camera service's metal2vulkan pipelines went from 319 of about 5,100 to 22 of 446. relish-gpu 393
  takes nearly all of them: 10 of 1,632, and of the photo merging, which is drawing and had been left out here, 130 of 1,398 pipelines still go there.
- A GPU driver bug found on the way: a draw that differed from an earlier one only in its 17th or 18th texture got the earlier one's texture. The
  camera's photo merging uses that many in places. Fixed in relish-gpu 394, which also takes the rest of the merging off metal2vulkan: on the phone 4 of 920 compute
  pipelines and a couple of drawing are left there. The test for the bug is right and photos look normal.

## 2026-12-26 (testing): the flashlight works (7T Pro 5G)
- iOS hid it (the phone did not say it has a flash) and nothing drove the LEDs. `relish-userland/ios/jb/torchd.c` does now, at most 200 mA an LED
  (OnePlus's setting: 300, its limit 500), with the power chip's guards for heat, shorts and a weak battery on; the camera service passes on
  the brightness iOS asks for. `scripts/ios/flashlight-install.sh PHONE_IP`, no reboot; new roots get it too. Flash for photos: not yet.

## 2026-12-26 (testing): the microphone works in apps (7T Pro 5G)
- iOS had a microphone that was always silent: nothing drove the phone's. The sound daemon does now (`relish-userland/ios/adsp/mic.h`): it turns on
  the SLIMbus through the audio DSP, sets up the WCD9340 codec and captures through the DSP, only
  while an app listens. `scripts/ios/mic-test.sh PHONE_IP` installs it without a reboot, tries all eleven inputs and plays a recording on the
  Mac; apps get the microphone once that test has heard something. Works on the 7T Pro 5G: its microphones are analog inputs 1,
  3 and 4 (3 is the loudest and is used); the digital ones in OnePlus's configuration are not there.
- Apps could still not record: iOS's routes for an iPhone X want its codec to take several microphones at once and refused ours, which did not
  say how many it takes. The audio plug-in says four now and gives the one microphone on each (`mic-test.sh PHONE_IP --apps` records the way
  apps do). Voice Memos and Siri by voice work with it. The gain is 12 dB, 6 below OnePlus's; not yet judged with speech.
- The sound daemon can be replaced without a reboot: the new one takes over the running DSP.

## 2026-12-25 (testing): iOS's own OpenGL ES on our Metal driver (first run on the phone, 7T Pro 5G)
- OpenGL ES on iOS is drawn through Metal, by a renderer that asks the driver for private Metal ours lacked, so games needed ANGLE added
  to each of them. The driver answers it now (relish-gpu 375): OpenGL's shaders (iOS's own converter makes them Metal's), alpha test,
  point sprites, targets stored bottom up as windows are, separate depth and stencil buffers, copies between framebuffers.
- `scripts/ios/gl-reference.sh` (Mac only) draws 19 test pictures on the Mac's GPU, `scripts/ios/gl-test.sh PHONE_IP` draws them on the
  phone and compares. All 38 of their shaders build in both of our shader compilers.
- First run on the phone (2026-12-26): 9 of the first 17 pictures were right (sprites, two textures, cube maps, skinning, drawing into a
  texture and more), then the test stopped at the first OpenGL ES 1 shader. With relish-gpu 376 triangle fans, GL_RGB textures, stencil buffers
  and ES 1's textured drawing are right too. relish-gpu 377 adds the nearer half of the depth range (it was cut away, which
  would have broken most 3D games), 5_5_5_1 textures and gl_InstanceID from client memory: 18 of 19 right. Points were
  drawn upside down inside, as every Metal point sprite was; with relish-gpu 378 all 19 are right, in a window too. relish-gpu 379: a
  new window buffer could have short runs of black pixels (any app, not only OpenGL; 231 of 300 in a test made for it, none now). Smoothed edges (multisampling) stay
  off for OpenGL as for every app; the test checks them with that rule off.
- Balatro without ANGLE opened black: every frame the GPU was stopped and reset, and its frame went with the reset. Not OpenGL's fault, nor its
  own job: iOS copies its finished screen turned into a landscape app's direction through the kernel's scaler, every frame, and that copy mapped
  only a quarter of the picture for the GPU (pages counted as 16 KB, handed over as 4 KB). relish71 maps all of it: 696 turned copies with
  Balatro open, no GPU reset, the four checked ones exact, 1.7 ms each. The GPU copy is now
  checked against the CPU's for the first four of a kind instead of every time, and no longer sleeps and logs per copy. Any landscape app went
  through this. `gl-test.sh PHONE_IP big` draws passes as large as a game's (all right); `scripts/ios/gl-app.sh PHONE_IP APP` records what an app
  draws, its shaders, and where the GPU stopped. relish-gpu 380: a stencil without depth no longer loads and stores an unused depth buffer.
- Balatro still black with relish71: our driver gave shaders the wrong vertex data when an earlier attribute is not used (the position came
  from the color). Fixed in relish-gpu 381; `gl-test.sh PHONE_IP big` has a tenth pass for it.
- Balatro draws with relish-gpu 381 (all ten passes of `gl-test.sh PHONE_IP big` right), but showed only while the phone was turning. For a
  landscape app standing still iOS has the kernel's scaler turn each finished frame into the surface the display shows, and that copy went
  backwards, over the app's frame. relish72 turns it the right way round.
- relish72 works: Balatro shows while the phone is still. Some letters are missing (64-byte pieces of the text's vertex data are zeros);
  relish-gpu 382 logged where: the pages OpenGL keeps vertices in are uncached, and the zeros the kernel had filled them with were still in the
  CPU's cache and landed on the letters. The kernel changed such pages to uncached without a flush when it did several at once (Apple's
  chips do not need one). relish73 flushes them: all of Balatro's text is there, no line lost. (With 382 alone no text was left: it cleans the cache more often.)
- Geometry Dash World runs on iOS's own OpenGL too, without ANGLE. Cut the Rope, which had no levels before, shows them now.
- Minecraft runs at 17-20 frames a second in a world, with the GPU busy 8-15 ms of each frame's 50. Two costs found: its idle worker threads
  spin in sched_yield, and our driver turned its commands into the GPU's on the game's own thread, 14 ms a frame. relish74 (testing) lets a
  thread that only spins sleep 50-200 us at a time (`kern.sweet_yield_us`); the driver has a thread for that work already, used by backboardd,
  and an app gets it with its name in `/var/local/relish-nmb-replay-thread-for` (testing with minecraftpe).
- `scripts/ios/app-slow.sh PHONE_IP APP`: why an app is slow, in one 25 s run (frame times, CPU profile, scaler, clocks).
- relish-gpu 384: drawing shaders are built by our own translator from the start, metal2vulkan only for what it does not take
  (before, every one was compiled by both). To put an app back on metal2vulkan: its process name in `/var/local/relish-nmb-m2v-for`.
  Its first gl-test.sh run had two wrong pictures (gl_FragCoord and point sprites in OpenGL): fixed in relish-gpu 385, all pictures right.
- Stutter in the interface: a recording (60 s, 307 late frames) showed Core Animation's drawing thread on the four small cores for 58 % of
  its CPU time in late frames, with the big ones less than half used. The kernel did not know it as interface work (it has a priority, but no
  QoS), and sent any woken thread back to the small core it was on last. relish75 fixes both: 33 % instead
  of 58, 6.9 % of the frames late instead of 8.2. SpringBoard's main thread did not gain (26 % after 17). relish76: a small core
  no longer takes an interface thread that a big one is waking up for, and does not keep one for more than 2 ms. Both threads
  are on the small cores 8 % of the time now, and 3.8 % of the frames are late.
- relish-gpu 386: the compositor makes 241 pipelines with our own translator and 2 with metal2vulkan (45 before). The shaders of icons, widgets and
  SwiftUI get further, but most still need metal2vulkan. relish-gpu 387 takes those too, all but custom effects: icons 403 with
  ours and 20 with metal2vulkan, widgets 69 and 0.
- relish-gpu 388: a new kind of layer could stop the whole interface for up to a second while our translator built its shader (since
  384, when the phone had not saved it yet). Such shaders build about 20 times faster now. The slowest took 24 ms on the phone, after 1,038.
- relish-gpu 389 (testing): the thread that draws the interface waits less for the driver. A helper thread that only polled is gone (it used
  more of the big cores than the drawing itself), the one that does the work has the drawing thread's priority, and making a
  layer's texture no longer waits for the driver's lock.
  Games: textures that disappeared after a draw that went through metal2vulkan (since 384): Balatro and Cut the Rope are right again; Geometry
  Dash and Minecraft with 390. `install-plugin-ios.sh` refuses a bundle older than the driver it should contain.
- relish-gpu 391 (testing): compute shaders (blurs, Core Image, photo filters) no longer go through metal2vulkan, apart from kinds nothing on the
  phone has used yet. They are compiled when an app prepares them, not at first use, which could stop the picture for 100 to 690 ms.
  `scripts/ios/compute-test.sh PHONE_IP` checks 18 cases against the CPU (first run: 17 right,
  the 18th found that shaders could not read the last two bytes of a buffer whose length is not a multiple of four, drawing included: fixed); `--log` lists what still used metal2vulkan.
- relish-gpu 390 (works): Geometry Dash was black and Minecraft lacked most of its picture, both flickering (since 384). With some shaders the
  GPU was not told where the triangles are when it sorts them into screen tiles, so it left them out. The interface does not draw in tiles.
- `scripts/ios/gl-app.sh` records from the moment you press Return, takes part of an app's name, and several apps in one run.
- `scripts/ios/angle-app.sh APP --no-angle`: an app's other fixes (extra dylibs, iCloud entitlements) without ANGLE. Balatro put back to its
  original closed at launch: that has no entitlements.

## 2026-12-25 (testing): Stocks and online Siri work, App Store pages load; Weather widget to confirm
- Their requests to Apple need a signature that Apple's code cannot make on these phones (-42184). `relish-signd` makes it on the phone;
  `relishsign.dylib` in Stocks, its widget, newsd and the Weather widget asks it (one call replaced). `scripts/ios/signd-install.sh`:
  `--check` (Mac only), `PHONE_IP`, `PHONE_IP --test`. What it tells Apple is in the README's legal section.
  Stocks works; Apple accepted the setup under the name Relish (1.9 s on the phone, about 108 MB of memory).
- Online Siri (works, 2026-12-25): its login to Apple's Siri server failed at the same -42184. relish-signd keeps that session now, assistantd
  talks to the server itself. The server refused logins with our hardware ID (InvalidFingerprint) and takes one that names none. Refused
  logins are thrown away (Siri would send them again and again). `signd-install.sh PHONE_IP --test Siri`; tests end with Enter.
- App Store (its pages load, 2026-12-25): requests signed as a whole (`-[AMSMescalSession signData:bag:]`) go to relish-signd too.
  Apple turned down 11 of 17 page requests with 429, shown as "Cannot Connect". iOS keeps one store token now instead of asking for a new one
  per request (it kept trying for a Private Access Token, which this phone cannot get): 2 of 7 turned down in the next test. Both were the
  first page, and it failed: iOS allows one retry per request (AMSErrorDomain 306). Its count is reset before each of our three waits now.
  Test after that: one 429, waited 1.2 s, the page loaded; no page failed.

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
- relish70: the main camera's pictures are blurred at the sharpest place too, the front's (the same processing, no moving lens) are not
  (to test): after the first focus the stabilizer is compared on and off by turns and the sharper way kept; the kernel logs its gyro
  and the lens's position. A main camera photograph is the sharpest of the frames around the shutter.
- Main camera focus (in the log all four automatic searches end at the sharpest place, to confirm by eye; taps to test): it went past the sharp place and settled on a blurry one. A place's best frame counts
  now (a shaking hand takes sharpness away), the sensor's noise is taken off the measure, and a lens that ends far less sharp than it
  was there a moment ago searches again instead of staying. 2.5 to 4 s a search.
- Main camera focus, before that: one search in seven ended at the far end, blurry: the first place looked at still had
  the picture from before the lens went there in it. That one waits for the lens too now, and a search no longer ends early on it.
  The camera's threads ask for the fast processors (the frame rate fell to about 20 during a search).
- relish69: main camera focus (the motor answers and sharpness follows the lens; to confirm by eye). The lens never moved before: focus went to the image stabilizer's chip, but the focus motor is a chip
  of its own (LC898217XC or AK7374, by who made the camera module; the kernel finds out which). The search goes coarse to fine and
  waits for the lens to stop; a tap takes 2 to 3 s. For the 7 Pro as well (to test): its Android trace is where the commands come from.
- Main camera focus on the 7T Pro 5G (blurry, see above). iOS waits for each focus to be reported done before it asks for another, and we never
  reported one, so at most the first tap could work; the place of a tap was wrong too (a sixteenth of it, its corner). Tap to focus,
  tap and hold to lock, and lens positions from apps; it focuses again by itself about half a second after the scene changes, and
  finds the place faster (about 30 frames for a tap over the lens's whole travel).
- The camera's preview on the GPU, faster (30 frames a second, main and front): the first version gave about 21, because every
  frame waited three times for the GPU. One go a frame now, the next frame read meanwhile, and faster shaders; GPU driver 374.
- The camera's preview on the GPU (works): the picture from the sensor's frame and its turn to the screen (`camera_gpu.metal`), and in
  GPU driver 373 the conversion to RGB in the compositor. All three were done by the CPU for every frame.
- GPU driver 372 (works): Photos was black because it binds an empty buffer slot, which the driver took for an error and dropped every
  frame after the first. Also two-plane YCbCr pictures as textures, which its larger pictures are.
- GPU driver 371: copies from a buffer into a compressed texture.
- GPU driver 370: shaders with computed texel offsets, more writable texture formats, 16 written textures a stage. iOS's camera
  service crashed every minute without the first.
- Cameras on the 7T Pro 5G (work: preview and photos, main and front; no kernel change). Preview: iOS's Preview Scaler failed on every frame (-21774), its output is made
  by our hook now. Photos: Apple's photonic engine cannot start on our Metal (-16808), our finished still is passed past it.
  `scripts/ios/camera-pull.sh` records and shows which node of the graph drops frames. `scripts/ios/camera-install.sh PHONE_IP` puts in what its root lacks for the
  7 Pro's camera driver: ISP.mediacapture, the focus program, the camera profile and cameracaptured's launchd job. The two phones'
  camera nodes in the device tree are the same. The preview's pictures take less than half of the CPU time they did; `--update` puts in
  a new ISP.mediacapture without a reboot. The camera service was ended every 18 s: Apple's file of memory limits gives it 50 MB while idle,
  and our driver's GPU memory (470 MB after its shaders are built) counts as its own. The limit is 1500 MB now, and iconservicesagent's 200
  instead of 15 (ended the same way): `camera-memlimit.py`, `camera-install.sh PHONE_IP --limits` (works: one process all through
  a recording, both cameras). A photo asked for while another was being given had no picture, and frames owed at a stop went to the next
  session: fixed; photos were too dark (the darks are lifted, a lamp in the
  picture takes less light from the rest). Photos showed them black although the files were right: driver 372 (`photos-capture.sh`). The four frames of a photo nobody sees are not drawn (150 ms each). Open: the service ends itself when a stop takes over
  10 s; its log now names the node it waited for. The app is hidden unless MobileGestalt says `still-camera` (now in sweet-mgfix).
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
