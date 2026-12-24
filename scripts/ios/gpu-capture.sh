#!/bin/sh
# Capture GPU draws on the phone (iOS, relish GPU driver) with every setting and input texture, and fetch them.
#   sh scripts/ios/gpu-capture.sh PHONE_IP FILTER NAME      e.g. ... 192.168.0.69 filter_distance_fragment:32 clock
# FILTER: relish-gpu's relish-nmb-capture (README there): fragment function names a|b, ":N" = up to N a process.
# The phone resprings twice (the driver reads its debug switch when a process starts). Result: research/NAME/MMDD-HHMM/
# (gitignored: it holds the system's textures).
set -u
[ $# -eq 3 ] || { sed -n 2,6p "$0"; exit 2; }
ip=$1 filter=$2 name=$3
here=$(cd "$(dirname "$0")/../.." && pwd)
O=$here/research/$name/$(date +%m%d-%H%M)
mkdir -p "$O"
p() { ssh -C -o HostName="$ip" -o ConnectTimeout=8 guac "$@" 2>/dev/null </dev/null; }
off='rm -f /var/local/relish-nmb-debug /var/local/relish-nmb-capture'
p "find /private/var/tmp /tmp/ -maxdepth 1 -name 'relish-capture-*' -exec rm -rf {} + 2>/dev/null; touch /var/local/relish-nmb-debug; printf %s '$filter' > /var/local/relish-nmb-capture; killall -9 backboardd" ||
	{ echo "phone not reached, or no backboardd"; p "$off"; exit 1; }
echo ">>> The phone resprings. Bring up what you want captured (for the clock: unlock, then lock and wake it again)."
echo ">>> Wait 10 s with it on the screen, then press Return here (a whole pass can take a minute or two to copy)."
read -r _
i=0
until p "cd /tmp/ && find . -maxdepth 1 -name 'relish-capture-*' -print0 | xargs -0 tar cf - " > "$O/captures.tar" && [ -s "$O/captures.tar" ]; do
	i=$((i + 1)); [ $i -ge 10 ] && { echo "nothing fetched (no capture yet, or Wi-Fi)"; break; }; sleep 3
done
p "find /var/local /var/mobile /private/var/tmp -maxdepth 2 -name 'relish*.log' 2>/dev/null -exec grep -aE 'capture|switch' {} + | tail -80" > "$O/log.txt"
p "$off; find /tmp/ -maxdepth 1 -name 'relish-capture-*' -exec rm -rf {} + ; killall -9 backboardd"
( cd "$O" && tar xf captures.tar 2>/dev/null; ls -d relish-capture-* 2>/dev/null; wc -c captures.tar; tail -20 log.txt )
echo "saved in $O"
