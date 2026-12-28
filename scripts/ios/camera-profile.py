#!/usr/bin/env python3
"""camera-profile.py IN OUT: the phone's D73/AVCaptureSession.plist without what our Metal and ISP cannot do. Off: the video effects
(their CoreImage kernels end cameracaptured at its start), the software ISP, multi-frame photos, packed 10-bit stills. Can be run on
its own output."""
import plistlib, sys

raw = open(sys.argv[1], 'rb').read()
d = plistlib.loads(raw)
n = 0
common = d['AVCaptureDeviceCommonSettings']
for k in ('BackgroundBlurSupported', 'StudioLightingSupported', 'ReactionEffectsSupported', 'BackgroundReplacementSupported',
          'softISPSupported'):
    if common.get(k):
        common[k] = False
        n += 1


def walk(o):
    global n
    if isinstance(o, dict):
        for k, v in o.items():
            if v is True and k in ('DeepFusionSupported', 'HDRSupported', 'UsesPacked10BitFirmwareStillImageOutputPixelFormat'):
                o[k] = False
                n += 1
            else:
                walk(v)
    elif isinstance(o, list):
        for v in o:
            walk(v)


walk(d['AVCaptureDevices'])
plistlib.dump(d, open(sys.argv[2], 'wb'), fmt=plistlib.FMT_BINARY if raw.startswith(b'bplist') else plistlib.FMT_XML)
print(n, 'switched off')
