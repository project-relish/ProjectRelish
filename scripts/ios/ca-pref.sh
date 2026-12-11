#!/bin/sh
# Set (or remove) a Core Animation default for the render server and restart it:
#   sh tools/ca-pref.sh KEY true|false|delete
# Written into backboardd's and the global domains of mobile and root, and /private/var/preferences/.GlobalPreferences
# (the any-user file backboardd reads); cfprefsd is restarted so the new values are read, then backboardd.
# Each file's original is kept once as FILE.pre-capref. 2026-12-07 (GPU cost experiments: CARendererDeepBuffers).
set -eu
KEY=${1:?usage: ca-pref.sh KEY true|false|delete}; VAL=${2:?usage: ca-pref.sh KEY true|false|delete}
H="-o HostName=192.168.0.69 guac"
W=$(mktemp -d /tmp/capref.XXXXXX)
for F in /private/var/mobile/Library/Preferences/com.apple.backboardd.plist \
         /private/var/mobile/Library/Preferences/.GlobalPreferences.plist \
         /private/var/root/Library/Preferences/com.apple.backboardd.plist \
         /private/var/preferences/.GlobalPreferences.plist; do
	ssh $H "[ -f '$F' ] && { [ -f '$F.pre-capref' ] || cp -p '$F' '$F.pre-capref'; cat '$F'; } || true" > "$W/p.plist"
	python3 - "$W/p.plist" "$KEY" "$VAL" <<'PYEOF'
import plistlib, sys, os
p, key, val = sys.argv[1:4]
d = plistlib.load(open(p, 'rb')) if os.path.getsize(p) else {}
if val == 'delete': d.pop(key, None)
else: d[key] = (val == 'true')
plistlib.dump(d, open(p, 'wb'), fmt=plistlib.FMT_BINARY)
PYEOF
	owner=mobile:mobile; case "$F" in /private/var/root/*|/private/var/preferences/*) owner=root:wheel;; esac
	mode=600; case "$F" in /private/var/preferences/*|/private/var/root/*) mode=644;; esac
	# an existing file is rewritten in place (its owner and mode stay); a new one gets the usual ones
	ssh $H "if [ -f '$F' ]; then cat > '$F'; else mkdir -p \"\$(dirname '$F')\"; cat > '$F' && chown $owner '$F' && chmod $mode '$F'; fi" < "$W/p.plist"
	echo "$F: $KEY=$VAL"
done
ssh $H 'killall cfprefsd 2>/dev/null; sleep 1; killall backboardd'
