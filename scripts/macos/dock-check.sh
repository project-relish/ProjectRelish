#!/bin/bash
# Is the dock's monitor part of macOS's desktop? On the Mac, the monitor plugged in for half a minute, the phone logged in to macOS:
#   bash scripts/macos/dock-check.sh PHONE_IP      -> research/dock/check-MMDD-HHMM.txt (gitignored) and the short lines here
set -u
[ $# -eq 1 ] || { sed -n 2,3p "$0"; exit 2; }
R=$(cd "$(dirname "$0")/../.." && pwd); mkdir -p "$R/research/dock"; O=$R/research/dock/check-$(date +%m%d-%H%M).txt
ssh -o LogLevel=ERROR -o ConnectTimeout=10 -o ServerAliveInterval=5 -o ServerAliveCountMax=12 -o HostName="$1" guacmac 'bash -s' <<'PHONE' 2>&1 | tee "$O" | grep --line-buffered -E '^(==|  \*)' | cut -c1-230
S() { sysctl -n "$1" 2>&1; }
echo "== link: $(S kern.sweet_fb_dp_mode), docked $(S kern.sweet_fb_dp_on), asked for: $(S kern.sweet_fb_dp_want)"
u=$(stat -f %u /dev/console)
[ "$u" -ge 500 ] && launchctl asuser "$u" sudo -u "#$u" /var/local/bin/relish-screens list 2>&1 | sed 's/^/  * /'
[ "$u" -ge 500 ] || echo "  * nobody is logged in"
echo "== the monitor for macOS"
grep -h "told to macOS" /var/local/dp/dock-last.log | sed 's/^ */  * /'
grep -h "  mode:" /var/local/dp/dock-last.log | tail -1 | sed 's/^ */  * /'
echo "  * modes: $(S kern.sweet_fb_dp_modes)"
echo "  * frames: $(S kern.sweet_fb_dp_frames | tr '\n' ' ')"
log show --last 10m --style compact --predicate 'process == "WindowServer" AND subsystem == "com.apple.SkyLight"' > /tmp/ws.txt 2>/dev/null
echo "  * buffers: $(S kern.sweet_fb_dp | cut -c1-150)"
dmesg | grep -a "SWEET FB: DP: .*buffer" | tail -4 | sed 's/^/  * /'
echo "  * left out as a television: $(grep -c 'independent output change' /tmp/ws.txt) times in 10 minutes"
tail -40 /var/local/dp/dockd.log | grep -v 'right half' | tail -10 | sed 's/^/  * /'
echo "== a size or rate chosen in Displays"
dmesg | grep -aE 'SetDigitalOutMode|SWEET FB: (DP: (on|off|mode)|desktop|display o)' | tail -14 | sed 's/^/  * /'
echo "== the phone's screen"; tail -6 /var/local/sweet-displayd.log | sed 's/^/  * /'
echo "-- WindowServer"; grep -E "Display:|presentation|Presentation|haring" /tmp/ws.txt | tail -400
echo "-- dock-last.log"; tail -c 60000 /var/local/dp/dock-last.log | sed 's/^=/ =/' 
echo "-- retime-last.log"; tail -c 20000 /var/local/dp/retime-last.log 2>/dev/null | sed 's/^=/ =/' 
echo "-- kernel"; dmesg | grep -aE 'SWEET (FB|PD)' | tail -80
echo "== done"
PHONE
echo "whole: $O ($(wc -l < "$O" | tr -d ' ') lines)"
