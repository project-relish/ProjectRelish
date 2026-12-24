#!/bin/bash
# What the lock screen's Now Playing player (MediaRemoteUI) asks the GPU to do: every kind of draw and compute step it
# uses, with its shaders, settings and input pictures (its job hangs the GPU when locking with a video playing). On the Mac:
#   bash scripts/ios/player-capture.sh PHONE_IP
# Only the player restarts, no respring; the switches are taken off again. Result: research/player/MMDD-HHMM/ (gitignored:
# system shaders and pictures).
set -u
[ $# -eq 1 ] || { sed -n 2,7p "$0"; exit 2; }
R=$(cd "$(dirname "$0")/../.." && pwd)
O=$R/research/player/$(date +%m%d-%H%M)
ip=$1
p() { ssh -C -o LogLevel=ERROR -o ConnectTimeout=8 -o HostName="$ip" guac "$@" 2>/dev/null </dev/null; }
p true || { echo "phone not reached at $ip"; exit 1; }
off='rm -f /var/local/relish-nmb-debug /var/local/relish-nmb-capture /var/local/relish-nmb-dump-libs'
trap 'p "$off"' EXIT
mkdir -p "$O"
p "find /private/var/tmp /tmp/ -maxdepth 1 \( -name 'relish-capture-*' -o -name 'relish-lib-*' \) -exec rm -rf {} + 2>/dev/null
wc -c < /var/local/relish-metal.log > /var/tmp/player-log-from; printf all > /var/local/relish-nmb-capture
touch /var/local/relish-nmb-debug /var/local/relish-nmb-dump-libs; killall -9 MediaRemoteUI; true"
echo "== NOW: play a video in Safari, press the power button, wait 5 s, wake it, and stay on the lock screen."
echo "        If the screen goes off, wake it again. This waits up to 90 s and says when it is done."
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
echo "DONE, you can unlock it. Fetching."
p 'cd /tmp/ && ls -d relish-capture-* relish-lib-* 2>/dev/null | tar -cf - -T -' | tar -xf - -C "$O"
p 'dmesg' > "$O/kernel.txt"
p 'tail -c +$(($(cat /var/tmp/player-log-from) + 1)) /var/local/relish-metal.log | grep -a MediaRemoteUI | cut -c1-1500 | head -60000' > "$O/driver.log"
p 'cd /var/local/relish-shader-cache/m2v && ls -la . | grep "\.m2v" | wc -l; du -sk .'
p 'cd /var/local/relish-shader-cache && tar -cf - --exclude front m2v' | tar -xf - -C "$O"
p "find /tmp/ -maxdepth 1 \( -name 'relish-capture-*' -o -name 'relish-lib-*' \) -exec rm -rf {} + ; killall -9 MediaRemoteUI"
echo "== captured"
for j in "$O"/relish-capture-*/capture.json; do [ -f "$j" ] && python3 - "$j" <<'P'
import json,sys,os
j=json.load(open(sys.argv[1])); d=j['draw']
print(os.path.basename(os.path.dirname(sys.argv[1])), j['label'], d.get('grid',''), d.get('per_group',''), 'threads' if d.get('threads') else '',
      ' '.join('%dx%d/f%d'%(t['width'],t['height'],t['format']) for t in j['textures']))
P
done
grep -aE "HANG: (>>|RBBM|IB1)|RECOVER #[0-9]+: (job|smmu)" "$O/kernel.txt" | cut -c1-200 | tail -30
du -sh "$O"; echo "saved in $O"
