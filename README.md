# Project Relish

iOS 27.2 and macOS 27 on Snapdragon phones, with a native XNU kernel port. A hobby project, not affiliated with Apple
or OnePlus. Nothing here is for sale, and no Apple files are in these repositories: the build uses the Apple
software you supply yourself.

## Devices

| Device | Codename | SoC | iOS 27.2 | macOS 27 |
|---|---|---|---|---|
| OnePlus 7T Pro 5G McLaren | `hotdogg` | SM8150 (855+) | see STATUS | Boots to the desktop |
| OnePlus 7 Pro | `guacamole` | SM8150 (855) | Works, see STATUS | Works on the older port |
| OnePlus 7T Pro (no 5G) | `hotdog` | SM8150 (855+) | Not tested: looking for a tester | Not yet |

What works and what doesn't is on each phone's status page, listed in [STATUS.md](STATUS.md); what changed is in [CHANGELOG.md](CHANGELOG.md).

## Repositories

| Repo | What |
|---|---|
| [ProjectRelish](https://github.com/project-relish/ProjectRelish) | This one: `build.sh`, device manifests, build scripts, docs |
| [relish-xnu-sm8150](https://github.com/project-relish/relish-xnu-sm8150) | XNU kernel for SM8150 (Apple's xnu-12377 + the port) |
| [relish-shim](https://github.com/project-relish/relish-shim) | Boot shim and boot-image tools (ADT, payload, Android boot wrapper, kext prelinker) |
| [relish-userland](https://github.com/project-relish/relish-userland) | Daemons and tools that run on the phone |
| [relish-device-hotdogg](https://github.com/project-relish/relish-device-hotdogg) | OnePlus 7T Pro 5G McLaren config |
| [relish-device-guacamole](https://github.com/project-relish/relish-device-guacamole) | OnePlus 7 Pro config |
| [relish-device-hotdog](https://github.com/project-relish/relish-device-hotdog) | OnePlus 7T Pro config (not tested) |

Every repo has `main` (tested) and `testing` (work in progress).

## Building

Clone all the repos next to each other, copy `local.conf.example` to `local.conf` and point it at your own copies of
the inputs Relish never ships (Apple's KDK, your phone's stock boot image and firmware, ...). Then:

```
./build.sh -device hotdogg -os iOS,macOS,Android -bootonly            # kernels + one boot image for all three
./build.sh -device hotdogg -os macOS -bootonly -nokernel               # boot-args / device tree / shim changes only
```

### Linux (experimental)

The same scripts as on a Mac, on x86_64 and arm64, without Xcode. A kernel, boot image and iOS root made on Fedora have started on a OnePlus 7 Pro
([issue 2](https://github.com/project-relish/ProjectRelish/issues/2)); please say how it goes for you. `guacamole` is the OnePlus 7 Pro; for the 7T Pro 5G write `hotdogg`. The kernel's branch is `main`.

```
sudo apt install build-essential curl git python3 perl bzip2 xz-utils gcc-aarch64-linux-gnu      # Debian, Ubuntu
mkdir relish && cd relish
git clone -b testing https://github.com/project-relish/ProjectRelish.git
git clone -b main https://github.com/project-relish/relish-xnu-sm8150.git
git clone -b testing https://github.com/project-relish/relish-shim.git
git clone -b testing https://github.com/project-relish/relish-userland.git
git clone -b testing https://github.com/project-relish/relish-device-hotdogg.git
git clone -b testing https://github.com/project-relish/relish-device-guacamole.git
cd ProjectRelish
bash scripts/linux/setup.sh                                            # once, about 2 GB
./build.sh -device guacamole -os iOS,macOS -kernelonly                 # both kernels: needs nothing else
./build.sh -device guacamole -os iOS,Android -bootonly                 # a boot image: needs your own files in local.conf
```

The whole way to a phone that starts iOS, step by step (iOS's files, firmware, root, `local.conf`, boot image, and what to do when it stops at the Apple logo): [docs/hfs-roots.md](docs/hfs-roots.md).
Relish's own programs (Wi-Fi, sound, Bluetooth ...) build there too, with `bash scripts/linux/userland.sh`.

`KERNEL_SDK_BOOTSTRAP` and `MACOS_FIREHOSE` in `local.conf` are not used on Linux. Kernels built there lack some of Apple's memory hardening, which only Apple's
clang can add (CHANGELOG, 2026-12-28). The GPU driver, the Relish app and sbkeep need a Mac to build; an iOS root made on Linux ([docs/hfs-roots.md](docs/hfs-roots.md)) takes them, ready made, from release 1.0.

One boot image holds every OS you list, compressed, behind the boot menu (iOS + macOS together is ~35 MB). The menu
has an **Options** screen (verbose boot, no Metal, no dock, 4 CPUs, ...) from `boot-options.conf`: switch them on the
phone, no rebuild. Other options: `-console` (verbose macOS), `-ram NNg`, `-gpuum` (test: GPU memory from system RAM, 10 GiB for
macOS on 12 GB phones), `-name vN`. The image goes to `../out` (or
`RELISH_OUT`) and the flash commands are printed at the end.

**Not yet:** building the OS roots (`-rootonly` / full build), `-os auto`. Until then the old scripts under
`scripts/` build the roots.

**External display (macOS):** `sh ../relish-userland/macos/dock/install-dockd.sh <host>` builds `dpaux` and installs
`relish-dockd`, which docks and undocks by itself and writes the monitor's modes to `/var/local/dp/modes.txt`
(see docs/gpu-memory-and-display.md). Since relish123 the monitor is a display of its own beside the phone's screen, as on any Mac:
arrange, mirror, size and rate are in System Settings > Displays (tested on hotdogg with an Odyssey G9 at 3840x1080 at 120 Hz over a
two-lane dock). `relish-screens phone off` (or `on`) switches the phone's screen off in macOS.

**Speed on macOS:** `bash scripts/macos/move-prof.sh IP "what changed"` moves a window by itself and counts the frames that reach the
phone's screen (45 s; about 63 a second with relish128). `build.sh` makes no image of a kernel with instructions the Snapdragon 855
does not have (`scripts/check-cpu-insns.sh`).

**Display refresh and speed checks (on the phone, no rebuild):** `sysctl kern.sweet_fb_refresh` says whether the
display timer is locked to the panel (hotdogg: ~89.6 Hz) and why not; `sysctl kern.sweet_fb_relock=1` measures again,
or `=11148` sets the period in microseconds (respring after). `kern.sweet_gpu_spin_us` sets how long a GPU fence wait spins
before sleeping (default 0).

**Clock and sound (iOS):** the counter runs at 19.2 MHz, Apple's audio code assumes 24 MHz, so the kernel presents 24 MHz
(relish65+; `sweettb24=0` in the boot-args turns that off). `bash scripts/ios/tb24-install.sh PHONE_IP` (then reboot) patches
the system's clock read so that it scales the counter itself instead of trapping; a newly built root has it already.
`kern.sweet_tb_user` 1/0 switches it live. `bash scripts/ios/audio-check.sh PHONE_IP` while something plays checks the rate.
`bash scripts/ios/camera-install.sh PHONE_IP` (then reboot) installs the cameras in iOS; `--check` shows what they said. `camera-lens-test.sh PHONE_IP` takes a picture with the ultra-wide and the telephoto by themselves.
`bash scripts/ios/signd-install.sh --check`, then with `PHONE_IP`, then `PHONE_IP --test Stocks` or `AppStore` or `Siri`: signed requests for Stocks
(works), the Weather widget and looking around in the App Store (its pages load; no sign-in or downloads), and Siri's login to its server (works; see `relish-userland/ios/signd`; needs `brew install go cmake`).
`bash scripts/ios/safari-check.sh PHONE_IP` records why a video app hangs or stays black (logs, stacks, sound flow).
`bash scripts/ios/lock-check.sh PHONE_IP` records locking and waking (kernel and system log).
`bash scripts/ios/player-capture.sh PHONE_IP` captures what the lock screen's Now Playing player draws; `player-replay.sh PHONE_IP` replays it step by step
and counts GPU hangs.
`bash scripts/ios/control-center.sh PHONE_IP` measures Control Center's GPU time per pass and compares the driver's tile memory
rules (relish-gpu 368+).
(`sweetaudio=0` is only the old kernel audio device; sound comes from the HakiosAudio plug-in and `adspd`.)

**After a panic or a sudden reboot:** `sysctl -n kern.sweet_log_prev` shows the previous boot's last 256 KiB of
console log, panic text included (relish39+).

**Hardware video (Venus, testing, by hand):** `sysctl kern.sweet_venus_step=4` powers the codec and starts its firmware,
`=5` decodes `/var/tmp/venus-test.264` (raw Annex B H.264) and writes the first picture to
`/var/tmp/venus-frame0.nv12`, `=3` shuts it down; `sysctl kern.sweet_venus_state` shows what happened.
`tools/venus/nv12-to-ppm.py` turns the picture into a PPM. The firmware itself never goes in a repo.
Programs reach the decoder through the kernel's `SweetVenus` IOKit service (relish35+); `tools/venus/venus-uc-test.c`
(built by `scripts/ios/venus-uc-test-build.sh`) is the reference client. VideoToolbox uses it through `video/vtvenus`
(ios-redfin's decoder plug-in, MIT): `scripts/ios/vtvenus-build.sh`, then `scripts/ios/vtvenus-install.sh PHONE_IP`.
The hardware scaler (display writeback) is being brought up with `tools/mdp/mdpwb.c` (`scripts/ios/mdpwb-build.sh`;
on the phone `mdpwb probe|on|test|off`, needs boot-arg sweetpmem=1). From relish45 the kernel does the same for the scaler
stand-in's YUV -> BGRA requests (`bsd/dev/sweet_mdpwb.c`; `sysctl kern.sweet_mdpwb`).
Video as a hardware display layer is being brought up with `tools/mdp/mdplayer.c` (`scripts/ios/mdplayer-build.sh`; on
the phone `mdplayer probe|test`). From relish56 the kernel does it on iOS (`sysctl kern.sweet_fb_video`).
From relish57 it scans the decoded picture at its full size, not CoreAnimation's smaller copy.
Smoothness, measured with the same swipes every time (relish112+): `sh scripts/ios/swipe-test.sh PHONE_IP pages 3 "what is being tried"`.
Played swipes with a score: `sh scripts/ios/swipe-test.sh PHONE_IP pages|widgets|cc` (relish112+); what the threads do meanwhile: `sh scripts/ios/swipe-prof.sh PHONE_IP`, then `python3 scripts/ios/swipe-prof.py DIR`. Pictures of the screen: `sh scripts/ios/shot.sh PHONE_IP`.
Stutter: `sh scripts/ios/hitch.sh PHONE_IP` (relish58+) records late frames while you use the phone and reports what caused them.

`bash scripts/ios/helpers-install.sh PHONE_IP` builds and installs the Wi-Fi, sound, sensor, Bluetooth and brightness programs (from the next boot). It also turns on the row in Settings > Wi-Fi > (i) that says 2.4 or 5 GHz.
`bash scripts/ios/carplay-log.sh PHONE_IP` records what iOS does while a CarPlay screen connects.

`bash scripts/ios/app-install.sh PHONE_IP` installs the Relish app (relish96+): resolution, refresh rate, speed and battery settings on the Home Screen, after the next restart.
It also installs apps from IPA files (unencrypted ones; App Store downloads are refused), signed on the phone itself, with three switches per app: more memory, JIT (relish100+, not tested yet), and System app. An app is a user app unless that last one is on: the Home Screen can delete it, with its data. Apps put into /Applications by hand can be moved with the same switch.
`bash scripts/ios/app-install.sh --build` only compiles it.

`bash scripts/ios/finger-install.sh PHONE_IP` (7T Pro 5G, relish138+; the glass bubble from relish139): the fingerprint sensor under the screen unlocks iOS and, from relish140, works as Touch ID in apps (`touchid-install.sh`, to be tested); fingers are added in Settings > Touch ID & Passcode or in Relish > Fingerprint. It needs files from your own phone: [docs/fingerprint.md](docs/fingerprint.md).
Logs and free space: `relish-clean`, installed with the app, keeps iOS's and our logs short by itself and warns when under 1.6 GB is free; by hand in the app under Storage, or `relish-clean status|now` on the phone.
HEIC pictures (not tested on a phone yet): `bash scripts/ios/heic-install.sh PHONE_IP`, back with `PHONE_IP remove`; needs FFmpeg 8.1 built for iOS (`FFMPEG=FOLDER`) and the Venus decoder installed. Its test on a Mac: `video/heic/tests/run.sh`.

**Recovery** (testing, relish133+; starts on the 7T Pro 5G, not tried on the 7 Pro): the boot menu's Recovery button. Checks iOS's disk, shows the log from before this start, restarts, powers off; it changes nothing on the disk. `build.sh` puts it into every boot image with iOS
(`relish-userland/recovery`, needs clang; a boot menu built since 2026-12-31).
**Updating iOS, apps and data kept** (testing, relish134+, 27.3.1 needs relish135+; 7T Pro 5G only so far): `python3 scripts/ios/ios-update.py PHONE_IP FOLDER --look`, then without `--look`, then recovery's Update iOS. FOLDER is the new version after `ios27-source-tars.sh` and `IOS27_RESEARCH=FOLDER bash scripts/ios/ios27-overlays.sh`.
**Is a new iOS ready for Relish?** Download the iPhone 14 Pro's IPSW, then `bash scripts/ios/ios27-source-tars.sh FILE.ipsw` and `python3 scripts/ios/ios-patch-check.py FOLDER` (it prints the folder). Nothing is installed.

**Updates over Wi-Fi** (testing, relish105+): `server/relish-server pair` on the Mac shows an address and a code for the Relish app (Updates > Update server); `server/relish-server run` then waits for the phone. Boot images, the
graphics driver, helpers and your own IPA files come through it. It serves only your own builds. Without it everything works as before, with fastboot and the scripts.
App icons that came out wrong: `bash scripts/ios/icons-fresh.sh PHONE_IP` makes iOS draw all of them anew; `icons-look.sh` records what the graphics driver draws them with. `notif-log.sh` records what iOS does when an app asks about notifications.
**Sileo** is not installed by default: Relish app > Sileo and tweaks.
iOS roots, also on Linux, on a partition or in a file: [docs/hfs-roots.md](docs/hfs-roots.md). The programs that only a Mac can build (graphics driver, helpers, the Relish app, sbkeep) are in this project's
[releases](https://github.com/project-relish/ProjectRelish/releases); the Linux scripts download them by themselves.
macOS: `bash scripts/macos/macos27-helpers-install.sh PHONE_IP` (Wi-Fi, sound, Bluetooth, brightness; `--build` only compiles, `--log` after a restart), `sh ../relish-userland/macos/dock/install-dockd.sh guacmac PHONE_IP` (monitors).

Battery use with the display off: `bash scripts/ios/sleep-test.sh PHONE_IP` (relish95+), then unplug and lock the phone for 8 minutes; `--log` shows the result.
Flashlight (works on the 7T Pro 5G): `bash scripts/ios/flashlight-install.sh PHONE_IP` lights the LEDs, installs it and asks for a respring; `--check` says what each side did.
Microphone (works on the 7T Pro 5G; run it once without an option first): `bash scripts/ios/mic-test.sh PHONE_IP` installs and tests it, `--again` only tests, `--apps` installs it and records the way apps do, `--check` after recording in an app.

Sensors: `bash scripts/ios/slpid-install.sh PHONE_IP` (then reboot), `--log` shows when each came up, the Wi-Fi start and failed power votes (`kern.sweet_rpmh_diag`);
`sh scripts/ios/motion-pull.sh PHONE_IP` records what iOS asks of them.
Tap to wake (two taps from relish141): `bash scripts/ios/tapwake.sh PHONE_IP` (`--undo`; `--log` records tap and raise to wake).
`sysctl kern.sweet_hid_motion_mute` (relish59+): motion services that send no events, a bit per slot.
`sh scripts/ios/health-pull.sh PHONE_IP` fetches today's crash reports and the memory and storage counters.
iPhone Storage in Settings: `bash scripts/ios/storage-install.sh PHONE_IP` (then restart; no boot image), `--check` records what happens while the page is open. New roots and the Relish app's installer have it.
More room for iOS where its root is a file (7T Pro 5G; relish132+): `bash scripts/ios/root-grow.sh android GIB` with the phone in Android, build and flash a boot image, then `root-grow.sh ios PHONE_IP`. Apps and data stay; it cannot be made smaller again.

Home screen pages, widgets and the App Library stay built (`sbkeep`): `bash scripts/ios/sbkeep-install.sh PHONE_IP`; no boot image needed.
Hardware encoding goes through VideoToolbox's encoder slot (`vtvenc`, installed by the same script; probe `vtenc_test`).
Test clips with reference CRCs: `scripts/ios/venus-clips.sh` (needs ffmpeg; output in the gitignored `research/video/`).

`bash scripts/commit-all.sh "MESSAGE"` commits every Relish repo at once (checks for files that must stay out first), `--push` pushes them.

## Contributing

Porting Relish to another phone, or fixing something: see [CONTRIBUTING.md](CONTRIBUTING.md) and the
[porting guide](https://project-relish.github.io/porting.html).

## History

This project continues [ios-guacamole](https://github.com/coreycusick/ios-guacamole) and the hotdogg port; their
NOTES.md files hold the full development log. Credits for the code this builds on are in [CREDITS.md](CREDITS.md).

## Licence and legal

Our own code: MIT ([LICENSE.txt](LICENSE.txt)). Apple's open-source code in the kernel keeps its APSL-2.0 licence;
other third-party code keeps its own (see [CREDITS.md](CREDITS.md)).

Project Relish is unofficial and not affiliated with or endorsed by Apple, Google, OnePlus or Qualcomm. iOS, macOS,
Mac and iPhone are trademarks of Apple Inc.; Android is a trademark of Google LLC. These repositories hold no Apple
software, firmware or images: you download Apple's software yourself, under your own account and Apple's licence
terms, and build on your own machine. Never sell a phone running it. Things this project will not do: bypass
FairPlay or App Store encryption, spoof Apple device identity or attestation, or emulate the Secure Enclave towards
Apple's servers.

One thing comes near that line, so here is exactly what it does. Stocks, News, Weather and the App Store sign their requests to Apple with code
of Apple's that does not run on these phones. The optional `relish-signd` runs Apple's own Mac version of that code on the phone
to make the signature. It calls itself Relish, uses a made-up hardware ID that is the same on every Relish phone and blank serial
numbers, uses no Apple Account and decrypts nothing. If Apple refuses it, it stops. Online Siri needs one step more: a
login to Apple's Siri server, made with the same code. It names no hardware at all. No attestation is faked, and no serial number of
a real device is used there. iOS itself shows the phone's own OnePlus model and serial number, never an Apple one. Apple's files are downloaded from Apple by whoever
builds it and are in no repository.
