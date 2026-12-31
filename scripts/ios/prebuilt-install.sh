#!/bin/bash
# Put a packed release (scripts/release-prebuilt.sh) on a phone that runs iOS already: its graphics driver, every helper program, the Relish app and sbkeep, exactly the files that
# will be published. To test a release before it goes out. On the Mac:
#   bash scripts/ios/prebuilt-install.sh PHONE_IP [FILE.tar.xz]           the newest ../out/relish-prebuilt-ios-*.tar.xz; they run from the next boot
#   bash scripts/ios/prebuilt-install.sh PHONE_IP [FILE.tar.xz] --check   after the boot and some use: is it all there, does it run, what went wrong
# What it replaces stays beside it as NAME.prev. Settings, networks and firmware are left alone.
set -euo pipefail
trap 'echo "STOPPED at line $LINENO of prebuilt-install.sh" >&2' ERR
[ $# -ge 1 ] || { sed -n 2,7p "$0"; exit 2; }
S=$(cd "$(dirname "$0")" && pwd); T=$(cd "$S/../../.." && pwd); ip=$1; shift; check=0; F=
for a in "$@"; do case "$a" in --check) check=1 ;; *) F=$a ;; esac; done
[ -n "$F" ] || F=$(ls -t "$T"/out/relish-prebuilt-ios-*.tar.xz 2>/dev/null | head -1) || true
[ -f "$F" ] || { echo "no packed release: bash scripts/release-prebuilt.sh first"; exit 1; }
p() { ssh -o LogLevel=ERROR -o ConnectTimeout=8 -o HostName="$ip" guac "PATH=\$PATH:/usr/sbin:/sbin; $1" 2> >(grep -v '^debug1:' >&2); }	# (the phone's sshd is talkative)
W=$(mktemp -d /tmp/prebuilt-install.XXXXXX); trap 'rm -rf "$W"' EXIT
tar -xJf "$F" -C "$W"; D=$(ls -d "$W"/relish-prebuilt-ios-*); [ -d "$D/userland" ] && [ -d "$D/NativeAdrenoMetal.bundle" ] || { echo "not a release: $F"; exit 1; }
b=$(p 'sysctl -n kern.sweet_board' </dev/null) || { echo "phone not reached at $ip"; exit 1; }
case "$b" in guacamole | hotdogg | hotdog) ;; *) echo "the phone at $ip says '$b': not one of ours, stopping"; exit 1 ;; esac
echo "== $(basename "$F") -> $b at $ip"
B=/var/local/bin; H=/System/Library/Audio/Plug-Ins/HAL/HakiosAudio.driver; E=/System/Library/Extensions/NativeAdrenoMetal.bundle
progs=(); for f in "$D"/userland/*; do case "$f" in *.dylib) continue ;; esac; [ ! -f "$f" ] || progs+=("$(basename "$f")"); done
# FILE-IN-THE-RELEASE PATH-ON-THE-PHONE, for the comparison
list() {
	local f; for f in "${progs[@]}"; do echo "userland/$f $B/$f"; done
	for f in sbkeep libsweet-tweaks; do echo "userland/$f.dylib /usr/lib/$f.dylib"; done
	(cd "$D/userland/Relish.app" && find . -type f) | sed "s#^\./\(.*\)#userland/Relish.app/\1 /Applications/Relish.app/\1#"
	(cd "$D/userland/HakiosAudio.driver" && find . -type f) | sed "s#^\./\(.*\)#userland/HakiosAudio.driver/\1 $H/\1#"
	(cd "$D/NativeAdrenoMetal.bundle" && find . -type f) | sed "s#^\./\(.*\)#NativeAdrenoMetal.bundle/\1 $E/\1#"
}
compare() {	# every file of the release against the phone's
	list > "$W/list"; cut -d' ' -f2 "$W/list" > "$W/paths"
	p 'while read -r f; do if [ -f "$f" ]; then echo "$(cksum < "$f") $f"; else echo "missing $f"; fi; done' < "$W/paths" > "$W/phone"
	while read -r r t; do echo "$(cksum < "$D/$r") $t"; done < "$W/list" > "$W/mac"
	tr -s ' ' < "$W/phone" | sort > "$W/a"; tr -s ' ' < "$W/mac" | sort > "$W/b"
	if cmp -s "$W/a" "$W/b"; then echo "ALL $(wc -l < "$W/b" | tr -d ' ') FILES OF THE RELEASE ARE ON THE PHONE"; return 0; fi
	echo "NOT the release's:"; comm -13 "$W/a" "$W/b" | sed 's/.* /  /'; return 1
}
if [ $check = 1 ]; then
	same=0; compare || same=1
	p 'uname -v; uptime; sysctl hw.memsize kern.sweet_gpu_stuck
echo "== running"; ps ax -o pid,etime,command | grep -E "/var/local/bin/(wland|adspd|slpid|btbridge|sweet-displayd|sweet-gnssfeed|sweet-bars|spinwatch|torchd|relish-settingsd)" | grep -v grep | cut -c1-110
echo "== Home Screen and app"; grep -c /usr/lib/sbkeep.dylib /System/Library/CoreServices/SpringBoard.app/SpringBoard; grep "SBK\[" /var/local/gl.log | tail -3 | cut -c1-160; tail -3 /var/local/relish-settingsd.out | cut -c1-160
echo "== Wi-Fi"; grep -aE "our address|FW READY|\*\*\* joined|dhcp rx: ACK" /var/local/wland.out | tail -4 | cut -c1-160
echo "== sound"; tail -3 /var/local/adspd.out | cut -c1-160
echo "== Bluetooth"; tail -3 /var/local/btbridge.out | cut -c1-160
echo "== driver"; grep -aE "refused|guard|panic" /var/local/relish-metal.log | tail -12 | cut -c1-200
echo "== newest crash reports"; for d in /var/mobile/Library/Logs/CrashReporter /Library/Logs/CrashReporter; do ls -t "$d" 2>/dev/null | grep "\.ips$" | head -12; done' </dev/null
	exit $same
fi
echo "== helper programs"
p "mkdir -p $B" </dev/null
for f in "${progs[@]}"; do
	p "cat > $B/$f.new && chmod 755 $B/$f.new" < "$D/userland/$f"
	[ "$(cksum < "$D/userland/$f")" = "$(p "cksum < $B/$f.new" </dev/null)" ] || { echo "$f did not arrive whole: nothing changed"; exit 1; }
done
p "cat > /var/local/hal.tar" < <(COPYFILE_DISABLE=1 tar -C "$D/userland" -cf - HakiosAudio.driver)
p "set -e; rm -rf /var/local/hal.new; mkdir /var/local/hal.new; tar -C /var/local/hal.new -xf /var/local/hal.tar; rm /var/local/hal.tar; [ -f /var/local/hal.new/HakiosAudio.driver/HakiosAudio ]
	chown -R 0:0 /var/local/hal.new; chmod 755 /var/local/hal.new/HakiosAudio.driver /var/local/hal.new/HakiosAudio.driver/HakiosAudio" </dev/null || { echo "the sound driver did not arrive whole: nothing changed"; exit 1; }
p "set -e; cd $B; for f in ${progs[*]}; do [ ! -f \$f ] || cp -p \$f \$f.prev; chown 0:0 \$f.new; mv \$f.new \$f; done
	rm -rf /var/local/HakiosAudio.driver.prev; [ ! -d $H ] || mv $H /var/local/HakiosAudio.driver.prev; mkdir -p \$(dirname $H); mv /var/local/hal.new/HakiosAudio.driver $H; rmdir /var/local/hal.new; sync" </dev/null
echo "${#progs[@]} programs and the sound driver: in place"
echo "== the Relish app"
put() {	# FILE PATH MODE: whole or not at all
	p "mkdir -p ${2%/*} && cat > $2.new && chmod $3 $2.new" < "$1"
	[ "$(cksum < "$1")" = "$(p "cksum < $2.new" </dev/null)" ] || { echo "$2 did not arrive whole: not used"; exit 1; }
	p "[ ! -f $2 ] || chown 0:0 $2.new; mv $2.new $2" </dev/null
}
put "$D/userland/libsweet-tweaks.dylib" /usr/lib/libsweet-tweaks.dylib 755
(cd "$D/userland/Relish.app" && find . -type f) | sed 's#^\./##' > "$W/app"
while read -r f <&4; do m=644; [ "$f" != Relish ] || m=755; put "$D/userland/Relish.app/$f" "/Applications/Relish.app/$f" $m; done 4< "$W/app"
L=/System/Library/xpc/launchd.plist
p "cat $L" </dev/null > "$W/j.plist"; python3 "$S/launchd-add-job.py" "$W/j.plist" "$W/j2.plist" settingsd $([ ! -f "$D/userland/relish-storaged" ] || echo storaged); put "$W/j2.plist" $L 644
echo "== the Home Screen (sbkeep)"
SB=/System/Library/CoreServices/SpringBoard.app/SpringBoard
put "$D/userland/sbkeep.dylib" /usr/lib/sbkeep.dylib 755; p 'touch /var/local/gl.log; chmod 666 /var/local/gl.log' </dev/null
if p "grep -q /usr/lib/sbkeep.dylib $SB" </dev/null; then echo "SpringBoard loads it already: only the library is new"
else
	p "cat $SB" </dev/null > "$W/sb"; [ "$(cksum < "$W/sb")" = "$(p "cksum < $SB" </dev/null)" ] || { echo "SpringBoard did not arrive whole"; exit 1; }
	python3 "$S/sbkeep-springboard.py" "$W/sb" "$W/sb2"
	p "[ -f $SB.pre-sbkeep ] || cp -p $SB $SB.pre-sbkeep" </dev/null; put "$W/sb2" $SB 755
	echo "SpringBoard loads it from now on (the old one: SpringBoard.pre-sbkeep)"
fi
# the sensor program is not in the release (a root gets it later), but it shares hardware with Wi-Fi and sound: from the same build
if [ -f "$T/relish-userland/ios/out/slpid" ] && p "[ -f $B/slpid ]" </dev/null; then
	s=$T/relish-userland/ios/out/slpid; p "cat > $B/slpid.new && chmod 755 $B/slpid.new" < "$s"
	[ "$(cksum < "$s")" = "$(p "cksum < $B/slpid.new" </dev/null)" ] || { echo "slpid did not arrive whole"; exit 1; }
	p "cd $B && cp -p slpid slpid.prev && mv slpid.new slpid" </dev/null; echo "slpid (sensors): from the same build"
fi
echo "== which of them iOS starts"
p 'cat /System/Library/xpc/launchd.plist' </dev/null > "$W/l.plist"
python3 - "$W/l.plist" <<'PY'
import plistlib, sys
have = {j.get('Label') for j in plistlib.load(open(sys.argv[1], 'rb'))['LaunchDaemons'].values()}
for n, l in (('wland', 'com.sweet.wland'), ('sweet-displayd', 'com.sweet.displayd'), ('adspd', 'com.sweet.adspd'), ('btbridge', 'com.sweet.btbridge'), ('sweet-gnssfeed', 'com.sweet.gnssfeed'),
             ('sweet-bars', 'com.sweet.bars'), ('spinwatch', 'com.sweet.spinwatch'), ('torchd', 'com.relish.torchd'), ('relish-settingsd', 'org.relish.settingsd'), ('relish-storaged', 'com.apple.spaceattributiond')):
    print('  %-15s %s' % (n, 'yes' if l in have else 'NO: this phone\'s root has no job for it (a new root has)'))
PY
bash "$S/app-install.sh" "$ip" --register || echo "(the app is not on the Home Screen yet: after the restart run app-install.sh $ip --register)"
echo "== graphics driver"
BUNDLE=$D/NativeAdrenoMetal.bundle sh "$T/relish-gpu/tools/m5/install-plugin-ios.sh" "$ip"
echo; compare || exit 1
echo "RELEASE INSTALLED. Now restart the phone (a new kernel first, if one is due):"
echo "  ssh -o HostName=$ip guac \"/var/local/bin/relish-settingsd do restart\""
