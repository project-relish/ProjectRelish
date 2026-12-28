#!/bin/bash
# The cameras in iOS (main and pop-up front; kernel driver: relish-xnu-sm8150/bsd/dev/sweet_camhw.c). On the Mac:
#   bash scripts/ios/camera-install.sh PHONE_IP           tests the camera hardware, builds and installs; then reboot the phone
#   bash scripts/ios/camera-install.sh PHONE_IP --check   after using Camera: what it said; its newest crash report -> relish/build
#   bash scripts/ios/camera-install.sh PHONE_IP --update  only a new ISP.mediacapture; the camera service restarts, no reboot
#   bash scripts/ios/camera-install.sh PHONE_IP --limits  only the services' idle memory limits; then reboot the phone
# For the OnePlus 7 Pro and 7T Pro 5G (the same sensors, wiring and pop-up motor by their device trees). Can be run again.
# LENS_FW: the focus chip's program (scripts/ios/lc898124-fw.py makes it). OS_ROOT_TAR: your iOS root tar.
set -euo pipefail
[ $# -ge 1 ] || { sed -n 2,9p "$0"; exit 2; }
ip=$1
S=$(cd "$(dirname "$0")" && pwd); top=$(cd "$S/../../.." && pwd); cam=$top/relish-userland/ios/camera
LOWER=${LOWER_MACHO:-$top/relish-shim/tools/pac/lower-macho.py}
old=$top/../ios-sweet-latest
LENS_FW=${LENS_FW:-$old/outputs/camhw/lc898124-so2820.fw}
OS_ROOT_TAR=${OS_ROOT_TAR:-$old/research/ios27.2/os-root.tar}
CACHE=$top/build/cameracaptured-job.plist
p() { ssh -o LogLevel=ERROR -o ConnectTimeout=8 -o HostName="$ip" guac "$@"; }
step() { printf '\n== %s\n' "$*"; }

if [ "${2:-}" = --check ]; then
	p 'uptime; ps -Ao pid,%cpu,rss,time,command | grep "[c]ameracaptured"
echo "== kernel"; dmesg | grep -a "SWEET CAMHW" | grep -avE "CSIPHY|rcg|rail|CCI|clocks|GDSC|smmu|PLL|hw version|IFE reset|IFE WM0|CSID RDI0|GPIO1" | cut -c1-230 | tail -30
echo "== ended for memory"; dmesg | grep -a "exceeded mem limit" | cut -c1-160 | tail -8
echo "== camera service"; L=/var/tmp/sweetcam.log; ls -l $L; grep -aE "frames from|made-up|frames of|first picture|preview drawn|gpu:|lens|focus|photograph|every pixel|refused|not for this|fault|No such|timing|zoom|telephoto|ultra-wide|triple|begins again|kept list|ahead of time|change of lens|phase:|streams|lux index" $L | cut -c1-230 | tail -40
echo "== crash reports"; ls -t /var/mobile/Library/Logs/CrashReporter/ /Library/Logs/CrashReporter/ 2>/dev/null | grep -iE "camera|mediaserverd|SpringBoard|JetsamEvent" | head -5' </dev/null
	p 'F=$(for d in /var/mobile/Library/Logs/CrashReporter /Library/Logs/CrashReporter; do ls -t $d 2>/dev/null | grep "^cameracaptured.*ips" | sed "s#^#$d/#"; done | head -1); [ -z "$F" ] || cat "$F"' </dev/null > "$top/build/cameracaptured-last.ips" || true
	[ -s "$top/build/cameracaptured-last.ips" ] && ls -l "$top/build/cameracaptured-last.ips" || echo "no crash report of the camera service"
	exit 0
fi

put() {	# FILE PATH MODE: whole or not at all
	p "cat > $2.new && chmod $3 $2.new" < "$1"
	[ "$(cksum < "$1")" = "$(p "cksum < $2.new" </dev/null)" ] || { echo "$2 did not arrive whole: not used"; exit 1; }
	p "mv $2.new $2; ls -l $2" </dev/null
}
limits() {	# the original is kept in /var/local: launchd looks at every jetsamproperties file next to it
	step "the idle memory limits: our GPU memory counts as the service's own"
	local J=/System/Library/LaunchDaemons/com.apple.jetsamproperties.D73.plist
	p "cat $J" </dev/null > "$W/j.plist"
	python3 "$S/camera-memlimit.py" "$W/j.plist" "$W/j2.plist"
	p "[ -f /var/local/jetsamproperties.D73.orig ] || cp -p $J /var/local/jetsamproperties.D73.orig" </dev/null
	put "$W/j2.plist" $J 644
}
lenses() {	# the Camera app notes which lenses it found; with some missing it never asks for the others again
	xcrun --sdk iphoneos clang -arch arm64e -miphoneos-version-min=16.0 -isysroot "$(xcrun --sdk iphoneos --show-sdk-path)" -O2 -Wall \
		-framework CoreFoundation -o "$W/prefs" "$top/relish-userland/ios/jb/prefs.c"
	codesign -f -s - "$W/prefs"
	python3 "$LOWER" "$W/prefs"
	put "$W/prefs" /var/local/bin/prefs 755
	p '/var/local/bin/prefs com.apple.camera CAMFallbackBackCameraModules; /var/local/bin/prefs com.apple.camera CAMFallbackBackCameraModules del
/var/local/bin/prefs com.apple.cameracapture.volatile CaptureSourceInfo del' </dev/null || echo "(the Camera app's note was not reached: 0.5x may stay hidden)"
}
W=$(mktemp -d /tmp/camera.XXXXXX); trap 'rm -rf "$W"' EXIT
if [ "${2:-}" = --limits ]; then
	limits
	p sync </dev/null
	printf '\nLIMITS INSTALLED. Now reboot the phone.\n'
	exit 0
fi

for f in "$LOWER" "$LENS_FW" "$cam/camera_device.c"; do [ -f "$f" ] || { echo "missing: $f"; exit 1; }; done
[ -f "$CACHE" ] || [ -f "$OS_ROOT_TAR" ] || { echo "missing: $OS_ROOT_TAR (set OS_ROOT_TAR=)"; exit 1; }
b=$(p 'sysctl -n kern.sweet_board 2>/dev/null; [ -c /dev/hakios-camera ] && echo camera' </dev/null) || { echo "phone not reached at $ip, or its kernel has no camera driver"; exit 1; }
echo "phone: $(echo $b)"

step "build"
xcrun --sdk iphoneos metal -mios-version-min=16.0 -o "$W/camera_gpu_metallib" "$cam/camera_gpu.metal" ||
	{ echo "camera_gpu.metal did not build (no Metal compiler? xcodebuild -downloadComponent MetalToolchain); nothing installed"; exit 1; }
(cd "$W" && xxd -i camera_gpu_metallib > camera_gpu_metallib.h)
xcrun --sdk iphoneos clang -arch arm64e -miphoneos-version-min=16.0 -I"$W" -isysroot "$(xcrun --sdk iphoneos --show-sdk-path)" \
	-O3 -Wall -Wno-unused-function -bundle -framework CoreFoundation -framework CoreMedia -framework CoreVideo -framework IOSurface \
	-framework Metal -framework Foundation -o "$W/ISP.mediacapture" \
	"$cam"/{camera_device,camera_pd,camera_isp,synth_camera,camera_source,capture_hooks}.c "$cam/camera_gpu.m" -lobjc
codesign -f -s - "$W/ISP.mediacapture"
python3 "$LOWER" "$W/ISP.mediacapture"
codesign --verify --strict "$W/ISP.mediacapture"

if [ "${2:-}" = --update ]; then
	step "the new ISP.mediacapture; the camera service restarts"
	put "$W/ISP.mediacapture" /System/Library/MediaCapture/ISP.mediacapture 755
	p 'rm -f /var/tmp/sweetcam.log; killall Camera' </dev/null 2>/dev/null || true
	lenses
	p 'killall cameracaptured' </dev/null || true
	printf '\nCAMERA UPDATED. No reboot needed.\n'
	exit 0
fi

step "the hardware: main camera (one frame into memory), then the front camera's chip"
p 'for m in 3 5; do sysctl -w kern.sweet_camhw=$m; done
dmesg | grep -a "SWEET CAMHW" | tail -70 | grep -av "CCI read" | grep -aiE "chip ID|frame|fault|fail|not |error|words|after" | cut -c1-230 | tail -30' </dev/null ||
	echo "(not confirmed: see the lines above)"

step "camera profile, focus program, ISP.mediacapture"
C=/System/Library/PrivateFrameworks/CMCapture.framework/D73/AVCaptureSession.plist
p "cat $C" </dev/null > "$W/in.plist"
python3 "$S/camera-profile.py" "$W/in.plist" "$W/out.plist"
p "[ -f $C.orig ] || cp -p $C $C.orig; mkdir -p /System/Library/MediaCapture /var/local/fw" </dev/null
put "$W/out.plist" $C 644
put "$LENS_FW" /var/local/fw/lc898124-so2820.fw 644
put "$W/ISP.mediacapture" /System/Library/MediaCapture/ISP.mediacapture 755
lenses
p 'ls -d /Applications/Camera.app; rm -f /var/tmp/sweetcam.log /var/tmp/sweetcam.synth' </dev/null || true

step "MobileGestalt: the phone has cameras (else the home screen hides the Camera app)"
p 'M=/var/local/bin/mgtool; [ -x $M ] || { echo "no $M on the phone: the Camera app may stay hidden"; exit 0; }
for k in '"still-camera video-camera front-facing-camera rear-facing-camera auto-focus-camera"'; do $M setbool $k true | tail -1; done; $M get '"still-camera video-camera front-facing-camera rear-facing-camera auto-focus-camera"'' </dev/null
put "$top/relish-userland/ios/jb/sweet-mgfix.sh" /var/local/bin/sweet-mgfix 755

step "the camera service starts with the phone"
L=/System/Library/xpc/launchd.plist
p "cat $L" </dev/null > "$W/l.plist"
python3 "$S/camera-camjob.py" "$W/l.plist" "$W/l2.plist" "$OS_ROOT_TAR" "$CACHE"
p "[ -f $L.pre-camera ] || cp -p $L $L.pre-camera" </dev/null
put "$W/l2.plist" $L 644
limits
p sync </dev/null
printf '\nCAMERA INSTALLED. Now reboot the phone.\n'
