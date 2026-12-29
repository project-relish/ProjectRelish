#!/bin/bash
# What iOS does when a CarPlay screen tries to connect: records two minutes of the phone. On the Mac:
#   bash scripts/ios/carplay-log.sh PHONE_IP
# Changes nothing on the phone. Result: research/carplay/MMDD-HHMM/ (gitignored: system logs, names of devices nearby).
#   summary.txt  the lines about CarPlay, accessories, Bluetooth and Wi-Fi     log.txt  all lines of those programs
set -u
[ $# -eq 1 ] || { sed -n 2,5p "$0"; exit 2; }
R=$(cd "$(dirname "$0")/../.." && pwd); O=$R/research/carplay/$(date +%m%d-%H%M); ip=$1
p() { ssh -C -o LogLevel=ERROR -o ConnectTimeout=8 -o HostName="$ip" guac "$@"; }
p true </dev/null || { echo "phone not reached at $ip"; exit 1; }
W=$(mktemp -d /tmp/carplay.XXXXXX); trap 'rm -rf "$W"' EXIT; mkdir -p "$O"
# may this iPhone model do CarPlay at all, as iOS sees it
cat > "$W/mg.c" <<'C'
#include <CoreFoundation/CoreFoundation.h>
#include <dlfcn.h>
#include <stdio.h>
int main(void) {
	void *h = dlopen("/usr/lib/libMobileGestalt.dylib", RTLD_NOW);
	CFTypeRef (*ask)(CFStringRef) = h ? (CFTypeRef (*)(CFStringRef))dlsym(h, "MGCopyAnswer") : NULL;
	CFStringRef k[] = { CFSTR("StarkCapability"), CFSTR("ProductType"), CFSTR("wifi"), CFSTR("bluetooth") };
	for (int i = 0; ask && i < 4; i++) { CFTypeRef v = ask(k[i]); CFStringRef s = CFStringCreateWithFormat(NULL, NULL, CFSTR("gestalt %@: %@"), k[i], v);
		char b[200] = ""; CFStringGetCString(s, b, sizeof(b), kCFStringEncodingUTF8); puts(b); }
	return 0;
}
C
xcrun --sdk iphoneos clang -arch arm64 -mios-version-min=16.0 -framework CoreFoundation -o "$W/mg" "$W/mg.c" && codesign -f -s - "$W/mg" 2>/dev/null
p 'cat > /var/local/bin/relish-mg && chmod 755 /var/local/bin/relish-mg && /var/local/bin/relish-mg; rm -f /var/local/bin/relish-mg' < "$W/mg" | tee "$O/state.txt"
p 'ps axo pid,etime,comm | grep -E "bluetoothd|btbridge|accessoryd|carkitd|CarPlay|wifid|wland|airplay|AirPlay" | grep -v grep; tail -5 /var/local/wifi-events.log' </dev/null | tee -a "$O/state.txt"
from=$(date "+%Y-%m-%d %H:%M:%S")
echo "== NOW: 1. Settings > Bluetooth: forget the CarPlay screen if it is there. 2. Pair with it. 3. Say yes to everything. 4. Settings > General > CarPlay."
echo "        Recording for two minutes."
for i in $(seq 1 12); do sleep 10; echo "   $((i * 10)) s"; done
echo "STOP. Fetching the log (a minute or two)"
A=$W/c.logarchive; mkdir -p "$A"
p 'cd /private/var/db && { find uuidtext diagnostics/timesync -type f 2>/dev/null; for d in Persist Special Signpost HighVolume; do ls -t diagnostics/$d/*.tracev3 2>/dev/null | head -3; done; } | tar -cf - -T -' </dev/null | tar -xf - -C "$W"
cp -R "$W/diagnostics/." "$A/"; cp -R "$W/uuidtext/." "$A/"
plutil -create xml1 "$A/Info.plist"; plutil -insert OSArchiveVersion -integer 4 "$A/Info.plist"
log show --archive "$A" --start "$from" --style compact --info --debug --predicate 'process IN {"bluetoothd", "accessoryd", "carkitd", "CarPlay", "wifid", "CarPlaySetup", "mediaserverd", "audiomxd", "airplayd", "AirPlayXPCHelper", "SpringBoard", "Preferences"}' > "$O/log.txt" 2>"$O/log-errors.txt"
p 'tail -c 60000 /var/local/btbridge.out 2>/dev/null || tail -c 60000 /var/local/btbridge.log' </dev/null > "$O/btbridge.txt" 2>/dev/null
grep -iE "carplay|carkit|stark|iap2|wirelessIAP|accessory.*(connect|auth|cert)|MFAA.*(auth|cert|fail)|pairing|SDP|WiFiCredential|error|fail" "$O/log.txt" | grep -viE "CloudKit|audioaccessoryd|widget|iCloud" > "$O/summary.txt"
echo "== CarPlay and accessories, the first 70 lines"; grep -iE "carplay|carkit|stark|iap2|accessoryd|WiFiCredential" "$O/summary.txt" | cut -c1-230 | awk '{k = $0; sub(/^[^ ]+ [^ ]+ /, "", k); if (!seen[k]++) print}' | head -70
wc -l "$O/log.txt" "$O/summary.txt"; echo "saved in $O"
