#!/bin/bash
# 2026-12-07: put another NativeAdrenoMetal.bundle build on the running iOS root over SSH (no image rebuild), the same
# way tools/mkios27root-mac.sh installs it: lowered with pac/lower-macho.py, root:wheel, 0644 files / 0755 binaries.
# The bundle that was there is kept as /var/local/NativeAdrenoMetal.bundle.before-swap-<time>. Reboot afterwards.
#   bash tools/swap-metal-bundle.sh ~/.../work/UniXNU/build/adreno-metal-plugin27-rotfix/NativeAdrenoMetal.bundle
set -euo pipefail
MB=${1:?usage: swap-metal-bundle.sh BUNDLE_DIR}
[ -f "$MB/NativeAdrenoMetal" ] && [ -f "$MB/libvulkan_freedreno.dylib" ] || { echo "not a NativeAdrenoMetal bundle: $MB" >&2; exit 1; }
LOWER=$(cd "$(dirname "$0")/../.." && pwd)/ios-sweet-latest/tools/pac/lower-macho.py
[ -f "$LOWER" ] || LOWER=$(cd "$(dirname "$0")" && pwd)/pac/lower-macho.py
[ -f "$LOWER" ] || { echo "no pac/lower-macho.py" >&2; exit 1; }
SSH="ssh -o HostName=${PHONE_IP:-192.168.0.69} guac"
T=$(mktemp -d /tmp/metalswap.XXXXXX)
cp -R "$MB" "$T/NativeAdrenoMetal.bundle"
python3 "$LOWER" "$T/NativeAdrenoMetal.bundle/NativeAdrenoMetal" "$T/NativeAdrenoMetal.bundle/libvulkan_freedreno.dylib"
echo "bundle: $MB ($(shasum -a 256 "$MB/NativeAdrenoMetal" | cut -c1-16))"
stamp=$(date +%Y%m%d-%H%M%S)
tar -C "$T" -cf - NativeAdrenoMetal.bundle | $SSH "set -e; E=/System/Library/Extensions; \
	find /var/local -maxdepth 1 -name \"NativeAdrenoMetal.bundle.before-*\" -exec rm -rf {} + ; \
	[ -d \$E/NativeAdrenoMetal.bundle ] && mv \$E/NativeAdrenoMetal.bundle /var/local/NativeAdrenoMetal.bundle.before-swap-$stamp; \
	tar -C \$E -xf -; chown -R 0:0 \$E/NativeAdrenoMetal.bundle; \
	find \$E/NativeAdrenoMetal.bundle -type d -exec chmod 0755 {} \; ; find \$E/NativeAdrenoMetal.bundle -type f -exec chmod 0644 {} \; ; \
	chmod 0755 \$E/NativeAdrenoMetal.bundle/NativeAdrenoMetal \$E/NativeAdrenoMetal.bundle/libvulkan_freedreno.dylib; \
	ls -la \$E/NativeAdrenoMetal.bundle | head; echo previous: /var/local/NativeAdrenoMetal.bundle.before-swap-$stamp"
rm -rf "$T"
echo "installed; reboot the phone: $SSH reboot"
