#!/bin/bash
# macOS: one recorded piece of glass (glass-capture.sh) drawn again on the phone's GPU, off screen, with one input changed at a time: the change that
# brings it back is what our driver gets wrong. Nothing restarts, nothing shows on the phone. On the Mac:
#   bash scripts/macos/glass-replay.sh PHONE_IP [CAPTURE_FOLDER]      (default: the newest research/glass/cap-*), about a minute
set -u
[ $# -ge 1 ] || { sed -n 2,4p "$0"; exit 2; }
R=$(cd "$(dirname "$0")/../.." && pwd); C=${2:-$(ls -d "$R"/research/glass/cap-*/ | tail -1)}; C=${C%/}; O=$C/replay
H="-C -o LogLevel=ERROR -o ConnectTimeout=10 -o ServerAliveInterval=5 -o ServerAliveCountMax=6 -o HostName=$1"
p() { ssh $H guacmac "$@"; }
p true </dev/null || { echo "phone not reached at $1"; exit 1; }
W=$(mktemp -d /tmp/glass-replay.XXXXXX); trap 'rm -rf "$W"; p "rm -rf /tmp/glassr" </dev/null' EXIT; mkdir -p "$O" "$W/s"
xcrun --sdk macosx clang -arch arm64 -mmacos-version-min=14.0 -O2 -w -fobjc-arc "$R/../relish-gpu/tools/m5/relish_replay.m" -framework Foundation -framework Metal \
	-framework CoreGraphics -o "$W/s/relish-replay" && codesign -f -s - "$W/s/relish-replay" 2>/dev/null || { echo "relish-replay not built"; exit 1; }
python3 - "$C" "$W/s" <<'P' || exit 1
import glob, json, os, shutil, struct, sys
C, S = sys.argv[1:]
caps = {}
for j in glob.glob(C + '/relish-capture-*/capture.json'):
    c = json.load(open(j)); caps.setdefault((c['label'].strip(), tuple(c['scissor'] or ())), (os.path.dirname(j), c))
cr = sorted((k[1][2] * k[1][3], v) for k, v in caps.items() if k[0].startswith('glass_background_cr'))
def f(c, stage, index): return [b for b in c['buffers'] if (b['stage'], b['index']) == (stage, index)][0]
def data(d, c, i, n): b = f(c, 2, i); return bytearray(open(d + '/' + b['file'], 'rb').read()[b['offset']:b['offset'] + n])
bad = cr[-1][1]
right = [v for _, v in cr if struct.unpack_from('<f', data(*v, 9, 24), 12)[0] == 1.0]
good = right[-1] if right else None
def make(name, src, change=None):
    d, c = src; to = S + '/' + name; shutil.copytree(d, to); c = json.loads(json.dumps(c))
    if change: change(to, c)
    json.dump(c, open(to + '/capture.json', 'w'))
def put(to, c, i, bytes_, at=0):   # the buffer's bytes from its offset on, in a file of its own at offset `at`
    b = f(c, 2, i); n = 'own-%d.bin' % i; all_ = bytes(at) + bytes(bytes_); all_ += bytes(4096 - len(all_))
    open(to + '/' + n, 'wb').write(all_); b.update(file=n, offset=at, length=len(all_))
def edit(i, fn, n=512):
    def g(to, c): q = data(to, c, i, n); fn(q); put(to, c, i, q)
    return g
fl = lambda q, o, v: struct.pack_into('<f', q, o, v)
def aligned(to, c):
    for i in (1, 2, 6, 9): put(to, c, i, data(to, c, i, 512))
make('00-as-recorded', bad)
make('01-buffers-at-0', bad, aligned)
make('02-only-f1-at-0', bad, edit(1, lambda q: None))
make('03-only-f6-at-0', bad, edit(6, lambda q: None, 16))
make('04-only-f9-at-0', bad, edit(9, lambda q: None, 32))
make('05-headroom-1', bad, edit(9, lambda q: fl(q, 12, 1.0), 32))
make('06-f9-16-is-0', bad, edit(9, lambda q: fl(q, 16, 0.0), 32))
make('07-f9-flags-off', bad, edit(9, lambda q: q.__setitem__(slice(20, 24), bytes(4)), 32))
def steps(q): struct.pack_into('<8e', q, 160, 1, .5, 0, -.5, -83, -1, 0, 0)
make('08-f1-steps', bad, edit(1, steps))
def noinf(q):
    for o in range(0, 128, 4):
        if q[o:o + 4] == b'\0\0\x80\x7f': fl(q, o, 1e4)
make('09-f1-no-infinity', bad, edit(1, noinf))
make('10-f1-lens-off', bad, edit(1, lambda q: (fl(q, 16, 0.0), struct.pack_into('<e', q, 192, 0))))
if good:
    g1, g9 = data(*good, 1, 272), data(*good, 9, 32)
    make('11-f1-of-the-right-one', bad, edit(1, lambda q: q.__setitem__(slice(0, 272), g1)))
    make('12-f9-of-the-right-one', bad, edit(9, lambda q: q.__setitem__(slice(0, 32), g9), 32))
    make('13-the-right-one', good)
print('== the clear one:', bad[1]['scissor'], ' the right one:', good and good[1]['scissor'])
P
( cd "$W/s" && COPYFILE_DISABLE=1 tar cf - . ) | p 'rm -rf /tmp/glassr; mkdir -p /tmp/glassr/lib /tmp/glassr/out && tar xf - -C /tmp/glassr'
p 'cd /tmp/glassr; n=0; for m in /System/Library/Frameworks/QuartzCore.framework/Versions/A/Resources/*.metallib /System/Library/PrivateFrameworks/SkyLight.framework/Versions/A/Resources/*.metallib; do
		grep -qa glass_background_cr_lph "$m" 2>/dev/null && { n=$((n + 1)); ln -s "$m" lib/relish-lib-$n.metallib; echo "  * library: $m"; }; done
	for d in [0-9]*-*; do [ -d "$d" ] && ./relish-replay $d lib out/$d > out/$d.txt 2>&1; done; true' </dev/null
p 'cd /tmp/glassr/out && tar cf - *.raw *.txt 2>/dev/null' </dev/null | tar xf - -C "$O"
python3 - "$O" "$W/s" <<'P'
import glob, json, os, sys
O, S = sys.argv[1:]
print('== drawn on the phone (the target starts as bgr 191 128 64; unchanged = clear)')
for d in sorted(x for x in os.listdir(S) if os.path.isdir(S + '/' + x)):
    c = json.load(open(S + '/' + d + '/capture.json')); t = c['target']; w = t['width']; x, y, sw, sh = c['scissor']
    if not os.path.exists(O + '/' + d + '.raw'):
        print('  * %-26s NOTHING:' % d, ' '.join(open(O + '/' + d + '.txt', errors='replace').read().split('\n')[-3:])[:200] if os.path.exists(O + '/' + d + '.txt') else 'no output'); continue
    r = open(O + '/' + d + '.raw', 'rb').read(); same = n = 0; s = [0] * 4
    for j in range(24):
        for i in range(24):
            o = 4 * ((y + (2 * j + 1) * sh // 48) * w + x + (2 * i + 1) * sw // 48); q = r[o:o + 4]; n += 1
            same += abs(q[0] - 191) < 3 and abs(q[1] - 128) < 3 and abs(q[2] - 64) < 3
            for k in range(4): s[k] += q[k]
    print('  * %-26s %3d %% clear, mean bgra %s' % (d, 100 * same // n, ' '.join(str(v // n) for v in s)))
    os.remove(O + '/' + d + '.raw')
P
echo "GLASS REPLAY DONE: $O"
