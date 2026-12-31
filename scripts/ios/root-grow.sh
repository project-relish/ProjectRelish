#!/bin/bash
# Make iOS's root larger where it is an APFS container in a file on userdata (the 7T Pro 5G: /data/apple/apple.img). Apps and data stay. On the Mac, in this order:
#   bash scripts/ios/root-grow.sh android GIB     the phone in Android, on USB, rooted: the file grows to GIB in all, and its new map is fetched
#   (then build a boot image: the map is in it; flash it, start iOS)
#   bash scripts/ios/root-grow.sh ios PHONE_IP    iOS takes the new room, while it runs
# The file cannot be made smaller again. The old boot image goes on working in between: the file's old part stays where it is.
set -euo pipefail
S=$(cd "$(dirname "$0")" && pwd); P=$(cd "$S/../.." && pwd); T=$(dirname "$P")
case "${1:-}:$#" in android:2 | ios:2) ;; *) sed -n 2,7p "$0"; exit 2 ;; esac
if [ "$1" = ios ]; then
	ip=$2; W=$(mktemp -d /tmp/rootgrow.XXXXXX); trap 'rm -rf "$W"' EXIT
	p() { ssh -o LogLevel=ERROR -o ConnectTimeout=8 -o HostName="$ip" guac "$@" 2> >(grep -v '^debug1:' >&2); }
	xcrun --sdk iphoneos clang -arch arm64 -mios-version-min=16.0 -isysroot "$(xcrun --sdk iphoneos --show-sdk-path)" -O2 -Wall -Wextra -o "$W/apfs-grow" "$T/relish-userland/ios/jb/apfs-grow.c"
	codesign -f -s - "$W/apfs-grow"
	p 'cat > /var/local/bin/apfs-grow.new && chmod 755 /var/local/bin/apfs-grow.new && mv /var/local/bin/apfs-grow.new /var/local/bin/apfs-grow' < "$W/apfs-grow"
	p '/var/local/bin/apfs-grow --grow; e=$?; df -h /; exit $e' </dev/null
	exit
fi
gib=$2; case "$gib" in '' | *[!0-9]*) echo "GIB is a whole number"; exit 2 ;; esac
. "$P/local.conf"; [ -f "${IOS_MAP:-}" ] || { echo "local.conf: IOS_MAP names no file"; exit 1; }
adb get-state >/dev/null 2>&1 || { echo "no phone on adb: start Android, connect it by USB"; exit 1; }
su() { adb exec-out "su -c '$1'" </dev/null; }
[ "$(su 'id -u' | tr -d '\r\n')" = 0 ] || { echo "no root on the phone"; exit 1; }
have=$(su 'stat -c %s /data/apple/apple.img' | tr -d '\r\n'); free=$(su 'stat -f -c "%a %S" /data' | tr -d '\r\n' | awk '{printf "%d", $1 * $2 / 1048576}')
case "$have" in '' | *[!0-9]*) echo "no /data/apple/apple.img"; exit 1 ;; esac
old=$((have / 1048576)); new=$((gib * 1024)); echo "the file: $old MiB; free in Android: $free MiB; asked for: $new MiB"
W=$(mktemp -d /tmp/rootgrow.XXXXXX); trap 'rm -rf "$W"' EXIT
if [ "$new" -gt "$old" ]; then
	[ $((new - old)) -le $((free - 8192)) ] || { echo "that would leave Android less than 8 GiB: nothing done"; exit 1; }
	adb push "$S/sweet-rootfile/rootfile.sh" /data/local/tmp/rootfile.sh >/dev/null
	echo "== growing (writes $(( (new - old) / 1024 )) GiB of zeros: some minutes; leave the phone alone)"
	adb shell "su -c 'sh /data/local/tmp/rootfile.sh grow $new'" </dev/null
elif [ "$new" -lt "$old" ]; then echo "it cannot be made smaller"; exit 1
else echo "== it has that size already: only the map"; adb shell "su -c 'sh /data/local/tmp/rootfile.sh map'" </dev/null; fi
su 'cat /data/apple/apple.img.map' > "$W/map"
python3 - "$IOS_MAP" "$W/map" "$new" <<'PY'
import struct, sys
def load(p):
    b = open(p, 'rb').read(); h = struct.unpack_from('<8sIIIIIIQQQQ', b); n = h[4]
    assert h[0] == b'SWRFEXT1' and h[3] == len(b) == 64 + 24 * n, p + ': not a whole map'
    x = 0xcbf29ce484222325
    for c in b[:56] + bytes(8) + b[64:]: x = (x ^ c) * 0x100000001b3 & (1 << 64) - 1
    assert x == h[10], p + ': checksum'
    e = [struct.unpack_from('<QQQ', b, 64 + 24 * i) for i in range(n)]; at = 0
    for l, _, k in e: assert l == at, p + ': a hole'; at += k
    assert at * 4096 == h[7], p + ': length'
    s = sorted((q, q + k) for _, q, k in e); assert all(a[1] <= b[0] for a, b in zip(s, s[1:])) and s[-1][1] <= h[9], p + ': overlap'
    return h, e
def phys(e, l):
    for a, q, k in e:
        if a <= l < a + k: return q + l - a
(h0, e0), (h1, e1) = load(sys.argv[1]), load(sys.argv[2])
assert h1[7] == int(sys.argv[3]) << 20, 'the map is not for the new size'
assert h1[4] <= 4096, 'too many pieces for the kernel: %d' % h1[4]
assert h0[9] == h1[9], 'another userdata partition'
moved = [l for l, q, k in e0 if phys(e1, l) != q or phys(e1, l + k - 1) != q + k - 1]
assert not moved, 'the old part of the file has moved: something is wrong, do not use this map'
print('map: %d MiB in %d pieces (%d before); the old part is where it was' % (h1[7] >> 20, h1[4], h0[4]))
PY
cmp -s "$W/map" "$IOS_MAP" || { cp "$IOS_MAP" "$IOS_MAP.$old"; cp "$W/map" "$IOS_MAP"; }
echo "THE FILE IS LARGER and $IOS_MAP is new (the old map: $IOS_MAP.$old). Now build and flash a boot image, start iOS, then: bash scripts/ios/root-grow.sh ios PHONE_IP"
