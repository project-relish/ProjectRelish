#!/bin/bash
# Fingerprints in iOS's own Settings, on Apple's page "Touch ID & Passcode" (relish-userland/ios/settings/prefs.m). On the Mac:
#   bash scripts/ios/prefs-install.sh PHONE_IP          build and install; after an iOS update again
#   bash scripts/ios/prefs-install.sh --build FOLDER    only build relish-prefs.dylib into FOLDER
#   bash scripts/ios/prefs-install.sh PHONE_IP --undo   Settings as Apple made it
# The first time Settings' program gets one more library to load (sbkeep-springboard.py); Apple's stays beside it as Preferences.pre-relish. The library is
# a "weak" one: Settings opens without it too. No restart is needed.
set -euo pipefail
[ $# -ge 1 ] || { sed -n 2,7p "$0"; exit 2; }
ip=$1; S=$(cd "$(dirname "$0")" && pwd); R=$(cd "$S/../../.." && pwd); U=$R/relish-userland/ios/settings
LOWER=${LOWER_MACHO:-$R/relish-shim/tools/pac/lower-macho.py}; P=/Applications/Preferences.app/Preferences; L=/usr/lib/relish-prefs.dylib
p() { ssh -o LogLevel=ERROR -o ConnectTimeout=8 -o HostName="$ip" guac "$1"; }
if [ "${2:-}" = --undo ]; then
	p "[ -f $P.pre-relish ] && cp -p $P.pre-relish $P.new && mv $P.new $P; rm -f $L; killall Preferences 2>/dev/null; ls -l $P*" </dev/null
	exit 0
fi
W=$(mktemp -d /tmp/relishprefs.XXXXXX); trap 'rm -rf "$W"' EXIT
put() {	# FILE PATH: whole or not at all
	p "cat > $2.new && chmod 755 $2.new" < "$1"
	[ "$(cksum < "$1")" = "$(p "cksum < $2.new" </dev/null)" ] || { echo "$2 did not arrive whole: not used"; exit 1; }
	p "mv $2.new $2" </dev/null
}
xcrun --sdk iphoneos clang -arch arm64e -mios-version-min=16.0 -isysroot "$(xcrun --sdk iphoneos --show-sdk-path)" -O2 -Wall -fobjc-arc -dynamiclib \
	-install_name $L -o "$W/relish-prefs.dylib" "$U/prefs.m" "$U/finger.m" "$U/enroll.m" "$U/touchdev.m" "$U/ask.m" -framework Foundation -framework UIKit -Wl,-not_for_dyld_shared_cache
codesign -f -s - "$W/relish-prefs.dylib"
python3 "$LOWER" "$W/relish-prefs.dylib"
if [ "$ip" = --build ]; then mkdir -p "$2"; cp "$W/relish-prefs.dylib" "$2/"; echo "== built into $2"; exit 0; fi
put "$W/relish-prefs.dylib" $L
if p "grep -q $L $P" </dev/null; then
	echo "Settings loads it already: only the library was replaced"
else
	p "cat $P" </dev/null > "$W/Preferences"
	[ "$(cksum < "$W/Preferences")" = "$(p "cksum < $P" </dev/null)" ] || { echo "Settings' program did not arrive whole: nothing changed"; exit 1; }
	python3 "$S/sbkeep-springboard.py" "$W/Preferences" "$W/Preferences.new" $L
	grep -q $L "$W/Preferences.new" || { echo "there was no room in Settings' program: nothing changed"; exit 1; }
	p "cp -p $P $P.pre-relish" </dev/null
	put "$W/Preferences.new" $P
fi
p 'touch /var/local/gl.log; chmod 666 /var/local/gl.log; killall Preferences 2>/dev/null; sync' </dev/null || true
# for an evening all of iOS was told of Touch ID: SpringBoard then waits for a service that is not there. Only Settings is told now (prefs.m)
p 'M=/var/local/bin/mgtool; [ -x $M ] || exit 0; n=/var/local/mg-biometry.undone; [ -e $n ] && exit 0
	for k in touch-id PearlIDCapability; do $M get $k | tail -1; $M unset $k | tail -1; done; touch $n; sync; echo "iOS answers these itself again: restart the phone now"' </dev/null
echo "SETTINGS INSTALLED: Settings > Touch ID & Passcode"
