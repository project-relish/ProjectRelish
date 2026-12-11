#!/bin/bash
# Build NativeAdrenoMetal with the rotation turn-pass fix (encodeRotatedCopies moved from -submit into -commit, before
# the command buffer is marked committed) against the exact up13 PAC bridge archive and the bo-cache-roles Turnip
# already in build/mesa-tu-ios27. Run on the Mac. Writes nothing to the phone. 2026-12-05.
set -euo pipefail
U=~/Documents/Codex/2026-11-06/ok/work/ios-sweet-latest/work/UniXNU
OUT=$U/build/adreno-metal-plugin27-rotfix
cd "$U"
grep -q 'BO cache limit' build/mesa-tu-ios27/src/freedreno/vulkan/libvulkan_freedreno.dylib || { echo "build/mesa-tu-ios27 is not the bo-cache-roles Turnip"; exit 1; }
grep -q '0196 turn pass: encode it while the command buffer is still open' drivers/AdrenoMetal/NativeBridgeMetalFrontend.mm || { echo "frontend lacks the rotation fix"; exit 1; }
python3 scripts/build-adreno-metal-plugin.py --target ios27 --bridge-baseline-dir build/adreno-metal-plugin27-up13 --output-dir "$OUT"
B=$OUT/NativeAdrenoMetal.bundle
grep -q 'BO cache limit' "$B/libvulkan_freedreno.dylib" && echo "bundle has the bo-cache-roles Turnip"
echo "turnip UUID: $(dwarfdump --uuid "$B/libvulkan_freedreno.dylib" | awk '{print $2}')"
shasum -a 256 "$B/NativeAdrenoMetal" "$B/libvulkan_freedreno.dylib" "$B/_CodeSignature/CodeResources"
