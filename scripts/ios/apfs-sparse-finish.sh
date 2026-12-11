#!/bin/bash
# 2026-12-07: finish an APFS root sparse image that tools/mkios27root-mac.sh FS=apfs left behind: decompress every
# decmpfs-compressed file (tools/apfs-root-decompress.py), check none is left, then copy the APFS container out to
# NAME.apfs like mkios27root-mac.sh does.
#   bash tools/apfs-sparse-finish.sh /Volumes/External/ios27-apfs-build/ios27-root-hotdogg-apfs.sparseimage
set -euo pipefail
S=$(cd "$(dirname "$1")" && pwd)/$(basename "$1"); NAME=${S%.sparseimage}
TOOLS=$(cd "$(dirname "$0")" && pwd)
R=/tmp/ios27-root
[ -f "$S" ] || { echo "no $S" >&2; exit 1; }
hdiutil attach -owners on -nobrowse -mountpoint "$R" "$S"
trap 'hdiutil detach "$R" >/dev/null 2>&1 || true' EXIT
echo "compressed files before: $(sudo find "$R" -xdev -flags +compressed 2>/dev/null | wc -l | tr -d ' ')"
sudo python3 "$TOOLS/apfs-root-decompress.py" "$R"
n=$(sudo find "$R" -xdev -flags +compressed 2>/dev/null | wc -l | tr -d ' ')
echo "compressed files left: $n"
[ "$n" = 0 ] || { echo "compressed files remain" >&2; exit 1; }
ls -lO "$R/private/etc/master.passwd"
df -h "$R"
hdiutil detach "$R"
trap - EXIT
dev=$(hdiutil attach -nomount -noverify "$S" | awk '/Apple_APFS/ {print $1; exit}')
[ -n "$dev" ] || { echo "no Apple_APFS partition in $S" >&2; exit 1; }
trap 'hdiutil detach "${dev%s*}" >/dev/null 2>&1 || true' EXIT
sudo python3 "$TOOLS/apfs-container-extract.py" "/dev/r${dev#/dev/}" "$NAME.apfs"
sudo chown "$(id -u):$(id -g)" "$NAME.apfs"
hdiutil detach "${dev%s*}"
trap - EXIT
ls -ls "$NAME.apfs"
