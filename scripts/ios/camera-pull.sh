#!/bin/bash
# Why the camera's preview is black or a photo fails: records 25 s while you use Camera. On the Mac:
#   bash scripts/ios/camera-pull.sh PHONE_IP
# Changes nothing on the phone but the camera's own log. Result: research/camera/MMDD-HHMM/ (gitignored); the short version is printed.
set -u
[ $# -ge 1 ] || { sed -n 2,4p "$0"; exit 2; }
R=$(cd "$(dirname "$0")/../.." && pwd); O=$R/research/camera/$(date +%m%d-%H%M); ip=$1
p() { ssh -C -o LogLevel=ERROR -o ConnectTimeout=8 -o HostName="$ip" guac "$@" </dev/null 2>/dev/null; }
p true || { echo "phone not reached at $ip"; exit 1; }
mkdir -p "$O"
p 'tail -c 300000 /var/tmp/sweetcam.log' > "$O/sweetcam-before.log"
p '[ ! -f /var/tmp/sweetcam.log ] || : > /var/tmp/sweetcam.log' || true	# the service stays up: it builds its shaders for 18 s at each start
echo "== NOW: open Camera, wait for the main camera, take a photo at about 10 s, then switch to the front one (recording for 25 s)"
p 'for t in /var/local/bin/oslog /usr/local/bin/oslog; do [ -x $t ] && exec $t -t 25; done; echo "no oslog on the phone"; exec /var/jb/usr/bin/sleep 25' > "$O/oslog.txt"
echo "== fetching"
p 'cat /var/tmp/sweetcam.log' > "$O/sweetcam.log"
p 'tail -c 4000000 /var/local/relish-metal.log | grep -a cameracaptured | tail -3000' > "$O/metal.txt"
p 'dmesg | grep -aE "SWEET CAMHW|SCALER|cameracaptured|GPU|exceeded mem limit" | tail -400; sysctl kern.sweet_scaler_stats kern.sweet_scaler_kinds kern.sweet_scaler_last kern.sweet_gpu_stuck' > "$O/kernel.txt"
p 'for F in $(for d in /var/mobile/Library/Logs/CrashReporter /Library/Logs/CrashReporter; do ls -t $d 2>/dev/null | grep "^cameracaptured.*ips" | sed "s#^#$d/#"; done | head -4); do echo "=== $F"; cat "$F"; done' > "$O/crashes.txt"
grep -aE "cameracaptured|Camera\[|Camera\(" "$O/oslog.txt" > "$O/oslog-camera.txt"
echo "== ended for memory"; grep -ah "exceeded mem limit" "$O/kernel.txt" | cut -c1-160
echo "== stops"; grep -ahE "TIMED OUT|frames not given|too many photographs" "$O/sweetcam-before.log" "$O/sweetcam.log" | cut -c1-260
echo "== focus and the GPU"; grep -ahE "focus motor|stabilizer" "$O/kernel.txt" | tail -4 | cut -c1-340; grep -ahE "focus|stabilizer|the sharpest of|gpu:|timing|the preview's pictures" "$O/sweetcam.log" | cut -d: -f3- | cut -c1-460 | tail -40
grep -ah "YCbCr pictures" "$O/metal.txt" | tail -2
echo "== crash reports"; grep -a "^=== /" "$O/crashes.txt"
echo "== the graph"; grep -aE "graph:|review|nil|refused|StillImage|photo|Preview Scaler's" "$O/sweetcam.log" | cut -c17-260 | head -60
echo "== the GPU driver, for the camera service"; grep -aiE "refus|fail|not impl|unsupported|error|guard" "$O/metal.txt" | sed -E 's/^[0-9:]+Z? *//' | cut -c1-240 | sort | uniq -c | sort -rn | head -25
echo "== iOS"; grep -aiE "err|fail|signal|drop|assert" "$O/oslog-camera.txt" | grep -aoE "<<<<.*|(Fig|BW|CMCapture|Metal|CI|VT)[A-Za-z]*.*" | cut -c1-220 | sort | uniq -c | sort -rn | head -30
ls -l "$O" | awk '{print $5,$9}'; echo "$O"
