#!/bin/bash
# Home screen without the page-building stutter (2026-12-07; see userland/jb/sbkeep.m): build libsweet-sbkeep.dylib
# (userland/jb/sbkeep.m, arm64e, PAC-lowered), install it as /usr/lib/sbkeep.dylib, and add it to SpringBoard's executable
# (tools/insert-dylib.py), re-signed ad hoc with SpringBoard's own entitlements; the original stays as
# SpringBoard.pre-sbkeep. SpringBoard restarts (a respring). Run on the Mac; the phone is `ssh $PHONE`.
#   tools/sbkeep-install.sh          install
#   tools/sbkeep-install.sh --undo   put SpringBoard's original back and respring
# ios-sweet, MIT.
set -euo pipefail
TOOLS=$(cd "$(dirname "$0")" && pwd)
SB=/System/Library/CoreServices/SpringBoard.app/SpringBoard
PHONE="-o HostName=192.168.0.69 guac"
if [ "${1:-}" = "--undo" ]; then
	ssh $PHONE "[ -f $SB.pre-sbkeep ] && cp -p $SB.pre-sbkeep $SB.new && mv $SB.new $SB && killall SpringBoard; ls -l $SB*"
	exit 0
fi
W=$(mktemp -d /tmp/sbkeep.XXXXXX)
trap 'rm -rf "$W"' EXIT
SDK=$(xcrun --sdk iphoneos --show-sdk-path)
xcrun --sdk iphoneos clang -arch arm64e -mios-version-min=16.0 -isysroot "$SDK" -O2 -fobjc-arc -dynamiclib \
	-install_name /usr/lib/sbkeep.dylib -o "$W/libsweet-sbkeep.dylib" "$TOOLS/../userland/jb/sbkeep.m" \
	-framework Foundation -Wl,-not_for_dyld_shared_cache
codesign -f -s - "$W/libsweet-sbkeep.dylib"
python3 "$TOOLS/pac/lower-macho.py" "$W/libsweet-sbkeep.dylib"
ssh $PHONE 'cat > /usr/lib/sbkeep.dylib.new' < "$W/libsweet-sbkeep.dylib"
ssh $PHONE 'mv /usr/lib/sbkeep.dylib.new /usr/lib/sbkeep.dylib'

# SpringBoard: start from the original if this ran before
ssh $PHONE "if [ -f $SB.pre-sbkeep ]; then cat $SB.pre-sbkeep; else cat $SB; fi" > "$W/SpringBoard"
codesign -d --entitlements :- "$W/SpringBoard" > "$W/ents.plist" 2>/dev/null
[ -s "$W/ents.plist" ] || { echo "SpringBoard's entitlements could not be read; stopping"; exit 1; }
python3 "$TOOLS/insert-dylib.py" "$W/SpringBoard" /usr/lib/sbkeep.dylib --make-room
codesign -f -s - --entitlements "$W/ents.plist" "$W/SpringBoard"
ssh $PHONE "cat > $SB.new" < "$W/SpringBoard"
ssh $PHONE "[ -f $SB.pre-sbkeep ] || cp -p $SB $SB.pre-sbkeep; chmod 755 $SB.new && mv $SB.new $SB && ls -l $SB*"
ssh $PHONE 'touch /var/local/gl.log; chmod 666 /var/local/gl.log; killall SpringBoard'
sleep 8
ssh $PHONE 'grep "SBK\[" /var/local/gl.log | tail -6'
echo "done; undo with: tools/sbkeep-install.sh --undo"
