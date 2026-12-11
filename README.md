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
| [relish](https://github.com/project-relish/relish) | This one: `build.sh`, device manifests, build scripts, docs |
| [relish-xnu-sm8150](https://github.com/project-relish/relish-xnu-sm8150) | XNU kernel for SM8150 (Apple's xnu-12377 + the port) |
| [relish-shim](https://github.com/project-relish/relish-shim) | Boot shim and boot-image tools (ADT, payload, Android boot wrapper, kext prelinker) |
| [relish-userland](https://github.com/project-relish/relish-userland) | Daemons and tools that run on the phone |
| [relish-device-hotdogg](https://github.com/project-relish/relish-device-hotdogg) | OnePlus 7T Pro 5G McLaren config |
| [relish-device-guacamole](https://github.com/project-relish/relish-device-guacamole) | OnePlus 7 Pro config |

Every repo has `main` (tested) and `testing` (work in progress).

## Building

Clone all the repos next to each other, then:

```
./build.sh -device hotdogg -ram 12g -os macOS
```

**Not wired up yet.** This first snapshot (2026-12-10) holds the code exactly as it was built; `build.sh` reads the
manifest and prints what it would do. The scripts under `scripts/` still expect the old folder layout until they
are moved over to this one.

## History

This project continues [ios-guacamole](https://github.com/coreycusick/ios-guacamole) and the hotdogg port; their
NOTES.md files hold the full development log. Credits for the code this builds on are in [CREDITS.md](CREDITS.md).

## Licence

Our own code: MIT ([LICENSE.txt](LICENSE.txt)). Apple's open-source code in the kernel keeps its APSL-2.0 licence;
other third-party code keeps its own (see CREDITS.md).
