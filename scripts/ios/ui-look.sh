#!/bin/bash
# iOS runs but the screen is black (or wrong): everything that says why, over SSH. Only reads. On the Mac:
#   bash scripts/ios/ui-look.sh PHONE_IP [MINUTES]      crash reports of the last MINUTES (default 240); waits up to 4 minutes for the phone
# Result: research/ui/MMDD-HHMM/ (gitignored: it shows what is on the phone)
#   shot/         what iOS has drawn (not what the panel shows)      state.txt   boot options, processes, the screen's switches and counters
#   kernel.txt    this start's kernel log                            metal.log   the graphics driver
#   crashes/      crash reports                                      ios-log.txt the iOS log of what draws and decides, since this start
set -u
[ $# -ge 1 ] || { sed -n 2,7p "$0"; exit 2; }
S=$(cd "$(dirname "$0")" && pwd); R=$(cd "$S/../.." && pwd); ip=$1; m=${2:-240}; O=$R/research/ui/$(date +%m%d-%H%M); mkdir -p "$O/crashes" "$O/shot"
p() { ssh -C -o LogLevel=ERROR -o ConnectTimeout=8 -o ServerAliveInterval=5 -o ServerAliveCountMax=6 -o HostName="$ip" guac "PATH=\$PATH:/usr/sbin:/sbin:/var/local/bin; $1" 2>/dev/null </dev/null; }
echo "== waiting for the phone at $ip"
for i in $(seq 24); do p true && break; [ "$i" -lt 24 ] || { echo "not reached in 4 minutes: is the address still right?"; exit 1; }; sleep 2; done
echo "== state"
p 'sw_vers; uptime; sysctl kern.bootargs; ps ax -o pid,etime,time,command; echo; sysctl kern 2>/dev/null | grep -aE "^kern.sweet_(fb|panel|display|bl|mdp|gpu|hwvsync)" | cut -c1-900
for k in ArtworkTraits main-screen-width main-screen-height main-screen-scale ProductVersion BuildVersion; do echo "$k: $(mgq $k 2>&1 | head -3)"; done
cat /var/local/relish-settings.conf; tail -20 /var/local/mgfix.out; tail -20 /var/local/relish-settingsd.out; ls -la /var/local/relish-metal-guard-* /var/local/mgfix.done /private/var/containers/Shared/SystemGroup/systemgroup.com.apple.mobilegestaltcache/Library/Caches/; cat /var/local/relish-metal-guard-*' > "$O/state.txt"
echo "== kernel log"; p dmesg > "$O/kernel.txt"
echo "== graphics driver"; p 'tail -c 3000000 /var/local/relish-metal.log' > "$O/metal.log"; p 'tail -300 /var/local/gl.log' > "$O/gl.log"
echo "== picture"; sh "$S/shot.sh" "$ip" 2 1000 > "$O/shot.txt" 2>&1; d=$(sed -n 's/^== //p' "$O/shot.txt" | tail -1); [ ! -d "${d:-/none}" ] || cp "$d"/*.png "$O/shot/"
tail -2 "$O/shot.txt"
echo "== crash reports"
p "cd /private/var && find mobile/Library/Logs/CrashReporter root/Library/Logs/CrashReporter -type f -mmin -$m -size -6000k 2>/dev/null | tar -cf - -T -" | tar -xf - -C "$O/crashes" 2>/dev/null
find "$O/crashes" -name '*.ips*' | sed 's#.*/##; s/-20[0-9][0-9].*//' | sort | uniq -c | sort -rn | head -25
echo "== iOS log (a few minutes)"
W=$(mktemp -d /tmp/uilook.XXXXXX); trap 'rm -rf "$W"' EXIT; A=$W/phone.logarchive; mkdir -p "$A"
p 'cd / && { find private/var/db/diagnostics/Persist private/var/db/diagnostics/Special private/var/db/diagnostics/Signpost -name "*.tracev3" -mmin -25; echo private/var/db/diagnostics/timesync; echo private/var/db/diagnostics/version.plist; echo private/var/db/uuidtext; } | tar -cf - -T -' | tar -xf - -C "$W" 2>/dev/null
cp -R "$W/private/var/db/diagnostics/." "$A/" 2>/dev/null; cp -R "$W/private/var/db/uuidtext/." "$A/" 2>/dev/null
plutil -create xml1 "$A/Info.plist"; plutil -insert OSArchiveVersion -integer 4 "$A/Info.plist"
log show --archive "$A" --start "$(date -v-25M "+%Y-%m-%d %H:%M:%S")" --style compact --info --predicate \
	'process IN {"SpringBoard","backboardd","PosterBoard","runningboardd","Setup","PreBoard","datamigrator","CheckerBoard","InCallService"} OR messageType >= 16' > "$O/ios-log.txt" 2> "$O/ios-log.err"
ls -l "$O" | sed 1d; echo "UI LOOK DONE: ${O#"$(cd "$R/.." && pwd)"/}"
