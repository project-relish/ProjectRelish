#!/bin/bash
# macOS docked: how smooth are the monitor and the phone's screen? Waits up to 25 minutes for the dock and an unlocked macOS, then about a minute: a glass window goes round on each
# screen, first with the monitor's frames copied by the CPU, then by the GPU (relish130). After every step it looks whether the monitor still gets pixels (INTF0 underrun); if not, the
# GPU's copies go off again at once. Nobody touches the phone meanwhile.
#   bash scripts/macos/dock-speed.sh PHONE_IP      -> research/dock/MMDD-HHMM-speed.txt
set -u
[ $# -eq 1 ] || { sed -n 2,6p "$0"; exit 2; }
R=$(cd "$(dirname "$0")/../.." && pwd); mkdir -p "$R/research/dock"; O=$R/research/dock/$(date +%m%d-%H%M)-speed.txt; W=$(mktemp -d /tmp/dock.XXXXXX); trap 'rm -rf "$W"' EXIT
H() { ssh -C -o LogLevel=ERROR -o ConnectTimeout=6 -o ServerAliveInterval=5 -o ServerAliveCountMax=6 -o HostName="$IP" guacmac "$@"; }; IP=$1
xcrun --sdk macosx clang -arch arm64 -mmacos-version-min=14.0 -O2 -fobjc-arc -framework AppKit -framework QuartzCore -o "$W/m" "$R/../relish-userland/macos/tests/macos-moves.m" && codesign -f -s - "$W/m" 2>/dev/null &&
	H 'cat > /tmp/macos-moves; chmod 755 /tmp/macos-moves; sysctl kern.sweet_fb_dp_gpu=0 >/dev/null' < "$W/m" || { echo "the phone does not answer"; exit 1; }
H 'bash -s' <<'P' 2>&1 | tee "$O"
S() { sysctl -n "$1" 2>/dev/null; }; D=/var/local/bin/dpaux
locked() { ioreg -n Root -d1 -a | grep -A1 CGSSessionScreenIsLocked | grep -q true; }
e=$((SECONDS + 1500)); while [ $SECONDS -lt $e ]; do [ "$(S kern.sweet_fb_dp_on)" = 1 ] && ! locked && break; sleep 3; done
[ "$(S kern.sweet_fb_dp_on)" = 1 ] && ! locked || { echo ">> not docked and unlocked within 25 minutes"; exit; }
caffeinate -u -d -t 100 >/dev/null 2>&1 & u=$(stat -f %u /dev/console); sleep 8; w=$(S kern.sweet_fb_dp_mode | cut -d' ' -f1); echo "== docked: $(S kern.sweet_fb_dp_mode)"
f() { S $1 | grep -oE 'gpu [0-9]+ cursor only [0-9]+ cpu [0-9]+' | head -1 | awk '{print $2, $5, $7}'; }
n=0; looks() { n=0; for i in 1 2 3 4; do $D poke 0xae01018 0x03000000 >/dev/null 2>&1; sleep 0.15; v=$($D peek 0xae01014 2>/dev/null | awk '/ = /{print $3; exit}'); [ $((0x${v:-0} >> 24 & 1)) = 0 ] || n=$((n + 1)); done; }
run() {	# LABEL WIDTH
	set -- "$1" "$2" $(f kern.sweet_fb_dp_frames) $(f kern.sweet_fb_panel_frames); m=$(launchctl asuser $u sudo -u "#$u" env MOVES_SCREEN=$2 /tmp/macos-moves 5 glass 2>/dev/null)
	a=($(f kern.sweet_fb_dp_frames) $(f kern.sweet_fb_panel_frames)); looks
	echo "$1: monitor GPU $((a[0] - $3)) CPU $((a[2] - $5)); phone GPU $((a[3] - $6)) CPU $((a[5] - $8)) in 5 s; monitor without pixels in $n of 4 looks; $m"
}
run "monitor by the CPU, window on the monitor" "$w"; run "monitor by the CPU, window on the phone  " 3120
sysctl kern.sweet_fb_dp_gpu=1 >/dev/null; sleep 2; looks
if [ $n -gt 0 ]; then echo ">> NO PIXELS in $n of 4 looks with the GPU's copies: off again"; sysctl kern.sweet_fb_dp_gpu=0 >/dev/null; sleep 3; looks; echo "   after that: $n of 4"
else for r in 1 2; do run "monitor by the GPU, window on the monitor" "$w"; [ $n = 0 ] || { echo ">> off again"; sysctl kern.sweet_fb_dp_gpu=0 >/dev/null; break; }; run "monitor by the GPU, window on the phone  " 3120; done; fi
echo "== monitor: $(S kern.sweet_fb_dp_frames)"; echo "== phone: $(S kern.sweet_fb_panel_frames)"; echo "== $(S kern.sweet_gpu_stuck | head -1)"; dmesg | grep -E 'SWEET FB: (DP|present)' | grep -v ' 5s: ' | tail -14
P
echo "whole: $O"
