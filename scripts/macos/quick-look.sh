#!/bin/bash
# macOS is up (SSH works) but the screen is dark, or sound crashed: the short questions, each at most a few seconds; one that hangs is named and left. Reads only.
#   bash scripts/macos/quick-look.sh PHONE_IP      -> research/quick/MMDD-HHMM.txt (gitignored); what it is at shows here
set -u
[ $# -eq 1 ] || { sed -n 2,3p "$0"; exit 2; }
R=$(cd "$(dirname "$0")/../.." && pwd); mkdir -p "$R/research/quick"; O=$R/research/quick/$(date +%m%d-%H%M%S).txt
ssh -o LogLevel=ERROR -o ConnectTimeout=10 -o ServerAliveInterval=5 -o ServerAliveCountMax=4 -o HostName="$1" guacmac 'bash -s' <<'PHONE' 2>&1 | tee "$O" | grep --line-buffered -E '^(==|  \*)' | cut -c1-200
q() {	# seconds, title, command: its output, or that it hangs
	echo "== $2"; f=/tmp/quick.$$; ( eval "$3" ) > $f 2>&1 < /dev/null & c=$!; i=0
	while kill -0 $c 2>/dev/null && [ $i -lt $(($1 * 5)) ]; do sleep 0.2; i=$((i + 1)); done
	if kill -0 $c 2>/dev/null; then echo "  * HANGS after $1 s: $2"; pkill -9 -P $c; kill -9 $c; fi 2>/dev/null
	cat $f; rm -f $f
}
q 3 "up" 'uptime; sysctl kern.version kern.sweet_try kern.sweet_display_off'
q 3 "dock" 'for s in dp_on dp_mode dp_want dp dp_modes desk dp_monitor dp_frames panel_frames panel_gpu; do echo "  * $s: $(sysctl -n kern.sweet_fb_$s 2>&1 | tr "\n" " ")"; done; sysctl -n kern.sweet_pd | tail -90; tail -12 /var/local/dp/dockd.log'
q 3 "processes" 'ps ax -o pid,stat,etime,%cpu,wchan,command | grep -E "[W]indowServer|[l]oginwindow|[D]ock.app|[F]inder.app|[c]oreaudiod|[a]dspd|[H]akios|[D]river-Service|[r]elish|[d]paux|[s]weet-" | cut -c1-170 | sed "s/^/  * /"'
q 4 "kernel, display" 'dmesg | grep -aE "SWEET (FB|HID)|WindowServer" | grep -avE " 5s: |compose swap" | cut -c1-300 | tail -250'
q 3 "kernel, GPU and the rest" 'dmesg | grep -aE "SWEET (GPU|SURF|METAL)|panic|smmu|fault|sandbox|AMFI" | grep -avE "hfi id|governor" | cut -c1-260 | tail -60'
q 8 "WindowServer, where it stands" 'sample $(pgrep -x WindowServer | head -1) 1 -mayDie -file /tmp/ws.txt >/dev/null 2>&1; sed -n "/Call graph/,/Total number/p" /tmp/ws.txt | cut -c1-200 | head -260; rm -f /tmp/ws.txt'
q 6 "the displays in the registry" 'ioreg -l -w0 -r -c AppleCLCD | grep -vE "Metal|IOGL" | cut -c1-1500 | head -150'
q 3 "driver log" 'tail -30 /var/local/relish-metal.log | cut -c1-300'
q 5 "reports of the last two days" 'find /Library/Logs/DiagnosticReports /Users/*/Library/Logs/DiagnosticReports -type f -mtime -2 | grep -v wakeups | tail -40 | sed "s/^/  * /"'
q 5 "the sound reports" 'for f in $(ls -t /Library/Logs/DiagnosticReports/* /Users/*/Library/Logs/DiagnosticReports/* 2>/dev/null | grep -iE "audio|driver-service|hakios|adspd" | head -3); do echo "-- $f"; head -c 70000 "$f"; echo; done'
q 3 "adspd" 'tail -80 /var/local/adspd.out | cut -c1-240; launchctl print system/com.apple.audio.coreaudiod | grep -E "runs =|last exit|last term"'
q 45 "WindowServer says (up to 45 s)" 'log show --last 10m --style compact --predicate "process == \"WindowServer\"" | head -500 | cut -c1-400'
q 30 "sound says (up to 30 s)" 'log show --last 10m --style compact --predicate "process CONTAINS \"coreaudiod\" OR process CONTAINS \"Driver-Service\"" | grep -iE "error|fault|hakios|speaker|crash|exit|invalid|interrupt" | tail -150 | cut -c1-400'
echo "== done"
PHONE
echo "whole: $O ($(wc -l < "$O") lines)"
