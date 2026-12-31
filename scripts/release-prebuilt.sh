#!/bin/bash
# Pack the iOS graphics driver and helper programs for people who build on Linux (they need Apple's SDK to build, so Linux downloads them). On the Mac:
#   bash scripts/release-prebuilt.sh             1. builds the helpers, takes the driver as it was built last, packs both into ../out
#   bash scripts/ios/prebuilt-install.sh IP      2. puts that very file on a phone, to test it (each phone; then the same with --check)
#   bash scripts/release-prebuilt.sh --publish 1.0   3. the newest packed file, not built again, becomes version 1.0: writes scripts/prebuilt.conf and prints the upload command
# Nothing is uploaded: it ends with the command that does. Only our own programs from the list below go in, each one looked at; no Apple file, no firmware,
# nothing under the GPL (dpaux, the request signer). Release only a driver that has run on a phone.
set -euo pipefail
trap 'echo "STOPPED at line $LINENO of release-prebuilt.sh: nothing packed" >&2' ERR
case "$#:${1:-}" in 0: | 2:--publish) ;; *) sed -n 2,8p "$0"; exit 2 ;; esac
[ "$(uname -s)" = Darwin ] || { echo "on a Mac only"; exit 1; }
P=$(cd "$(dirname "$0")/.." && pwd); T=$(dirname "$P"); REPO=${PREBUILT_REPO:-project-relish/ProjectRelish}
G=$T/relish-gpu; U=$T/relish-userland/ios; B=$G/out/m5-plugin-ios27/NativeAdrenoMetal.bundle
MESA_LICENSE=${MESA_LICENSE:-$T/../metal-work/turnip/mesa/docs/license.rst}; [ -f "$MESA_LICENSE" ] || MESA_LICENSE=$T/../../metal-work/turnip/mesa/docs/license.rst
UNI=${UNIXNU:-$T/../ios-sweet-latest/work/UniXNU}; [ -d "$UNI" ] || UNI=$T/../../ios-sweet-latest/work/UniXNU
HELPERS="wland netsvc sweet-displayd rebootbl sweet-gnssfeed sweet-bars adspd tfa btbridge spinwatch tsample ptop oslog mgtool perfstate torchd relish-settingsd relish-storaged relish-ipa relish-clean relish-update relish-tweaks lsreg mgq panelbright"
NEEDED="wland netsvc sweet-displayd rebootbl sweet-gnssfeed adspd tfa btbridge spinwatch oslog mgtool relish-settingsd relish-storaged relish-ipa relish-clean relish-update relish-tweaks lsreg mgq panelbright"	# without these the root script stops or the phone lacks something
if [ "${1:-}" = --publish ]; then
	V=$2; [[ "$V" =~ ^[0-9]+\.[0-9]+(\.[0-9]+)?$ ]] || { echo "a version is like 1.0 or 1.0.1, not '$V'"; exit 2; }
	TAR=$(ls -t "$T"/out/relish-prebuilt-ios-*.tar.xz 2>/dev/null | head -1) || true; [ -f "$TAR" ] || { echo "nothing packed yet"; exit 1; }
	last=$(sed -n 's/^PREBUILT_IOS_VERSION=//p' "$P/scripts/prebuilt.conf")
	python3 -c "import sys; v = lambda s: ([int(x) for x in s.split('.')] + [0, 0])[:3]; sys.exit(bool(sys.argv[2]) and v(sys.argv[1]) <= v(sys.argv[2]))" "$V" "$last" || { echo "$V is not newer than the last one, $last"; exit 1; }
	NAME=$(basename "$TAR" .tar.xz); N=${NAME#relish-prebuilt-ios-}; N=${N%%-*}; SUM=$(shasum -a 256 "$TAR" | cut -d' ' -f1); OUT=$T/out/relish-ios-$V.tar.xz
	echo "== version $V: $NAME (driver $N), packed $(stat -f %Sm "$TAR")"
	read -r -p "Which phones did this very file run on (prebuilt-install.sh, --check)? It goes into the release notes, e.g. OnePlus 7 Pro: " on
	case "$on" in "" | *[!A-Za-z0-9\ ,.+-]*) echo "nothing written (letters, digits, spaces and commas)"; exit 1 ;; esac
	read -r -p "Is everything committed? (yes/no) " a; [ "$a" = yes ] || { echo "nothing written"; exit 1; }
	cp "$TAR" "$OUT"	# the tested file, byte for byte; only its name is new (the folder in it keeps the old one)
	cat > "$P/scripts/prebuilt.conf" <<CONF
# The ready-made iOS programs that scripts/fetch-prebuilt.sh downloads (Linux cannot build them: they need Apple's SDK). scripts/release-prebuilt.sh writes
# this file; it is committed, so that a download is only taken when it is exactly the file meant here. NAME is the folder inside.
PREBUILT_IOS_VERSION=$V
PREBUILT_IOS_NAME=$NAME
PREBUILT_IOS_URL=https://github.com/$REPO/releases/download/v$V/relish-ios-$V.tar.xz
PREBUILT_IOS_SHA256=$SUM
CONF
	echo "scripts/prebuilt.conf names it. To publish it:"
	echo "  gh release create v$V '$OUT' --repo $REPO --target $(git -C "$P" branch --show-current) --prerelease --title 'Project Relish $V' --notes 'Graphics driver $N, helper programs, the Relish app and sbkeep for iOS 27.2. Tested on: $on. Other phones: please open an issue if something is wrong. scripts/fetch-prebuilt.sh downloads it.'"
	echo "then commit scripts/prebuilt.conf."; exit 0
fi
for f in "$B/NativeAdrenoMetal" "$B/librelish_nmb.dylib" "$MESA_LICENSE" "$UNI/drivers/AdrenoMetal/LICENSE"; do [ -f "$f" ] || { echo "missing: $f"; exit 1; }; done
N=$(ls "$G"/build-ios*.log | sed -nE 's/.*build-ios([0-9]+)\.log$/\1/p' | sort -n | tail -1)
[ "$(python3 -c "import json,sys; print(json.load(open(sys.argv[1]))['target'])" "$B/gpu-build.json")" = ios27 ] || { echo "the bundle is not iOS's"; exit 1; }
echo "== driver $N, built $(stat -f %Sm "$B/librelish_nmb.dylib")"
echo "== the helpers"; mkdir -p "$T/build"
sh "$U/build.sh" > "$T/build/prebuilt-helpers.log" 2>&1 || { tail -15 "$T/build/prebuilt-helpers.log"; echo "helpers not built: $T/build/prebuilt-helpers.log"; exit 1; }
# what is newer in the script that puts the helpers on a phone goes over it
bash "$P/scripts/ios/helpers-install.sh" --build "$U/out" >> "$T/build/prebuilt-helpers.log" 2>&1 || { tail -15 "$T/build/prebuilt-helpers.log"; exit 1; }
# the Relish app with its helpers, and the library that keeps the Home Screen smooth
for s in app-install sbkeep-install; do
	bash "$P/scripts/ios/$s.sh" --build "$U/out" >> "$T/build/prebuilt-helpers.log" 2>&1 || { tail -15 "$T/build/prebuilt-helpers.log"; echo "$s: not built"; exit 1; }
done
NAME=relish-prebuilt-ios-$N-$(date +%Y%m%d-%H%M); W=$(mktemp -d /tmp/prebuilt.XXXXXX); trap 'rm -rf "$W"' EXIT; D=$W/$NAME
mkdir -p "$D/userland" "$D/licenses"
for h in $HELPERS; do
	if [ -f "$U/out/$h" ]; then cp "$U/out/$h" "$D/userland/$h"
	else case " $NEEDED " in *" $h "*) echo "missing: $U/out/$h"; exit 1 ;; *) echo "  (no $h)" ;; esac; fi
done
cp -R "$U/out/HakiosAudio.driver" "$U/out/Relish.app" "$D/userland/"; cp "$U/out/sbkeep.dylib" "$U/out/libsweet-tweaks.dylib" "$D/userland/"; cp -R "$B" "$D/"
cp "$P/LICENSE.txt" "$D/licenses/project-relish.txt"; cp "$P/CREDITS.md" "$D/licenses/CREDITS.md"
cat "$MESA_LICENSE" "$(dirname "$MESA_LICENSE")/../licenses/MIT" > "$D/licenses/mesa.txt"; cp "$UNI/drivers/AdrenoMetal/LICENSE" "$D/licenses/adrenometal.txt"
R=$(rustc --print sysroot 2>/dev/null || true); for f in LICENSE-MIT COPYRIGHT; do c=$(find "$R/share/doc" -name "$f*" 2>/dev/null | head -1) || true; [ -z "$c" ] || cp "$c" "$D/licenses/rust-$f.txt"; done
rev() { git -C "$T/$1" --no-optional-locks rev-parse HEAD; [ -z "$(git -C "$T/$1" --no-optional-locks status --porcelain)" ] || echo '  (with changes committed after it)'; }
cat > "$D/README.txt" <<TXT
Project Relish: ready-made programs for iOS 27 on OnePlus phones, for a root built on Linux. https://github.com/$REPO
NativeAdrenoMetal.bundle  the Metal driver, number $N       https://github.com/project-relish/relish-gpu at $(rev relish-gpu)
userland/                 the helper programs, the Relish app, sbkeep   https://github.com/project-relish/relish-userland at $(rev relish-userland)
Our own code, no file of Apple's and no firmware. Licences: licenses/ (MIT; Mesa's and UniXNU's parts under their own notices).
scripts/fetch-prebuilt.sh downloads and unpacks this; docs/hfs-roots.md says what for.
TXT
echo "== looked at"
python3 - "$D" "$HOME" <<'PY'
import os, re, sys
D, home = sys.argv[1:]; bad = 0; n = size = 0
may = re.compile(r'^(README\.txt|licenses/[\w.-]+|userland/([\w-]+|(sbkeep|libsweet-tweaks)\.dylib|HakiosAudio\.driver/.+|Relish\.app/(Relish|Info\.plist|AppIcon60x60@[23]x\.png|Assets\.car|_CodeSignature/CodeResources))|NativeAdrenoMetal\.bundle/(NativeAdrenoMetal|librelish_nmb\.dylib|relish-air-warm|gpu-build\.json|Info\.plist|_CodeSignature/CodeResources))$')
for r, ds, fs in os.walk(D):
    for f in ds + fs:
        p = os.path.join(r, f)
        if os.path.islink(p): print('  a link:', p); bad = 1
    for f in fs:
        p = os.path.join(r, f); q = os.path.relpath(p, D); b = open(p, 'rb').read(); n += 1; size += len(b)
        if not may.match(q): print('  not on the list:', q); bad = 1
        for what, x in (('a private key', b'PRIVATE KEY-----'), ('Unicorn', b'uc_emu_start'), ("Apple's anchor", b'Apple iPhone OS Application Signing'), ('a Wi-Fi password', b'psk="')):
            if x in b: print('  %s in %s' % (what, q)); bad = 1
        if '/' in q and q.startswith('userland/') and '.' not in q and b[:4] != b'\xcf\xfa\xed\xfe': print('  not a program:', q); bad = 1
print('  %d files, %.1f MB%s' % (n, size / 1e6, '' if bad else ', nothing wrong')); sys.exit(bad)
PY
mkdir -p "$T/out"; TAR=$T/out/$NAME.tar.xz
( cd "$W" && COPYFILE_DISABLE=1 tar --no-xattrs --uid 0 --gid 0 --uname root --gname root -cJf "$TAR" "$NAME" )
echo "PACKED: $TAR ($(du -h "$TAR" | cut -f1)). Now test this file: bash scripts/ios/prebuilt-install.sh PHONE_IP"
