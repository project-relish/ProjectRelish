#!/bin/bash
# Build and install the programs that drive hardware from iOS's side: wland (Wi-Fi), adspd (sound), slpid (sensors), btbridge
# (Bluetooth), sweet-displayd (brightness). On the Mac:
#   bash scripts/ios/helpers-install.sh PHONE_IP      they run from the next boot; the running ones are left alone
#   bash scripts/ios/helpers-install.sh PHONE_IP --modem-test   and the next boot leaves the 7T Pro 5G's modem alone, for modem-test.sh
# From relish82 on they wait for the hardware's interrupts; on an older kernel they ask it as before.
set -euo pipefail
[ $# -ge 1 ] || { sed -n 2,6p "$0"; exit 2; }
ip=$1; U=$(cd "$(dirname "$0")/../../../relish-userland/ios" && pwd)
p() { ssh -o LogLevel=ERROR -o ConnectTimeout=8 -o HostName="$ip" guac "$@"; }
W=$(mktemp -d /tmp/helpers.XXXXXX); trap 'rm -rf "$W"' EXIT
cc() { xcrun --sdk iphoneos clang -arch arm64 -mios-version-min=16.0 -isysroot "$(xcrun --sdk iphoneos --show-sdk-path)" -O2 -Wall \
	-Wno-unused-function "$@"; }
cd "$U"
DSP="adsp/adspd.c adsp/edge.c wland/smem.c wland/qmi.c wland/pmem.c"
cc -Iwland -o "$W/adspd" $DSP
cc -Iwland -DSLPI -o "$W/slpid" $DSP
(cd wland && cc -o "$W/wland" wland.c smem.c pmem.c glink.c link.c qmi.c rmtfs.c pdmapper.c tftp.c scm.c wlfw.c radio.c ipnet.c \
	bridge.c dms.c gnss.c mdm.c -framework IOKit -framework CoreFoundation)
cc -Iwland -Ibt -o "$W/btbridge" bt/btbridge.c wland/pmem.c
cc -fobjc-arc -o "$W/sweet-displayd" jb/sweet-displayd.m -framework Foundation
codesign -f -s - "$W/adspd" "$W/slpid" "$W/wland" "$W/btbridge"
codesign -f -s - --entitlements jb/sweet-displayd-ents.plist "$W/sweet-displayd"
ALL="wland adspd slpid btbridge sweet-displayd"
echo "== built; copying"
for b in $ALL; do
	p "[ -f /var/local/bin/$b ] || { echo 'no /var/local/bin/$b on the phone'; exit 1; }; cat > /var/local/bin/$b.new && chmod 755 /var/local/bin/$b.new" < "$W/$b"
	[ "$(cksum < "$W/$b")" = "$(p "cksum < /var/local/bin/$b.new" </dev/null)" ] || { echo "$b did not arrive whole: nothing changed"; exit 1; }
done
p "cd /var/local/bin && for b in $ALL; do cp -p \$b \$b.prev && mv \$b.new \$b || exit 1; done; sync; ls -l $ALL" </dev/null
if [ "${2:-}" = --modem-test ]; then p ': > /var/local/modem-test; sync' </dev/null; echo "the next boot leaves the modem to modem-test.sh"; fi
echo "HELPERS INSTALLED: they run from the next boot"
