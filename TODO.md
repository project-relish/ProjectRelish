# hotdogg macOS 27: later list

Things to come back to after clamshell docking (see `DP-HANDOFF.md`) is done. Not in priority order inside each group.

## Next (after the vclaude2 test)
- **Touch mode:** trackpad mode by default, and a five-finger touch toggles between trackpad and touchscreen (absolute)
  mode, at any time, docked or not. Today the mode only follows DP on/off (SweetHID `setClamshell`, called from
  `kern.sweet_fb_dp_on`). Plan: SweetHID starts in trackpad mode; a 5-contact touch-down toggles `fPad` (with a haptic
  tick and an IOLog line); docking no longer forces the mode, it only updates the pointer bounds.

- **Bluetooth audio plugin:** `/System/Library/Audio/Plug-Ins/HAL/BTAudioHALPlugin.driver` is parked in
  `/var/local/disabled-audio-plugins/`. coreaudiod's plugin looks up the Mach service `com.apple.BTAudioHALPlugin.xpc`
  about once a second forever; launchd answers "No such process" (the Bluetooth daemon that vends it is not running
  on this port), which costs ~50 % coreaudiod + ~70 % launchd. Put it back when Bluetooth works, or make the plugin back off.

## Fix
- **Audio**
  - Speakers, earpiece, mics and headset on macOS, through the ADSP (`userland/audio`, `userland/adsp`). Reuse what the iOS
    port already has working.
  - (2026-12-10: the phone speaker already plays on macOS, e.g. `say`, even with sweetaudio=0.)
- **Audio over DP/HDMI to the dock/TV (low priority):** the DP audio engine (downstream `dp_audio`, MDP `HDMI_DP_CORE_SELECT`), shown as an
    output device that appears and disappears with the external display.
- **WindowServer robustness** (with the docking work, if not already done): vsync delivery can stall ("vsyncs sent 0", which
  is behind the boot stuck on the Apple logo), and a killed WindowServer leaves a stale IOMobileFramebufferUserClient behind.
- **Leftovers from the DP bring-up:** the 500 mA PD contract (ask the dock for real charging power), reliability when the dock
  is plugged in before boot, and FAT/exFAT mounting for USB drives on the dock.

## Features
- **Rotation of the internal display**
  - Reuse the iOS port's sensor-DSP path for the accelerometer.
  - A small daemon (sweet-rotated) with debounce and hysteresis decides the orientation.
  - SweetFramebuffer supports 0/90/180/270 and tells macOS the display can rotate, so the Rotation menu appears and
    WindowServer handles the mode swap.
  - SweetHID rotates touch to match.
  - Disabled while docked (clamshell).
- **External display modes from the EDID:** 1080p120, 1440p120, 3840x1080@120 (may need CVT-RB2 timings) and 5120x1440@60.
  - This dock gives x2 lanes, so the ceiling is HBR3 x2, about 13 Gb/s.
  - Anything wider than 2560 needs the dual-mixer path LM2+LM3 -> MERGE_3D_1 -> INTF0.
  - The pixel clock, MDP clock vote, TU/MSA and timing should all come from the selected mode.
- **VideoToolbox on the Venus video block:** hardware H.264/HEVC decode (up to 4K60) and encode (about 4K30).
  - Smooth video in Safari and QuickTime.
  - Required for Final Cut Pro H.264/HEVC export; ProRes may export in software.
- **Final Cut Pro (for fun)**, in four milestones: it launches (needs a Metal device that passes its checks), a 1080p project
  plays back, a ProRes export finishes, then H.264/HEVC through Venus.
- **iServices groundwork:** give the port a clean, stable identity of its own: serials, a built-in en0 with a stable MAC, and
  persistent NVRAM. Expect iMessage/FaceTime/Apple Pay/Find My to need Apple-silicon attestation, which the phone does not
  have. App Store and iCloud sign-in may partly work. No FairPlay bypass, and no copying another device's identity.

## Speed (measure first: per-frame compose time, emulation traps per instruction and process, which core WindowServer runs on)
1. **Hardware-layer compositing:** let the MDP's VIG/DMA pipes blend the layers instead of the kernel compositing on the CPU
   (3-25 ms per frame today).
2. **Emulation hot spots:** about 5-9k traps a second of ARMv8.4 LDAPUR/STLUR, mostly in WindowServer. Patch or rewrite the
   hottest call sites.
3. **GPU:** real Metal on the Adreno 640 (it sits at 0% busy today).
4. **Scheduling and frequency:** WindowServer and the foreground app on the 2.96 GHz prime core at full clock; check the
   CPU governor.

## What to strive for: a daily-drivable pocket Mac
The target is a phone you can dock at a desk and use like a 2018/2019 MacBook Air, then undock and carry. That means:
- **Dock and go always works:** plugging and unplugging (dock first, TV first, at boot, while asleep) never needs a reboot,
  and the desktop moves cleanly between the panel and the TV.
- **A responsive desktop at 1080p60:** compositing off the CPU and the emulation hot spots fixed. That is about what makes it
  feel like the Air rather than a demo.
- **Sleep and wake, and battery:** screen-off/lid-close behaviour, CPU idle states, charging over PD while docked, and
  thermals that hold clocks on a dock.
- **Peripherals:** Bluetooth keyboard and mouse, and USB 3 keyboard/mouse/drives through the dock.
- **Audio everywhere:** phone speakers and headset undocked, the TV/dock when docked.
- **Video plays smoothly:** VideoToolbox on Venus.
- Then the fun extras: rotation, high-refresh external modes, Final Cut Pro.

Parked (curiosity only): multiple external displays. The chip has 2 DP streams via MST; the work dock mirrors one stream to
all 3 outputs, as One UI does.

## 2026-12-10 (vkeychain-sentinel1)
- DONE: keychain sentinel sysctl works; corey's login keychain created + set as default/login (as root keychain too).
- DONE: five-finger trackpad/touchscreen toggle works.
- Wi-Fi did not come up on one boot after `ssh guacmac reboot` (ssh timed out); fine after another reboot. Intermittent; watch for it.
- `security delete-keychain` on a missing keychain aborts (Abort trap 6). Minor.
- Phone clock reads 3 h behind Eastern (time zone probably Pacific).
- Sentinel patch is applied by tools/mkmacos27kernel.sh, not committed into sweet_amfi.c yet: fold into source in the Relish move.
