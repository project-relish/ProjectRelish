#!/bin/bash
# HEIC on this Mac: heic_tiles in the Mac's own VideoToolbox and ImageIO, compared with Apple's decoder. About a minute.
#   FFMAC=FOLDER bash tests/run.sh      FOLDER: FFmpeg 8.1 for macOS (include/, lib/), only its hevc decoder: ./configure --prefix=FOLDER --disable-everything --disable-programs
#                                       --disable-network --enable-shared --disable-static --enable-decoder=hevc --enable-parser=hevc && make install
set -u; cd "$(dirname "$0")/.."; F=${FFMAC:?a folder with FFmpeg for macOS}; O=$(mktemp -d /tmp/heictest.XXXXXX); bad=0
C="-Wall -Wextra -Wno-unused-parameter -Wno-deprecated-declarations -Wno-multichar -Wno-four-char-constants"; W="-framework Foundation -framework ImageIO -framework CoreGraphics -framework AVFoundation -framework VideoToolbox -framework CoreMedia -framework CoreVideo -framework CoreFoundation -Wl,-undefined,dynamic_lookup"
b() { n=$1 r=$2 s=$3; shift 3; xcrun clang -g -O1 $C "$@" -DHEIC_RATING=$r -DSWEET_AVCODEC="\"$F/lib/libavcodec.dylib\"" -DSWEET_AVUTIL="\"$F/lib/libavutil.dylib\"" -I"$F/include" -Ivideo -I. -fobjc-arc $W -o "$O/$n" tests/heictest.m heic_tiles.c "$s"; }
sed 's/memcpy(d, s, (size_t)r.cw);/memcpy(d, s, (size_t)r.cw), d[0] ^= 32;/' hevc_tile.c > "$O/planted.c"
b t 6000 hevc_tile.c & b low 900 hevc_tile.c & b planted 6000 "$O/planted.c" & b asan 6000 hevc_tile.c -fsanitize=address,undefined & b tsan 6000 hevc_tile.c -fsanitize=thread & xcrun clang -w -fobjc-arc $W tests/heicmk.m -o "$O/mk" & wait
for a in "one 200 160 rgb 1 .9" "many 2200 1700 rgb 1 .8" "odd 1023 777 rgb 1 .8" "thin 513 1 rgb 1 .8" "rot6 1500 1100 rgb 6 .8" "rot3 700 1300 rgb 3 .8" "rot8 1100 900 rgb 8 .8" "alpha 900 700 alpha 1 .8" "alphabig 1800 1200 alpha 1 .8" "deep 1400 900 deep 1 .9" "deepodd 1001 601 deep 5 .9" "big 6000 4000 rgb 1 .7"; do set -- $a; "$O/mk" "$O/$1.heic" $2 $3 $4 $5 $6 >/dev/null & done; wait
for k in h264 hevc hevc10; do "$O/mk" clip "$O/$k.mov" $k > /dev/null; done
t() { perl -e 'alarm 50; exec @ARGV' "$@" 2>&1; }
pic() { a=$(t "$O/t" apple "$O/$1.heic" "$O/$1.a" | tail -1); o=$(t "$O/t" ours "$O/$1.heic" "$O/$1.o" | tail -1); n=${o#*tiles=}; if cmp -s "$O/$1.a" "$O/$1.o" && [ "${n%% *}" -gt 0 ]; then echo "ok   $1: ${o%% status*}, ${n%% *} tiles, every pixel as Apple's"; else echo "FAIL $1: $a / $o"; fi; }
for x in one many odd thin rot6 rot3 rot8 alpha alphabig deep deepodd; do pic $x & done > "$O/r1"; wait; pic big >> "$O/r1"
{ t "$O/planted" ours "$O/many.heic" "$O/p.o" > /dev/null; cmp -s "$O/p.o" "$O/many.a" && echo "FAIL a planted fault was not seen" || echo "ok   a planted fault is seen"
  t "$O/t" ours+fail "$O/many.heic" "$O/f.o" > "$O/f.t"; cmp -s "$O/f.o" "$O/many.a" && ! grep -q 'refused=0\|tiles=0' "$O/f.t" && echo "ok   a decoder before ours refuses: ours is asked" || echo "FAIL before ours: $(cat "$O/f.t")"; } > "$O/r2" &
for k in h264 hevc hevc10; do for w in t low; do { t "$O/$w" video "$O/$k.mov" "$O/$k.$w.a" > /dev/null; x=$(t "$O/$w" video+ours "$O/$k.mov" "$O/$k.$w.o"); cmp -s "$O/$k.$w.a" "$O/$k.$w.o" && [ -s "$O/$k.$w.a" ] && echo "ok   video $k (rating $w): $x, the same frames" || echo "FAIL video $k $w: $x"; } > "$O/r3$k$w" & done; done
i=0; for x in "one 2400" "many 240" "alpha 800" "deep 320"; do i=$((i + 1)); { r=$(t "$O/asan" ours-fuzz "$O/${x% *}.heic" ${x#* } $i); echo "$r" | grep -q ': ended' && echo "ok   ${x% *}: $r" || echo "FAIL ${x% *}: $(echo "$r" | grep -v '^ *#[0-9]*[0-9][0-9]' | head -20)"; } > "$O/r4$i" & done; wait
r=$(t "$O/tsan" ours-fuzz "$O/one.heic" 400 9); { echo "$r" | grep -q ': ended' && ! echo "$r" | grep -q 'heic_tiles.c\|hevc_tile.c'; } && echo "ok   threads: $(echo "$r" | tail -1)" > "$O/r5" || echo "FAIL threads: $(echo "$r" | head -30)" > "$O/r5"
cat "$O"/r1 "$O"/r2 "$O"/r3* "$O"/r4* "$O"/r5; grep -q FAIL "$O"/r[1-5]* && bad=1; if [ $bad = 0 ]; then rm -rf "$O"; echo "heic PASS"; else echo "heic FAIL ($O)"; fi; exit $bad
