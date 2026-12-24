# Status

Updated 2026-12-24. ✅ works · 🟡 partly · ❌ not yet

## macOS 27 on hotdogg

| Area | | Notes |
|---|---|---|
| Boot to desktop | ✅ | |
| Touchscreen | ✅ | Trackpad mode by default; five fingers switch trackpad / touchscreen |
| DP dock (external display) | ✅ | `dpaux dock nopause notpg`; phone panel blanks while docked |
| Keychain | ✅ | Login keychain works (sandbox sentinel sysctl) |
| Speaker | ✅ | Phone speaker plays |
| Wi-Fi | 🟡 | Works; once failed to come up after a reboot |
| Metal / GPU | 🟡 | WindowServer can abort in NativeAdrenoMetal (App Store) |
| Text-to-speech voices | 🟡 | `say` works; voice extensions crash |
| Bluetooth | ❌ | Audio plugin parked |
| DP/HDMI audio | ❌ | Low priority |
| Rotation | ❌ | |
| Cellular data | ❌ | Planned |

## iOS 27.2 on hotdogg (OnePlus 7T Pro 5G McLaren)

| Area | | Notes |
|---|---|---|
| Boot to lock and home screen | ✅ | Passcode, widgets, App Library |
| Touch, 90 Hz display, rotation | ✅ | |
| Metal / GPU | ✅ | Own driver (relish-gpu). Control Center is still slow; Liquid Glass flickers now and then |
| Wi-Fi | ✅ | Joins by itself, 11 s after the lock screen shows |
| Bluetooth | ✅ | |
| Sound | ✅ | Speaker, haptics, mute switch. Microphone not confirmed |
| Hardware video | ✅ | H.264 and HEVC up to 1440p (Safari, YouTube) on its own display layer; hardware encoding too |
| Sensors | ✅ | Compass, level, wallpaper parallax, raise to wake, tap to wake. Tilt controls in games not tested |
| Charging, Battery Health | ✅ | |
| Smoothness | 🟡 | Some stutter in the interface; busy for a few minutes after a boot |
| Cameras | 🟡 | Not tested on this phone |
| Cellular | ❌ | The 5G modem drops off its bus while starting |
| System sleep | ❌ | The screen turns off, the phone does not suspend |

## iOS 27.2 on guacamole (OnePlus 7 Pro)

Moving over from its own repository; see relish-device-guacamole.
