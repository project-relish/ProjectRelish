# OnePlus 7 Pro (`guacamole`): status

✅ works · 🟡 partly or not tested · ❌ not yet

Snapdragon 855, Adreno 640, 8 GB. Device repo:
[relish-device-guacamole](https://github.com/project-relish/relish-device-guacamole). [All devices](../../STATUS.md)

Updated 2026-12-24, on Relish's own kernel (relish68). What is newer (microphone, flashlight, all cameras, OpenGL games, the Relish app,
power saving, 6 GB for iOS) is in the shared code but has only run on the 7T Pro 5G so far.

## iOS 27.2

| Area | | Notes |
|---|---|---|
| Boot to lock and home screen | ✅ | Passcode works |
| Touch, rotation, brightness, Night Shift | ✅ | |
| Metal / GPU | ✅ | Own driver (relish-gpu), as on the 7T Pro 5G |
| Wi-Fi, Bluetooth | ✅ | |
| Sound, haptics | ✅ | Speaker. Microphone not confirmed |
| Hardware video | ✅ | H.264 and HEVC |
| Sensors | ✅ | Compass, level, raise to wake, tap to wake |
| Location | ✅ | From Wi-Fi and the modem's GPS (about 100 m indoors) |
| Cameras | 🟡 | Main and pop-up front camera take photos; the preview is not smooth; no ultra-wide or telephoto |
| Memory | 🟡 | iOS gets about 5 of the 8 GB, the GPU about 2 |
| Root on APFS | 🟡 | Not tested; it runs from HFS+ partitions |
| Cellular | ❌ | No calls, SMS or data |
| NFC | ❌ | |
| System sleep | ❌ | The screen turns off, the phone does not suspend |

## macOS 27.2

Works on the older port. Relish's own build includes it since relish68 (2026-12-24) and is being tested. An APFS root is not tested yet.
