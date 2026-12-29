#!/bin/bash
# App icons come out wrong: every picture the driver draws them with and into, and all the icon service says. On the Mac:
#   bash scripts/ios/icons-look.sh PHONE_IP      restarts the Home Screen once; about a minute; nothing stays switched on
# Result: research/icons/MMDD-HHMM/ (gitignored: Apple's icons and system logs)
set -u
[ $# -eq 1 ] || { sed -n 2,4p "$0"; exit 2; }
R=$(cd "$(dirname "$0")/../.." && pwd); ip=$1; O=$R/research/icons/$(date +%m%d-%H%M)
p() { ssh -C -o LogLevel=ERROR -o ConnectTimeout=8 -o HostName="$ip" guac "$@" 2>/dev/null </dev/null; }
p true || { echo "phone not reached at $ip"; exit 1; }
mkdir -p "$O"
S="128x128 130x130 132x134 182x182 120x120 116x116"; W=$S; for s in $S; do W="$W src:$s"; done
echo "== recording, then the Home Screen starts anew"
# the switch goes off by itself, also when the connection breaks
p "rm -f /tmp/relish-src-* /tmp/relish-tex-*; wc -c < /var/local/relish-metal.log > /tmp/icons-look.at; echo '$W' > /var/local/relish-nmb-dump; chmod 644 /var/local/relish-nmb-dump
	nohup sh -c 'sleep 90; rm -f /var/local/relish-nmb-dump' > /dev/null 2>&1 &
	/var/local/bin/relish-settingsd do respring"
echo "Unlock the phone and leave the Home Screen open. 50 s."
sleep 50
p 'rm -f /var/local/relish-nmb-dump'
p 'a=$(cat /tmp/icons-look.at); n=$(wc -c < /var/local/relish-metal.log); [ $n -ge $a ] || a=0; tail -c +$((a + 1)) /var/local/relish-metal.log | grep -a -E "iconservicesagent|SpringBoard|refused" | grep -a -v frametimes' > "$O/metal.log"
p 'cd /tmp && tar -cf - $(ls | grep -E "^relish-(src|tex)-")' | tar -xf - -C "$O"
p 'rm -f /tmp/relish-src-* /tmp/relish-tex-* /tmp/icons-look.at'
p 'date; ps ax -o pid,etime,time,command | grep -E "[i]conservicesagent|[S]pringBoard.app"; ls -lat /var/mobile/Library/Logs/CrashReporter | head -8; find /private/var -maxdepth 9 \( -iname "*iconscache*" -o -iname "*iconservices*" \) 2>/dev/null | head -20' > "$O/state.txt"
echo "$(ls "$O" | grep -c raw) pictures, $(wc -l < "$O/metal.log") log lines, $(grep -a -c 'CS air:ci_' "$O/metal.log") Core Image kernels, $(grep -a -c refused "$O/metal.log") refused"
p '[ ! -e /var/local/relish-nmb-dump ]' && echo "ICONS LOOK DONE: ${O#"$(cd "$R/.." && pwd)"/}" || echo "the recording is still on: ssh -o HostName=$ip guac 'rm -f /var/local/relish-nmb-dump'"
