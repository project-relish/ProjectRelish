#!/bin/sh
# Test clips for the Venus decoder (up to 1440p, the most it is used for) (ffmpeg's testsrc2 pattern: generated, nobody's footage) into research/video/
# (gitignored), each raw clip with FILE.crc: one CRC32 per frame of the visible luma, display order, from ffmpeg's
# own decode (venus-uc-test and vtdecode --crc compare against it). MP4 copies for the AVFoundation path.
#   sh scripts/ios/venus-clips.sh        (needs ffmpeg with libx264 and libx265)
set -eu
here=$(cd "$(dirname "$0")/../.." && pwd)
D=${OUT:-$here/research/video}
mkdir -p "$D"
T=$(mktemp -d /tmp/venus-clips.XXXXXX)
mk() {	# NAME SIZE FRAMES ENCODER-ARGS...
	n=$1 size=$2 frames=$3
	shift 3
	ffmpeg -hide_banner -loglevel error -f lavfi -i "testsrc2=size=$size:rate=30" -frames:v "$frames" -pix_fmt yuv420p \
		"$@" -y "$D/$n"
	w=${size%x*} h=${size#*x}
	ffmpeg -hide_banner -loglevel error -i "$D/$n" -f rawvideo -pix_fmt yuv420p -y "$T/$n.yuv"
	python3 - "$T/$n.yuv" "$w" "$h" > "$D/$n.crc" <<'PY'
import sys, zlib
f, w, h = sys.argv[1], int(sys.argv[2]), int(sys.argv[3])
n = w * h
fs = n * 3 // 2
with open(f, 'rb') as fh:
    while True:
        b = fh.read(fs)
        if len(b) < fs:
            break
        print('%08x' % zlib.crc32(b[:n]))
PY
	rm -f "$T/$n.yuv"
	echo "$n: $(wc -c < "$D/$n") bytes, $(wc -l < "$D/$n.crc") frames"
}
mk c1080.264 1920x1080 60 -c:v libx264 -profile:v high -crf 26 -g 30 -bsf:v h264_mp4toannexb -f h264
mk c1080.265 1920x1080 60 -c:v libx265 -profile:v main -x265-params log-level=error:keyint=30 -crf 28 -f hevc
mk c1440.264 2560x1440 60 -c:v libx264 -profile:v high -level 5.1 -crf 28 -g 30 -bsf:v h264_mp4toannexb -f h264
mk c1440.265 2560x1440 60 -c:v libx265 -profile:v main -x265-params log-level=error:keyint=30 -crf 30 -f hevc
ffmpeg -hide_banner -loglevel error -i "$D/c1080.264" -c copy -y "$D/c1080-h264.mp4"
ffmpeg -hide_banner -loglevel error -i "$D/c1080.265" -c copy -tag:v hvc1 -y "$D/c1080-hevc.mp4"
ffmpeg -hide_banner -loglevel error -i "$D/c1440.265" -c copy -tag:v hvc1 -y "$D/c1440-hevc.mp4"
ls -l "$D"/c1080* "$D"/c1440*
