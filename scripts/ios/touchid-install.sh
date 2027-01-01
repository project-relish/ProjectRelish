#!/bin/bash
# Touch ID in apps (locked notes, locked apps, passwords) with the sensor under the screen: relish-userland/ios/settings/touchid.m. On the Mac:
#   bash scripts/ios/touchid-install.sh PHONE_IP          build and install; after an iOS update again. Needs finger-install.sh before and a kernel from relish140
#   bash scripts/ios/touchid-install.sh --build FOLDER    only build relish-touchid.dylib into FOLDER
#   bash scripts/ios/touchid-install.sh PHONE_IP --log    what coreauthd, the helper, the kernel and iOS said in the last 10 minutes (also about locked apps)
#   bash scripts/ios/touchid-install.sh PHONE_IP --undo   coreauthd as Apple made it
# As prefs-install.sh does with Settings: coreauthd's program gets one more library to load, a "weak" one; Apple's stays beside it as coreauthd.pre-relish.
set -euo pipefail
[ $# -ge 1 ] || { sed -n 2,7p "$0"; exit 2; }
ip=$1; S=$(cd "$(dirname "$0")" && pwd); R=$(cd "$S/../../.." && pwd); U=$R/relish-userland/ios/settings
LOWER=${LOWER_MACHO:-$R/relish-shim/tools/pac/lower-macho.py}; P=/System/Library/Frameworks/LocalAuthentication.framework/Support/coreauthd; L=/usr/lib/relish-touchid.dylib
p() { ssh -o LogLevel=ERROR -o ConnectTimeout=8 -o HostName="$ip" guac "PATH=\$PATH:/usr/sbin:/sbin; $1"; }
if [ "${2:-}" = --undo ]; then
	p "[ -f $P.pre-relish ] && cp -p $P.pre-relish $P.new && mv $P.new $P; rm -f $L; killall coreauthd 2>/dev/null; ls -l $P*" </dev/null
	exit 0
fi
if [ "${2:-}" = --log ]; then
	O=$S/../../research/fingerprint/apps-$(date +%m%d-%H%M); mkdir -p "$O"
	p 'echo "== coreauthd"; ps ax -o pid,user,etime,command | grep -E "[c]oreauthd|[a]ppprotectiond|[r]elish-fpd|[C]oreAuthUI"; grep "TOUCHID\[" /var/local/gl.log | tail -40
		echo "== helper"; tail -20 /var/local/relish-fpd.out; echo "== kernel"; sysctl kern.sweet_acm_bio kern.sweet_acm_state kern.sweet_passcode_state kern.version
		dmesg | grep -a "SWEET ACM" | grep -aE "VerifyPolicy|finger|Credential" | tail -40' </dev/null 2>&1 | tee "$O/short.txt"
	echo "== iOS's own log (a minute)"
	A=$O/ti.logarchive; mkdir -p "$A" "$O/w"
	p 'cd /private/var/db && { find uuidtext diagnostics/timesync -type f 2>/dev/null; for d in Persist Special Signpost HighVolume; do ls -t diagnostics/$d/*.tracev3 2>/dev/null | head -3; done; } | tar -cf - -T -' </dev/null | tar -xf - -C "$O/w" || true
	mv "$O/w/diagnostics"/* "$O/w/uuidtext"/* "$A/"; rm -rf "$O/w"
	plutil -create xml1 "$A/Info.plist"; plutil -insert OSArchiveVersion -integer 4 "$A/Info.plist"
	log show --archive "$A" --start "$(date -v-10M "+%Y-%m-%d %H:%M:%S")" --style compact --info --debug --predicate 'process IN {"coreauthd", "appprotectiond", "CoreAuthUI", "AppProtectionUIHost", "MobileNotes"} AND (subsystem CONTAINS "LocalAuth" OR subsystem CONTAINS[c] "appprotection" OR subsystem CONTAINS "BiometricKit") OR (process == "SpringBoard" AND (subsystem CONTAINS[c] "appprotection" OR eventMessage CONTAINS[c] "app protection"))' > "$O/ios.txt" 2>&1 || true
	wc -l < "$O/ios.txt" | xargs echo "lines:"; echo "SAVED: $O"
	exit 0
fi
W=$(mktemp -d /tmp/relishtouch.XXXXXX); trap 'rm -rf "$W"' EXIT
put() {	# FILE PATH: whole or not at all
	p "cat > $2.new && chmod 755 $2.new" < "$1"
	[ "$(cksum < "$1")" = "$(p "cksum < $2.new" </dev/null)" ] || { echo "$2 did not arrive whole: not used"; exit 1; }
	p "mv $2.new $2" </dev/null
}
xcrun --sdk iphoneos clang -arch arm64e -mios-version-min=16.0 -isysroot "$(xcrun --sdk iphoneos --show-sdk-path)" -O2 -Wall -fobjc-arc -dynamiclib \
	-install_name $L -o "$W/relish-touchid.dylib" "$U/touchid.m" "$U/touchdev.m" "$U/ask.m" -framework Foundation -Wl,-not_for_dyld_shared_cache
codesign -f -s - "$W/relish-touchid.dylib"
python3 "$LOWER" "$W/relish-touchid.dylib"
if [ "$ip" = --build ]; then mkdir -p "$2"; cp "$W/relish-touchid.dylib" "$2/"; echo "== built into $2"; exit 0; fi
p 'sysctl -n kern.sweet_acm_bio >/dev/null 2>&1' </dev/null || echo "NOTE: this kernel is too old for it (relish140): apps go on asking for the passcode until then"
put "$W/relish-touchid.dylib" $L
if p "grep -q $L $P" </dev/null; then
	echo "coreauthd loads it already: only the library was replaced"
else
	p "cat $P" </dev/null > "$W/coreauthd"
	[ "$(cksum < "$W/coreauthd")" = "$(p "cksum < $P" </dev/null)" ] || { echo "coreauthd did not arrive whole: nothing changed"; exit 1; }
	python3 "$S/sbkeep-springboard.py" "$W/coreauthd" "$W/coreauthd.new" $L
	grep -q $L "$W/coreauthd.new" || { echo "there was no room in coreauthd: nothing changed"; exit 1; }
	p "cp -p $P $P.pre-relish" </dev/null
	put "$W/coreauthd.new" $P
fi
p 'touch /var/local/gl.log; chmod 666 /var/local/gl.log; killall coreauthd 2>/dev/null; sync' </dev/null || true
echo "TOUCH ID IN APPS INSTALLED"
