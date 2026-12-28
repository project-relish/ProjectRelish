#!/bin/bash
# OpenGL ES on ANGLE for one app (2026-11-27): add /usr/lib/libsweet-glapp.dylib (userland/gpu: eagl.c + gl_angle.c,
# ANGLE on Vulkan / Turnip) to the app's executable on the phone, re-signed ad hoc with the executable's own
# entitlements. The original stays as EXECUTABLE.pre-angle next to it. Run on the Mac; the phone is `ssh guac`.
#   tools/angle-app.sh /Applications/Name.app            add ANGLE
#   tools/angle-app.sh /Applications/Name.app --undo     put the original back
#   EXTRA_DYLIBS="/usr/lib/libX.dylib ..." tools/angle-app.sh ...   also load these (e.g. libsweet-skquiet.dylib)
#   ENTS=ents.plist tools/angle-app.sh ...                sign with these entitlements instead (an app installed without
#                                                         its IPA's, e.g. iCloud: CloudKit traps in CKContainer)
#   tools/angle-app.sh /Applications/Name.app --no-angle  no ANGLE (iOS's own OpenGL ES on relish-gpu 378 or later), only what else
#                                                         the app needs: EXTRA_DYLIBS, and iCloud entitlements if its executable has none
#                                                         (written here: its bundle ID, and the containers it names)
# ios-sweet, MIT.
set -euo pipefail
APP=${1:?usage: angle-app.sh /Applications/Name.app [--undo | --no-angle]}
P="-o HostName=${PHONE_IP:-192.168.0.69} guac"
TOOLS=$(cd "$(dirname "$0")" && pwd)
W=$(mktemp -d /tmp/angle-app.XXXXXX)
trap 'rm -rf "$W"' EXIT

ssh $P "cat \"$APP/Info.plist\"" > "$W/Info.plist"
EXE=$(plutil -extract CFBundleExecutable raw "$W/Info.plist")
echo "app $APP, executable $EXE"

if [ "${2:-}" = "--undo" ]; then
	ssh $P "cd \"$APP\" && [ -f \"$EXE.pre-angle\" ] && mv \"$EXE.pre-angle\" \"$EXE\" && echo restored"
	exit 0
fi

# start from the original if ANGLE was added before
ssh $P "cd \"$APP\" && if [ -f \"$EXE.pre-angle\" ]; then cat \"$EXE.pre-angle\"; else cat \"$EXE\"; fi" > "$W/$EXE"
if [ -n "${ENTS:-}" ]; then cp "$ENTS" "$W/ents.plist"; else codesign -d --entitlements :- "$W/$EXE" > "$W/ents.plist" 2>/dev/null || true; fi
if [ "${2:-}" = "--no-angle" ]; then
	# an executable without entitlements: CloudKit stops an app at launch that asks for a container it is not entitled to (Balatro)
	if ! grep -q icloud-container-identifiers "$W/ents.plist"; then
		python3 - "$W/Info.plist" "$W/$EXE" "$W/ents.plist" <<'PY'
import plistlib, re, sys
app = plistlib.load(open(sys.argv[1], 'rb'))['CFBundleIdentifier']
try: e = plistlib.load(open(sys.argv[3], 'rb'))
except Exception: e = {}
# the same as resign-app.sh gives an app that has none
team = e.get('com.apple.developer.team-identifier') or 'SWEET00000'; me = e.get('application-identifier') or team + '.' + app
named = {m.decode() for m in re.findall(rb'(?<![\w.])iCloud\.[A-Za-z0-9][A-Za-z0-9._-]+[A-Za-z0-9]', open(sys.argv[2], 'rb').read())}
boxes = sorted(named | {'iCloud.' + app})
e.update({'application-identifier': me, 'com.apple.developer.team-identifier': team, 'keychain-access-groups': e.get('keychain-access-groups') or [me], 'get-task-allow': True,
     'com.apple.developer.icloud-services': ['CloudKit', 'CloudDocuments'], 'com.apple.developer.icloud-container-environment': 'Production',
     'com.apple.developer.icloud-container-identifiers': boxes, 'com.apple.developer.ubiquity-container-identifiers': boxes})
plistlib.dump(e, open(sys.argv[3], 'wb'))
print('entitlements written for', app, '| iCloud containers:', ', '.join(boxes))
PY
	fi
else
	python3 "$TOOLS/insert-dylib.py" "$W/$EXE" /usr/lib/libsweet-glapp.dylib
fi
for extra in ${EXTRA_DYLIBS:-}; do python3 "$TOOLS/insert-dylib.py" "$W/$EXE" "$extra"; done
if [ -s "$W/ents.plist" ]; then
	codesign -f -s - --entitlements "$W/ents.plist" "$W/$EXE"
else
	codesign -f -s - "$W/$EXE"
fi
ssh $P "cat > \"$APP/$EXE.new\"" < "$W/$EXE"
ssh $P "cd \"$APP\" && { [ -f \"$EXE.pre-angle\" ] || cp -p \"$EXE\" \"$EXE.pre-angle\"; } && mv \"$EXE.new\" \"$EXE\" && chmod 755 \"$EXE\" && ls -l \"$EXE\" \"$EXE.pre-angle\""
echo "done: open the app; undo with: tools/angle-app.sh \"$APP\" --undo"
