#!/bin/bash
# Relish's own programs (relish-userland: Wi-Fi, sound, Bluetooth, sensors, brightness, GPS ...) on Linux, without Xcode or Apple's SDK.
# Once: bash scripts/linux/setup.sh
#   bash scripts/linux/userland.sh                  what an iOS root needs -> ../relish-userland/ios/out (USERLAND_OUT for mkios27root-mac.sh)
#   bash scripts/linux/userland.sh macos            macOS's: Wi-Fi, sound, Bluetooth, brightness -> ../relish-userland/macos/out/macos
#   bash scripts/linux/userland.sh run COMMAND...   any of the other scripts with these tools, such as
#        bash scripts/linux/userland.sh run bash scripts/ios/helpers-install.sh PHONE_IP
# Not on Linux: what needs UIKit, Metal or IOSurface (the Relish app, the camera, the graphics driver, a few test programs).
set -euo pipefail
here=$(cd "$(dirname "$0")/../.." && pwd); top=$(dirname "$here"); U=$top/relish-userland
export RELISH_LINUX=$here/scripts/linux RELISH_LINUX_TOOLS=${RELISH_LINUX_TOOLS:-$top/build/linux-tools} RELISH_USER_SDK=1
[ -f "$RELISH_LINUX_TOOLS/user-sdk/ready" ] || { echo "userland.sh: run 'bash scripts/linux/setup.sh' first" >&2; exit 1; }
[ -d "$U/ios" ] || { echo "userland.sh: no $U: clone relish-userland beside this folder" >&2; exit 1; }
export PATH=$RELISH_LINUX/bin:$PATH
if [ ! -x "$RELISH_LINUX_TOOLS/machosign" ] || [ "$U/ios/settings/machosign.c" -nt "$RELISH_LINUX_TOOLS/machosign" ]; then	# for bin/codesign
	[ -f "$U/ios/settings/machosign.c" ] || { echo "userland.sh: relish-userland has no ios/settings/machosign.c: it is too old" >&2; exit 1; }
	E=$RELISH_LINUX_TOOLS/env
	cc -O1 -I"$U/ios/settings" -I"$E/include" -o "$RELISH_LINUX_TOOLS/machosign" "$RELISH_LINUX/machosign-main.c" "$U/ios/settings/machosign.c" \
		-L"$E/lib" -lcrypto -Wl,-rpath,"$E/lib"
fi
case "${1:-ios}" in
run) shift; [ $# -gt 0 ] || { echo "run what?" >&2; exit 2; }; exec "$@" ;;
macos) cd "$U/macos"; ONLY=helpers exec sh build-macos.sh ;;
ios) ;;
*) sed -n 2,9p "$0"; exit 2 ;;
esac
# ios/build.sh stops at the first program that cannot be built; here it goes on, and what a root needs is looked for afterwards
NEED="wland netsvc wifisvc adspd slpid tfa btbridge sweet-displayd sweet-gnssfeed sweet-bars rebootbl mgtool mgq spinwatch torchd oslog perfstate lsreg
	libsweet-skquiet.dylib HakiosAudio.driver/HakiosAudio"
cd "$U/ios"; mkdir -p out; log=$PWD/out/linux-build.log; mark=$(mktemp); trap 'rm -f "$mark"' EXIT
echo "== relish-userland/ios (a minute; all of it is in $log)"
sed -e '/^set -e$/d' -e 's/^cd "\$(dirname "\$0")"$//' build.sh | sh > "$log" 2>&1 || true
bad=0
for f in $NEED; do [ out/$f -nt "$mark" ] || { echo "NOT BUILT: $f"; bad=1; }; done
grep -oE '^[^ ]+: (fatal )?error: .*' "$log" | grep -vE "'(UIKit|Metal|IOSurface|AVFoundation|AudioToolbox)/" | sort -u > "$mark.e" || true
if [ $bad = 1 ]; then head -20 "$mark.e"; grep -A4 '^Undefined symbols' "$log" | head -20 || true; rm -f "$mark.e"; exit 1; fi
rm -f "$mark.e"
echo "OK: $(echo $NEED | wc -w) programs in $PWD/out"
