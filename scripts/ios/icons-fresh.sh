#!/bin/bash
# iOS keeps the app icons it drew; ones that a driver bug spoiled stay until they are drawn anew. This makes it draw all of them again. On the Mac:
#   bash scripts/ios/icons-fresh.sh PHONE_IP      restarts the Home Screen once; the saved pictures are moved to /var/local/icons-old, not deleted
set -u
[ $# -eq 1 ] || { sed -n 2,3p "$0"; exit 2; }
ip=$1
p() { ssh -o LogLevel=ERROR -o ConnectTimeout=8 -o HostName="$ip" guac "$@" </dev/null; }
p true || { echo "phone not reached at $ip"; exit 1; }
p 'K=/var/local/icons-old/$(date +%m%d-%H%M%S)
	# a folder of the icon service: it has its index or its pictures in it
	{ find /private/var -type f -name "*.isdata"; find /private/var -type f -name "store.index" | grep -i icons; } 2>/dev/null | grep -v "^/private/var/local/" | sed "s,/[^/]*\$,," | sort -u > /tmp/icons-fresh.dirs
	if [ ! -s /tmp/icons-fresh.dirs ]; then
		echo "NO SAVED ICONS FOUND; folders of the icon service (user 276), and of the Home Screen:"
		find /private/var -user 276 2>/dev/null | head -30
		find /private/var -type d \( -iname "*iconscache*" -o -iname "*iconservices*" -o -iname "*ImageCache*" \) 2>/dev/null | head -20
		exit 1
	fi
	n=0
	while IFS= read -r d; do
		n=$((n + 1)); mkdir -p "$K/$n"; echo "$d" > "$K/$n.from"
		echo "$(ls "$d" | wc -l | tr -d " ") files, $(du -sk "$d" | cut -f1) KB: $d"
		find "$d" -maxdepth 1 -type f -exec mv {} "$K/$n/" \;
	done < /tmp/icons-fresh.dirs
	rm -f /tmp/icons-fresh.dirs; sync
	killall iconservicesagent 2>/dev/null
	/var/local/bin/relish-settingsd do respring; echo "ICONS FRESH: moved to $K. Unlock the phone; the icons come one after the other, up to a minute"'
