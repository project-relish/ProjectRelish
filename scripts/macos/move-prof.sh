#!/bin/bash
# macOS: how smooth is a moving window, and where does its frame go? A test window (relish-userland/macos/tests/macos-moves.m) goes round in a circle for 6 s,
# once opaque and once as glass. For each: frames that reached the panel, what the driver and the GPU took a frame, what the copy to the panel took,
# WindowServer's busy threads. The driver's switch (relish-nmb-frametimes) is off again at the end. Nothing restarts.
#   bash scripts/macos/move-prof.sh PHONE_IP "what changed"      (on the Mac; the phone logged in, nobody touching it) -> research/move/MMDD-HHMMSS/, about 45 s
set -u
[ $# -ge 1 ] || { sed -n 2,6p "$0"; exit 2; }
R=$(cd "$(dirname "$0")/../.." && pwd); D=$R/research/move/$(date +%m%d-%H%M%S); mkdir -p "$D"; echo "${2:-}" > "$D/note.txt"
H="-C -o LogLevel=ERROR -o ConnectTimeout=10 -o ServerAliveInterval=5 -o ServerAliveCountMax=6 -o HostName=$1"
W=$(mktemp -d /tmp/move.XXXXXX); trap 'rm -rf "$W"' EXIT
xcrun --sdk macosx clang -arch arm64 -mmacos-version-min=14.0 -O2 -Wall -fobjc-arc -framework AppKit -framework QuartzCore -o "$W/macos-moves" "$R/../relish-userland/macos/tests/macos-moves.m" &&
	codesign -f -s - "$W/macos-moves" 2>/dev/null && ssh $H guacmac 'cat > /tmp/macos-moves && chmod 755 /tmp/macos-moves' < "$W/macos-moves" || { echo "macos-moves not on the phone"; exit 1; }
cat > "$W/phone.sh" <<'PHONE'
ioreg -n Root -d1 -a 2>/dev/null | grep -A1 CGSSessionScreenIsLocked | grep -q true && { echo "macOS is at its lock screen: the window would move behind it, and its blinking cursor holds frames back. Unlock it first" >&2; exit 3; }
u=$(stat -f %u /dev/console); V=/var/local/relish-nmb-frametimes; T=/tmp/movep; rm -rf $T; mkdir $T; caffeinate -u -d -t 60 >/dev/null 2>&1 & C=$!
trap 'rm -f $V; kill $C 2>/dev/null' EXIT; sleep 1.5; touch $V
for k in plain glass; do
	sleep 9; L=$(stat -f %z /var/local/relish-metal.log); dmesg | tail -1 > $T/$k.d0; sysctl -n kern.sweet_fb_panel_frames > $T/$k.fb0
	sysctl 'kern.sweet_profile=WindowServer 5' >/dev/null
	launchctl asuser $u sudo -u "#$u" /tmp/macos-moves 6 $k > $T/$k.moved 2>/dev/null; sysctl -n kern.sweet_fb_panel_frames > $T/$k.fb1
	sysctl -n kern.sweet_profile > $T/$k.prof; sleep 5
	tail -c +$((L + 1)) /var/local/relish-metal.log | grep -a 'WindowServer\]' > $T/$k.driver; dmesg | grep 'SWEET FB: 5s' | tail -20 > $T/$k.fb5
done
sysctl -n kern.sweet_gpufreq_stats > $T/freq; sysctl -n kern.sweet_gpu_stuck > $T/stuck; tar -C $T -cf - .
PHONE
ssh $H guacmac 'bash -s' < "$W/phone.sh" | tar -C "$D" -xf - 2>/dev/null; [ -s "$D/glass.fb1" ] || { echo "NOT MEASURED"; rm -f "$D/note.txt"; rmdir "$D" 2>/dev/null; exit 1; }
n() { grep -oE 'cpu [0-9]+' "$D/$1" | head -1 | cut -d' ' -f2; }
for k in plain glass; do echo "== $k: $(cat "$D/$k.moved"); to the panel $(( $(n $k.fb1) - $(n $k.fb0) ))"
	grep -ohE 'command buffers.*gpu median [0-9.]+ p95 [0-9.]+ max [0-9.]+ ms' "$D/$k.driver" | sort -t' ' -k1 | tail -1 | cut -c1-260
	grep -ohE 'composed [0-9]+ frames \([0-9]+ us each\)|CPU compose .*' "$D/$k.fb5" | sort -t' ' -k2 -rn | head -3
done; echo "whole: $D"
