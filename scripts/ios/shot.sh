#!/bin/sh
# Pictures of the iOS screen, over SSH. On the Mac:   sh scripts/ios/shot.sh PHONE_IP [N] [MS] [SWIPES]
#   N pictures MS apart (default 1); SWIPES: played first (kern.sweet_touch_play, e.g. "s 1330 8 1330 1500 180")
# Output: research/shots/TIME/N.png (gitignored: they show what is on the phone)
set -eu
[ $# -ge 1 ] || { sed -n 2,5p "$0"; exit 2; }
here=$(cd "$(dirname "$0")/../.." && pwd); n=${2:-1}; ms=${3:-300}; U=$here/../relish-userland/ios/jb
P="ssh -C -o LogLevel=ERROR -o ConnectTimeout=10 -o ServerAliveInterval=3 -o ServerAliveCountMax=4 -o HostName=$1 guac"
W=$(mktemp -d); trap 'rm -rf "$W"' EXIT
if [ -n "${FRESH:-}" ] || ! $P '[ -x /var/local/bin/shot ]'; then
	xcrun --sdk iphoneos clang -arch arm64 -mios-version-min=16.0 -isysroot "$(xcrun --sdk iphoneos --show-sdk-path)" -O2 -Wall -o "$W/shot" "$U/shot.c"
	codesign -f -s - --entitlements "$U/tsample.plist" "$W/shot" 2>/dev/null
	$P 'cat > /var/local/bin/shot && chmod 755 /var/local/bin/shot' < "$W/shot"
fi
O=$here/research/shots/$(date +%m%d-%H%M%S); mkdir -p "$O"
$P "mkdir -p /var/tmp/shots; [ -z '${4:-}' ] || sysctl 'kern.sweet_touch_play=${4:-}' > /dev/null; /var/local/bin/shot /var/tmp/shots/s $n $ms; cd /var/tmp/shots && tar cf - s*; rm -rf /var/tmp/shots" | tar xf - -C "$W"
python3 - "$W" "$O" <<'P'
import glob, os, struct, sys, zlib
for p in sorted(glob.glob(sys.argv[1] + '/s*')):
    if p.endswith('shot'): continue
    b = open(p, 'rb').read(); i = b.index(b'\n'); w, h = map(int, b[:i].split()); b = b[i + 1:]
    rows = b''.join(b'\0' + b[y * w * 3:(y + 1) * w * 3] for y in range(h))
    c = lambda t, d: struct.pack('>I', len(d)) + t + d + struct.pack('>I', zlib.crc32(t + d))
    k = os.path.basename(p).split('.')[-1]; k = '0' if k == 's' else k
    open(f'{sys.argv[2]}/{k}.png', 'wb').write(b'\x89PNG\r\n\x1a\n' + c(b'IHDR', struct.pack('>2I5B', w, h, 8, 2, 0, 0, 0)) + c(b'IDAT', zlib.compress(rows, 6)) + c(b'IEND', b''))
P
ls "$O"; echo "== $O"
