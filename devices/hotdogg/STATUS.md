# OnePlus 7T Pro 5G McLaren (`hotdogg`): status

Updated 2026-12-26. ✅ works · 🟡 partly or not tested · ❌ not yet

Snapdragon 855+, Adreno 640, 12 GB. Files, board notes and the install guide are in
[relish-device-hotdogg](https://github.com/project-relish/relish-device-hotdogg). [All devices](../../STATUS.md)

## iOS 27.2

| Area | | Notes |
|---|---|---|
| Boot to lock and home screen | ✅ | Passcode, widgets, App Library |
| Touch, 90 Hz display, rotation | ✅ | |
| Metal / GPU | ✅ | Own driver (relish-gpu). Control Center is still slow; Liquid Glass flickers now and then |
| OpenGL games | ✅ | iOS's own OpenGL ES, no ANGLE: Balatro, Geometry Dash World, Cut the Rope, Minecraft. Needs relish-gpu 390 and kernel relish73 |
| Wi-Fi | ✅ | Joins by itself, 11 s after the lock screen shows |
| Bluetooth | ✅ | |
| Sound | ✅ | Speaker, microphone (Voice Memos, Siri), haptics, mute switch |
| Hardware video | ✅ | H.264 and HEVC up to 1440p (Safari, YouTube) on its own display layer; hardware encoding too |
| Sensors | ✅ | Compass, level, wallpaper parallax, raise to wake, tap to wake. Tilt controls in games not tested |
| Charging, Battery Health | ✅ | |
| Smoothness | 🟡 | Some stutter in the interface; busy for a few minutes after a boot |
| Cameras | 🟡 | Main and pop-up front camera: preview and photos work. Ultra-wide (0.5x) and telephoto (3x) work on kernel relish80. Focus still slow |
| Flashlight | ✅ | With brightness. No flash for photos yet |
| Stocks | ✅ | Needs `relish-signd` (`scripts/ios/signd-install.sh`) |
| Siri | ✅ | Online, by voice, with `relish-signd`; no Apple Account needed |
| App Store | 🟡 | Browsing works with `relish-signd`. No sign-in or downloads |
| Cellular | ❌ | The 5G modem runs its own firmware and sleeps; nothing talks to it yet |
| System sleep | ❌ | The screen turns off and most of the hardware rests (106 mA, from 598), but the phone does not suspend |
| Fingerprint | ❌ | Begun: a finger can be added and is found again, unlocking works and refuses a wrong finger (relish138); adding in the Relish app is to be tested (docs/fingerprint.md) |

## macOS 27.2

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
