#!/bin/bash
# The glass draws recorded by glass-capture.sh, drawn again from the same inputs on the Mac's own GPU and on the phone. The same
# picture on both: iOS asks for clear glass. Different ones: our driver draws it wrong. On the Mac:
#   bash scripts/ios/glass-replay.sh PHONE_IP [CAPTURE_FOLDER]     (default: the newest research/glass/ folder)
# Nothing is asked for, no respring; the phone stays usable. Result: CAPTURE_FOLDER/replay/ (gitignored): N-mac.ppm, N-phone.ppm
set -u
[ $# -ge 1 ] || { sed -n 2,6p "$0"; exit 2; }
R=$(cd "$(dirname "$0")/../.." && pwd); G=$R/../relish-gpu; ip=$1
C=${2:-$(ls -d "$R"/research/glass/*/ | tail -1)}; C=${C%/}; O=$C/replay
LOWER=${LOWER_MACHO:-$R/../relish-shim/tools/pac/lower-macho.py}
W=$(mktemp -d /tmp/glass-replay.XXXXXX)
p() { ssh -C -o LogLevel=ERROR -o ConnectTimeout=8 -o HostName="$ip" guac "$@" 2>/dev/null; }
trap 'rm -rf "$W"; p "rm -rf /var/tmp/glassr" </dev/null' EXIT
set -e
mkdir -p "$O" "$W/ioslib" "$W/maclib"
tar -xf "$C/libs.tar" -C "$W/ioslib"
# the library's header names the system it was made for: iOS -> macOS, for the Mac's own Metal
python3 - "$W/ioslib" "$W/maclib" <<'P'
import glob, os, struct, sys
for f in glob.glob(sys.argv[1] + '/relish-lib-*.metallib'):
    b = open(f, 'rb').read()
    if b[:4] == b'\xca\xfe\xba\xbe':       # several parts: the one in AIR (cpu type 0x01000017), not the iPhone GPU's own code
        parts = [struct.unpack_from('>5I', b, 8 + 20 * i) for i in range(struct.unpack('>I', b[4:8])[0])]
        at = [q for q in parts if q[0] == 0x01000017]
        if not at: continue
        b = b[at[0][2]:at[0][2] + at[0][3]]
    b = bytearray(b)
    if b[:4] != b'MTLB': continue
    was = bytes(b[4:16]).hex()
    b[4:6] = b'\x01\x80'; b[11] = 0x81
    if '4b34fc4749b39d1f' in f: print('library header', was, '->', bytes(b[4:16]).hex())
    open(os.path.join(sys.argv[2], os.path.basename(f)), 'wb').write(b)
P
S=$G/tools/m5/relish_replay.m; F="-O2 -fobjc-arc -framework Foundation -framework Metal -framework CoreGraphics"
clang $F "$S" -o "$W/replay-mac"
xcrun --sdk iphoneos clang -arch arm64e -mios-version-min=17.0 -isysroot "$(xcrun --sdk iphoneos --show-sdk-path)" $F "$S" -o "$W/relish-replay"
codesign -f -s - "$W/relish-replay"; python3 "$LOWER" "$W/relish-replay"; codesign --verify --strict "$W/relish-replay"
set +e
# the first draw of every kind and size, at most 14
L=$(cd "$C/bad" && python3 - <<'P'
import glob, json
seen, out = set(), []
for f in sorted(glob.glob('relish-capture-*/capture.json'), key=lambda f: int(f.split('/')[0].rsplit('-', 1)[1])):
    j = json.load(open(f)); s = j['scissor'] or [0] * 4
    k = (j['label'].strip(), s[2] // 64, s[3] // 64)
    if k not in seen and len(out) < 14: seen.add(k); out.append(f.split('/')[0])
print(' '.join(out))
P
)
echo "== on the Mac"
for d in $L; do n=${d##*-}; echo "$n $("$W/replay-mac" "$C/bad/$d" "$W/maclib" "$O/$n-mac" 2>&1 | tail -2 | tr '\n' ' ' | cut -c1-260)"; done | tee "$O/mac.txt"
echo "== on the phone"
cp "$W"/ioslib/relish-lib-*.metallib "$W/relish-replay" "$W/ioslib/" 2>/dev/null; mkdir -p "$W/send"; cp "$W"/ioslib/* "$W/send/"; for d in $L; do cp -R "$C/bad/$d" "$W/send/"; done
( cd "$W/send" && COPYFILE_DISABLE=1 tar -cf - . ) | p 'rm -rf /var/tmp/glassr; mkdir -p /var/tmp/glassr && tar -xf - -C /var/tmp/glassr' || { echo "phone not reached at $ip"; exit 1; }
p "cd /var/tmp/glassr; export RELISH_METAL=1; for d in $L; do n=\${d##*-}; echo \"\$n \$(./relish-replay \$d . \$n-phone 2>&1 | grep -v '^debug' | tail -2 | tr '\n' ' ' | cut -c1-260)\"; done" </dev/null | tee "$O/phone.txt"
p 'cd /var/tmp/glassr && tar -cf - *-phone.raw *-phone.ppm' </dev/null | tar -xf - -C "$O"
echo "== the same picture?"
python3 - "$O" "$C/bad" $L <<'P'
import os, sys
O, B = sys.argv[1:3]
for d in sys.argv[3:]:
    n = d.rsplit('-', 1)[1]; a, b = (os.path.join(O, f'{n}-{w}.raw') for w in ('mac', 'phone'))
    if not (os.path.exists(a) and os.path.exists(b)): print(n, 'missing:', *[w for w, f in (('mac', a), ('phone', b)) if not os.path.exists(f)]); continue
    x, y = open(a, 'rb').read(), open(b, 'rb').read()
    if len(x) != len(y): print(n, 'sizes differ', len(x), len(y)); continue
    k = [abs(p - q) for p, q in zip(x[::61], y[::61])]
    print(f'{n}: {sum(v > 8 for v in k) * 100 / len(k):.2f} % of bytes differ by more than 8, most {max(k)}')
P
echo "GLASS REPLAY DONE: research/glass/$(basename "$C")/replay"
