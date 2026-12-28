#!/bin/sh
# The OpenGL ES test drawings on this Mac (no phone): the right pictures, and the shaders Apple's OpenGL ES hands to Metal, for the
# driver work and for comparing on the phone later (gl-test.sh). Only reads the Mac; writes to research/gl/reference (gitignored:
# the shaders are Apple's compiler's output).
#   bash scripts/ios/gl-reference.sh
set -eu
here=$(cd "$(dirname "$0")/../.." && pwd)
src=$here/../relish-userland/ios/gpu/gltest.m
OUT=$here/research/gl; B=$here/../build/gl; mkdir -p "$OUT" "$B"
SDK=$(xcrun --sdk macosx --show-sdk-path)
W="-O1 -g -fobjc-arc -fblocks -Wall -Wno-unused-function -Wno-deprecated-declarations"
if [ "${1:-}" != air ]; then # "air": only convert the shaders already saved
echo "== iPhone OpenGL ES on this Mac"
xcrun clang $W -target "$(uname -m | sed s/arm64e/arm64/)-apple-ios17.0-macabi" -isysroot "$SDK" -iframework "$SDK/System/iOSSupport/System/Library/Frameworks" \
	-o "$B/gltest-mac" "$src" -framework Foundation -framework Metal -framework CoreGraphics
codesign -f -s - "$B/gltest-mac" 2>/dev/null
r=0; "$B/gltest-mac" -r "$OUT/reference" || r=$?
if [ $r -gt 1 ] || [ ! -f "$OUT/reference/solid.rgba" ]; then
	echo "== that did not work (code $r); the Mac's own OpenGL instead"
	xcrun clang $W -DDESKTOP -target "$(uname -m | sed s/arm64e/arm64/)-apple-macos14.0" -isysroot "$SDK" -o "$B/gltest-desktop" "$src" -framework Foundation -framework Metal -framework CoreGraphics
	codesign -f -s - "$B/gltest-desktop" 2>/dev/null
	"$B/gltest-desktop" -r "$OUT/desktop" || true
fi
fi
if [ -f "$OUT/reference/01-vertex.glir" ]; then
	echo "== the shaders as Metal's own language (AIR), as the phone's driver will make them"
	xcrun clang -O1 -g -Wall -target "$(uname -m | sed s/arm64e/arm64/)-apple-ios17.0-macabi" -isysroot "$SDK" -o "$B/gl2air" "$here/../relish-userland/ios/gpu/gl2air.c"
	codesign -f -s - "$B/gl2air" 2>/dev/null
	"$B/gl2air" "$OUT/reference/"*.glir || true
fi
ls "$OUT"/*/ | grep -c glir | sed 's/$/ shaders saved/' || true
echo "saved in $OUT"
