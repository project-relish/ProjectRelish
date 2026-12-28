#!/bin/bash
# The newest photos the phone took and Photos' own small copies of them, to look at the files themselves. On the Mac:
#   bash scripts/ios/camera-photos.sh PHONE_IP [HOW_MANY]
# Only reads on the phone. Result: research/camera/photos-MMDD-HHMM/ (gitignored: they are your photos).
set -u
[ $# -ge 1 ] || { sed -n 2,4p "$0"; exit 2; }
R=$(cd "$(dirname "$0")/../.." && pwd); O=$R/research/camera/photos-$(date +%m%d-%H%M); ip=$1; n=${2:-4}
p() { ssh -o LogLevel=ERROR -o ConnectTimeout=8 -o HostName="$ip" guac "$@" </dev/null; }
p true || { echo "phone not reached at $ip"; exit 1; }
mkdir -p "$O"
p "ls -t /var/mobile/Media/DCIM/1*APPLE/IMG_* 2>/dev/null | head -$n" > "$O/list.txt"
[ -s "$O/list.txt" ] || { echo "no photos in /var/mobile/Media/DCIM"; exit 1; }
while read -r f; do
	b=$(basename "$f"); d=$(basename "$(dirname "$f")")
	p "cat '$f'" > "$O/$b"
	p "ls /var/mobile/Media/PhotoData/Thumbnails/V2/DCIM/$d/$b/ 2>/dev/null" | while read -r t; do
		p "cat '/var/mobile/Media/PhotoData/Thumbnails/V2/DCIM/$d/$b/$t'" > "$O/thumb-${b%.*}-$t"
	done
done < "$O/list.txt"
ls -l "$O" | awk '{print $5,$9}'; echo "$O"
