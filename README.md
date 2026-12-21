# Project Relish

macOS 27 and iOS 27.2 on Snapdragon phones, with a native XNU kernel port. A hobby project, not affiliated with Apple
or OnePlus. Nothing here is for sale, and no Apple files are in these repositories: the build uses the Apple
software you supply yourself.

## Devices

| Device | Codename | SoC | macOS 27 | iOS 27.2 |
|---|---|---|---|---|
| OnePlus 7T Pro 5G McLaren | `hotdogg` | SM8150 (855+) | Boots to the desktop | see STATUS |
| OnePlus 7 Pro | `guacamole` | SM8150 (855) | Boots to the desktop | see STATUS |

What works and what doesn't is in [STATUS.md](STATUS.md); what changed is in [CHANGELOG.md](CHANGELOG.md).

## Repositories

| Repo | What |
|---|---|
| [ProjectRelish](https://github.com/project-relish/ProjectRelish) | This one: `build.sh`, device manifests, build scripts, docs |
| [relish-xnu-sm8150](https://github.com/project-relish/relish-xnu-sm8150) | XNU kernel for SM8150 (Apple's xnu-12377 + the port) |
| [relish-shim](https://github.com/project-relish/relish-shim) | Boot shim and boot-image tools (ADT, payload, Android boot wrapper, kext prelinker) |
| [relish-userland](https://github.com/project-relish/relish-userland) | Daemons and tools that run on the phone |
| [relish-device-hotdogg](https://github.com/project-relish/relish-device-hotdogg) | OnePlus 7T Pro 5G McLaren config |
| [relish-device-guacamole](https://github.com/project-relish/relish-device-guacamole) | OnePlus 7 Pro config |

Every repo has `main` (tested) and `testing` (work in progress).

## Building

Clone all the repos next to each other, copy `local.conf.example` to `local.conf` and point it at your own copies of
the inputs Relish never ships (Apple's KDK, your phone's stock boot image and firmware, ...). Then:

```
./build.sh -device hotdogg -os macOS,iOS,Android -bootonly            # kernels + one boot image for all three
./build.sh -device hotdogg -os macOS -bootonly -nokernel               # boot-args / device tree / shim changes only
```

One boot image holds every OS you list, compressed, behind the boot menu (iOS + macOS together is ~35 MB). The menu
has an **Options** screen (verbose boot, no Metal, no dock, 4 CPUs, ...) from `boot-options.conf`: switch them on the
phone, no rebuild. Other options: `-console` (verbose macOS), `-ram NNg`, `-gpuum` (test: GPU memory from system RAM, 10 GiB for
macOS on 12 GB phones), `-name vN`. The image goes to `../out` (or
`RELISH_OUT`) and the flash commands are printed at the end.

**Not yet:** building the OS roots (`-rootonly` / full build), `-os auto`. Until then the old scripts under
`scripts/` build the roots.

**External display (macOS):** `sh ../relish-userland/macos/dock/install-dockd.sh <host>` builds `dpaux` and installs
`relish-dockd`, which docks and undocks by itself and writes the monitor's modes to `/var/local/dp/modes.txt`
(see docs/gpu-memory-and-display.md). Since relish20 the monitor's own preferred mode and refresh are driven and the
modes show in System Settings > Displays (built, not yet tested on a monitor).

**Display refresh and speed checks (on the phone, no rebuild):** `sysctl kern.sweet_fb_refresh` says whether the
display timer is locked to the panel (hotdogg: ~89.6 Hz) and why not; `sysctl kern.sweet_fb_relock=1` measures again,
or `=11148` sets the period in microseconds (respring after). Without the kernel's IOAudio2 stand-in (`sweetaudio=0`)
iOS keeps the counter's own 19.2 MHz timebase so clock reads don't trap into the kernel (the HakiosAudio HAL plug-in is
fine with either; `sweettb24=1` forces the old 24 MHz). `kern.sweet_gpu_spin_us` sets how long a GPU fence wait spins
before sleeping (default 0).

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
