#!/bin/bash
# Combine Codex's 0196-style rotation plugin (render pass, gated by /var/local/NativeAdrenoMetal.rotation) with the
# bo-cache-roles Turnip from outputs/NativeAdrenoMetal.bundle-bocache, re-signed like build-adreno-metal-plugin.py
# (4 KiB pages). Run on the Mac. Writes nothing to the phone. 2026-12-05.
set -euo pipefail
OK=~/Documents/Codex/2026-11-06/ok/work
ROT=$OK/ios-sweet-latest/work/UniXNU/build/adreno-metal-plugin27-rotation-render-20261205/NativeAdrenoMetal.bundle
BOC=$OK/ios-hotdogg/outputs/NativeAdrenoMetal.bundle-bocache
OUT=$OK/ios-hotdogg/outputs/NativeAdrenoMetal.bundle-rotation-bocache
[ "$(shasum -a 256 "$ROT/NativeAdrenoMetal" | cut -c1-16)" = ae21549150c560d4 ] || { echo "rotation plugin is not ae215491"; exit 1; }
grep -q 'BO cache limit' "$BOC/libvulkan_freedreno.dylib" || { echo "$BOC has no bo-cache-roles Turnip"; exit 1; }
rm -rf "$OUT"; mkdir -p "$OUT"
cp "$ROT/Info.plist" "$ROT/NativeAdrenoMetal" "$OUT/"
cp "$BOC/libvulkan_freedreno.dylib" "$OUT/"       # already stripped, weak-bound and signed (org.blu-sharky.turnip)
codesign --force --sign - --pagesize 4096 --identifier org.blu-sharky.NativeAdrenoMetal "$OUT"
codesign --verify --strict "$OUT"
codesign --display --verbose=4 "$OUT" 2>&1 | grep -q '^Page size=4096$'
echo "turnip UUID: $(dwarfdump --uuid "$OUT/libvulkan_freedreno.dylib" | awk '{print $2}')"
shasum -a 256 "$OUT/NativeAdrenoMetal" "$OUT/libvulkan_freedreno.dylib" "$OUT/_CodeSignature/CodeResources"
