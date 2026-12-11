#!/bin/bash
# Rebuild only Turnip (libvulkan_freedreno.dylib) with patches/mesa/turnip-darwin-bo-cache-roles.patch and put it into a
# copy of the NativeAdrenoMetal bundle the phone runs now (plugin binary 0dedbdf0 unchanged), signed as
# build-adreno-metal-plugin.py signs it (4 KiB pages). Run on the Mac. Writes nothing to the phone. 2026-12-05.
set -euo pipefail
OK=~/Documents/Codex/2026-11-06/ok/work
U=$OK/ios-sweet-latest/work/UniXNU
OUT=$OK/ios-hotdogg/outputs/NativeAdrenoMetal.bundle-bocache
PHONEBIN=~/Downloads/ios-metal-bins/NativeAdrenoMetal      # pulled from the phone earlier (SHA-256 0dedbdf077fb7511...)
[ "$(shasum -a 256 "$PHONEBIN" | cut -c1-16)" = 0dedbdf077fb7511 ] || { echo "$PHONEBIN is not the phone's plugin (0dedbdf0)"; exit 1; }
cd "$U"
rm -rf .cache/mesa-patch-check-*          # left by a check run from the Linux side
python3 scripts/build-turnip-darwin.py --target ios27
TU=build/mesa-tu-ios27/src/freedreno/vulkan/libvulkan_freedreno.dylib
rm -rf "$OUT"; mkdir -p "$OUT"
cp build/adreno-metal-plugin27-up13/NativeAdrenoMetal.bundle/Info.plist "$OUT/"
cp "$PHONEBIN" "$OUT/NativeAdrenoMetal"
cp "$TU" "$OUT/libvulkan_freedreno.dylib"
strip -x "$OUT/libvulkan_freedreno.dylib"
python3 scripts/macho-self-bind-weak-imports.py "$OUT/libvulkan_freedreno.dylib"
codesign --force --sign - --pagesize 4096 --identifier org.blu-sharky.turnip "$OUT/libvulkan_freedreno.dylib"
codesign --force --sign - --pagesize 4096 --identifier org.blu-sharky.NativeAdrenoMetal "$OUT"
codesign --verify --strict "$OUT"
codesign --display --verbose=4 "$OUT" 2>&1 | grep -q '^Page size=4096$'
grep -c 'BO cache limit' "$OUT/libvulkan_freedreno.dylib" >/dev/null && echo "turnip has the bo-cache-roles change"
echo "turnip UUID: $(dwarfdump --uuid "$OUT/libvulkan_freedreno.dylib" | awk '{print $2}')"
shasum -a 256 "$OUT/NativeAdrenoMetal" "$OUT/libvulkan_freedreno.dylib" "$OUT/_CodeSignature/CodeResources"
