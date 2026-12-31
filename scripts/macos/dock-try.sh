#!/bin/bash
# The dock step by step: docks with the hardware cursor and the GPU's copies off, then adds one, then the other, and says when the pixels stop.
#   bash scripts/macos/dock-try.sh PHONE_IP       (on the Mac; macOS freshly started, up for 2 minutes, the dock NOT plugged in yet)
# It says when to plug the dock in. Keep a finger moving on the phone from then on. -> research/dock/MMDD-HHMM-try.txt (gitignored), short lines here.
# Choose the monitor's own size in System Settings > Displays before it (relish118: 2560x1440), or the GPU and the cursor pipe have nothing to do.
# Both are off again at the end; if one of them jammed the display, restart macOS afterwards.
set -u
[ $# -eq 1 ] || { sed -n 2,5p "$0"; exit 2; }
R=$(cd "$(dirname "$0")/../.." && pwd); mkdir -p "$R/research/dock"; O=$R/research/dock/$(date +%m%d-%H%M)-try.txt
ssh -o LogLevel=ERROR -o ConnectTimeout=10 -o ServerAliveInterval=5 -o HostName="$1" guacmac 'bash -s' <<'PHONE' 2>&1 | tee "$O" | grep --line-buffered -E '^(==|>>|  \*)' | cut -c1-240
D=/var/local/bin/dpaux; S() { sysctl -n "$1" 2>&1; }
pk() { $D peek "$@" 2>/dev/null | awk '/ = /{printf "%s ", $3}'; }
stuck=0
look() {	# 5 looks of 0.2 s: did the monitor's output run out of pixels (INTF0 underrun)?
	n=0; for i in 1 2 3 4 5; do $D poke 0xae01018 0x03000000 >/dev/null 2>&1; sleep 0.2; v=$(pk 0xae01014); v=${v%% *}; [ $((0x${v:-0} >> 24 & 1)) = 0 ] || n=$((n + 1)); done
	stuck=$n
	echo "  * $1: $([ $n = 0 ] && echo "picture fine" || echo "NO PIXELS in $n of 5 looks"); docked $(S kern.sweet_fb_dp_on), $(S kern.sweet_fb_dp_mode)"
	echo "    CTL1 layers $(pk 0xae02208) ext2 $(pk 0xae02278 0xae0227c) flush, intf flush $(pk 0xae02218 0xae02310) LM2 op, out $(pk 0xae47000 0xae47004)"
	echo "    DMA0 $(pk 0xae25000 0xae2500c 0xae25010 0xae25014 0xae25024 0xae25030 0xae25038)"
	echo "    DMA2 $(pk 0xae29000 0xae2900c 0xae29010 0xae29014 0xae29024 0xae29030 0xae29038 0xae29048 0xae2904c 0xae29060 0xae29064 0xae2906c 0xae29074 0xae29078)"
	echo "    VBIF halt, idle $(pk 0xaeb0200 0xaeb0204) TOP clocks $(pk 0xae012ac 0xae012b4 0xae012bc 0xae012c4 0xae012b0) output frame, line $(pk 0xae6b0ac 0xae6b0b0)"
	echo "    display clock: $(S kern.sweet_fb_video | grep -o 'MDP [^;]*'), hold $(S kern.sweet_mdp_hold)"
	echo "    frames: $(S kern.sweet_fb_dp_frames)"
}
size() { ioreg -l -w0 -r -c AppleCLCD 2>/dev/null | grep -o '"Active"=[0-9]*' | paste -sd' ' - | sed 's/^/    sizes offered to macOS: /'; dmesg | grep -aE 'hotplug notif|SetDigital|display mode|compose swap .* layer 0|DP: ' | tail -8; }
echo "== up $(uptime | sed 's/.*up //; s/, *[0-9]* user.*//'), docked $(S kern.sweet_fb_dp_on)"
[ "$(S kern.sweet_fb_dp_on)" = 0 ] || { echo ">> it is docked already: unplug the dock, restart macOS, start this again after 2 minutes"; exit 0; }
sysctl kern.sweet_fb_dp_cursor=0 kern.sweet_fb_dp_gpu=0 >/dev/null
dmesg > /tmp/dock0.txt; echo ">> plug the dock in now"
for i in $(seq 1 90); do [ "$(S kern.sweet_fb_dp_on)" = 1 ] && break; sleep 1; done
if [ "$(S kern.sweet_fb_dp_on)" != 1 ]; then echo ">> it did not dock within 90 s"; else
	echo ">> docked. Step 1: both off (as before relish106). Keep your finger moving, watch the monitor"; sleep 12; look "1 both off"; size
	if [ $stuck -gt 0 ]; then
		echo ">> step 2: still both off, at 1920x1080"; $D retime mode=1920x1080@60 nopause notpg > /var/local/dp/retime-try.log 2>&1; sleep 8; look "2 both off, 1920x1080"
	fi
	if [ $stuck = 0 ]; then
		echo ">> step 3: the GPU's copies on"; sysctl kern.sweet_fb_dp_gpu=1 >/dev/null; sleep 12; look "3 GPU copies"
		[ $stuck = 0 ] || { echo ">> off again: does it recover?"; sysctl kern.sweet_fb_dp_gpu=0 >/dev/null; sleep 6; look "3b both off again"; }
	fi
	if [ $stuck = 0 ]; then
		echo ">> step 4: the hardware cursor on"; sysctl kern.sweet_fb_dp_cursor=1 >/dev/null; sleep 12; look "4 hardware cursor"
		[ $stuck = 0 ] || { echo ">> off again: does it recover?"; sysctl kern.sweet_fb_dp_cursor=0 >/dev/null; sleep 6; look "4b cursor off again"; }
	fi
fi
sysctl kern.sweet_fb_dp_cursor=0 kern.sweet_fb_dp_gpu=0 >/dev/null	# as relish118 starts
echo "== the logs"; tail -6 /var/local/dp/dockd.log; tail -c 14000 /var/local/dp/dock-last.log; tail -c 14000 /var/local/dp/retime-try.log 2>/dev/null
dmesg | grep -aE 'SWEET (FB|HID|MDP|GPU)|smmu|SMMU' | grep -av ' 5s: ' | tail -150
echo "== done"
PHONE
echo "whole: $O ($(wc -l < "$O") lines)"
