#!/bin/bash
# Battery Health in Settings stays empty or keeps turning: brings its state file back (jb/perfstate.c says which) and shows what the page does. On the Mac, phone in iOS:
#   bash scripts/ios/battery-health.sh PHONE_IP
# Result of the look: research/battery/MMDD-HHMM.txt (gitignored)
set -euo pipefail
[ $# -eq 1 ] || { sed -n 2,4p "$0"; exit 2; }
S=$(cd "$(dirname "$0")" && pwd); R=$(cd "$S/../.." && pwd); U=$R/../relish-userland/ios/jb; ip=$1; B=/var/local/bin
W=$(mktemp -d /tmp/bhealth.XXXXXX); trap 'rm -rf "$W"' EXIT
p() { ssh -o LogLevel=ERROR -o ConnectTimeout=8 -o ServerAliveInterval=10 -o HostName="$ip" guac "PATH=\$PATH:/usr/sbin:/sbin; $1" 2> >(grep -v '^debug1:' >&2); }
put() { p "cat > $2.new && chmod 755 $2.new" < "$1"; [ "$(cksum < "$1")" = "$(p "cksum < $2.new" </dev/null)" ] || { echo "$2 did not arrive whole"; exit 1; }; p "mv $2.new $2" </dev/null; }
xcrun --sdk iphoneos clang -arch arm64 -mios-version-min=16.0 -isysroot "$(xcrun --sdk iphoneos --show-sdk-path)" -O2 -Wall -o "$W/perfstate" "$U/perfstate.c" -framework CoreFoundation
codesign -f -s - --entitlements "$U/perfstate-ents.plist" "$W/perfstate"
p true </dev/null || { echo "phone not reached at $ip"; exit 1; }
echo "== before"; p "$B/perfstate" </dev/null || true
p 'sysctl -n kern.sweet_gauge' </dev/null | cut -c1-600
put "$W/perfstate" $B/perfstate; put "$U/sweet-mgfix.sh" $B/sweet-mgfix
echo "== the state file"; r=0; p "$B/perfstate 1" </dev/null || r=$?
[ $r = 0 ] || [ $r = 3 ] || echo "NOT MADE: the lines above say why"
p 'killall Preferences 2>/dev/null; killall cfprefsd; sync' </dev/null || true
mkdir -p "$R/research/battery"; O=$R/research/battery/$(date +%m%d-%H%M).txt
echo; echo "NOW on the phone: Settings > Battery > Battery Health, and leave it open (40 s)"
p "$B/oslog -t 40 -l Preferences powerd thermalmonitord cfprefsd" </dev/null > "$O" || true
echo "== what the page said"; grep -aiE "health|managementstate|current state|powerlogd|auth|capacity|unavail" "$O" | grep -avE "entitle|nw_|boringssl" | cut -c1-230 | sort -u -k4 | tail -45 || true
p "$B/perfstate; ls -la /private/var/containers/Shared/SystemGroup | grep -i power" </dev/null || true
echo "BATTERY HEALTH DONE: ${O#"$(cd "$R/.." && pwd)"/}"
