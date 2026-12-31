#!/bin/bash
# The dock's monitor is blue (dpaux's colour for "no pixels arrived"), black or in the wrong mode: why? On the Mac, with the monitor plugged in:
#   bash scripts/macos/dock-look.sh PHONE_IP      -> research/dock/MMDD-HHMM.txt (gitignored) and the short lines here
# Move the phone's trackpad all the time while it runs (about 45 s), and watch the monitor: it says which step it is at. Everything is put back.
set -u
[ $# -eq 1 ] || { sed -n 2,4p "$0"; exit 2; }
R=$(cd "$(dirname "$0")/../.." && pwd); mkdir -p "$R/research/dock"; O=$R/research/dock/$(date +%m%d-%H%M).txt
ssh -o LogLevel=ERROR -o ConnectTimeout=10 -o HostName="$1" guacmac 'bash -s' <<'PHONE' 2>&1 | tee "$O" | grep --line-buffered -E '^(==|>>|  \*)' | cut -c1-230
D=/var/local/bin/dpaux; S() { sysctl -n "$1" 2>&1; }
pk() { $D peek "$@" 2>/dev/null | awk '/ = /{printf "%s ", $3}'; }	# the values only
look() {	# underruns of the monitor's output in 5 looks of 0.2 s, and what the pipes read
	n=0; for i in 1 2 3 4 5; do $D poke 0xae01018 0x03000000 >/dev/null 2>&1; sleep 0.2; v=$(pk 0xae01014); [ $((0x${v% } >> 24 & 1)) = 0 ] || n=$((n + 1)); done
	echo "  * $1: no pixels in $n of 5 looks"
	echo "    CTL1 layers, ext, flush, intf: $(pk 0xae02208 0xae02200 0xae02278 0xae0227c 0xae02218 0xae022f4)"
	echo "    DMA0 size, out, xy, addr, stride: $(pk 0xae25000 0xae2500c 0xae25010 0xae25014 0xae25024) DMA1 $(pk 0xae27000 0xae27014) DMA2 $(pk 0xae29000 0xae29010 0xae29014 0xae29024)"
	echo "    line and frame of the output: $(pk 0xae6b0ac 0xae6b0b0)"
	echo "    frames: $(S kern.sweet_fb_dp_frames)"
}
echo "== docked: $(S kern.sweet_fb_dp_on), mode on the link: $(S kern.sweet_fb_dp_mode), asked for: $(S kern.sweet_fb_dp_want)"
echo "  * modes from the monitor: $(S kern.sweet_fb_dp_modes)"
echo "  * buffers: $(S kern.sweet_fb_dp)"
echo "  * display clock: hold $(S kern.sweet_mdp_hold), $(S kern.sweet_fb_video | head -c 160)"
c=$(S kern.sweet_fb_dp_cursor); g=$(S kern.sweet_fb_dp_gpu)
if [ "$(S kern.sweet_fb_dp_on)" = 1 ]; then
	echo ">> 1 as it is"; sleep 4; look "as it is"
	echo ">> 2 without the hardware cursor: does the picture come back?"; sysctl kern.sweet_fb_dp_cursor=0 >/dev/null; sleep 8; look "no hardware cursor"
	echo ">> 3 also without the GPU's copies"; sysctl kern.sweet_fb_dp_gpu=0 >/dev/null; sleep 8; look "no GPU copies"
	echo ">> 4 the GPU's copies again, still no hardware cursor"; sysctl kern.sweet_fb_dp_gpu=1 >/dev/null; sleep 8; look "GPU copies, no hardware cursor"
	sysctl kern.sweet_fb_dp_cursor=$c kern.sweet_fb_dp_gpu=$g >/dev/null
else echo ">> not docked: the logs only"; fi
echo "== what macOS makes of it"
system_profiler SPDisplaysDataType 2>/dev/null | grep -iE 'resolution|looks like|display|main|rotation' | sed 's/^ */  * /'
ioreg -l -w0 -r -c AppleCLCD 2>/dev/null | grep -E 'TimingElements|IOMFBDisplayRefresh' | cut -c1-6000
echo "-- dockd.log"; tail -40 /var/local/dp/dockd.log; echo "-- modes.txt"; cat /var/local/dp/modes.txt; echo "-- skipped modes"; cat /var/local/dp/*skip* 2>/dev/null
echo "-- dock-last.log"; tail -c 60000 /var/local/dp/dock-last.log; echo "-- retime-last.log"; tail -c 30000 /var/local/dp/retime-last.log 2>/dev/null
echo "-- PD"; S kern.sweet_pd | head -4; echo "-- kernel"; dmesg | grep -aE 'SWEET (FB|HID|MDP|PD)|smmu|SMMU' | tail -120
echo "== done"
PHONE
echo "whole: $O ($(wc -l < "$O") lines)"
