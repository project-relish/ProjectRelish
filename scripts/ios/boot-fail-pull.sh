#!/bin/sh
# After a boot that failed (cannot unlock, crashed, rebooted itself): fetch what it left, from the next, working boot.
#   sh scripts/ios/boot-fail-pull.sh PHONE_IP        (run on the Mac before rebooting again: the kernel log is in RAM)
# Result: research/unlock/MMDD-HHMM/ (gitignored: system logs)
#   prev-kernel.txt  the previous boot's last 256 KiB of kernel log, a panic's text included
#   crashes/         crash reports of the last 2 days
#   ios-log.txt      the iOS log of the last 6 h of SpringBoard, backboardd, launchd, the keybag and what kills apps
#   video.txt        the video layer's counters (this boot)
set -u
[ $# -eq 1 ] || { sed -n 2,4p "$0"; exit 2; }
ip=$1
here=$(cd "$(dirname "$0")/../.." && pwd)
O=$here/research/unlock/$(date +%m%d-%H%M)
mkdir -p "$O/crashes"
p() { ssh -C -o HostName="$ip" -o ConnectTimeout=8 guac "$@" 2>/dev/null </dev/null; }
p true || { echo "phone not reached at $ip"; exit 1; }
echo "kernel log of the failed boot..."
p 'sysctl kern.sweet_log_prev' > "$O/prev-kernel.txt"
p 'date; sysctl kern.boottime kern.sweet_fb_video kern.sweet_fb_compose_stats kern.sweet_mdpwb kern.sweet_venus_state; dmesg | grep -aE "MDPVID|CPU compose"' > "$O/video.txt"
echo "crash reports..."
p 'cd /private/var && find mobile/Library/Logs/CrashReporter root/Library/Logs/CrashReporter db/PanicReporter -type f -mtime -2 2>/dev/null | tar -cf - -T -' > "$O/crashes.tar"
tar -xf "$O/crashes.tar" -C "$O/crashes" 2>/dev/null
echo "iOS log (a few minutes)..."
p 'cd / && { find private/var/db/diagnostics/Persist private/var/db/diagnostics/Special -name "*.tracev3" -mmin -400; echo private/var/db/diagnostics/timesync; echo private/var/db/diagnostics/version.plist; echo private/var/db/uuidtext; } | tar -cf - -T -' > "$O/diag.tar"
work=$(mktemp -d /tmp/bootfail.XXXXXX)
arc=$work/phone.logarchive
mkdir -p "$arc"
tar -xf "$O/diag.tar" -C "$work" 2>/dev/null
cp -R "$work/private/var/db/diagnostics/." "$arc/" 2>/dev/null
cp -R "$work/private/var/db/uuidtext/." "$arc/" 2>/dev/null
plutil -create xml1 "$arc/Info.plist"
plutil -insert OSArchiveVersion -integer 4 "$arc/Info.plist"
log show --archive "$arc" --start "$(date -v-6H "+%Y-%m-%d %H:%M:%S")" --style compact --info --predicate \
	'process IN {"SpringBoard","backboardd","launchd","runningboardd","keybagd","mobile_keybag","watchdogd","ReportCrash","UserEventAgent","PreBoard","SecurityAgent"} OR messageType >= 16' > "$O/ios-log.txt" 2> "$O/ios-log.err"
rm -rf "$work"
grep -aoE "ENOSPC|out of space" "$O/prev-kernel.txt" | sort | uniq -c
ls -l "$O" | sed 1d
ls "$O/crashes"/*/*/*/*/* 2>/dev/null | tail -15
grep -aniE "panic|Debugger|watchdog|userspace" "$O/prev-kernel.txt" | tail -8 | cut -c1-200
echo "saved in $O"
