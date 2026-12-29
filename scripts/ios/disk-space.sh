#!/bin/sh
# What fills the iOS root (a fixed-size APFS volume). At ~116 MB free APFS refuses new files, SpringBoard cannot make its
# image cache and crashes at every start: "resprings after the passcode, then reboots" (2026-12-24).
#   sh scripts/ios/disk-space.sh PHONE_IP          report only
#   sh scripts/ios/disk-space.sh PHONE_IP clean    delete system logs over a day old, crash reports over a week old, and
#                                                  our own leftovers: every replaced GPU driver (the installers moved
#                                                  each one, 53 MB, to /var/local/NativeAdrenoMetal.bundle.*), GPU traces,
#                                                  test clips and captures; empties our logs over 20 MB. Then report.
#                                                  The driver in use (/System/Library/Extensions) is not touched.
# Since 2026-12-28 the phone keeps its logs short by itself (relish-userland/ios/settings/relish-clean.c); this clears more, and shows everything.
set -u
[ $# -ge 1 ] || { sed -n 2,12p "$0"; exit 2; }
ip=$1
p() { ssh -o HostName="$ip" -o ConnectTimeout=8 guac "$@" 2>/dev/null </dev/null; }
p true || { echo "phone not reached at $ip"; exit 1; }
report() {
	p 'df -k / 2>/dev/null
	echo; echo "== biggest folders (MB)"
	cd / && du -xk -d 5 private/var Applications usr System Library 2>/dev/null | sort -rn | head -70 | while read -r k d; do echo "$((k / 1024)) $d"; done
	echo; echo "== /var/local (MB)"
	du -xk -d 1 private/var/local 2>/dev/null | sort -rn | head -15 | while read -r k d; do echo "$((k / 1024)) $d"; done
	echo; echo "== biggest files (MB)"
	find private/var -xdev -type f -size +100000k -exec du -k {} + 2>/dev/null | sort -rn | head -30 | while read -r k f; do echo "$((k / 1024)) $f"; done
	echo; echo "== apps by bundle id (container folder)"
	for f in private/var/mobile/Containers/Data/Application/*/.com.apple.mobile_container_manager.metadata.plist; do
		d=${f%/.com*}; k=$(du -xsk "$d" 2>/dev/null | cut -f1); [ "${k:-0}" -gt 100000 ] || continue
		echo "$((k / 1024)) $(basename "$d") $(grep -aoE "[a-zA-Z0-9-]+(\.[a-zA-Z0-9-]+){2,}" "$f" | head -1)"
	done | sort -rn | head -15'
}
if [ "${2:-}" = clean ]; then
	echo "before:"; p 'df -k /'
	p 'cd /private/var || exit
	find db/diagnostics/Persist db/diagnostics/Special db/diagnostics/Signpost db/diagnostics/HighVolume -name "*.tracev3" -mtime +0 -exec rm -f {} + 2>/dev/null
	find mobile/Library/Logs/CrashReporter root/Library/Logs/CrashReporter -name "*.ips" -mtime +7 -exec rm -f {} + 2>/dev/null
	find tmp -maxdepth 1 \( -name "c1080.*" -o -name "c1080-*" -o -name "c1440.*" -o -name "c1440-*" -o -name "c2160*" -o -name "venus-*" -o -name "mdpwb*" -o -name "relish-capture-*" -o -name "relish-dump-*" -o -name "relish-gmemcheck-*" \) -exec rm -rf {} + 2>/dev/null
	find /tmp/ -maxdepth 1 \( -name "relish-capture-*" -o -name "relish-dump-*" -o -name "relish-gmemcheck-*" \) -exec rm -rf {} + 2>/dev/null
	n=0; for d in local/NativeAdrenoMetal.bundle.*; do [ -d "$d" ] && rm -rf "$d" && n=$((n + 1)); done; echo "old GPU drivers removed: $n"
	rm -rf local/relish-gputrace
	find local -maxdepth 1 -type f \( -name "*.log" -o -name "*.out" \) -size +20000k | while read -r f; do : > "$f"; echo "emptied $f"; done
	[ -f /System/Library/Extensions/NativeAdrenoMetal.bundle/librelish_nmb.dylib ] && echo "GPU driver in use: still there"
	sync'
	echo "after:"
fi
report
