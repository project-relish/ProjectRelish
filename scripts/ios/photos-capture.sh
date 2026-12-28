#!/bin/bash
# What Photos asks the GPU to do (its photos are black, the files are right): every kind of draw and compute step it uses,
# with its shaders, settings and input pictures, and what the app logged. On the Mac:
#   bash scripts/ios/photos-capture.sh PHONE_IP
# Only Photos restarts, no respring; the switches are taken off again. Result: research/photos/MMDD-HHMM/ (gitignored:
# your pictures and system shaders).
set -u
[ $# -eq 1 ] || { sed -n 2,7p "$0"; exit 2; }
R=$(cd "$(dirname "$0")/../.." && pwd)
O=$R/research/photos/$(date +%m%d-%H%M)
ip=$1
p() { ssh -C -o LogLevel=ERROR -o ConnectTimeout=8 -o HostName="$ip" guac "$@" 2>/dev/null </dev/null; }
p true || { echo "phone not reached at $ip"; exit 1; }
off='rm -f /var/local/relish-nmb-debug /var/local/relish-nmb-capture /var/local/relish-nmb-dump-libs'
trap 'p "$off"' EXIT
mkdir -p "$O"
p "find /private/var/tmp /tmp/ -maxdepth 1 \( -name 'relish-capture-*' -o -name 'relish-lib-*' \) -exec rm -rf {} + 2>/dev/null
wc -c < /var/local/relish-metal.log > /var/tmp/photos-log-from; printf all > /var/local/relish-nmb-capture
touch /var/local/relish-nmb-debug /var/local/relish-nmb-dump-libs; killall -9 Photos; true"
(p 'for t in /var/local/bin/oslog /usr/local/bin/oslog; do [ -x $t ] && exec $t -t 60; done' | grep -a " Photos\[" > "$O/oslog.txt") &
echo "== NOW: open Photos, stay on the library for 10 s, then open one black photo and leave it on the screen."
echo "        This waits up to 90 s and says when it is done."
last=0 same=0
for i in $(seq 1 18); do
	sleep 5
	n=$(p "ls -d /tmp/relish-capture-*/capture.json 2>/dev/null | wc -l" | tr -d ' '); n=${n:-0}
	echo "   $((i * 5)) s: $n captured"
	if [ "$n" -gt 0 ] && [ "$n" = "$last" ]; then same=$((same + 1)); else same=0; fi
	last=$n
	[ "$n" -ge 12 ] && [ $same -ge 4 ] && break
done
p "$off"
echo "DONE: you can use the phone. Fetching."
p 'cd /tmp/ && ls -d relish-capture-* relish-lib-* 2>/dev/null | tar -cf - -T -' | tar -xf - -C "$O"
wait
p 'dmesg' > "$O/kernel.txt"
p 'tail -c +$(($(cat /var/tmp/photos-log-from) + 1)) /var/local/relish-metal.log | grep -a " Photos\]" | cut -c1-1500 | head -60000' > "$O/driver.log"
p "find /tmp/ -maxdepth 1 \( -name 'relish-capture-*' -o -name 'relish-lib-*' \) -exec rm -rf {} + ; killall -9 Photos"
echo "== captured"
for j in "$O"/relish-capture-*/capture.json; do [ -f "$j" ] && python3 - "$j" <<'P'
import json,sys,os
j=json.load(open(sys.argv[1])); d=j['draw']
print(os.path.basename(os.path.dirname(sys.argv[1])), j['label'], d.get('grid',''), d.get('per_group',''), 'threads' if d.get('threads') else '',
      ' '.join('%dx%d/f%d'%(t['width'],t['height'],t['format']) for t in j['textures']))
P
done
echo "== the driver, for Photos"; grep -aiE "refus|fail|not impl|unsupported|no draw" "$O/driver.log" | sed -E 's/^[0-9T:.-]+Z? *//' | cut -c1-260 | sort | uniq -c | sort -rn | head -25
echo "== Photos"; cat "$O/oslog.txt" | grep -aiE " (Er|Ft) |fail|error|texture|unrecognized" | cut -c14-280 | sort | uniq -c | sort -rn | head -25
du -sh "$O"; echo "saved in $O"
