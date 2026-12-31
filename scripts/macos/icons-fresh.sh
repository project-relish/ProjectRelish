#!/bin/bash
# macOS keeps the app icons it drew; ones that a driver bug spoiled (Messages, Mail in the Dock, 2026-12-30) stay until they are drawn anew. This makes it
# draw all of them again. On the Mac, the phone logged in to macOS:
#   bash scripts/macos/icons-fresh.sh PHONE_IP      restarts the Dock and Finder; the saved pictures are moved to /var/local/icons-old, not deleted
set -u
[ $# -eq 1 ] || { sed -n 2,4p "$0"; exit 2; }
ip=$1
p() { ssh -o LogLevel=ERROR -o ConnectTimeout=8 -o HostName="$ip" guacmac "$@" </dev/null; }
p true || { echo "phone not reached at $ip"; exit 1; }
p 'K=/var/local/icons-old/$(date +%m%d-%H%M%S)
	# a folder of the icon service: it has its index or its pictures in it
	{ find /private/var /Library/Caches -type f -name "*.isdata"; find /private/var /Library/Caches -type f -name "store.index" | grep -i icons
		find /private/var/folders -type f -path "*com.apple.dock.iconcache*"; } 2>/dev/null | grep -v "^/private/var/local/" | sed "s,/[^/]*\$,," | sort -u > /tmp/icons-fresh.dirs
	if [ ! -s /tmp/icons-fresh.dirs ]; then
		echo "NO SAVED ICONS FOUND; folders that look like it:"
		find /private/var /Library/Caches -type d \( -iname "*iconscache*" -o -iname "*iconservices*" -o -iname "*ImageCache*" \) 2>/dev/null | head -20
		exit 1
	fi
	n=0
	while IFS= read -r d; do
		n=$((n + 1)); mkdir -p "$K/$n"; echo "$d" > "$K/$n.from"
		echo "$(ls "$d" | wc -l | tr -d " ") files, $(du -sk "$d" | cut -f1) KB: $d"
		case "$d" in *icon*) find "$d" -maxdepth 1 -type f -exec mv {} "$K/$n/" \; ;; *) find "$d" -maxdepth 1 -type f -name "com.apple.dock.iconcache*" -exec mv {} "$K/$n/" \; ;; esac
	done < /tmp/icons-fresh.dirs
	rm -f /tmp/icons-fresh.dirs; sync
	killall iconservicesagent iconservicesd 2>/dev/null; killall Dock Finder 2>/dev/null
	echo "ICONS FRESH: moved to $K. The Dock comes back in a few seconds; the icons are drawn one after the other, up to a minute"'
