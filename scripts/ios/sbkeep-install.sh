#!/bin/bash
# Home screen without the page-building stutter (relish-userland/ios/jb/sbkeep.m): build sbkeep.dylib (arm64e,
# PAC-lowered), install it as /usr/lib/sbkeep.dylib and respring. The first time it is also added to SpringBoard's
# executable (insert-dylib.py), re-signed ad hoc with SpringBoard's own entitlements; the original stays as
# SpringBoard.pre-sbkeep. Run on the Mac:
#   bash scripts/ios/sbkeep-install.sh PHONE_IP          install or update
#   bash scripts/ios/sbkeep-install.sh --build FOLDER    only build sbkeep.dylib, into FOLDER (for a root or a release)
#   bash scripts/ios/sbkeep-install.sh PHONE_IP --undo   put SpringBoard's original back and respring
# ios-sweet, MIT.
set -euo pipefail
[ $# -ge 1 ] || { sed -n 2,9p "$0"; exit 2; }
TOOLS=$(cd "$(dirname "$0")" && pwd)
R=$(cd "$TOOLS/../../.." && pwd)
LOWER=${LOWER_MACHO:-$R/relish-shim/tools/pac/lower-macho.py}
SRC=$R/relish-userland/ios/jb/sbkeep.m
FINGER=$R/relish-userland/ios/jb/sbfinger.m		# the lock screen's part of the fingerprint sensor; does nothing without it
GLASS=$R/relish-userland/ios/jb/sbglass.m		# its glass bubble; the same
SB=/System/Library/CoreServices/SpringBoard.app/SpringBoard
PHONE="-o LogLevel=ERROR -o HostName=$1 guac"
if [ "${2:-}" = "--undo" ]; then
	ssh $PHONE "[ -f $SB.pre-sbkeep ] && cp -p $SB.pre-sbkeep $SB.new && mv $SB.new $SB && killall SpringBoard; ls -l $SB $SB.pre-sbkeep"
	exit 0
fi
for f in "$LOWER" "$SRC" "$FINGER" "$GLASS"; do [ -f "$f" ] || { echo "missing: $f" >&2; exit 1; }; done
W=$(mktemp -d /tmp/sbkeep.XXXXXX)
trap 'rm -rf "$W"' EXIT
xcrun --sdk iphoneos clang -arch arm64e -mios-version-min=16.0 -isysroot "$(xcrun --sdk iphoneos --show-sdk-path)" \
	-O2 -Wall -fobjc-arc -dynamiclib -install_name /usr/lib/sbkeep.dylib -o "$W/sbkeep.dylib" "$SRC" "$FINGER" "$GLASS" \
	-framework Foundation -framework UIKit -framework QuartzCore -framework CoreGraphics -Wl,-not_for_dyld_shared_cache
codesign -f -s - "$W/sbkeep.dylib"
python3 "$LOWER" "$W/sbkeep.dylib"
if [ "$1" = --build ]; then mkdir -p "$2"; cp "$W/sbkeep.dylib" "$2/sbkeep.dylib"; echo "== built into $2"; exit 0; fi
echo "== built; installing on $1"
ssh $PHONE 'cat > /usr/lib/sbkeep.dylib.new && chmod 755 /usr/lib/sbkeep.dylib.new && mv /usr/lib/sbkeep.dylib.new /usr/lib/sbkeep.dylib' < "$W/sbkeep.dylib"

if ssh $PHONE "grep -q /usr/lib/sbkeep.dylib $SB"; then
	echo "SpringBoard already loads it: only the library was replaced"
else
	# start from the original if this ran before
	ssh $PHONE "if [ -f $SB.pre-sbkeep ]; then cat $SB.pre-sbkeep; else cat $SB; fi" > "$W/SpringBoard"
	codesign -d --entitlements :- "$W/SpringBoard" > "$W/ents.plist" 2>/dev/null
	[ -s "$W/ents.plist" ] || { echo "SpringBoard's entitlements could not be read; stopping"; exit 1; }
	python3 "$TOOLS/insert-dylib.py" "$W/SpringBoard" /usr/lib/sbkeep.dylib --make-room
	codesign -f -s - --entitlements "$W/ents.plist" "$W/SpringBoard"
	ssh $PHONE "cat > $SB.new" < "$W/SpringBoard"
	ssh $PHONE "[ -f $SB.pre-sbkeep ] || cp -p $SB $SB.pre-sbkeep; chmod 755 $SB.new && mv $SB.new $SB && ls -l $SB $SB.pre-sbkeep"
fi
ssh $PHONE 'touch /var/local/gl.log; chmod 666 /var/local/gl.log; killall SpringBoard'
echo "== respringing; SpringBoard's own lines in 12 s:"
sleep 12
ssh $PHONE 'grep "SBK\[" /var/local/gl.log | tail -20; ps ax | grep "[S]pringBoard.app/SpringBoard"'
