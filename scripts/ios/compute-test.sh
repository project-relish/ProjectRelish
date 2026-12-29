#!/bin/sh
# Metal compute on the phone's driver: small kernels whose results are worked out again on the CPU. No reboot; as often as you like.
#   bash scripts/ios/compute-test.sh PHONE_IP [NAME]   NAME: only the tests whose name contains it
#   bash scripts/ios/compute-test.sh PHONE_IP --log    after using the phone: which shaders the driver refused, and why (up to 403: went through metal2vulkan);
#                                                      the compute ones are copied to research/kernels (gitignored) to compile here
set -eu
[ $# -ge 1 ] || { sed -n 2,6p "$0"; exit 2; }
here=$(cd "$(dirname "$0")/../.." && pwd)
P="ssh -o LogLevel=ERROR -o HostName=$1 guac"; D=/var/local/cstest; L=/var/local/relish-metal.log; B=$here/../build/cs
if [ "${2:-}" = --log ]; then
	R=$here/research/kernels; A=/var/local/relish-shader-cache/air-recipes; mkdir -p "$R"
	$P "grep -a -E 'pipeline (refused|through metal2vulkan)|stays on metal2vulkan|: refused: |compute [0-9]+ / [0-9]+' $L" > "$R/log.txt" || true
	python3 "$here/scripts/ios/compute-log.py" "$R/log.txt" "$R/names.txt"
	[ -s "$R/names.txt" ] || exit 0
	$P "cd $A && ls | grep '\.crcp\$' | tar -cf - -T -" > "$R/recipes.tar"
	python3 "$here/scripts/ios/compute-log.py" --recipes "$R/recipes.tar" "$R/names.txt" "$R/bc.txt"
	[ -s "$R/bc.txt" ] || exit 0
	$P "cd $A && tar -cf - $(tr '\n' ' ' < "$R/bc.txt")" > "$R/bc.tar"
	ls -la "$R/bc.tar"
	exit 0
fi
N=$here/../relish-gpu/out/m5-plugin-ios27/NativeAdrenoMetal.bundle/librelish_nmb.dylib
if [ -z "${ANY_DRIVER:-}" ] && [ -f "$N" ]; then
	have=$($P "tail -c 65536 /System/Library/Extensions/NativeAdrenoMetal.bundle/librelish_nmb.dylib" 2>/dev/null | shasum | cut -c1-40)
	want=$(tail -c 65536 "$N" | shasum | cut -c1-40)
	[ "$have" = "$want" ] || { echo "compute-test.sh: the driver on the phone is not the one last built. Install it first:"
		echo "  (cd $(cd "$here/../relish-gpu" && pwd) && sh tools/m5/install-plugin-ios.sh $1)"; echo "(ANY_DRIVER=1 tests the installed one all the same)"; exit 1; }
fi
mkdir -p "$B/cstest"; S=$here/../relish-userland/ios/gpu
M="xcrun --sdk iphoneos metal -std=metal3.0 -mios-version-min=17.0"
$M -c "$S/cstest.metal" -o "$B/cstest.air" || { echo "== again without the sized slice (imageblock-yuv will fail)"; $M -DNO_SIZED_SLICE -c "$S/cstest.metal" -o "$B/cstest.air"; }
xcrun --sdk iphoneos metallib "$B/cstest.air" -o "$B/cstest/cstest.metallib"
xcrun --sdk iphoneos clang -arch arm64e -mios-version-min=17.0 -isysroot "$(xcrun --sdk iphoneos --show-sdk-path)" -O1 -g -fobjc-arc -fblocks -Wall \
	"$S/cstest.m" -o "$B/cstest/cstest" -framework Foundation -framework Metal
codesign -f -s - "$B/cstest/cstest"
python3 "${LOWER_MACHO:-$here/../relish-shim/tools/pac/lower-macho.py}" "$B/cstest/cstest"
COPYFILE_DISABLE=1 tar -C "$B" -cf - cstest | $P "mkdir -p /var/local && tar -C /var/local -xf - && chmod 755 $D/cstest"
from=$($P "wc -c < $L" | tr -dc 0-9)
$P "cd $D && RELISH_METAL=1 TMPDIR=$D/ ./cstest $D ${2:-} 2>&1" 2>&1 | grep -a -E '^(ids|mixed|groupsum|count|paint|look|chain|simd|table|imageblock|pack10|pick|many|compute:|no |  )' || echo "cstest said nothing"
echo "== of these, refused"
$P "tail -c +$((${from:-0} + 1)) $L" | grep -a -E 'cstest.*(metal2vulkan: kernel|refused|dispatch failed|stall)' | cut -c1-260 || echo none
