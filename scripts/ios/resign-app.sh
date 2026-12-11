#!/bin/bash
# Re-sign an app's executable on the phone ad hoc WITH entitlements (2026-12-07). An app copied into /Applications without
# its IPA's entitlements dies early: Minecraft's keychain asserts ("Client has neither application-identifier nor
# keychain-access-groups"), Cut the Rope traps in CKContainer. The entitlements come from the app's embedded.mobileprovision
# if it has one, else the executable's own signature, and always get application-identifier, team-identifier and
# keychain-access-groups for the bundle id. The original stays as EXECUTABLE.pre-resign. Keeps ANGLE if angle-app.sh added it
# (it signs the current executable). Run on the Mac.
#   tools/resign-app.sh /Applications/Name.app
#   tools/resign-app.sh /Applications/Name.app --undo
# ios-sweet, MIT.
set -euo pipefail
APP=${1:?usage: resign-app.sh /Applications/Name.app [--undo]}
P="-o HostName=${PHONE_IP:-192.168.0.69} guac"
W=$(mktemp -d /tmp/resign-app.XXXXXX)
trap 'rm -rf "$W"' EXIT

ssh $P "cat \"$APP/Info.plist\"" > "$W/Info.plist"
EXE=$(plutil -extract CFBundleExecutable raw "$W/Info.plist")
BID=$(plutil -extract CFBundleIdentifier raw "$W/Info.plist")
echo "app $APP, executable $EXE, bundle id $BID"
if [ "${2:-}" = "--undo" ]; then
	ssh $P "cd \"$APP\" && [ -f \"$EXE.pre-resign\" ] && mv \"$EXE.pre-resign\" \"$EXE\" && chmod 755 \"$EXE\" && echo restored"
	exit 0
fi

ssh $P "cat \"$APP/$EXE\"" > "$W/$EXE"
if ssh $P "[ -f \"$APP/embedded.mobileprovision\" ]"; then
	ssh $P "cat \"$APP/embedded.mobileprovision\"" > "$W/prov"
	security cms -D -i "$W/prov" > "$W/prov.plist"
	plutil -extract Entitlements xml1 -o "$W/ents.plist" "$W/prov.plist"
	echo "entitlements from embedded.mobileprovision"
else
	codesign -d --entitlements :- "$W/$EXE" > "$W/ents.plist" 2>/dev/null || true
		echo "entitlements from the executable's signature"
fi
# containers for iCloud (CloudKit traps in CKContainer when the asked container isn't named): every "iCloud.x.y" string in the
# executable and its frameworks, plus iCloud.BUNDLEID; used only if the entitlements name none
ssh $P "cd \"$APP\" && cat \"$EXE\" Frameworks/*.framework/*(N.) 2>/dev/null" | LC_ALL=C grep -a -o -E 'iCloud\.[A-Za-z0-9][A-Za-z0-9._-]+[A-Za-z0-9]' | sort -u > "$W/containers" || true
python3 - "$W/ents.plist" "$BID" "$W/containers" <<'PY'
import plistlib, sys
path, bid, cpath = sys.argv[1:4]
try:
    e = plistlib.load(open(path, "rb"))
except Exception:
    e = {}
team = e.get("com.apple.developer.team-identifier") or "SWEET00000"
aid = f"{team}.{bid}"
e["application-identifier"] = aid
e["com.apple.developer.team-identifier"] = team
e["keychain-access-groups"] = [aid]
e["get-task-allow"] = True
# a provisioning profile's wildcards ("TEAM.*") mean nothing in a signature: name the app itself
for k, v in list(e.items()):
    if isinstance(v, str) and v.endswith(".*"): e[k] = aid
    if isinstance(v, list): e[k] = [aid if isinstance(x, str) and x.endswith(".*") else x for x in v]
if not e.get("com.apple.developer.icloud-container-identifiers"):
    cs = sorted({l.strip() for l in open(cpath) if l.strip()} | {f"iCloud.{bid}"})
    print("iCloud containers:", ", ".join(cs))
    e["com.apple.developer.icloud-container-identifiers"] = cs
    e["com.apple.developer.ubiquity-container-identifiers"] = cs
    e["com.apple.developer.icloud-services"] = ["CloudKit", "CloudDocuments"]
    e["com.apple.developer.icloud-container-environment"] = "Production"
plistlib.dump(e, open(path, "wb"))
PY
echo "---- entitlements"; plutil -p "$W/ents.plist"
codesign -f -s - --entitlements "$W/ents.plist" "$W/$EXE"
ssh $P "cat > \"$APP/$EXE.new\"" < "$W/$EXE"
ssh $P "cd \"$APP\" && { [ -f \"$EXE.pre-resign\" ] || cp -p \"$EXE\" \"$EXE.pre-resign\"; } && mv \"$EXE.new\" \"$EXE\" && chmod 755 \"$EXE\" && ls -l \"$EXE\""
echo "done: open the app"
