#!/bin/bash
# Notifications: does iOS keep the answer to "would like to send you notifications", and how far does push get. On the Mac:
#   bash scripts/ios/notif-log.sh PHONE_IP [BUNDLEID]      records 75 s; changes nothing on the phone. BUNDLEID: the app that asks (YouTube)
# Result: research/notif/MMDD-HHMM/ (gitignored: system logs, names of apps)
set -u
[ $# -ge 1 ] || { sed -n 2,4p "$0"; exit 2; }
R=$(cd "$(dirname "$0")/../.." && pwd); ip=$1; B=${2:-com.google.ios.youtube}; O=$R/research/notif/$(date +%m%d-%H%M)
p() { ssh -C -o LogLevel=ERROR -o ConnectTimeout=8 -o HostName="$ip" guac "$@" </dev/null; }
p true || { echo "phone not reached at $ip"; exit 1; }
mkdir -p "$O"
P=/var/mobile/Library/BulletinBoard/VersionedSectionInfo.plist
p "cat $P" > "$O/before.plist"
# what kind of app iOS takes it for: its Info.plist and what it is signed with
APP=$(p "LSREG_UID=501 /var/local/bin/lsreg -t $B" | sed 's/^[A-Za-z]* //'); echo "app: ${APP:-$B is not known}"
[ -z "$APP" ] || { p "cat '$APP/Info.plist'" > "$O/Info.plist"; E=$(plutil -extract CFBundleExecutable raw "$O/Info.plist"); p "cat '$APP/$E'" > "$O/program" && codesign -d --entitlements :- "$O/program" > "$O/entitlements.plist" 2>/dev/null; mv "$O/program" /tmp/notif-log.program 2>/dev/null; rm -f /tmp/notif-log.program; }
echo "== NOW, for 75 s: open the app, tap Allow EVERY time it asks. Close it in the app switcher. Open it again and see whether it asks again."
p 'for t in /var/local/bin/oslog /usr/local/bin/oslog; do [ -x $t ] && exec $t -t 75 -l SpringBoard usernotificationsd apsd mobileactivationd locationd; done; echo "no oslog on the phone"' > "$O/log.txt" 2>&1
echo "== STOP"
p "cat $P" > "$O/after.plist"
p 'cd /var/mobile/Library/Logs/CrashReporter && tar -cf - $(ls -t | grep -E "^(locationd|apsd|usernotificationsd|mobileactivationd).*ips" | head -6)' | tar -xf - -C "$O" 2>/dev/null
p 'otool -L /System/Library/CoreServices/SpringBoard.app/SpringBoard 2>/dev/null | grep -i sweet; ls /usr/lib | grep -i sweet; launchctl print system/com.apple.apsd 2>/dev/null | grep -E "state|last exit|runs"' > "$O/state.txt" 2>&1
grep -a -E 'Authorization|authorization|custom data provider|requires topics|Update settings|Section info|No data provider' "$O/log.txt" > "$O/prompt.txt"
grep -a -E '^.*apsd' "$O/log.txt" | grep -a -i -E 'cert|identity|connect|token|error|fail|courier|activat' > "$O/push.txt"
echo "$(wc -l < "$O/log.txt") log lines, $(wc -l < "$O/prompt.txt") about permission, $(wc -l < "$O/push.txt") about push, $(ls "$O" | grep -c ips) crash reports; saved answers $(cmp -s "$O/before.plist" "$O/after.plist" && echo unchanged || echo changed)"
echo "$(grep -a -c "$B" "$O/log.txt") lines name $B"
echo "NOTIF LOG DONE: ${O#"$(cd "$R/.." && pwd)"/}"
