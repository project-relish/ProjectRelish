#!/bin/bash
# The monitor's picture has the wrong size or black around it: who made it which size? Reads only, changes nothing. On the Mac, docked, with the picture as it is:
#   bash scripts/macos/dock-size.sh PHONE_IP      -> research/dock/size-MMDD-HHMM.txt (gitignored) and the short lines here
set -u
[ $# -eq 1 ] || { sed -n 2,3p "$0"; exit 2; }
R=$(cd "$(dirname "$0")/../.." && pwd); mkdir -p "$R/research/dock"; O=$R/research/dock/size-$(date +%m%d-%H%M).txt
ssh -o LogLevel=ERROR -o ConnectTimeout=10 -o HostName="$1" guacmac 'bash -s' <<'PHONE' 2>&1 | tee "$O" | grep --line-buffered -E '^(==|  \*)' | cut -c1-230
D=/var/local/bin/dpaux; L=/var/local/dp
echo "== kernel"
for k in dp_on dp_mode dp_want dp_modes dp desk size dp_frames compose_stats; do echo "  * $k: $(sysctl -n kern.sweet_fb_$k 2>&1 | tr '\n' ' ')"; done
echo "== what is on the wire (INTF0: line and frame length, active; mixer sizes)"
echo "  * $($D peek 0xae6b008 0xae6b00c 0xae6b03c 0xae6b01c 0xae6b024 0xae47004 0xae48004 0xae25000 0xae2500c 0xae25010 2>/dev/null | awk '/ = /{printf "%s ", $0}')"
echo "== macOS"
system_profiler SPDisplaysDataType 2>/dev/null | grep -iE 'resolution|looks like|display|refresh|rotation' | sed 's/^ */  * /'
for f in /Library/Preferences/com.apple.windowserver.displays.plist /var/root/Library/Preferences/ByHost/com.apple.windowserver.displays.*.plist /Users/*/Library/Preferences/ByHost/com.apple.windowserver.displays.*.plist; do
	[ -f "$f" ] && { echo "-- $f"; plutil -p "$f"; }; done
echo "== sizes macOS asked for"
dmesg | grep -aE 'SetDigitalOutMode|desktop [0-9]+x|DP: mode|DP: on at|native compose|hotplug' | tail -30 | sed 's/^/  * /'
echo "== dock daemon"; tail -15 $L/dockd.log | cut -c1-220 | sed 's/^/  * /'
echo "  * skipped for good: $(cat $L/skip-modes 2>/dev/null | tr '\n' ';')"
echo "-- retime-last.log"; tail -c 60000 $L/retime-last.log 2>/dev/null
echo "-- dock-last.log"; tail -c 60000 $L/dock-last.log 2>/dev/null
echo "-- kernel log"; dmesg | grep -aE 'SWEET (FB|HID|MDP|GPU)|smmu|SMMU' | tail -400
echo "== done"
PHONE
echo "whole: $O ($(wc -l < "$O") lines)"
