#!/bin/bash
# Build and install the programs that drive hardware from iOS's side: wland (Wi-Fi), adspd (sound), slpid (sensors), btbridge
# (Bluetooth), sweet-displayd (brightness). On the Mac:
#   bash scripts/ios/helpers-install.sh PHONE_IP      they run from the next boot; the running ones are left alone
#   bash scripts/ios/helpers-install.sh PHONE_IP --modem-test   and the next boot leaves the 7T Pro 5G's modem alone, for modem-test.sh
#   bash scripts/ios/helpers-install.sh --build FOLDER   only build them, into FOLDER (relish-server does this for the Relish app)
# From relish82 on they wait for the hardware's interrupts; on an older kernel they ask it as before.
set -euo pipefail
[ $# -ge 1 ] || { sed -n 2,7p "$0"; exit 2; }
ip=$1; out=${2:-}
[ "$ip" != --build ] || { [ -n "$out" ] || exit 2; mkdir -p "$out"; out=$(cd "$out" && pwd); echo "== the helpers"; }
U=$(cd "$(dirname "$0")/../../../relish-userland/ios" && pwd)
p() { ssh -o LogLevel=ERROR -o ConnectTimeout=8 -o HostName="$ip" guac "$@"; }
W=$(mktemp -d /tmp/helpers.XXXXXX); trap 'rm -rf "$W"' EXIT
cc() { xcrun --sdk iphoneos clang -arch arm64 -mios-version-min=16.0 -isysroot "$(xcrun --sdk iphoneos --show-sdk-path)" -O2 -Wall \
	-Wno-unused-function "$@"; }
cd "$U"
DSP="adsp/adspd.c adsp/edge.c wland/smem.c wland/qmi.c wland/pmem.c"
cc -Iwland -o "$W/adspd" $DSP
cc -Iwland -DSLPI -o "$W/slpid" $DSP
(cd wland && cc -o "$W/wland" wland.c smem.c pmem.c glink.c link.c qmi.c rmtfs.c pdmapper.c tftp.c scm.c wlfw.c radio.c ipnet.c \
	bridge.c dms.c gnss.c mdm.c gps5g.c -framework IOKit -framework CoreFoundation)
cc -Iwland -Ibt -o "$W/btbridge" bt/btbridge.c wland/pmem.c
cc -fobjc-arc -o "$W/sweet-displayd" jb/sweet-displayd.m -framework Foundation
codesign -f -s - "$W/adspd" "$W/slpid" "$W/wland" "$W/btbridge"
codesign -f -s - --entitlements jb/sweet-displayd-ents.plist "$W/sweet-displayd"
cc -fobjc-arc -o "$W/sweet-gnssfeed" jb/sweet-gnssfeed.m -framework Foundation -framework CoreLocation
codesign -f -s - --entitlements jb/simloc-ents.plist "$W/sweet-gnssfeed"
ALL="wland adspd slpid btbridge sweet-displayd sweet-gnssfeed"
if [ "$ip" = --build ]; then
	mkdir -p "$out" && for b in $ALL; do cp "$W/$b" "$out/$b"; done
	echo "== built into $out"; exit 0
fi
echo "== built; copying"
for b in $ALL; do
	p "[ -f /var/local/bin/$b ] || { echo 'no /var/local/bin/$b on the phone'; exit 1; }; cat > /var/local/bin/$b.new && chmod 755 /var/local/bin/$b.new" < "$W/$b"
	[ "$(cksum < "$W/$b")" = "$(p "cksum < /var/local/bin/$b.new" </dev/null)" ] || { echo "$b did not arrive whole: nothing changed"; exit 1; }
done
p "cd /var/local/bin && for b in $ALL; do cp -p \$b \$b.prev && mv \$b.new \$b || exit 1; done; sync; ls -l $ALL" </dev/null
# Settings > Wi-Fi > (i): the row that says 2.4, 5 or 6 GHz. Apple has it in iOS 27.2 behind a switch of its own that is not on ("WiFiBand")
F=/System/Library/FeatureFlags/Domain/WiFiSettingsKit.plist
if p "cat $F" </dev/null > "$W/flags" && python3 - "$W/flags" <<'P'
import plistlib, sys
raw = open(sys.argv[1], 'rb').read(); d = plistlib.loads(raw)
if d.get('WiFiBand', {}).get('Enabled') is True or 'WiFiType' not in d: sys.exit(1)
d['WiFiBand'] = {'Enabled': True}
plistlib.dump(d, open(sys.argv[1], 'wb'), fmt=plistlib.FMT_BINARY if raw[:6] == b'bplist' else plistlib.FMT_XML)
P
then
	p "cat > /var/tmp/flags && [ \"\$(cksum < /var/tmp/flags)\" = \"$(cksum < "$W/flags")\" ] && cat /var/tmp/flags > $F && rm -f /var/tmp/flags && sync" < "$W/flags" \
		&& echo "Settings shows the Wi-Fi band from the next boot" || echo "the Wi-Fi band in Settings: not changed"
fi
if [ "${2:-}" = --modem-test ]; then p ': > /var/local/modem-test; sync' </dev/null; echo "the next boot leaves the modem to modem-test.sh"; fi
echo "HELPERS INSTALLED: they run from the next boot"
