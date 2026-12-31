#!/bin/bash
# macOS: does WindowServer ask for the Dock's glass, and what does the driver draw for it? Turns the driver's glass log on (/var/local/relish-nmb-glass-log,
# read live), starts the Dock again twice, takes the screens' pixels after each, turns the log off and fetches it. No reboot. On the Mac, logged in to macOS:
#   bash scripts/macos/glass-look.sh PHONE_IP      -> research/glass/mac-MMDD-HHMM/ (gitignored), about 40 s
set -u
[ $# -eq 1 ] || { sed -n 2,4p "$0"; exit 2; }
R=$(cd "$(dirname "$0")/../.." && pwd); D=$R/research/glass/mac-$(date +%m%d-%H%M); mkdir -p "$D"
H="-C -o LogLevel=ERROR -o ConnectTimeout=10 -o ServerAliveInterval=5 -o ServerAliveCountMax=6 -o HostName=$1"
p() { ssh $H guacmac "$@" </dev/null; }
p true || { echo "phone not reached at $1"; exit 1; }
trap 'p "rm -f /var/local/relish-nmb-glass-log"' EXIT; trap 'exit 130' INT TERM
T=$(mktemp -d) && xcrun --sdk macosx clang -arch arm64 -mmacos-version-min=14.0 -O2 -Wall -o "$T/screen-pixels" "$R/../relish-userland/macos/dock/screen-pixels.c" &&
	codesign -f -s - "$T/screen-pixels" 2>/dev/null && scp -q $H "$T/screen-pixels" guacmac:/tmp/screen-pixels || echo "  * screen-pixels not built or not sent: no pictures"
echo "== the Dock starts again twice (it goes away for a moment)"
p 'L=/var/local/relish-metal.log; rm -rf /tmp/glasslook; mkdir -p /tmp/glasslook/0 /tmp/glasslook/1 /tmp/glasslook/2; stat -f %z $L > /tmp/glasslook/from
	/tmp/screen-pixels /tmp/glasslook/0
	touch /var/local/relish-nmb-glass-log; sleep 2
	for i in 1 2; do echo "$(date -u +%H:%M:%S) Dock restart $i" | tee -a /tmp/glasslook/marks.txt; killall Dock; sleep 9; /tmp/screen-pixels /tmp/glasslook/$i; done
	rm -f /var/local/relish-nmb-glass-log
	from=$(cat /tmp/glasslook/from); [ "$(stat -f %z $L)" -ge "$from" ] || from=0
	tail -c +$((from + 1)) $L | grep -a " WindowServer\]" | grep -av "stall thread" | head -c 40000000 > /tmp/glasslook/metal.log
	defaults read /Library/Preferences/com.apple.universalaccess 2>/dev/null | grep -i transp; sysctl -n kern.sweet_gpu_stuck | head -1'
p 'cd /tmp/glasslook && tar cf - .' | tar -xf - -C "$D"
p 'rm -rf /tmp/glasslook'
python3 - "$D" <<'P'
import collections, re, struct, sys
P, F, T, n = {}, collections.OrderedDict(), collections.OrderedDict(), 0
for l in open(sys.argv[1] + '/metal.log', errors='replace'):
    m = re.search(r'glass-params (\w{16}) \[.*?\] (\w+)', l)
    if m: P[m[1]] = bytes.fromhex(m[2])
    m = re.search(r'glass-log: \S+ (\w+) (\d+x\d+) (\w+): (\d+) draws, fill (\d+) other (\d+)', l)
    if m:
        n += 1; c = T.setdefault((m[1], m[2], m[3]), [0, 0, 0]); c[0] += 1; c[1] += int(m[5]) > 0; c[2] += int(m[5]) == 0 and int(m[6]) > 0
    if 'glass-end' not in l: continue
    for part in l.split(' | ')[1:]:
        m = re.match(r'\S+ \[(\d+), (\d+), (\d+), (\d+)\] (\w{16})(.*)', part)
        if not m: continue
        q = P.get(m[5]); o = 'not logged' if q is None or len(q) < 226 else '%.2f' % struct.unpack_from('<e', q, 182)[0]
        b = re.search(r'bgr (\d+ \d+ \d+) rough (\d+)', m[6])
        F.setdefault(', '.join(m.groups()[:4]), collections.Counter())['opacity %s drawn %s' % (o, 'bgr ' + b[1] + ' rough ' + b[2] if b else '?')] += 1
print('== big targets:', n, 'passes')
for k, c in T.items(): print('  * %s %s %s: %d passes, %d with the glass fill, %d with its outline only' % (*k, *c))
print('== glass fills (x, y, width, height)')
for r, c in list(F.items())[:24]: print('  *', r, '|', '; '.join('%dx %s' % (v, k) for k, v in c.most_common(3)))
if not n: print('  * no glass-log lines: the switch did not reach WindowServer')
P
echo "GLASS LOOK DONE: $D"
