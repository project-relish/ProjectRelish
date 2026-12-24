#!/bin/sh
# Build tools/venus/venus-uc-test.c for the phone (arm64e, PAC lowered like the system's code) into
# research/video/venus-uc-test. Run on the Mac; copying it to the phone is a separate step.
set -eu
here=$(cd "$(dirname "$0")/../.." && pwd)
SDK=$(xcrun --sdk iphoneos --show-sdk-path)
OUT=$here/research/video/venus-uc-test
LOWER=${LOWER_MACHO:-$here/../relish-shim/tools/pac/lower-macho.py}
mkdir -p "$here/research/video"
xcrun --sdk iphoneos clang -arch arm64e -mios-version-min=17.0 -isysroot "$SDK" -O2 -Wall \
	"$here/tools/venus/venus-uc-test.c" -framework IOKit -framework CoreFoundation -lz -o "$OUT"
codesign -f -s - "$OUT"
python3 "$LOWER" "$OUT"
codesign --verify --strict "$OUT"
echo "venus-uc-test-build.sh: $OUT"
