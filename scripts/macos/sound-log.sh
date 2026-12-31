#!/bin/bash
# macOS: what the sound service said in a given time, from the phone's own log, and the dock's USB-C talk since the start. Reads only. On the Mac:
#   bash scripts/macos/sound-log.sh PHONE_IP "2026-12-29 20:06:00" "2026-12-29 20:32:00"     (the phone's own clock: `ssh ... guacmac date`)
#                       -> research/sound/log-MMDD-HHMM.txt (gitignored); lines show as they come, a few minutes
set -u
[ $# -eq 3 ] || { sed -n 2,4p "$0"; exit 2; }
R=$(cd "$(dirname "$0")/../.." && pwd); mkdir -p "$R/research/sound"; O=$R/research/sound/log-$(date +%m%d-%H%M).txt
{ echo "from='$2' to='$3'"; cat <<'PHONE'
echo "== dock"; sysctl -n kern.sweet_pd
echo "== coreaudiod's own reports, newest"; ls -lat /Library/Logs/DiagnosticReports /Library/Logs/CoreAudio 2>/dev/null | grep -iE "audio|hal" | head
echo "== log $from to $to"
log show --start "$from" --end "$to" --style compact --info --predicate '(process == "launchd" AND (eventMessage CONTAINS "coreaudio" OR eventMessage CONTAINS "Audio-Driver" OR eventMessage CONTAINS "audiomxd")) OR process == "ReportCrash" OR (process == "coreaudiod" AND messageType >= 16) OR (process CONTAINS "Core-Audio" ) OR eventMessage CONTAINS[c] "hakios"' 2>&1 | grep -v "TCCAccessRequest\|com.apple.xpc:connection" | cut -c1-420
echo "== done"
PHONE
} | ssh -o LogLevel=ERROR -o ConnectTimeout=10 -o ServerAliveInterval=5 -o ServerAliveCountMax=6 -o HostName="$1" guacmac 'bash -s' 2>&1 | tee "$O" | cut -c1-150 | awk 'NR<=60 || /^==/ {print; fflush()} NR==61 {print "... (more in the file)"; fflush()}'
echo "whole: $O ($(wc -l < "$O") lines)"
