#!/bin/bash
# Settings > General > iPhone Storage (relish-userland/ios/settings/relish-storaged.m measures; why, is written there). On the Mac:
#   bash scripts/ios/storage-install.sh PHONE_IP           build, install, and print the sizes it finds; Settings has them after the next restart
#   bash scripts/ios/storage-install.sh PHONE_IP --check   after that restart: records 40 s while you open the page, shows what each side did
# No boot image needed. App and root script install it too (app-install.sh, mkios27root-mac.sh).
set -euo pipefail
[ $# -ge 1 ] || { sed -n 2,5p "$0"; exit 2; }
ip=$1; S=$(cd "$(dirname "$0")" && pwd); P=$(cd "$S/../.." && pwd); U=$(cd "$P/../relish-userland/ios" && pwd); L=/System/Library/xpc/launchd.plist
p() { ssh -o LogLevel=ERROR -o ConnectTimeout=8 -o HostName="$ip" guac "PATH=\$PATH:/usr/sbin:/sbin; $1" 2> >(grep -v '^debug1:' >&2); }
p true </dev/null || { echo "phone not reached at $ip"; exit 1; }
if [ "${2:-}" = --check ]; then
	O=$P/research/storage/$(date +%m%d-%H%M); mkdir -p "$O"
	echo "Now open Settings > General > iPhone Storage and leave it open (40 s)"
	p '/var/local/bin/oslog -t 40' </dev/null > "$O/oslog.txt" || true
	p 'ps ax -o pid,etime,command | grep "[r]elish-storaged"; echo "== the measuring program"; tail -25 /var/local/relish-storaged.out; echo "== crash reports"
		for d in /var/mobile/Library/Logs/CrashReporter /Library/Logs/CrashReporter; do ls -t "$d" 2>/dev/null | grep -E "^(Preferences|relish-storaged|storagedatad|deleted)" | head -4; done' </dev/null | tee "$O/phone.txt"
	echo "== the system log about it"; grep -aiE "spaceattrib|StorageSettings|StorageUI|StorageData|SAAppSizer|relish-storaged" "$O/oslog.txt" | cut -c1-220 | tail -30 || true
	echo "saved in $O"; exit 0
fi
W=$(mktemp -d /tmp/storage.XXXXXX); trap 'rm -rf "$W"' EXIT
put() {	# FILE PATH MODE: whole or not at all
	p "cat > $2.new && chmod $3 $2.new" < "$1"
	[ "$(cksum < "$1")" = "$(p "cksum < $2.new" </dev/null)" ] || { echo "$2 did not arrive whole: not used"; exit 1; }
	p "mv $2.new $2" </dev/null
}
echo "== build"
xcrun --sdk iphoneos clang -arch arm64 -mios-version-min=16.0 -isysroot "$(xcrun --sdk iphoneos --show-sdk-path)" -O2 -Wall -fobjc-arc -o "$W/relish-storaged" "$U/settings/relish-storaged.m" -framework Foundation
codesign -f -s - "$W/relish-storaged"
echo "== install, and measure once (iOS itself takes the longest)"
put "$W/relish-storaged" /var/local/bin/relish-storaged 755
p '/var/local/bin/relish-storaged print 2>&1' </dev/null
echo "== Settings asks it from the next restart on"
p "cat $L" </dev/null > "$W/l.plist"
python3 "$S/launchd-add-job.py" "$W/l.plist" "$W/l2.plist" storaged
put "$W/l2.plist" $L 644
p 'killall relish-storaged 2>/dev/null; sync; true' </dev/null
echo "INSTALLED. Restart the phone:"
echo "  ssh -o HostName=$ip guac \"/var/local/bin/relish-settingsd do restart\""
