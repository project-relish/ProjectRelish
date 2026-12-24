#!/bin/sh
# Build the VideoToolbox decoder and encoder on Venus (video/vtvenus: ios-redfin's vtvenus and vtvenc, MIT) and the probes
# vtdecode and vtenc_test for
# the phone (arm64e, PAC lowered like the system's code) into ../build/vtvenus. Run on the Mac. Installing is
# scripts/ios/vtvenus-install.sh, a separate step.
set -eu
here=$(cd "$(dirname "$0")/../.." && pwd)
src=$here/video/vtvenus
OUT=$here/../build/vtvenus
SDK=$(xcrun --sdk iphoneos --show-sdk-path)
LOWER=${LOWER_MACHO:-$here/../relish-shim/tools/pac/lower-macho.py}
CC="xcrun --sdk iphoneos clang -arch arm64e -mios-version-min=17.0 -isysroot $SDK"
W="-O2 -Wall -Wextra -Wno-unused-parameter"
mkdir -p "$OUT"
$CC $W -dynamiclib -install_name /System/Library/VideoDecoders/ExampleIPB.videodecoder \
	-framework CoreFoundation -framework CoreMedia -framework CoreVideo -framework IOSurface -framework VideoToolbox \
	-framework IOKit -Wl,-undefined,dynamic_lookup -Wl,-not_for_dyld_shared_cache -o "$OUT/vtvenus.dylib" "$src/vtvenus.c" "$src/venus_hevc.c"
$CC $W -dynamiclib -install_name /System/Library/VideoEncoders/ExampleIPB.videoencoder \
	-framework CoreFoundation -framework CoreMedia -framework CoreVideo -framework IOSurface -framework VideoToolbox \
	-framework IOKit -Wl,-undefined,dynamic_lookup -Wl,-not_for_dyld_shared_cache -o "$OUT/vtvenc.dylib" "$src/vtvenc.c"
$CC $W -o "$OUT/vtenc_test" "$src/vtenc_test.c" -framework CoreFoundation -framework CoreMedia -framework CoreVideo \
	-framework VideoToolbox
$CC -O2 -Wall -fobjc-arc -o "$OUT/vtdecode" "$src/vtdecode.m" "$src/venus_h264.c" -framework Foundation \
	-framework AVFoundation -framework VideoToolbox -framework CoreMedia -framework CoreVideo
for f in vtvenus.dylib vtvenc.dylib vtdecode vtenc_test; do
	codesign -f -s - "$OUT/$f"
	python3 "$LOWER" "$OUT/$f"
	codesign --verify --strict "$OUT/$f"
done
nm -gU "$OUT/vtvenus.dylib" | grep -q _ExampleIPBDecoderRegister || { echo "vtvenus: no ExampleIPBDecoderRegister export"; exit 1; }
nm -gU "$OUT/vtvenc.dylib" | grep -q _ExampleIPBEncoderRegister || { echo "vtvenc: no ExampleIPBEncoderRegister export"; exit 1; }
echo "vtvenus-build.sh: $OUT/vtvenus.dylib $OUT/vtvenc.dylib $OUT/vtdecode $OUT/vtenc_test"
