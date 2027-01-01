#!/usr/bin/env python3
"""Add one of our boot jobs to a copy of the phone's /System/Library/xpc/launchd.plist.

  launchd-add-job.py IN OUT NAME [NAME ...]      NAME: adspd

IN is the plist pulled from the phone; OUT is written as a binary plist for pushing back (scp onto the existing file
keeps its owner and mode). The job definitions are the ones tools/mkios27root-mac.sh adds when building a root.
2026-11-17: the iOS 27 root was built without extras/fw/tfa98xx.cnt, so mkios27root-mac.sh left com.sweet.adspd out
and the speaker stack (adspd serve: ADSP boot, AFE, TFA amps, PCM ring) never starts at boot.
"""
import plistlib, sys

JOBS = {
    'adspd': ('/System/Library/LaunchDaemons/com.sweet.adspd.plist', {
        'Label': 'com.sweet.adspd', 'ProgramArguments': ['/var/local/bin/adspd', 'serve'], 'RunAtLoad': True,
        'KeepAlive': True, 'EnvironmentVariables': {'ADSPD_BOOT': '30'}, 'POSIXSpawnType': 'Interactive',
        'StandardOutPath': '/var/local/adspd.out', 'StandardErrorPath': '/var/local/adspd.out'}),
    # 2026-11-30 hotdogg: its root came without it, and locationd spun a core for good (mkios27root-mac.sh's job)
    'spinwatch': ('/System/Library/LaunchDaemons/com.sweet.spinwatch.plist', {
        'Label': 'com.sweet.spinwatch', 'ProgramArguments': ['/var/local/bin/spinwatch', 'locationd'], 'RunAtLoad': True,
        'KeepAlive': True, 'ProcessType': 'Background',
        'StandardOutPath': '/var/local/spinwatch.log', 'StandardErrorPath': '/var/local/spinwatch.log'}),
    # 2026-12-01 hotdogg sensors: slpid daemon (SLPI boot, file server, accel/gyro/mag into /var/run/sweet-sensors.bin).
    # No KeepAlive (a second SLPI boot in one boot is untried), out of jetsam's idle band (killed, the sensors PD's
    # watchdog would take the SLPI down, and a SLPI crash can stall the modem). Off: touch /var/local/slpid.disable.
    'slpid': ('/System/Library/LaunchDaemons/com.sweet.slpid.plist', {
        'Label': 'com.sweet.slpid', 'ProgramArguments': ['/var/local/bin/slpid', 'daemon'], 'RunAtLoad': True,
        'KeepAlive': False, 'EnvironmentVariables': {'SLPID_BOOT': '15'}, 'POSIXSpawnType': 'Interactive',
        'StandardOutPath': '/var/local/slpid.out', 'StandardErrorPath': '/var/local/slpid.out',
        'JetsamProperties': {'JetsamPriority': 190, 'JetsamMemoryLimit': -1}}),
    # 2026-12-26: the flashlight (relish-userland/ios/jb/torchd.c; flashlight-install.sh)
    'torchd': ('/System/Library/LaunchDaemons/com.relish.torchd.plist', {
        'Label': 'com.relish.torchd', 'ProgramArguments': ['/var/local/bin/torchd', 'serve'], 'RunAtLoad': True,
        'KeepAlive': True, 'ThrottleInterval': 10, 'POSIXSpawnType': 'Interactive',
        'StandardOutPath': '/var/local/torchd.out', 'StandardErrorPath': '/var/local/torchd.out'}),
    # 2026-12-27: the root half of the Relish app (relish-userland/ios/settings; app-install.sh)
    'settingsd': ('/System/Library/LaunchDaemons/org.relish.settingsd.plist', {
        'Label': 'org.relish.settingsd', 'ProgramArguments': ['/var/local/bin/relish-settingsd', 'serve'], 'RunAtLoad': True,
        'KeepAlive': True, 'ThrottleInterval': 10, 'POSIXSpawnType': 'Interactive',
        'StandardOutPath': '/var/local/relish-settingsd.out', 'StandardErrorPath': '/var/local/relish-settingsd.out'}),
    # 2026-12-31: iPhone Storage in Settings (relish-userland/ios/settings/relish-storaged.m; storage-install.sh). In the place of Apple's job, which launchd
    # leaves out here (_LimitLoadToDeviceTree filesystems:e-apfs). Started when Settings asks
    'storaged': ('/System/Library/LaunchDaemons/com.apple.spaceattributiond.plist', {
        'Label': 'com.apple.spaceattributiond', 'ProgramArguments': ['/var/local/bin/relish-storaged'], 'POSIXSpawnType': 'Interactive',
        'MachServices': {'com.apple.spaceattributiond': True, 'com.apple.spaceattributiond.public': True},
        'StandardOutPath': '/var/local/relish-storaged.out', 'StandardErrorPath': '/var/local/relish-storaged.out'}),
    # 2026-12-25: signatures for Stocks and the Weather widget (relish-userland/ios/signd; signd-install.sh)
    'signd': ('/System/Library/LaunchDaemons/org.relish.signd.plist', {
        'Label': 'org.relish.signd', 'RunAtLoad': True, 'KeepAlive': True, 'POSIXSpawnType': 'Interactive',
        'ProgramArguments': ['/var/local/bin/relish-signd', '-home', '/var/local/signd', '-roots', '/var/local/signd/roots.pem'],
        'StandardOutPath': '/var/local/signd/log', 'StandardErrorPath': '/var/local/signd/log',
        'JetsamProperties': {'JetsamPriority': 100, 'JetsamMemoryLimit': -1}}),
    # 2027-01-01: the fingerprint sensor under the screen (relish-userland/ios/fp/serve.c; finger-install.sh)
    'fpd': ('/System/Library/LaunchDaemons/org.relish.fpd.plist', {
        'Label': 'org.relish.fpd', 'ProgramArguments': ['/var/local/bin/relish-fpd', '/var/local/fp', 'serve'], 'RunAtLoad': True,
        'KeepAlive': True, 'ThrottleInterval': 10, 'POSIXSpawnType': 'Interactive', 'ExitTimeOut': 25,
        'StandardOutPath': '/var/local/relish-fpd.out', 'StandardErrorPath': '/var/local/relish-fpd.out',
        'JetsamProperties': {'JetsamPriority': 190, 'JetsamMemoryLimit': -1}}),
    # the unified log of the first 240 s of every boot (mkios27root-mac.sh's job): wifid's auto-join decisions
    'bootlog': ('/System/Library/LaunchDaemons/com.sweet.bootlog.plist', {
        'Label': 'com.sweet.bootlog', 'RunAtLoad': True, 'KeepAlive': False, 'POSIXSpawnType': 'Interactive',
        'ProgramArguments': ['/bin/zsh', '-c', '[ -e /var/local/bootlog.on ] || exit 0; exec > /var/local/boot-oslog.txt 2>&1; '
                             'for p in /usr/local/bin/oslog /var/local/bin/oslog; do '
                             '[ -x $p ] && exec $p -t 240; done; echo no oslog']}),
}

src, dst, names = sys.argv[1], sys.argv[2], sys.argv[3:]
with open(src, 'rb') as f:
    plist = plistlib.load(f)
for n in names:
    if n not in JOBS:
        sys.exit(f'unknown job {n} (known: {", ".join(JOBS)})')
    key, job = JOBS[n]
    print(('replaced: ' if key in plist['LaunchDaemons'] else 'added: ') + job['Label'])
    plist['LaunchDaemons'][key] = job
with open(dst, 'wb') as f:
    plistlib.dump(plist, f, fmt=plistlib.FMT_BINARY)
