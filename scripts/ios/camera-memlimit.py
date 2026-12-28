#!/usr/bin/env python3
"""camera-memlimit.py IN OUT: the phone's com.apple.jetsamproperties.D73.plist with idle memory limits that fit our GPU driver.

launchd takes a service's limits from this file, not from its job's JetsamProperties. Our driver's GPU memory and shaders count as
the service's own memory, so a service that has just built its shaders is far over Apple's idle limit and the kernel ends it, without
a crash report ("exceeded mem limit: InactiveHard 50 MB (fatal)"): cameracaptured every 18 s, holding about 470 MB of GPU memory.
Can be run on its own output."""
import plistlib, sys

LIMITS = {'com.apple.cameracaptured': 1500, 'com.apple.iconservices.iconservicesagent': 200}     # MB while idle

raw = open(sys.argv[1], 'rb').read()
d = plistlib.loads(raw)
jobs = d['Version4']['Daemon']['Override']
for label, mb in LIMITS.items():
    if label not in jobs:
        sys.exit(label + ': not in this file')
    old = jobs[label].get('InactiveHardMemoryLimit')
    jobs[label]['InactiveHardMemoryLimit'] = mb
    print(f'{label}: {old} MB -> {mb} MB while idle')
with open(sys.argv[2], 'wb') as f:
    plistlib.dump(d, f, fmt=plistlib.FMT_BINARY if raw.startswith(b'bplist') else plistlib.FMT_XML, sort_keys=False)
