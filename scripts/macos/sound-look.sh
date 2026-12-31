#!/bin/bash
# macOS: sound from the speaker stops or crashes: what, and why? Reads only. On the Mac, right after it happened:
#   bash scripts/macos/sound-look.sh PHONE_IP      -> research/sound/MMDD-HHMM.txt (gitignored) and the short lines here
set -u
[ $# -eq 1 ] || { sed -n 2,3p "$0"; exit 2; }
R=$(cd "$(dirname "$0")/../.." && pwd); mkdir -p "$R/research/sound"; O=$R/research/sound/$(date +%m%d-%H%M).txt
ssh -o LogLevel=ERROR -o ConnectTimeout=10 -o HostName="$1" guacmac 'bash -s' <<'PHONE' 2>&1 | tee "$O" | grep --line-buffered -E '^(==|  \*)' | cut -c1-230
echo "== up since: $(sysctl -n kern.boottime | sed 's/.*} //'), now $(date)"
ps ax -o pid,etime,%cpu,command | grep -E '[a]dspd|[c]oreaudiod|[H]akios|[D]river-Service|[a]udiomxd' | cut -c1-150 | sed 's/^/  * /'
for j in system/com.apple.audio.coreaudiod system/com.apple.audio.audiomxd; do launchctl print $j 2>/dev/null | grep -E 'runs =|last exit|last terminating|state =' | tr -s ' \t\n' ' ' | sed "s|^|  * $j:|"; echo; done
echo "== crash reports of the last two days"
D="/Library/Logs/DiagnosticReports /Users/*/Library/Logs/DiagnosticReports"
find $D -type f -mtime -2 2>/dev/null | sed 's/^/  * /'
for f in $(find $D -type f -mtime -2 2>/dev/null | grep -iE 'audio|driver-service|hakios|adsp|panic|music|quicktime' | tail -6); do echo "-- $f"; head -c 60000 "$f"; echo; done
echo "== adspd"; tail -12 /var/local/adspd.out | cut -c1-200 | sed 's/^/  * /'
echo "-- adspd, all"; tail -300 /var/local/adspd.out
echo "-- log"; log show --last 15m --predicate 'process CONTAINS "audio" OR process CONTAINS "Driver-Service" OR eventMessage CONTAINS[c] "hakios"' --style compact 2>/dev/null | tail -500
echo "-- kernel"; dmesg | grep -aiE 'adsp|audio|tfa|panic|abort|exc_|namespace|killed' | tail -120
echo "== done"
PHONE
echo "whole: $O ($(wc -l < "$O") lines)"
