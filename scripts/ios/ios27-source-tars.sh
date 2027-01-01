#!/bin/bash
# 2026-12-07: regenerate the source tars mkios27root-mac.sh needs, os-root.tar, systemos-cryptex.tar and appos-cryptex.tar,
# from the iOS 27.2 (24B119) iPhone15,2 IPSW: download it with `ipsw` if it is not there yet, extract the OS and
# SystemOS cryptex disk images (ipsw decrypts the .aea wrappers), mount them read-only and tar them as root with
# numeric owners. Then scripts/ios/ios27-overlays.sh. A tar that is there already is left alone.
#   bash tools/ios27-source-tars.sh 2>&1 | tee /tmp/ios27-source-tars.txt
# Another version (2026-12-31): the IPSW you downloaded; its tars go to a folder of their own beside ios27.2 (iPhone15,2_27.3.1_... -> research/ios27.3.1). Each
# disk image is deleted as soon as its tar is there (the IPSW stays): 40 GB free is enough. Then scripts/ios/ios-patch-check.py says what fits.
#   bash scripts/ios/ios27-source-tars.sh ~/Downloads/iPhone15,2_27.3.1_24C101_Restore.ipsw
# Needs: ipsw (brew install blacktop/tap/ipsw), sudo, ~45 GB free (IPSW ~9 GB, images ~12 GB, tars ~20 GB).
# Linux (2026-12-28, not tried with a whole IPSW yet): ipsw's Linux build, bsdtar, and something that reads APFS: the kernel module linux-apfs-rw (it knows every
# compression Apple uses), or apfs-fuse. Images that are not plain disk images also need dmg2img.
set -euo pipefail
LINUX=0; [ "$(uname -s)" != Linux ] || LINUX=1
W=~/Documents/Codex/2026-11-06/ok/work
OWN=${1:-}      # the IPSW, when it is given
if [ -n "$OWN" ]; then
	[ -f "$OWN" ] || { echo "no file $OWN" >&2; exit 1; }
	v=$(basename "$OWN" | cut -d_ -f2)
	case "$v" in [0-9]*.[0-9]*) ;; *) echo "no iOS version in the name $(basename "$OWN") (iPhone15,2_27.3.1_24C101_Restore.ipsw)" >&2; exit 1 ;; esac
	case "$(basename "$OWN")" in iPhone15,2_*) ;; *) echo "Relish uses the iPhone 14 Pro's iOS: iPhone15,2_..." >&2; exit 1 ;; esac
	base=$W/ios-sweet-latest/research; [ $LINUX = 0 ] || base=$(cd "$(dirname "$0")/../.." && pwd)/research
	IOS27_RESEARCH=${RESEARCH_NEW:-$base/ios$v}
	IPSW_DIR=$IOS27_RESEARCH/images
	if [ -f "$IOS27_RESEARCH/os-root.tar" ] && [ -f "$IOS27_RESEARCH/systemos-cryptex.tar" ] && [ -f "$IOS27_RESEARCH/appos-cryptex.tar" ]; then
		echo "the tars of $v are in $IOS27_RESEARCH already"; exit 0
	fi
fi
R=${IOS27_RESEARCH:-${RESEARCH:-$W/ios-sweet-latest/research/ios27.2}}
[ $LINUX = 0 ] || [ -n "${IOS27_RESEARCH:-${RESEARCH:-}}" ] || R=$(cd "$(dirname "$0")/../.." && pwd)/research/ios27.2
mkdir -p "$R"
D=${IPSW_DIR:-$R/ipsw-24B119}
command -v ipsw >/dev/null || { echo "ipsw not installed: brew install blacktop/tap/ipsw"; exit 1; }
[ $LINUX = 0 ] || for t in bsdtar sudo; do command -v $t >/dev/null || { echo "install $t (bsdtar: libarchive-tools)"; exit 1; }; done
mkdir -p "$D"
IPSW=${OWN:-$(ls "$D"/*.ipsw 2>/dev/null | head -1 || true)}
if [ -z "$IPSW" ]; then
	echo "== download iPhone15,2 24B119"
	ipsw download ipsw --device iPhone15,2 --build 24B119 --output "$D" --confirm
	IPSW=$(ls "$D"/*.ipsw | head -1)
fi
echo "IPSW: $IPSW"
ipsw info "$IPSW" | head -20
# image KIND: the disk image of that kind out of the IPSW, decrypted; its path in $IMG
image() {
	local t=$1 a; mkdir -p "$D/dmg-$t"
	IMG=$(find "$D/dmg-$t" -name '*.dmg' 2>/dev/null | head -1)
	[ -z "$IMG" ] || [ -n "$(find "$D/dmg-$t" -name '*.dmg.aea')" ] || return 0
	echo "== extract $t"
	find "$D/dmg-$t" -name '*.dmg.aea' 2>/dev/null | grep -q . || ipsw extract --dmg "$t" "$IPSW" --output "$D/dmg-$t"
	# iOS 18+: the images are AEA-encrypted (.dmg.aea); ipsw fetches the key and decrypts to .dmg
	while IFS= read -r a; do
		if [ ! -f "${a%.aea}" ] || [ -n "$OWN" ]; then ipsw fw aea "$a" --output "$(dirname "$a")"; fi
		[ -z "$OWN" ] || rm -f "$a"
	done < <(find "$D/dmg-$t" -name '*.dmg.aea')
	IMG=$(find "$D/dmg-$t" -name '*.dmg' | head -1)
	[ -n "$IMG" ] || { echo "no decrypted image in $D/dmg-$t"; find "$D" -name '*.dmg*'; exit 1; }
	ls -l "$IMG"
}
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
	sudo tar --numeric-owner --no-mac-metadata --no-xattrs --no-fflags -cf "$2.part" -C "$mp" .
	sudo chown "$(id -u):$(id -g)" "$2.part"
	hdiutil detach "$mp"
	mv "$2.part" "$2"
	ls -l "$2"
}
make() {	# KIND TAR
	[ ! -e "$2" ] || { echo "$2: there"; return 0; }
	image "$1"
	pack "$IMG" "$2"
	[ -z "$OWN" ] || rm -f "$IMG" "$IMG.raw"        # only what this script took out of the IPSW itself
}
make app "$R/appos-cryptex.tar"
make sys "$R/systemos-cryptex.tar"
make fs "$R/os-root.tar"
# the iPhone 14 Pro's device tree, which build.sh needs for the boot image
if [ ! -s "$R/d73ap.adt" ]; then
	python3 - "$IPSW" "$D/DeviceTree.d73ap.im4p" <<'PY'
import sys, zipfile
z = zipfile.ZipFile(sys.argv[1])
open(sys.argv[2], 'wb').write(z.read('Firmware/all_flash/DeviceTree.d73ap.im4p'))
PY
	ipsw img4 im4p extract "$D/DeviceTree.d73ap.im4p" -o "$R/d73ap.adt" || echo "WARNING: no device tree (d73ap.adt): build.sh will ask for it" >&2
fi
echo "done: $R"
if [ -n "$OWN" ]; then echo "Next: python3 scripts/ios/ios-patch-check.py $R"; else echo "Next: IOS27_RESEARCH=$R bash scripts/ios/ios27-overlays.sh"; fi
