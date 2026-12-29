#!/bin/bash
# HEIC pictures (video/heic): a tile decoder in software beside the Venus video decoder, which stays as it is. On the Mac:
#   bash scripts/ios/heic-install.sh --build           only build, into ../build/heic; no phone needed
#   bash scripts/ios/heic-install.sh PHONE_IP          build and install; no restart, then one respring
#   bash scripts/ios/heic-install.sh PHONE_IP remove   back to how it was: the video decoder that was there before, no tile decoder
#   bash scripts/ios/heic-install.sh PHONE_IP --log    what it said, and what is installed
# On the phone: /usr/lib/sweet-ffmpeg/{libavcodec,libavutil,heic_tiles}.dylib, and /System/Library/VideoDecoders/ExampleIPB.videodecoder (vtvenus.c, which loads
# heic_tiles.dylib when it is there; the one from before is kept in /var/local/heic-undo). FFmpeg 8.1 (LGPL, shared libraries): FFMPEG=FOLDER, default work/ffmpeg/out-ios.
set -euo pipefail
[ $# -ge 1 ] || { sed -n 2,9p "$0"; exit 2; }
ip=$1; what=${2:-}; here=$(cd "$(dirname "$0")/../.." && pwd); OUT=$here/../build/heic; FF=${FFMPEG:-$here/../../ffmpeg/out-ios}
D=/System/Library/VideoDecoders/ExampleIPB.videodecoder; L=/usr/lib/sweet-ffmpeg; K=/var/local/heic-undo
p() { ssh -o LogLevel=ERROR -o ConnectTimeout=8 -o HostName="$ip" guac "$@"; }
again="killall mediaserverd videocodecd 2>/dev/null; true"
case "$what" in
--log)	p "ls -l $D $L $K 2>&1; tail -20 /var/local/vtvenus.log; for t in /var/local/bin/oslog /usr/local/bin/oslog; do [ -x \$t ] && exec \$t -t 20 -l | grep -a heic_tiles; done" </dev/null; exit 0 ;;
remove)	p "set -e; mkdir -p $K; [ ! -f $L/heic_tiles.dylib ] || mv $L/heic_tiles.dylib $K/heic_tiles.dylib
		if [ -f $K/ExampleIPB.videodecoder ]; then cp -p $K/ExampleIPB.videodecoder $D.new; [ \"\$(cksum < $K/ExampleIPB.videodecoder)\" = \"\$(cksum < $D.new)\" ]; mv $D.new $D; echo 'the video decoder from before is back'; fi
		sync; $again; ls -l $D" </dev/null
	echo "REMOVED: respring once: ssh -o HostName=$ip guac \"/var/local/bin/relish-settingsd do respring\""; exit 0 ;;
"") ;;
*)	sed -n 2,9p "$0"; exit 2 ;;
esac

echo "== build"
[ -f "$FF/libavcodec.dylib" ] && [ -f "$FF/include/libavcodec/avcodec.h" ] || { echo "no FFmpeg for iOS in $FF"; exit 1; }
mkdir -p "$OUT"
sh "$here/scripts/ios/vtvenus-build.sh" | tail -1
grep -q heic_tiles_register "$here/../build/vtvenus/vtvenus.dylib" || { echo "the video decoder was built without the way in"; exit 1; }
xcrun --sdk iphoneos clang -arch arm64e -mios-version-min=17.0 -isysroot "$(xcrun --sdk iphoneos --show-sdk-path)" -O2 -Wall -Wextra -Wno-multichar -Wno-four-char-constants \
	-dynamiclib -install_name $L/heic_tiles.dylib -I"$FF/include" -framework CoreFoundation -framework CoreMedia -framework CoreVideo -framework VideoToolbox \
	-Wl,-undefined,dynamic_lookup -Wl,-not_for_dyld_shared_cache -o "$OUT/heic_tiles.dylib" "$here/video/heic/heic_tiles.c" "$here/video/heic/hevc_tile.c"
cp "$FF/libavcodec.dylib" "$FF/libavutil.dylib" "$OUT/"; cp "$here/../build/vtvenus/vtvenus.dylib" "$OUT/ExampleIPB.videodecoder"
codesign -f -s - "$OUT/heic_tiles.dylib" "$OUT/libavcodec.dylib" "$OUT/libavutil.dylib" 2>/dev/null
python3 "${LOWER_MACHO:-$here/../relish-shim/tools/pac/lower-macho.py}" "$OUT/heic_tiles.dylib"
codesign --verify --strict "$OUT"/*.dylib "$OUT/ExampleIPB.videodecoder"
nm -gU "$OUT/heic_tiles.dylib" | grep -q _heic_tiles_register
[ "$ip" != --build ] || { echo "BUILD OK (nothing was installed): $OUT"; exit 0; }

echo "== copy"
p "grep -q org.iosonpixel.venus $D" </dev/null || { echo "$D is not the Venus decoder (scripts/ios/vtvenus-install.sh first): nothing changed"; exit 1; }
p "mkdir -p $L $K" </dev/null
put() { p "cat > $2.new && chmod 755 $2.new" < "$1"; [ "$(cksum < "$1")" = "$(p "cksum < $2.new" </dev/null)" ] || { echo "$2 did not arrive whole: nothing changed"; exit 1; }; }
for f in libavutil libavcodec heic_tiles; do put "$OUT/$f.dylib" $L/$f.dylib; done
put "$OUT/ExampleIPB.videodecoder" $D
# the decoder from before is kept once, and only when it is one without this; then all four at once, the way in last
p "set -e; grep -q heic_tiles_register $D || { cp -p $D $K/.new && mv $K/.new $K/ExampleIPB.videodecoder; }
	for f in libavutil libavcodec heic_tiles; do mv $L/\$f.dylib.new $L/\$f.dylib; done; mv $D.new $D; sync; $again; ls -l $D $L $K" </dev/null
echo "HEIC INSTALLED: now ssh -o HostName=$ip guac \"/var/local/bin/relish-settingsd do respring\"   Undo: bash scripts/ios/heic-install.sh $ip remove"
