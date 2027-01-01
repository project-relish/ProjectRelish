#!/bin/bash
# Signatures for Stocks (prices and news), the Weather widget, looking around in the App Store, and Siri's login: relish-signd makes them on the phone with Apple's own code,
# because iOS's FairPlay code fails there (-42184). Source and explanation: relish-userland/ios/signd. On the Mac:
#   bash scripts/ios/signd-install.sh --check          no phone: does Apple accept a signer that calls itself Relish?
#   bash scripts/ios/signd-install.sh PHONE_IP         build and install; no reboot, no respring
#   bash scripts/ios/signd-install.sh PHONE_IP --look     changes nothing: is the signer running, does it sign, do the programs load its library
#   bash scripts/ios/signd-install.sh PHONE_IP --test [Stocks|AppStore|Siri]  open the app when it says so: what it asked for, what failed
# Needs Xcode, and: brew install go cmake. Everything downloaded (ipatool's and Unicorn's source, four files of Apple's OS X
# 10.9 update from Apple) stays on this Mac and the phone, never in a repo. No sudo.
set -euo pipefail
[ $# -ge 1 ] || { sed -n 2,10p "$0"; exit 2; }
S=$(cd "$(dirname "$0")" && pwd); top=$(cd "$S/../../.." && pwd); src=$top/relish-userland/ios/signd
B=$top/build/signd; NAME="Relish/1.0"
LOWER=${LOWER_MACHO:-$top/relish-shim/tools/pac/lower-macho.py}
D=/var/local/signd; LIB=/usr/lib/relishsign.dylib
APPLE="CommerceKit CommerceCore CoreFP CoreFP.icxs"
MACCACHE=$HOME/Library/Caches/ipatool/sap/apple-assets-v2
step() { printf '\n== %s\n' "$*"; }
ip=$1
p() { ssh -o LogLevel=ERROR -o ConnectTimeout=8 -o HostName="$ip" guac "$@" 2> >(grep -v "^debug1:" >&2); }

if [ "${2:-}" = --look ]; then
	p "true" </dev/null || { echo "phone not reached at $ip"; exit 1; }
	step "the signer"
	p "sw_vers -productVersion 2>/dev/null || true; ls -l /var/local/bin/relish-signd $LIB $D $D/Library/Caches/ipatool/sap/apple-assets-v2 2>&1; ls -l /var/run/relish-signd.sock 2>&1; ps -axo pid,rss,etime,comm | grep relish-signd || echo 'NOT RUNNING'; tail -45 $D/log" </dev/null | cut -c1-220
	step "a signature now, by itself"
	p "/var/local/bin/relish-signd -check -home $D -roots $D/roots.pem 2>&1 | tail -5" </dev/null || true
	step "who loads $LIB"
	F=/System/Library/PrivateFrameworks
	p "for f in /Applications/AppStore.app/AppStore $F/AppStoreDaemon.framework/Support/appstored $F/AppStoreComponents.framework/Support/appstorecomponentsd $F/JetCore.framework/Support/jetpackassetd $F/AssistantServices.framework/assistantd /Applications/Stocks.app/Stocks $F/NewsDaemon.framework/newsd /System/Library/ExtensionKit/Extensions/ProductPageExtension.appex/ProductPageExtension; do grep -q $LIB \$f && echo \"yes  \$f\" || echo \"NO   \$f\"; done; /var/local/bin/lsreg -t com.apple.AppStore 2>&1; ls -d /private/var/containers/Bundle/Application/*/AppStore.app 2>/dev/null" </dev/null || true
	exit 0
fi

if [ "${2:-}" = --test ]; then
	app=${3:-Stocks}
	case $app in
	Stocks) kill="Stocks StocksWidget newsd"; watch="Stocks newsd"; secs=50; todo="open Stocks, tap one stock, then leave it open";;
	AppStore) kill="AppStore appstored appstorecomponentsd jetpackassetd"; secs=80
		watch="AppStore appstored appstorecomponentsd jetpackassetd amsaccountsd ProductPageExtension"
		todo="open the App Store, wait on Today; if something shows, tap Search and look for an app; leave it open";;
	Siri) kill="Siri assistantd assistant_service"; secs=120
		watch="assistantd Siri assistant_service assistant_cdmd localspeechrecognition"
		todo="ask Siri something only the internet knows (who won the 1998 World Cup?), by voice, then typed";;
	*) echo "Stocks, AppStore or Siri"; exit 2;;
	esac
	O=$top/ProjectRelish/research/signd/$app-$(date +%m%d-%H%M); mkdir -p "$O"
	mark=true; [ $app != Siri ] || mark="touch /var/tmp/relish-siri-test; chmod 644 /var/tmp/relish-siri-test"
	p "$mark; killall $kill 2>/dev/null; ps -axo pid,rss,comm | grep relish-signd || echo 'the signer is NOT running'; wc -l < $D/log > /var/tmp/signd-from" </dev/null
	(p "for t in /var/local/bin/oslog /usr/local/bin/oslog; do [ -x \$t ] && exec \$t -t $((secs + 20)) -l $watch; done" </dev/null > "$O/oslog.txt" || true) &
	rec=$!
	echo "== NOW: $todo."
	echo "== PRESS ENTER HERE when you are done (it stops by itself after $secs s)."
	trap : INT	# Ctrl-C: the same, but tee is gone then; the files are saved first
	if [ -r /dev/tty ]; then read -r -t $secs _ </dev/tty || true; else sleep $secs; fi
	p 'killall oslog 2>/dev/null; rm -f /var/tmp/relish-siri-test' </dev/null || true
	wait $rec || true
	p "cat $D/log" </dev/null > "$O/signd-all.txt" || true
	p "tail -n +\$((\$(cat /var/tmp/signd-from) + 1)) $D/log" </dev/null > "$O/signd.txt" || true
	p 'for d in /var/mobile/Library/Logs/CrashReporter /Library/Logs/CrashReporter; do ls -lt $d 2>/dev/null | grep "[.]ips" | head -4; done' </dev/null > "$O/crashes.txt" || true
	step "the signer"; tail -40 "$O/signd.txt" | cut -c1-200
	step "answers from Apple (status, how many)"
	grep -aoE "received response, status [0-9]+" "$O/oslog.txt" | awk '{print $4}' | sort | uniq -c || true
	step "newest crash reports"; cat "$O/crashes.txt"
	step "errors"
	grep -aiE " (Er|Ft) |fail|HTTP.?[45]|status.?code|escal" "$O/oslog.txt" | cut -c14-300 | sed -E 's/\[[0-9]+[^]]*\]//; s/[0-9A-F]{8}(-[0-9A-F]{4})?[-0-9A-F_]*/U/g; s/0x[0-9a-f]+/X/g' | sort | uniq -c | sort -rn | head -45 || true
	wc -l "$O/oslog.txt"; echo "saved in $O"
	exit 0
fi

for t in go cmake xcrun; do command -v $t >/dev/null || { echo "missing: $t (brew install go cmake; Xcode)"; exit 1; }; done
for f in "$src/main.go" "$LOWER"; do [ -f "$f" ] || { echo "missing: $f"; exit 1; }; done
mkdir -p "$B"

step "ipatool's signing engine (source, checked by Go)"
if [ ! -f "$B/ipatool/go.mod" ]; then
	(cd "$B" && go mod download github.com/majd/ipatool/v2@v2.7.0)
	mkdir -p "$B/ipatool"
	cp -R "$(go env GOMODCACHE)/github.com/majd/ipatool/v2@v2.7.0/." "$B/ipatool"
	chmod -R u+w "$B/ipatool"
fi
# it introduces itself to Apple as Apple Configurator on a Mac; this one says what it is
python3 - "$B/ipatool/pkg/http/constants.go" "$NAME" <<'P'
import re, sys
t = open(sys.argv[1]).read()
n, k = re.subn(r'(DefaultUserAgent\s*=\s*)"[^"]*"', r'\1"%s"' % sys.argv[2], t)
assert k == 1, "the name was not found: ipatool changed"
open(sys.argv[1], "w").write(n)
P
# Siri's login may have no hardware ID; the engine insists on one
python3 - "$B/ipatool/internal/sap/machine/machine.go" <<'P'
import sys
t = open(sys.argv[1]).read()
old, new = "if len(hardwareID) == 0 || len(hardwareID) > 20 {", "if len(hardwareID) > 20 {"
assert t.count(old) + t.count(new) == 1, "the hardware ID's check was not found: ipatool changed"
open(sys.argv[1], "w").write(t.replace(old, new))
P
! grep -rn "Configurator" --include=*.go "$B/ipatool/internal/sap" "$B/ipatool/pkg/http" || { echo "still calls itself Configurator: stopped"; exit 1; }
mkdir -p "$B/ipatool/cmd/relish-signd"; cp "$src"/{main,sessions,memory_ios,memory_other}.go "$B/ipatool/cmd/relish-signd/"
cp "$src/sap_sessions.go" "$B/ipatool/internal/sap/relish_sessions.go"
echo "calls itself: $NAME"

if [ "$ip" = --check ]; then
	step "one setup with Apple and one signature, on this Mac (the first time it downloads Apple's files)"
	(cd "$B/ipatool" && go run ./cmd/relish-signd -check)
	exit
fi
[ -f "$MACCACHE/CoreFP" ] || { echo "run this first: bash scripts/ios/signd-install.sh --check"; exit 1; }
p true </dev/null || { echo "phone not reached at $ip"; exit 1; }

W=$(mktemp -d /tmp/signd.XXXXXX); trap 'rm -rf "$W"' EXIT
SDK=$(xcrun --sdk iphoneos --show-sdk-path); CLANG=$(xcrun --sdk iphoneos --find clang)
if [ ! -f "$B/unicorn/libunicorn.a" ]; then
	step "Unicorn 2.1.4 for iOS (once, a few minutes; output in $B/unicorn.log)"
	curl -fsSL --retry 3 https://github.com/unicorn-engine/unicorn/archive/refs/tags/2.1.4.tar.gz -o "$W/u.tgz"
	echo "ea8863f095a0136388694e5a6063afd9bb7650e30243dd6251af59c5ce5601f4  $W/u.tgz" | shasum -a 256 -c -
	tar -xzf "$W/u.tgz" -C "$W"
	patch -d "$W/unicorn-2.1.4" -p1 < "$B/ipatool/tools/patches/unicorn-ios.patch"
	(	export SDKROOT=$SDK CC=$CLANG IPHONEOS_DEPLOYMENT_TARGET=16.0 ARCHFLAGS='-arch arm64'
		cmake -S "$W/unicorn-2.1.4" -B "$W/ub" -DCMAKE_SYSTEM_NAME=iOS -DCMAKE_OSX_SYSROOT="$SDK" -DCMAKE_OSX_ARCHITECTURES=arm64 \
			-DCMAKE_OSX_DEPLOYMENT_TARGET=16.0 -DCMAKE_C_FLAGS='-target arm64-apple-ios16.0' -DCMAKE_BUILD_TYPE=Release \
			-DBUILD_SHARED_LIBS=OFF -DUNICORN_ARCH=x86 -DUNICORN_BUILD_TESTS=OFF -DUNICORN_INSTALL=OFF &&
		cmake --build "$W/ub" --parallel "$(sysctl -n hw.ncpu)" ) > "$B/unicorn.log" 2>&1 ||
		{ tail -30 "$B/unicorn.log"; echo "Unicorn did not build; nothing installed"; exit 1; }
	mkdir -p "$B/unicorn"; cp "$W/ub/libunicorn.a" "$B/unicorn/libunicorn.a"
fi

step "relish-signd and relishsign.dylib"
(	cd "$B/ipatool"
	export SDKROOT=$SDK CC=$CLANG IPHONEOS_DEPLOYMENT_TARGET=16.0 GOOS=ios GOARCH=arm64 CGO_ENABLED=1
	export CGO_LDFLAGS="-Wl,-force_load,$B/unicorn/libunicorn.a -Wl,-export_dynamic"
	go build -trimpath -ldflags='-s -w' -o "$W/relish-signd" ./cmd/relish-signd )
cat > "$W/signd.plist" <<'P'
<?xml version="1.0" encoding="UTF-8"?>
<!DOCTYPE plist PUBLIC "-//Apple//DTD PLIST 1.0//EN" "http://www.apple.com/DTDs/PropertyList-1.0.dtd">
<plist version="1.0"><dict>
	<key>dynamic-codesigning</key><true/>
	<key>com.apple.private.security.no-container</key><true/>
</dict></plist>
P
codesign -f -s - -i org.relish.signd --entitlements "$W/signd.plist" "$W/relish-signd"
"$CLANG" -arch arm64e -mios-version-min=16.0 -isysroot "$SDK" -O2 -Wall -fobjc-arc -dynamiclib -install_name $LIB \
	-o "$W/relishsign.dylib" "$src/relishsign.m" -framework Foundation -Wl,-not_for_dyld_shared_cache
codesign -f -s - "$W/relishsign.dylib"
python3 "$LOWER" "$W/relishsign.dylib"
security find-certificate -a -p /System/Library/Keychains/SystemRootCertificates.keychain > "$W/roots.pem"

put() {	# FILE PATH MODE: whole or not at all
	p "cat > '$2.new' && chmod $3 '$2.new'" < "$1"
	[ "$(cksum < "$1")" = "$(p "cksum < '$2.new'" </dev/null)" ] || { echo "$2 did not arrive whole: not used"; exit 1; }
	p "mv '$2.new' '$2'; ls -l '$2'" </dev/null
}
step "on the phone: the signer and Apple's four files"
A=$D/Library/Caches/ipatool/sap/apple-assets-v2
p "mkdir -p $A /var/local/bin" </dev/null
for f in $APPLE; do
	[ "$(cksum < "$MACCACHE/$f")" = "$(p "cksum < $A/$f 2>/dev/null" </dev/null || true)" ] || put "$MACCACHE/$f" "$A/$f" 644
done
put "$W/roots.pem" $D/roots.pem 644
put "$W/relish-signd" /var/local/bin/relish-signd 755
put "$W/relishsign.dylib" $LIB 755

step "it starts with the phone"
L=/System/Library/xpc/launchd.plist
p "cat $L" </dev/null > "$W/l.plist"
python3 "$S/launchd-add-job.py" "$W/l.plist" "$W/l2.plist" signd
put "$W/l2.plist" $L 644

# not amsaccountsd: it signs people in, which is not what this is for
step "the apps and services load relishsign.dylib"
F=/System/Library/PrivateFrameworks
for f in /Applications/Stocks.app/Stocks /Applications/Stocks.app/PlugIns/StocksWidget.appex/StocksWidget \
	$F/NewsDaemon.framework/newsd /Applications/Weather.app/PlugIns/WeatherWidget.appex/WeatherWidget \
	/Applications/AppStore.app/AppStore $F/AppStoreDaemon.framework/Support/appstored \
	$F/AppStoreComponents.framework/Support/appstorecomponentsd $F/JetCore.framework/Support/jetpackassetd \
	/System/Library/ExtensionKit/Extensions/ProductPageExtension.appex/ProductPageExtension \
	$F/AssistantServices.framework/assistantd; do
	has=$(p "[ -f $f ] || { echo none; exit 0; }; grep -q $LIB $f && echo loaded || echo no" </dev/null)
	case $has in
	none) echo "NOT FOUND on the phone, left out: $f"; continue;;
	loaded) echo "loads it already: $f"; continue;;
	esac
	n=$(basename $f)
	p "cat $f" </dev/null > "$W/$n"
	id=$(codesign -dv "$W/$n" 2>&1 | sed -n 's/^Identifier=//p')
	codesign -d --entitlements :- "$W/$n" > "$W/$n.ents" 2>/dev/null || true
	[ -n "$id" ] && [ -s "$W/$n.ents" ] || { echo "$f: its identity or entitlements could not be read, left out"; continue; }
	python3 "$S/insert-dylib.py" "$W/$n" $LIB --weak --make-room || { echo "$f: left out"; continue; }
	codesign -f -s - -i "$id" --entitlements "$W/$n.ents" "$W/$n"
	p "[ -f $f.pre-sign ] || cp -p $f $f.pre-sign" </dev/null
	put "$W/$n" $f 755
done

step "start it now"
mkdir -p "$top/ProjectRelish/research/signd"	# what it said so far would be gone otherwise
p "cat $D/log 2>/dev/null" </dev/null > "$top/ProjectRelish/research/signd/before-$(date +%m%d-%H%M).txt" || true
p 'killall relish-signd 2>/dev/null; killall Stocks StocksWidget WeatherWidget newsd AppStore appstored appstorecomponentsd jetpackassetd ProductPageExtension assistantd 2>/dev/null; sync; : > /var/local/signd/log; sleep 13
ps -axo comm | grep -q relish-signd || { (trap "" HUP; exec /var/local/bin/relish-signd -home /var/local/signd -roots /var/local/signd/roots.pem >> /var/local/signd/log 2>&1 </dev/null) & }
i=0; while [ $i -lt 45 ] && ! grep -qE "ready:|REFUSED" /var/local/signd/log; do sleep 2; i=$((i + 1)); done
ps -axo pid,rss,time,comm | grep relish-signd || echo "NOT RUNNING"; tail -12 /var/local/signd/log' </dev/null
printf '\nINSTALLED if a "ready" line is above. No reboot needed.\n'
