#!/bin/bash
# iOS: the clock read that sound needs (24 MHz) without a kernel trap: patches mach_absolute_time in the phone's shared cache
# (scripts/ios/tb24-patch.py says how). Safe with any kernel; it takes effect with relish65 or later. On the Mac:
#   bash scripts/ios/tb24-install.sh PHONE_IP           install, then reboot
#   bash scripts/ios/tb24-install.sh PHONE_IP --undo    the original file back, then reboot
set -euo pipefail
[ $# -ge 1 ] || { sed -n 2,5p "$0"; exit 2; }
HERE=$(cd "$(dirname "$0")" && pwd)
p() { ssh -o LogLevel=ERROR -o ConnectTimeout=8 -o HostName="$ip" guac "$@"; }
ip=$1
A=/private/preboot/Cryptexes/OS/System/Library/Caches/com.apple.dyld
B=/System/Library/Caches/com.apple.dyld
F=dyld_shared_cache_arm64e.42
D=$(p "for d in $A $B; do [ -f \$d/$F ] && { echo \$d; break; }; done" </dev/null)
[ -n "$D" ] || { echo "no $F on the phone"; exit 1; }
# both paths are names of one file in a built root; put the new file under both
put='for d in '"$A $B"'; do [ -f $d/'$F' ] && { ln -f "$SRC" $d/'$F'.new 2>/dev/null || cp -p "$SRC" $d/'$F'.new; mv $d/'$F'.new $d/'$F'; ls -li $d/'$F'; }; done; sync'
if [ "${2:-}" = "--undo" ]; then
	p "[ -f $D/$F.pre-tb24 ] || { echo 'no original kept: nothing to undo'; exit 1; }; SRC=$D/$F.pre-tb24; $put" </dev/null
	echo "== original back; reboot the phone"
	exit 0
fi
W=$(mktemp -d /tmp/tb24.XXXXXX)
trap 'rm -rf "$W"' EXIT
echo "== fetching $D/$F (131 MB)"
p "cat $D/$F" </dev/null > "$W/f"
[ "$(cksum < "$W/f")" = "$(p "cksum < $D/$F" </dev/null)" ] || { echo "the copy differs from the phone's file: nothing changed"; exit 1; }
state=$(python3 "$HERE/tb24-patch.py" "$W/f" --check)
if [ "$state" = patched ]; then echo "already patched: nothing to do"; exit 0; fi
[ "$state" = unpatched ] || { echo "mach_absolute_time is not in this file ($state): nothing changed"; exit 1; }
python3 "$HERE/tb24-patch.py" "$W/f"
echo "== sending it back"
p "cp -p $D/$F $D/$F.tb24 && cat > $D/$F.tb24" < "$W/f"
[ "$(cksum < "$W/f")" = "$(p "cksum < $D/$F.tb24" </dev/null)" ] || { p "rm -f $D/$F.tb24" </dev/null; echo "copy damaged on the way: nothing changed"; exit 1; }
p "[ -f $D/$F.pre-tb24 ] || ln $D/$F $D/$F.pre-tb24; SRC=$D/$F.tb24; $put; rm -f $D/$F.tb24" </dev/null
echo "== installed (original: $D/$F.pre-tb24); used from the next boot"
