#!/bin/bash
# 2026-12-07: regenerate the source tars mkios27root-mac.sh needs, os-root.tar, systemos-cryptex.tar and appos-cryptex.tar,
# from the iOS 27.2 (24B119) iPhone15,2 IPSW: download it with `ipsw` if it is not there yet, extract the OS and
# SystemOS cryptex disk images (ipsw decrypts the .aea wrappers), mount them read-only and tar them as root with
# numeric owners. Then scripts/ios/ios27-overlays.sh. A tar that is there already is left alone.
#   bash tools/ios27-source-tars.sh 2>&1 | tee /tmp/ios27-source-tars.txt
# Needs: ipsw (brew install blacktop/tap/ipsw), sudo, ~45 GB free (IPSW ~9 GB, images ~12 GB, tars ~20 GB).
# Linux (2026-12-28, not tried with a whole IPSW yet): ipsw's Linux build, bsdtar, and something that reads APFS: the kernel module linux-apfs-rw (it knows every
# compression Apple uses), or apfs-fuse. Images that are not plain disk images also need dmg2img.
set -euo pipefail
LINUX=0; [ "$(uname -s)" != Linux ] || LINUX=1
W=~/Documents/Codex/2026-11-06/ok/work
R=${IOS27_RESEARCH:-${RESEARCH:-$W/ios-sweet-latest/research/ios27.2}}
[ $LINUX = 0 ] || [ -n "${IOS27_RESEARCH:-${RESEARCH:-}}" ] || R=$(cd "$(dirname "$0")/../.." && pwd)/research/ios27.2
mkdir -p "$R"
D=${IPSW_DIR:-$R/ipsw-24B119}
command -v ipsw >/dev/null || { echo "ipsw not installed: brew install blacktop/tap/ipsw"; exit 1; }
[ $LINUX = 0 ] || for t in bsdtar sudo; do command -v $t >/dev/null || { echo "install $t (bsdtar: libarchive-tools)"; exit 1; }; done
mkdir -p "$D"
IPSW=$(ls "$D"/*.ipsw 2>/dev/null | head -1 || true)
if [ -z "$IPSW" ]; then
	echo "== download iPhone15,2 24B119"
	ipsw download ipsw --device iPhone15,2 --build 24B119 --output "$D" --confirm
	IPSW=$(ls "$D"/*.ipsw | head -1)
fi
echo "IPSW: $IPSW"
ipsw info "$IPSW" | head -20
echo "== extract the filesystem (OS) and SystemOS cryptex images"
for t in fs sys app; do
	find "$D/dmg-$t" -name '*.dmg.aea' 2>/dev/null | grep -q . || ipsw extract --dmg $t "$IPSW" --output "$D/dmg-$t"
	# iOS 18+: the images are AEA-encrypted (.dmg.aea); ipsw fetches the key and decrypts to .dmg
	for a in $(find "$D/dmg-$t" -name '*.dmg.aea'); do
		[ -f "${a%.aea}" ] || ipsw fw aea "$a" --output "$(dirname "$a")"
	done
done
FS=$(find "$D/dmg-fs" -name '*.dmg' -size +1G | head -1)
SYS=$(find "$D/dmg-sys" -name '*.dmg' | head -1)
APP=$(find "$D/dmg-app" -name '*.dmg' | head -1)
[ -n "$FS" ] && [ -n "$SYS" ] && [ -n "$APP" ] || { echo "decrypted images not found under $D/dmg-fs, $D/dmg-sys, $D/dmg-app"; find "$D" -name '*.dmg*'; exit 1; }
ls -l "$FS" "$SYS" "$APP"
pack_linux() {	# IMAGE TAR
	local img=$1 mp off top
	mp=$(mktemp -d /tmp/ios27-src.XXXXXX)
	if [ "$(tail -c 512 "$img" | head -c 4)" = koly ]; then	# compressed as Apple's Disk Utility does it
		command -v dmg2img >/dev/null || { echo "$img is a compressed .dmg: install dmg2img"; exit 1; }
		[ -f "$img.raw" ] || dmg2img -s "$img" "$img.raw"
		img=$img.raw
	fi
	# where the APFS container begins: at once, or in a partition
	off=$(python3 - "$img" <<'PY'
import struct, sys
f = open(sys.argv[1], 'rb')
def nx(o):
    f.seek(o + 32)
    return f.read(4) == b'NXSB'
found = [0] if nx(0) else []
for bs in (512, 4096):
    f.seek(bs)
    h = f.read(92)
    if h[:8] == b'EFI PART':
        lba, n, sz = struct.unpack_from('<QII', h, 72)
        for i in range(min(n, 128)):
            f.seek(lba * bs + i * sz)
            first, = struct.unpack_from('<Q', f.read(sz), 32)
            if first and nx(first * bs):
                found.append(first * bs)
print(found[0] if found else sys.exit('no APFS in ' + sys.argv[1]))
PY
)
	if sudo modprobe apfs 2>/dev/null && sudo mount -t apfs -o "ro,loop,offset=$off" "$img" "$mp"; then
		top=$mp
	elif command -v apfs-fuse >/dev/null; then
		echo "note: apfs-fuse does not know Apple's newest compression; if the tar is refused later, use linux-apfs-rw"
		local loop; loop=$(sudo losetup --find --show --read-only -o "$off" "$img")
		sudo apfs-fuse "$loop" "$mp"
		top=$mp/root
	else
		echo "nothing here reads APFS: install linux-apfs-rw (kernel module) or apfs-fuse"; exit 1
	fi
	echo "== $2 from $(basename "$1")"
	sudo env LC_ALL=C.UTF-8 bsdtar --numeric-owner --no-xattrs --no-acls --no-fflags --format pax -cf "$2.part" -C "$top" .
	sudo umount "$mp"; [ -z "${loop:-}" ] || sudo losetup -d "$loop"
	rmdir "$mp"
	sudo chown "$(id -u):$(id -g)" "$2.part"; mv "$2.part" "$2"; ls -l "$2"
}
pack() {	# pack IMAGE TAR
	[ ! -e "$2" ] || { echo "$2: there"; return 0; }
	[ $LINUX = 0 ] || { pack_linux "$1" "$2"; return; }
	local mp=/tmp/ios27-src-mount
	hdiutil detach "$mp" >/dev/null 2>&1 || true
	hdiutil attach -readonly -nobrowse -noverify -owners on -mountpoint "$mp" "$1"
	echo "== $2 from $(basename "$1") ($(du -sh "$mp" 2>/dev/null | cut -f1))"
	# 2026-12-07: --no-mac-metadata/--no-fflags: no decmpfs flags in the tar (tools/mkios27root-mac.sh TARX)
	sudo tar --numeric-owner --no-mac-metadata --no-xattrs --no-fflags -cf "$2" -C "$mp" .
	sudo chown "$(id -u):$(id -g)" "$2"
	hdiutil detach "$mp"
	ls -l "$2"
}
pack "$FS" "$R/os-root.tar"
pack "$SYS" "$R/systemos-cryptex.tar"
pack "$APP" "$R/appos-cryptex.tar"
echo "done. Next: IOS27_RESEARCH=$R bash scripts/ios/ios27-overlays.sh"
