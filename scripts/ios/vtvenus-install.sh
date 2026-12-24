#!/bin/sh
# Install the Venus VideoToolbox decoder (built by vtvenus-build.sh) on the phone over SSH:
#   VideoToolbox's ExampleIPB decoder slot  <- vtvenus.dylib, /var/root/vtdecode (probe),
#   VideoToolbox's ExampleIPB encoder slot  <- vtvenc.dylib (also /var/local/lib/vtvenc.dylib for vtenc_test -L),
#   /var/root/vtenc_test (probe),
#   /var/local/vtvenus-env (H.264 + 8-bit HEVC, pictures placed into the pool's IOSurfaces by the kernel), /var/local/venus.on (vtvenus refuses without it).
# Then mediaserverd is restarted so it loads the decoder list again. Off: sh vtvenus-install.sh HOST remove
# (only the switch file goes: VideoToolbox's software decoder takes over).
#   sh scripts/ios/vtvenus-install.sh 172.28.200.7 [remove]
set -eu
H=${1:?phone address}
here=$(cd "$(dirname "$0")/../.." && pwd)
OUT=$here/../build/vtvenus
S="ssh -o HostName=$H guac"
if [ "${2:-}" = remove ]; then
	$S 'rm -f /var/local/venus.on; killall mediaserverd 2>/dev/null; echo "vtvenus off (software decoders)"'
	exit 0
fi
$S 'cat > /var/root/vtdecode && chmod 755 /var/root/vtdecode' < "$OUT/vtdecode"
$S 'cat > /var/root/vtenc_test && chmod 755 /var/root/vtenc_test' < "$OUT/vtenc_test"
$S 'mkdir -p /System/Library/VideoEncoders /var/local/lib && cat > /System/Library/VideoEncoders/ExampleIPB.videoencoder &&
	chmod 755 /System/Library/VideoEncoders/ExampleIPB.videoencoder &&
	cp /System/Library/VideoEncoders/ExampleIPB.videoencoder /var/local/lib/vtvenc.dylib' < "$OUT/vtvenc.dylib"
$S 'mkdir -p /System/Library/VideoDecoders && cat > /System/Library/VideoDecoders/ExampleIPB.videodecoder &&
	chmod 755 /System/Library/VideoDecoders/ExampleIPB.videodecoder &&
	printf "VTVENUS_HEVC=1\nVTVENUS_HEVC10=0\nVTVENUS_SURF=1\n" > /var/local/vtvenus-env && touch /var/local/venus.on &&
	sysctl kern.sweet_venus_kernel && killall mediaserverd 2>/dev/null; ls -l /System/Library/VideoDecoders /System/Library/VideoEncoders' \
	< "$OUT/vtvenus.dylib"
