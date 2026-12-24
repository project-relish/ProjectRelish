#!/bin/sh
# Build tools/mdp/mdplayer.c for the phone (arm64e, PAC lowered like the system's code) into research/mdp/mdplayer.
# Run on the Mac; copying it to the phone is a separate step.
set -eu
here=$(cd "$(dirname "$0")/../.." && pwd)
SDK=$(xcrun --sdk iphoneos --show-sdk-path)
OUT=$here/research/mdp/mdplayer
LOWER=${LOWER_MACHO:-$here/../relish-shim/tools/pac/lower-macho.py}
mkdir -p "$here/research/mdp"
xcrun --sdk iphoneos clang -arch arm64e -mios-version-min=17.0 -isysroot "$SDK" -O2 -Wall \
	"$here/tools/mdp/mdplayer.c" -o "$OUT"
codesign -f -s - "$OUT"
python3 "$LOWER" "$OUT"
codesign --verify --strict "$OUT"
echo "mdplayer-build.sh: $OUT"
