#!/bin/bash
# macOS: a piece of glass that WindowServer asks for and the screen does not show, though the same draw is right by itself (glass-replay.sh). Turns the
# driver's diagnostic switches on one at a time (read live, all off again at the end), has the screen drawn anew (the Dock starts again each time) and
# reads what the driver measured in the glass's place. Another number than with "nothing" = that switch changes it. No build, no reboot. On the Mac,
# Maps open on the phone with its sidebar clear, nothing touched meanwhile: (for a fault that comes and goes, glass-odds.sh: here each switch is measured once.)
#   bash scripts/macos/glass-sweep.sh PHONE_IP      -> research/glass/sweep-MMDD-HHMM.txt, about 3 minutes
set -u
[ $# -eq 1 ] || { sed -n 2,6p "$0"; exit 2; }
R=$(cd "$(dirname "$0")/../.." && pwd); O=$R/research/glass/sweep-$(date +%m%d-%H%M).txt; mkdir -p "$R/research/glass"
H="-C -o LogLevel=ERROR -o ConnectTimeout=10 -o ServerAliveInterval=5 -o ServerAliveCountMax=6 -o HostName=$1"
SW="wait-idle flush-all flush-passes flush-read alias-sample-flush no-dedupe no-eager lazy-submit submit-now no-cull no-fb-barrier no-commit-flush no-texture-pool no-heap-alias gmem"
off="cd /var/local && rm -f relish-nmb-glass-log relish-nmb-skip-draws $(for s in $SW; do printf 'relish-nmb-%s ' "$s"; done)"
trap 'ssh $H guacmac "$off" </dev/null' EXIT; trap 'exit 130' INT TERM
{ echo "SW='$SW'"; cat <<'PHONE'
L=/var/local/relish-metal.log; V=/var/local/relish-nmb
measure() {	# what the last glass-end lines say of each large piece of glass on the screen
	from=$(stat -f %z $L); sleep 2; killall Dock; sleep 6
	printf '%s' "  * $1:"
	tail -c +$((from + 1)) $L | grep -a 'WindowServer\]: glass-end' | grep -oaE '\[[0-9]+, [0-9]+, [0-9]+, [0-9]+\] [0-9a-f]{16}( CHANGED)? bgr [0-9]+ [0-9]+ [0-9]+ rough [0-9]+' |
		sed -E 's/\] [0-9a-f]{16}/]/' | awk -F'[][, ]+' '$4 * $5 >= 6000 { r = $2 "," $3 " " $4 "x" $5; sub(/^.*bgr /, "", $0); v[r] = $0; if (!(r in n)) { n[r] = ++k; o[k] = r } } END { for (i = 1; i <= k && i <= 5; i++) printf " | %s = %s", o[i], v[o[i]]; print (k ? "" : " nothing measured") }'
}
rm -f $V-glass-log; for s in $SW; do rm -f $V-$s; done; touch $V-glass-log; sleep 2
echo "== x,y size = blue green red, rough (rough: how sharp; glass is low)"
measure "nothing"; measure "nothing, again"
echo glass_background_cr > $V-skip-draws; measure "that glass not drawn at all"; rm -f $V-skip-draws
for s in $SW; do touch $V-$s; measure "$s"; rm -f $V-$s; done
measure "nothing, at the end"
rm -f $V-glass-log
sysctl -n kern.sweet_gpu_stuck | head -1 | sed 's/^/  * /'
PHONE
} | ssh $H guacmac 'bash -s' 2>&1 | tee "$O"
echo "GLASS SWEEP DONE: $O"
