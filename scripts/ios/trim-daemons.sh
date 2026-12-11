#!/bin/sh
# Leave background daemons out of the phone's launchd.plist (OneiOS's recommended trims: the galaxy-s26 profile, kernel
# 0053's defaults, the A56 fork's idle jobs; plus the analytics daemons). Matches jobs by executable name, in every section of the plist. Takes effect at the next reboot.
# Keeps the original on the phone as /System/Library/xpc/launchd.plist.pre-trim (first run only).
#   sh tools/trim-daemons.sh            trim
#   sh tools/trim-daemons.sh --restore  put the original back
# Run on the Mac in the repo folder.
set -eu
cd "$(dirname "$0")/.."
H="-o HostName=192.168.0.69 guac"
P=/System/Library/xpc/launchd.plist
if [ "${1:-}" = "--restore" ]; then
	ssh $H "cp -p $P.pre-trim $P && echo restored $P; ls -l $P"
	exit 0
fi
W=$(mktemp -d /tmp/trim.XXXXXX)
# the aonsensed stand-in (userland/jb/aonsense-stub.c), built and installed first
SDK=$(xcrun --sdk iphoneos --show-sdk-path)
xcrun --sdk iphoneos clang -arch arm64e -mios-version-min=16.0 -isysroot "$SDK" -O2 -fblocks \
	userland/jb/aonsense-stub.c -o "$W/aonsense-stub"
codesign -f -s - "$W/aonsense-stub"
python3 tools/pac/lower-macho.py "$W/aonsense-stub"
ssh $H 'cat > /var/local/bin/aonsense-stub.new && chmod 755 /var/local/bin/aonsense-stub.new && mv /var/local/bin/aonsense-stub.new /var/local/bin/aonsense-stub' < "$W/aonsense-stub"
ssh $H "[ -f $P.pre-trim ] || cp -p $P $P.pre-trim; cat $P.pre-trim" > "$W/launchd.plist"
python3 - "$W/launchd.plist" "$W/launchd.new" <<'PYEOF'
import os, plistlib, sys
src, dst = sys.argv[1:3]
names = {'biomed', 'modelcatalogd', 'analyticsd', 'audioanalyticsd', 'wifianalyticsd', 'inputanalyticsd',
         'geoanalyticsd', 'photoanalysisd', 'mediaanalysisd', 'suggestd', 'siriknowledged', 'spotlightknowledged',
         'spotlightknowledged.updater', 'tipsd', 'triald', 'tailspind', 'followupd', 'gamed', 'parsec-fbf',
         'intelligenceflowd', 'intelligenceplatformd'}
# OneiOS's other recommendations (kernel 0053's defaults, the A56 fork's idle jobs, the S25/S26 profiles), by label:
labels = {'com.apple.PerfPowerServices', 'com.apple.mediaanalysisd', 'com.apple.mediaanalysisd.service',
          'com.apple.intelligenceflowd', 'com.apple.intelligenceplatformd', 'com.apple.accessibility.axassetsd',
          'com.apple.prngseedd', 'com.apple.corespotlightservice', 'com.apple.biomed',
          'com.apple.modelcatalogd', 'com.apple.analyticsd', 'com.apple.photoanalysisd', 'com.apple.suggestd',
          'com.apple.siriknowledged', 'com.apple.spotlightknowledged', 'com.apple.spotlightknowledged.updater',
          'com.apple.tipsd', 'com.apple.triald', 'com.apple.tailspind', 'com.apple.followupd', 'com.apple.gamed',
          'com.apple.parsec-fbf',
          # OneiOS userland/config/daemons.toml group "telemetry" (osanalyticshelper used 55-103 % of a CPU for
          # minutes after a Wi-Fi join there); crash reports are still written by ReportCrash, nothing is uploaded
          'com.apple.osanalytics.osanalyticshelper', 'com.apple.osanalytics.osanalyticshelper.agent',
          'com.apple.analyticsagent', 'com.apple.audioanalyticsd', 'com.apple.cloudtelemetryd',
          'com.apple.diagnosticextensionsd', 'com.apple.diagnosticspushd', 'com.apple.ecosystemanalyticsd',
          'com.apple.geoanalyticsd', 'com.apple.hangtelemetryd', 'com.apple.inputanalyticsd',
          'com.apple.libsqlite3.dbtelemetryd', 'com.apple.perfpowermetricd', 'com.apple.rtcreportingd',
          'com.apple.symptomsd-diag', 'com.apple.usbctelemetryd', 'com.apple.wifianalyticsd',
          'com.apple.wirelessinsightsd'}
with open(src, 'rb') as f:
    pl = plistlib.load(f)
found, found_labels = set(), set()
for section, jobs in pl.items():
    if not isinstance(jobs, dict):
        continue
    for key in list(jobs):
        job = jobs[key]
        if not isinstance(job, dict):
            continue
        prog = job.get('Program') or (job.get('ProgramArguments') or [''])[0]
        exe = os.path.basename(prog)
        if exe in names or job.get('Label') in labels:
            print(f"drop {section}: {job.get('Label')} ({exe})")
            del jobs[key]
            found.add(exe)
            found_labels.add(job.get('Label'))
# com.apple.aonsensed stays, running userland/jb/aonsense-stub.c instead: with no aonsensed service at all,
# locationd's AONSense client loops reconnecting while holding the queue the rest of locationd waits on (Maps hangs).
for section, jobs in pl.items():
    if isinstance(jobs, dict):
        for key, job in jobs.items():
            if isinstance(job, dict) and job.get('Label') == 'com.apple.aonsensed':
                services = sorted((job.get('MachServices') or {}).keys())
                job.pop('Program', None)
                job['ProgramArguments'] = ['/var/local/bin/aonsense-stub'] + services
                job['StandardErrorPath'] = '/var/local/aonsense-stub.log'
                job.pop('Disabled', None)
                print('aonsensed: runs /var/local/bin/aonsense-stub for', ', '.join(services) or '(no Mach services!)')
print('not in the plist:', ', '.join(sorted((names - found) | (labels - found_labels))) or 'none')
with open(dst, 'wb') as f:
    plistlib.dump(pl, f, fmt=plistlib.FMT_BINARY)
PYEOF
ssh $H "cat > $P.new && chown root:wheel $P.new && chmod 644 $P.new && mv $P.new $P && ls -l $P $P.pre-trim" < "$W/launchd.new"
echo "trimmed; reboot to apply:  ssh -o HostName=192.168.0.69 guac reboot"
