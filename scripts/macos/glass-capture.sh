#!/bin/bash
# macOS: why is a piece of glass clear? Saves what its draw reads (the blurred background, the shape) while it is wrong, and which draw made them. On the Mac:
#   bash scripts/macos/glass-capture.sh PHONE_IP
# Reboots the phone once (the driver reads its debug switch when WindowServer starts; killing WindowServer left a blank screen with a cursor,
# 2026-12-30: the login window does not come back). Nothing private open: the pictures are kept in
# research/glass/cap-MMDD-HHMM/ (gitignored). Can be run again; Control-C takes the switches off.
set -u
[ $# -eq 1 ] || { sed -n 2,6p "$0"; exit 2; }
R=$(cd "$(dirname "$0")/../.." && pwd); O=$R/research/glass/cap-$(date +%m%d-%H%M)
p() { ssh -C -o LogLevel=ERROR -o ConnectTimeout=10 -o ServerAliveInterval=5 -o ServerAliveCountMax=6 -o HostName="$ip" guacmac "$@" </dev/null; }
ip=$1; p true || { echo "phone not reached at $ip"; exit 1; }
off='rm -f /var/local/relish-nmb-debug /var/local/relish-nmb-capture /var/local/relish-nmb-glass-log'
clear_tmp="find /private/tmp -maxdepth 1 -name 'relish-capture-*' -exec rm -rf {} + 2>/dev/null"
trap 'p "$off; $clear_tmp"' EXIT; trap 'exit 130' INT TERM
mkdir -p "$O"
p "$clear_tmp; touch /var/local/relish-nmb-debug /var/local/relish-nmb-glass-log; sync"
from=$(p "stat -f %z /var/local/relish-metal.log"); from=${from:-0}
p reboot
echo "== The phone reboots. Start macOS, log in, open Maps and wait until its map is there. (No dock.)"
read -r -p "   With the clear sidebar in sight, press Return here (or type the phone's new address first, if it changed): " a
ip=${a:-$ip}; until p true; do read -r -p "   phone not reached at $ip; its address: " a; ip=${a:-$ip}; done
p "printf %s 'glass_background:40' > /var/local/relish-nmb-capture; sleep 3; for i in 1 2 3 4; do killall Dock; sleep 5; done; rm -f /var/local/relish-nmb-capture; sleep 3; ls -d /private/tmp/relish-capture-*/capture.json 2>/dev/null | wc -l" | sed 's/^ */== captures: /'
p "cd /private/tmp && find . -maxdepth 1 -name 'relish-capture-*' -print0 | xargs -0 tar cf -" | tar -xf - -C "$O"
p "from=$from"'; L=/var/local/relish-metal.log; [ "$(stat -f %z $L)" -ge "$from" ] || from=0; tail -c +$((from + 1)) $L | grep -a " WindowServer\]" | grep -av "stall thread" | head -c 80000000' > "$O/metal.log"
p "$off"
python3 - "$O" <<'P'
import array, collections, glob, json, os, re, struct, sys
O = sys.argv[1]
def numbers(b, f):  # each channel's lowest, highest and middle value
    if f in (80, 81, 70, 71): v, k = b, 4
    elif f == 115: v, k = [x[0] for x in struct.iter_unpack('<e', b)], 4
    else: return 'format %d, %d bytes, %s' % (f, len(b), 'ALL ZERO' if not any(b) else 'not empty')
    if not any(b): return 'ALL ZERO (empty)'
    c = [sorted(v[i::k]) for i in range(k)]
    return ' '.join('%.3g..%.3g~%.3g' % (x[0], x[-1], x[len(x) // 2]) for x in c)
seen = set()
for j in sorted(glob.glob(O + '/relish-capture-*/capture.json')):
    try: c = json.load(open(j))
    except ValueError: print('  * unreadable:', j); continue
    t = c['target'] or {}
    print('  * %s: %s into %sx%s, scissor %s' % (os.path.basename(os.path.dirname(j)), c['label'], t.get('width'), t.get('height'), c['scissor']))
    for x in sorted(c['textures'], key=lambda x: (x['stage'], x['index'])):
        for f in x['files'][:1]:
            print('  *    texture %d, %dx%d format %d: %s' % (x['index'], x['width'], x['height'], x['format'], numbers(open(os.path.dirname(j) + '/' + f['file'], 'rb').read(), x['format'])))
made = collections.Counter()
for l in open(O + '/metal.log', errors='replace'):
    for part in l.split(' | reads')[1:] if 'glass-log:' in l else []:
        for i, w, by in re.findall(r' (\d+):0x\S+ (\S+) \S+ \(([^)]*)\)', part): made[i, w, re.sub(r'^\d+ ago ', '', by)] += 1
print('== who made what the glass reads (texture index, size, by)')
for (i, w, by), n in made.most_common(24): print('  * %5d  %s %s %s' % (n, i, w, by))
P
echo "GLASS CAPTURE DONE: $O"
