#!/bin/bash
# macOS: Wi-Fi, sound with the microphone, Bluetooth and brightness, from the same sources as on iOS (relish-userland/ios), in one go. On the Mac:
#   bash scripts/macos/macos27-helpers-install.sh PHONE_IP            build and install; they run from the next restart
#   bash scripts/macos/macos27-helpers-install.sh --build             only see that it compiles; no phone needed
#   bash scripts/macos/macos27-helpers-install.sh PHONE_IP --log      after a restart: what they say
# Sound also needs the clock read that is patched into macOS's shared cache (scripts/ios/tb24-patch.py), so that 24 MHz costs no kernel trap.
# FW=FOLDER: the phone's firmware (modem-all/adsp.*, bt/), when the phone has none yet; default by model, as macos27-extras.sh.
set -euo pipefail
[ $# -ge 1 ] || { sed -n 2,7p "$0"; exit 2; }
ip=$1; S=$(cd "$(dirname "$0")" && pwd); TOP=$(cd "$S/../../.." && pwd); U=$TOP/relish-userland/macos
p() { ssh -o LogLevel=ERROR -o ConnectTimeout=8 -o HostName="$ip" guacmac "$@"; }
if [ "${2:-}" = --log ]; then
	p 'ps ax -o pid,etime,%cpu,command | grep -E "[w]land|[a]dspd|[b]tbridge|[s]weet-bt|[b]luetoothd|[c]oreaudiod"
		echo "== clock"; sysctl kern.sweet_tb24 kern.sweet_tb24_traps; sleep 5; sysctl kern.sweet_tb24_traps
		echo "== sound"; tail -40 /var/local/adspd.out; system_profiler SPAudioDataType 2>/dev/null | head -40
		log show --last 5m --predicate "process CONTAINS \"coreaudiod\" OR eventMessage CONTAINS \"hakios\"" --style compact 2>/dev/null | grep -iE "hakios|error|fail" | tail -25
		echo "== Wi-Fi"; tail -25 /var/local/wland.out; ifconfig en0 | head -4
		/var/local/bin/sweet-bt status' </dev/null
	exit 0
fi
echo "== build"
(cd "$U" && ONLY=helpers sh build-macos.sh)
O=$U/out/macos
[ "$ip" != --build ] || { echo "BUILD OK (nothing was installed)"; exit 0; }
board=$(p 'sysctl -n kern.sweet_board 2>/dev/null || echo unknown' </dev/null)
case "$board" in
hotdogg) FW=${FW:-$TOP/../ios-hotdogg/backup/hotdogg-fw} ;;
guacamole) FW=${FW:-$TOP/../ios-sweet-latest/research/ios27.2/extras/fw} ;;
*) echo "this phone says it is \"$board\": is it running macOS?"; exit 1 ;;
esac
TFA=${TFA_CNT:-$TOP/../ios-sweet-latest/research/ios27.2/extras/fw/tfa98xx.cnt}
W=$(mktemp -d /tmp/macoshelpers.XXXXXX); trap 'rm -rf "$W"' EXIT
D=$W/d; mkdir -p "$D/bin" "$D/fw"
cp "$O/wland" "$O/adspd" "$O/tfa" "$O/btbridge" "$O/sweet-displayd" "$D/bin/"
cp "$U/bt/sweet-bt.sh" "$D/bin/sweet-bt"; cp "$U/macos/netsvc.sh" "$D/bin/netsvc"; chmod 755 "$D/bin/"*
cp -R "$O/HakiosAudio.driver" "$D/"
cp "$U/../ios/adsp/adspd.boot" "$D/adspd.boot"
have=$(p 'for f in adsp/adsp.mdt tfa98xx.cnt bt/crbtfw21.tlv bt/crnv21.bin; do [ -f /var/local/fw/$f ] && echo $f; done; true' </dev/null)
case "$have" in *adsp.mdt*) ;; *) [ -f "$FW/modem-all/adsp.mdt" ] || { echo "no sound firmware on the phone, nor in $FW"; exit 1; }
	mkdir -p "$D/fw/adsp"; cp "$FW"/modem-all/adsp.* "$D/fw/adsp/"; cp "$FW"/modem-all/adsp[ru]*.jsn "$D/fw/adsp/" 2>/dev/null || true; echo "sound firmware: from $FW" ;; esac
case "$have" in *tfa98xx.cnt*) ;; *) cp "$TFA" "$D/fw/" ;; esac
case "$have" in *crbtfw21.tlv*crnv21.bin*) ;; *) mkdir -p "$D/fw/bt"; cp "$FW"/bt/cr* "$D/fw/bt/"; echo "Bluetooth firmware: from $FW" ;; esac
job() {	# LABEL PROGRAM ARG LOG ENVKEY ENVVALUE [KEEPALIVE]
	cat > "$D/$1.plist" <<PL
<?xml version="1.0" encoding="UTF-8"?>
<!DOCTYPE plist PUBLIC "-//Apple//DTD PLIST 1.0//EN" "http://www.apple.com/DTDs/PropertyList-1.0.dtd">
<plist version="1.0"><dict>
<key>Label</key><string>$1</string>
<key>ProgramArguments</key><array><string>$2</string><string>$3</string></array>
<key>RunAtLoad</key><true/><key>KeepAlive</key>${7:-<true/>}<key>ThrottleInterval</key><integer>10</integer>
<key>EnvironmentVariables</key><dict><key>$5</key><string>$6</string></dict>
<key>POSIXSpawnType</key><string>Interactive</string>
<key>StandardOutPath</key><string>$4</string><key>StandardErrorPath</key><string>$4</string>
</dict></plist>
PL
	plutil -lint "$D/$1.plist" >/dev/null
}
job com.sweet.adspd /var/local/bin/adspd serve /var/local/adspd.out ADSPD_BOOT 30
job org.relish.bt /var/local/bin/sweet-bt run /var/local/sweet-bt.log RELISH 1 '<dict><key>SuccessfulExit</key><false/></dict>'

echo "== the clock read in the shared cache"
DIRS="/System/Volumes/Preboot/Cryptexes/OS/System/Library/dyld /System/Library/dyld"
found=
for f in $(p "for d in $DIRS; do [ -f \$d/dyld_shared_cache_arm64e.01 ] && { ls \$d/dyld_shared_cache_arm64e.0? \$d/dyld_shared_cache_arm64e.1? \$d/dyld_shared_cache_arm64e 2>/dev/null; break; }; done; true" </dev/null); do
	case "$f" in *arm64e.01) found=$f ;; esac
done
[ -n "$found" ] || { echo "no dyld_shared_cache_arm64e.01 on the phone: is it macOS 27.2?"; exit 1; }
p "cat $found" </dev/null > "$W/c01"
[ "$(cksum < "$W/c01")" = "$(p "cksum < $found" </dev/null)" ] || { echo "the copy differs from the phone's file: nothing changed"; exit 1; }
state=$(python3 "$S/../ios/tb24-patch.py" "$W/c01" --check); echo "$found: $state"
case "$state" in
patched) ;;
unpatched)
	python3 "$S/../ios/tb24-patch.py" "$W/c01"
	sum=$(cksum < "$W/c01")
	p "cat > /var/local/c01.new" < "$W/c01"
	[ "$(p 'cksum < /var/local/c01.new' </dev/null)" = "$sum" ] || { p 'rm -f /var/local/c01.new' </dev/null; echo "damaged on the way: nothing changed"; exit 1; }
	p "for d in $DIRS; do f=\$d/dyld_shared_cache_arm64e.01; [ -f \$f ] || continue; [ \"\$(cksum < \$f)\" = '$sum' ] && continue
		cp -p \$f \$f.new && cat /var/local/c01.new > \$f.new && mv \$f.new \$f && ls -l \$f; done; rm -f /var/local/c01.new; sync" </dev/null ;;
*) echo "mach_absolute_time is not in this file: nothing changed"; exit 1 ;;
esac

echo "== copy"
COPYFILE_DISABLE=1 tar -C "$D" -cf "$W/all.tar" .
sum=$(cksum < "$W/all.tar")
p 'rm -rf /var/local/helpers-new && mkdir -p /var/local/helpers-new && cat > /var/local/helpers-new/all.tar' < "$W/all.tar"
[ "$(p 'cksum < /var/local/helpers-new/all.tar' </dev/null)" = "$sum" ] || { echo "damaged on the way: nothing changed"; exit 1; }
p 'bash -s' <<'PHONE'
set -e
N=/var/local/helpers-new; L=/var/local
cd $N; tar -xf all.tar; rm all.tar; chown -R 0:0 .
mkdir -p $L/bin $L/fw
for f in bin/*; do b=$(basename $f); [ ! -f $L/bin/$b ] || cp -p $L/bin/$b $L/bin/$b.prev; mv $f $L/bin/$b; done
[ -z "$(ls fw)" ] || cp -R fw/. $L/fw/
install -m 0644 adspd.boot $L/adspd.boot
H=/Library/Audio/Plug-Ins/HAL; mkdir -p $H; rm -rf $H/HakiosAudio.driver; mv HakiosAudio.driver $H/
C=/System/Library/xpc/launchd.plist
plutil -convert xml1 -o $N/ld.xml $C
for j in com.sweet.adspd org.relish.bt; do
	J=/System/Library/LaunchDaemons/$j.plist
	install -m 0644 $j.plist $J
	/usr/libexec/PlistBuddy -c "Delete :LaunchDaemons:$J" $N/ld.xml 2>/dev/null || true
	/usr/libexec/PlistBuddy -c "Add :LaunchDaemons:$J dict" $N/ld.xml
	/usr/libexec/PlistBuddy -c "Merge $J :LaunchDaemons:$J" $N/ld.xml
	launchctl enable system/$j
done
launchctl disable system/com.apple.bluetoothd
plutil -convert binary1 -o $C.new $N/ld.xml; plutil -lint $C.new >/dev/null; chown 0:0 $C.new; chmod 644 $C.new; mv $C.new $C
rm -rf $N; sync
ls -l $L/bin/wland $L/bin/adspd $L/bin/tfa $L/bin/btbridge $L/bin/sweet-bt
PHONE
echo "HELPERS INSTALLED: restart the phone; a minute later: bash scripts/macos/macos27-helpers-install.sh $ip --log"
