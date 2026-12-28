#!/usr/bin/env python3
"""Put cameracaptured's launchd job back into a copy of the phone's /System/Library/xpc/launchd.plist.

  camera-camjob.py IN OUT OS_ROOT_TAR CACHE

Our roots leave the job out (mkios27root-mac.sh). It is read from your own os-root.tar (kept in CACHE for the next time). Its memory
limits come from com.apple.jetsamproperties.D73.plist, not from here (camera-memlimit.py).
"""
import os, plistlib, sys, tarfile

src, dst, tar, cache = sys.argv[1:5]
KEY = '/System/Library/LaunchDaemons/com.apple.cameracaptured.plist'
if os.path.exists(cache):
    job = plistlib.load(open(cache, 'rb'))
else:
    job = None
    with tarfile.open(tar, 'r:') as t:
        for m in t:
            if m.name.endswith('System/Library/xpc/launchd.plist'):
                job = plistlib.load(t.extractfile(m))['LaunchDaemons'][KEY]
                break
    if not job:
        sys.exit('no launchd.plist in ' + tar)
    plistlib.dump(job, open(cache, 'wb'))
d = plistlib.load(open(src, 'rb'))
print(('replaced: ' if KEY in d['LaunchDaemons'] else 'added: ') + job['Label'])
d['LaunchDaemons'][KEY] = job
plistlib.dump(d, open(dst, 'wb'), fmt=plistlib.FMT_BINARY)
