#!/bin/sh
# iOS's own OpenGL ES on the phone's Metal driver, compared with the pictures an Apple GPU makes of the same drawings
# (gl-reference.sh made them on this Mac). No reboot, run it as often as you like; the installed driver is what it tests.
#   bash scripts/ios/gl-test.sh PHONE_IP [NAME]        NAME: only the drawings whose name contains it; "big": only the full-screen passes
# What differs comes back to research/gl/phone (NAME.got.rgba, refused shaders).
set -eu
[ $# -ge 1 ] || { sed -n 2,6p "$0"; exit 2; }
here=$(cd "$(dirname "$0")/../.." && pwd)
P="ssh -o LogLevel=ERROR -o HostName=$1 guac"
REF=$here/research/gl/reference; B=$here/../build/gl; OUT=$here/research/gl/phone; D=/var/local/gltest
[ -f "$REF/solid.rgba" ] || { echo "gl-test.sh: no reference pictures (bash scripts/ios/gl-reference.sh)"; exit 1; }
mkdir -p "$B" "$OUT"
# the driver tested is the installed one: stop if a newer build was not installed (the file's end holds the hashes of all its pages)
N=$here/../relish-gpu/out/m5-plugin-ios27/NativeAdrenoMetal.bundle/librelish_nmb.dylib
if [ -z "${ANY_DRIVER:-}" ] && [ -f "$N" ]; then
	have=$($P "tail -c 65536 /System/Library/Extensions/NativeAdrenoMetal.bundle/librelish_nmb.dylib" 2>/dev/null | shasum | cut -c1-40)
	want=$(tail -c 65536 "$N" | shasum | cut -c1-40)
	[ "$have" = "$want" ] || { echo "gl-test.sh: the driver on the phone is not the one last built. Install it first:"
		echo "  (cd $(cd "$here/../relish-gpu" && pwd) && sh tools/m5/install-plugin-ios.sh $1)"; echo "(ANY_DRIVER=1 tests the installed one all the same)"; exit 1; }
fi
xcrun --sdk iphoneos clang -arch arm64e -mios-version-min=17.0 -isysroot "$(xcrun --sdk iphoneos --show-sdk-path)" -O1 -g -fobjc-arc -fblocks -Wall \
	-Wno-unused-function -Wno-deprecated-declarations "$here/../relish-userland/ios/gpu/gltest.m" -o "$B/gltest-ios" \
	-framework Foundation -framework Metal -framework IOSurface
codesign -f -s - "$B/gltest-ios"
python3 "${LOWER_MACHO:-$here/../relish-shim/tools/pac/lower-macho.py}" "$B/gltest-ios"
rm -f "$OUT"/*.got.rgba "$OUT"/relish-gl-refused-*
T=$(mktemp -d /tmp/gltest.XXXXXX); mkdir "$T/gltest"; cp "$B/gltest-ios" "$T/gltest/gltest"; for f in "$REF"/*.rgba; do case $f in *.got.rgba) ;; *) cp "$f" "$T/gltest/" ;; esac; done
COPYFILE_DISABLE=1 tar -C "$T" -cf - gltest | $P "mkdir -p /var/local && tar -C /var/local -xf - && chmod 755 $D/gltest && find $D -maxdepth 1 \( -name '*.got.rgba' -o -name 'relish-gl-refused-*' \) -exec rm -f {} +"
# the results and what the driver refused or could not do; everything it said: /var/local/relish-metal.log
quiet() { grep -v -E 'debug1:|shaderstats|half rounding|drawn rows|BO frees|shader cache:|switch |frame gap|frametimes|pending work|shadow texture|without renderTarget usage|vertex attributes fetched' || true; }
[ "${2:-}" = big ] || $P "cd $D && RELISH_METAL=1 TMPDIR=$D/ ./gltest -c $D ${2:-} 2>&1" 2>&1 | quiet
case ${2:-big} in big)
echo "== passes as large as a game's"
only() { grep -a -E '^[0-9] ' || true; }
big() { $P "cd $D && for n in $1; do RELISH_METAL=1 TMPDIR=$D/ ./gltest -b $D \$n 2>&1; done" 2>&1 | only; }
last=$($P "dmesg | tail -1" 2>/dev/null | sed -n 's/^\[ *\([0-9.]*\)\].*/\1/p'); from=$($P 'wc -c < /var/local/relish-metal.log' | tr -dc 0-9)
R=$(big "0 1 2 3 4 5 6 7 8 9"); echo "$R"
bad=; for n in 0 1 2 3 4 5 6 7 8 9; do echo "$R" | grep -q "^$n .* OK: " || bad="$bad $n"; done	# one that said nothing is bad too
if [ -n "$bad" ]; then	# where it goes wrong: the same again without the sorting pass, then without tiles
	trap '$P "rm -f /var/local/relish-nmb-nobin /var/local/relish-nmb-sysmem"' EXIT
	echo "== the bad ones without the sorting pass"; $P "touch /var/local/relish-nmb-nobin"; big "$bad"; $P "rm -f /var/local/relish-nmb-nobin"
	echo "== the bad ones without tiles"; $P "touch /var/local/relish-nmb-sysmem"; big "$bad"; $P "rm -f /var/local/relish-nmb-sysmem"
	$P "dmesg" | grep -a "SWEET GPU" | awk -v t="${last:-0}" '{s=$0; sub(/^\[ */,"",s); if (s+0 >= t+0) print}' > "$OUT/big-kernel.txt"
	$P "tail -c +$((${from:-0} + 1)) /var/local/relish-metal.log" | grep -a -E 'gltest\].*(stall|slow|refused)' > "$OUT/big-driver.txt" || true
	echo "== kernel, the first stop"; grep -a -E 'smmu|HANG' "$OUT/big-kernel.txt" | head -6 | cut -c1-200
	echo "saved: $OUT/big-kernel.txt ($(wc -l < "$OUT/big-kernel.txt" | tr -d ' ') lines), big-driver.txt ($(wc -l < "$OUT/big-driver.txt" | tr -d ' ') lines)"
fi ;; esac
[ "${2:-}" != big ] || exit 0
case es3-msaa in *"${2:-}"*) echo "== multisampling, with the driver's one-sample rule off"
$P "cd $D && RELISH_MULTISAMPLE=1 RELISH_METAL=1 TMPDIR=$D/ ./gltest -c $D es3-msaa 2>&1" 2>&1 | quiet ;; esac
$P "cd $D && tar -cf - gltest \$(ls | grep -E 'got.rgba|gl-refused')" 2>/dev/null | tar -C "$OUT" -xf - 2>/dev/null || true
ls "$OUT" | grep -E 'got.rgba|refused' || echo "no pictures or shaders to bring back"
