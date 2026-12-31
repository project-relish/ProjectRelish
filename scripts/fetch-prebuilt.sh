#!/bin/bash
# The ready-made iOS driver and helper programs, downloaded from Project Relish's GitHub releases and checked (scripts/prebuilt.conf says which file). Building them
# needs Apple's SDK, so on Linux mkios27root-mac.sh calls this by itself. Mac or Linux:
#   bash scripts/fetch-prebuilt.sh              downloads once, unpacks into ../build/prebuilt, ends with the folder's path
#   PREBUILT_FILE=FILE.tar.xz bash ...          the same file fetched some other way
set -euo pipefail
P=$(cd "$(dirname "$0")/.." && pwd); . "${PREBUILT_CONF:-$P/scripts/prebuilt.conf}"
[ -n "${PREBUILT_IOS_URL:-}" ] && [ -n "${PREBUILT_IOS_SHA256:-}" ] && [ -n "${PREBUILT_IOS_NAME:-}" ] || {
	echo "no ready-made programs are released yet (scripts/prebuilt.conf is empty): set USERLAND_OUT and METAL_BUNDLE to a Mac's build" >&2; exit 1; }
D=${PREBUILT_DIR:-$(dirname "$P")/build/prebuilt}; mkdir -p "$D"; D=$(cd "$D" && pwd); F=$D/$PREBUILT_IOS_NAME.tar.xz
[ ! -f "$D/$PREBUILT_IOS_NAME/.whole-$PREBUILT_IOS_SHA256" ] || { echo "$D/$PREBUILT_IOS_NAME"; exit 0; }
sum() { if command -v sha256sum > /dev/null; then sha256sum "$1"; else shasum -a 256 "$1"; fi | cut -d' ' -f1; }
if [ -n "${PREBUILT_FILE:-}" ]; then F=$PREBUILT_FILE
elif [ ! -f "$F" ] || [ "$(sum "$F")" != "$PREBUILT_IOS_SHA256" ]; then
	command -v curl > /dev/null || { echo "install curl first" >&2; exit 1; }
	echo "== downloading Project Relish ${PREBUILT_IOS_VERSION:-} ($PREBUILT_IOS_URL)" >&2
	curl -fL --retry 3 -o "$F.part" "$PREBUILT_IOS_URL" >&2 || { echo "not downloaded: $PREBUILT_IOS_URL" >&2; exit 1; }
	mv "$F.part" "$F"
fi
[ "$(sum "$F")" = "$PREBUILT_IOS_SHA256" ] || { echo "NOT the file scripts/prebuilt.conf means (SHA-256 differs): $F; nothing unpacked" >&2; exit 1; }
W=$(mktemp -d "$D/new.XXXXXX"); trap 'rm -rf "$W"' EXIT
tar -xJf "$F" -C "$W" >&2
for f in NativeAdrenoMetal.bundle/NativeAdrenoMetal NativeAdrenoMetal.bundle/librelish_nmb.dylib userland/wland userland/mgtool userland/btbridge userland/Relish.app/Relish userland/sbkeep.dylib; do
	[ -f "$W/$PREBUILT_IOS_NAME/$f" ] || { echo "incomplete: no $f in $F" >&2; exit 1; }; done
: > "$W/$PREBUILT_IOS_NAME/.whole-$PREBUILT_IOS_SHA256"
[ ! -e "$D/$PREBUILT_IOS_NAME" ] || mv "$D/$PREBUILT_IOS_NAME" "$W/old"
mv "$W/$PREBUILT_IOS_NAME" "$D/$PREBUILT_IOS_NAME"
echo "$D/$PREBUILT_IOS_NAME"
