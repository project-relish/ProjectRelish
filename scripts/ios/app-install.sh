#!/bin/bash
# The Relish app (relish-userland/ios/settings): apps from IPA files, resolution, refresh rate, speed and battery settings on the Home Screen. On the Mac:
#   bash scripts/ios/app-install.sh --build [FOLDER]   only see that it compiles, or build into FOLDER (for a root or a release); no phone needed
#   bash scripts/ios/app-install.sh PHONE_IP           build and install; the app works from the next restart on (needs relish96)
#   bash scripts/ios/app-install.sh PHONE_IP --register   the app is not on the Home Screen: check it, tell iOS about it, respring
#   bash scripts/ios/app-install.sh PHONE_IP --log     what its helper did
# If the screen is unusable after a change: ssh in and  /var/local/bin/relish-settingsd set size 828x1792 , or restart the phone.
set -euo pipefail
[ $# -ge 1 ] || { sed -n 2,8p "$0"; exit 2; }
ip=$1; S=$(cd "$(dirname "$0")" && pwd); U=$(cd "$S/../../../relish-userland/ios" && pwd)
p() { ssh -o LogLevel=ERROR -o ConnectTimeout=8 -o HostName="$ip" guac "$@"; }
if [ "${2:-}" = --log ]; then
	p 'ps ax -o pid,etime,command | grep "[r]elish-settingsd"; echo "== settings"; cat /var/local/relish-settings.conf
		echo "== helper"; tail -60 /var/local/relish-settingsd.out; echo "== disk"; /var/local/bin/relish-clean status; echo "== screen"; sysctl kern.sweet_fb_size kern.sweet_fb_refresh kern.sweet_gpu_pool
		/var/local/bin/mgtool get ArtworkTraits/ArtworkDeviceSubType ArtworkTraits/ArtworkDeviceScaleFactor
		echo "== what MobileGestalt answers now"; /var/local/bin/mgq main-screen-width main-screen-height main-screen-scale main-screen-pitch main-screen-class screen-dimensions ArtworkTraits ProductType
		echo "== kernel"; dmesg | grep -aE "SWEET FB: (iOS draws|hardware scaling|panel refresh|IOMFBDisplay|page flip)" | tail -12' </dev/null
	exit 0
fi
register() {
	p 'A=/Applications/Relish.app; L=/var/local/bin/lsreg
		chmod 755 $A $A/_CodeSignature $A/Relish; chown -R root:wheel $A 2>/dev/null
		echo "== files"; ls -la $A
		listed() { LSREG_UID=501 $L -l 2>/dev/null | grep -i relish; }
		echo "== register"; $L $A; LSREG_UID=501 $L $A; sleep 2
		if listed; then echo "iOS knows it"; else
			echo "not listed: all system apps anew (up to a minute)"; $L -r; LSREG_UID=501 $L -r; sleep 5
			listed && echo "iOS knows it" || { echo "STILL NOT LISTED; apps iOS lists: $(LSREG_UID=501 $L -l 2>&1 | grep -c /)"; LSREG_UID=501 $L -l 2>&1 | head -5; }
		fi
		echo "== helper"; ps ax -o pid,etime,command | grep "[r]elish-settingsd"; tail -8 /var/local/relish-settingsd.out 2>/dev/null; sysctl kern.sweet_fb_size
		sync' </dev/null
}
if [ "${2:-}" = --register ]; then
	register
	p 'killall SpringBoard' </dev/null
	echo "The Home Screen starts anew. Look at the last page, and pull down and search for Relish (it can be in the App Library only)."
	exit 0
fi
W=$(mktemp -d /tmp/relishapp.XXXXXX); trap 'rm -rf "$W"' EXIT
cc() { xcrun --sdk iphoneos clang -arch arm64 -mios-version-min=16.0 -isysroot "$(xcrun --sdk iphoneos --show-sdk-path)" -O2 -Wall "$@"; }
put() {	# FILE PATH MODE: whole or not at all
	p "mkdir -p ${2%/*} && cat > $2.new && chmod $3 $2.new" < "$1"
	[ "$(cksum < "$1")" = "$(p "cksum < $2.new" </dev/null)" ] || { echo "$2 did not arrive whole: not used"; exit 1; }
	p "mv $2.new $2" </dev/null
}
echo "== build"
A=$W/Relish.app; mkdir "$A"
cc -fobjc-arc -o "$A/Relish" "$U/settings/main.m" "$U/settings/apps.m" "$U/settings/updates.m" "$U/settings/finger.m" "$U/settings/enroll.m" "$U/settings/ask.m" -framework UIKit -framework Foundation -framework UniformTypeIdentifiers
cp "$U/settings/Info.plist" "$U/settings/AppIcon60x60@2x.png" "$U/settings/AppIcon60x60@3x.png" "$A/"
# the icon for dark mode: only an asset catalog can hold one; without it iOS darkens the plain icon by itself
mkdir "$W/icons"
if xcrun actool "$U/settings/Assets.xcassets" --compile "$W/icons" --platform iphoneos --target-device iphone --minimum-deployment-target 18.0 \
    --app-icon AppIcon --output-partial-info-plist "$W/icons.plist" > "$W/actool.log" 2>&1 && [ -s "$W/icons/Assets.car" ]; then
	cp "$W/icons/Assets.car" "$A/"
	/usr/libexec/PlistBuddy -c 'Add :CFBundleIcons:CFBundlePrimaryIcon:CFBundleIconName string AppIcon' "$A/Info.plist"
	echo "dark mode icon: yes"
else
	echo "dark mode icon: NO, actool did not make it:"; tail -15 "$W/actool.log"
fi
codesign -f -s - --entitlements "$U/settings/entitlements.plist" "$A"
cc -o "$W/relish-settingsd" "$U/settings/relish-settingsd.c"
cc -fobjc-arc -o "$W/relish-ipa" "$U/settings/relish-ipa.m" "$U/settings/machosign.c" -framework Foundation -larchive
cc -o "$W/relish-update" "$U/settings/relish-update.c"
cc -o "$W/relish-clean" "$U/settings/relish-clean.c"
cc -fobjc-arc -o "$W/relish-tweaks" "$U/settings/relish-tweaks.m" -framework Foundation
cc -dynamiclib -install_name /usr/lib/libsweet-tweaks.dylib -Wl,-not_for_dyld_shared_cache -o "$W/libsweet-tweaks.dylib" "$U/settings/tweaks.c"
cc -o "$W/panelbright" "$U/jb/panelbright.c"
cc -o "$W/rebootbl" "$U/jb/rebootbl.c"
cc -o "$W/mgtool" "$U/jb/mgtool.c" -framework CoreFoundation
cc -fobjc-arc -o "$W/lsreg" "$U/flame/lsreg.m" -framework Foundation -framework MobileCoreServices
cc -o "$W/mgq" "$U/jb/mgq.c" -framework CoreFoundation -lMobileGestalt
cc -fobjc-arc -o "$W/relish-storaged" "$U/settings/relish-storaged.m" -framework Foundation	# iPhone Storage in Settings
codesign -f -s - "$W/relish-storaged" "$W/relish-clean" "$W/relish-settingsd" "$W/relish-ipa" "$W/relish-update" "$W/relish-tweaks" "$W/libsweet-tweaks.dylib" "$W/mgq" "$W/panelbright" "$W/rebootbl" "$W/mgtool"
codesign -f -s - --entitlements "$U/flame/lsreg-ents.plist" "$W/lsreg"
if [ "$ip" = --build ]; then
	[ -n "${2:-}" ] || { echo "BUILD OK (nothing was installed)"; exit 0; }
	mkdir -p "$2"; rm -rf "$2/Relish.app"; cp -R "$A" "$2/"
	for f in relish-storaged relish-settingsd relish-ipa relish-clean relish-update relish-tweaks lsreg mgq panelbright libsweet-tweaks.dylib; do cp "$W/$f" "$2/$f"; done
	echo "== built into $2"; exit 0
fi

echo "== copy"
B=/var/local/bin
put "$W/relish-settingsd" $B/relish-settingsd 755
put "$W/relish-ipa" $B/relish-ipa 755
put "$W/relish-clean" $B/relish-clean 755	# before the new relish-settingsd starts it
put "$W/relish-update" $B/relish-update 755
put "$W/relish-storaged" $B/relish-storaged 755
put "$W/relish-tweaks" $B/relish-tweaks 755
put "$W/libsweet-tweaks.dylib" /usr/lib/libsweet-tweaks.dylib 755	# loads nothing until tweaks are turned on
put "$W/lsreg" $B/lsreg 755
put "$W/mgq" $B/mgq 755
put "$W/mgtool" $B/mgtool 755
put "$U/jb/sweet-mgfix.sh" $B/sweet-mgfix 755
for t in panelbright rebootbl; do	# only where the phone has none
	p "[ -x $B/$t ]" </dev/null || put "$W/$t" $B/$t 755
done
for f in Relish Info.plist AppIcon60x60@2x.png AppIcon60x60@3x.png Assets.car _CodeSignature/CodeResources; do
	[ -e "$A/$f" ] || continue
	m=644; [ "$f" = Relish ] && m=755
	put "$A/$f" "/Applications/Relish.app/$f" $m
done

echo "== the helper starts with the phone"
L=/System/Library/xpc/launchd.plist
p "cat $L" </dev/null > "$W/l.plist"
python3 "$S/launchd-add-job.py" "$W/l.plist" "$W/l2.plist" settingsd storaged
put "$W/l2.plist" $L 644

echo "== the Home Screen is told"
register || echo "that did not work: after the restart run this again with --register"
if p 'ps ax -o command | grep -q "[r]elish-settingsd serve"' </dev/null; then	# it runs already: the new one takes over (launchd starts it)
	p 'killall relish-settingsd; sleep 12; ps ax -o pid,etime,command | grep "[r]elish-settingsd"; tail -25 /var/local/relish-settingsd.out' </dev/null || true
	echo "APP UPDATED: no restart needed; open Relish (the Home Screen may have started anew)"
else
	echo "APP INSTALLED: restart the phone; then Relish is on the Home Screen"
fi
