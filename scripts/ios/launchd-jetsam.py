#!/usr/bin/env python3
"""Give jobs a fixed jetsam band in a copy of the phone's /System/Library/xpc/launchd.plist.

  launchd-jetsam.py IN OUT PRIORITY LABEL...

launchd puts a daemon without JetsamProperties in the idle band (0) whenever it holds no transaction, and resets a band
the daemon sets for itself (wland's memorystatus_control call returned 0, yet JetsamEvent showed it at 0, idle). Under
memory pressure jetsam kills band 0 first (hotdogg 2026-11-30: wland killed for vm-compressor-thrashing, and a wland
started again cannot boot the modem DSP twice: no Wi-Fi until a reboot). PRIORITY 19 = JETSAM_PRIORITY_CRITICAL.
The memory limit is lifted too (-1). IN is pulled from the phone; OUT is written as a binary plist.
"""
import plistlib
import sys

src, dst, prio, labels = sys.argv[1], sys.argv[2], int(sys.argv[3]), sys.argv[4:]
with open(src, 'rb') as f:
    plist = plistlib.load(f)
for label in labels:
    jobs = [j for j in plist['LaunchDaemons'].values() if j.get('Label') == label]
    if len(jobs) != 1:
        sys.exit(f'{label}: {len(jobs)} jobs with that label')
    jobs[0]['JetsamProperties'] = {'JetsamPriority': prio, 'JetsamMemoryLimit': -1}
    print(f'{label}: JetsamProperties {jobs[0]["JetsamProperties"]}')
with open(dst, 'wb') as f:
    plistlib.dump(plist, f, fmt=plistlib.FMT_BINARY)
