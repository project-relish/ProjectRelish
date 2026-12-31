#!/bin/bash
# Copy a phone's own firmware (Wi-Fi, sound, Bluetooth, graphics) out of its Android, for the iOS root: mkios27root-mac.sh takes it from extras/fw. Only
# reads from the phone. The files are Qualcomm's and OnePlus's, and rmtfs/ holds the phone's IMEI and calibration: for this phone only, never shared, never
# in a repository (research/ is git-ignored). Mac or Linux, the phone in Android with USB debugging on and root, on USB: Magisk (allow "Shell"), or in LineageOS, crDroid and
# the like Developer options > Rooted debugging:
#   bash scripts/ios/mkwlanfw.sh            into research/ios27.2/extras/fw (IOS27_RESEARCH=DIR: DIR/extras/fw; EXTRAS_FW=DIR: DIR)
# Needs adb and python3. SLOT=a or b: another slot's modem than the one Android runs from.
set -euo pipefail
S=$(cd "$(dirname "$0")" && pwd)
F=${EXTRAS_FW:-${IOS27_RESEARCH:-$S/../../research/ios27.2}/extras/fw}
command -v adb >/dev/null || { echo "install adb first (Android platform tools)" >&2; exit 1; }
adb get-state >/dev/null 2>&1 || { echo "no phone on adb: start Android, switch USB debugging on, allow this computer" >&2; exit 1; }
[ ! -e "$F/modem/modem.mdt" ] || { echo "$F has firmware already: move it away first" >&2; exit 1; }
W=$(mktemp -d "${TMPDIR:-/tmp}/phonefw.XXXXXX"); trap 'rm -rf "$W"' EXIT; umask 077
how=su
root() { if [ $how = adb ]; then adb exec-out "$1" </dev/null; else adb exec-out "su -c '$1'" </dev/null; fi; }
uid0() { [ "$(root 'id -u' 2>/dev/null | tr -d '\r\n')" = 0 ]; }
if ! uid0; then	# no su: adb itself as root, which LineageOS and its relatives can do
	adb root >/dev/null 2>&1 || true; sleep 2; adb wait-for-device; how=adb
	uid0 || { echo "no root on the phone: these partitions cannot be read without it. LineageOS, crDroid ...: Developer options > Rooted debugging. Others: Magisk, and allow \"Shell\" on the phone's screen." >&2; exit 1; }
fi
slot=${SLOT:-$(adb shell getprop ro.boot.slot_suffix </dev/null | tr -d '\r\n_')}
echo "== $(adb shell getprop ro.product.model </dev/null | tr -d '\r'), slot ${slot:-?}"
rd() {	# partition, file: whole, its size compared
	local d n
	d=$(root "readlink -f /dev/block/by-name/$1 || readlink -f /dev/block/bootdevice/by-name/$1" | tr -d '\r' | head -1) || true
	case "$d" in /dev/block/*) ;; *) echo "no partition $1" >&2; return 1 ;; esac
	n=$(root "blockdev --getsize64 $d" | tr -d '\r\n') || true
	root "cat $d" > "$2" || true
	[ "$(wc -c < "$2" | tr -d ' ')" = "$n" ] || { echo "$1 did not arrive whole ($(wc -c < "$2" | tr -d ' ') of $n bytes)" >&2; return 1; }
	echo "  $1: $n bytes"
}
lc() { printf '%s' "$1" | tr 'A-Z' 'a-z'; }
N=$W/fw; mkdir -p "$N"/{modem,modem-all,rmtfs,gpu,bt}
rd "modem_$slot" "$W/modem.img"
for p in modemst1 modemst2 fsg fsc; do rd $p "$N/rmtfs/$p.img"; done
python3 "$S/fat16x.py" "$W/modem.img" "$W/modem" image >/dev/null
for f in "$W"/modem/*/*; do
	[ -f "$f" ] || continue
	n=$(lc "$(basename "$f")"); cp "$f" "$N/modem-all/$n"
	case "$n" in modem.mdt|modem.b[0-9][0-9]|wlanmdsp.mbn|*.jsn|bdwlan.*|*bdwlan*.t0a) cp "$f" "$N/modem/$n" ;; esac
done
# the 7T Pro 5G's second modem (the layout is hotdogg-extras.sh's, relish-device-hotdogg)
if [ -d "$W/modem/image/sdx55m" ]; then
	mkdir -p "$N/sdx55m"
	for f in apps.mbn aop.mbn tz.mbn acdb.mbn hyp.mbn multi_image_qti.mbn multi_image.mbn apdp.mbn devcfg.mbn sec.elf sbl1.mbn qdsp6sw.mbn; do
		cp "$W/modem/image/sdx55m/$f" "$N/sdx55m/$f"
	done
	cp "$W/modem/image/sdx55m/xbl_cfg.elf" "$N/sdx55m/xbl_config.elf"
	for i in 1 2 3; do rd mdm1m9kefs$i "$N/sdx55m/efs$i.img"; done
	rd mdmddr "$N/sdx55m/mdmddr.img"; rd mdm1oemnvbktmp "$N/sdx55m/oemnvbk.img"
fi
for f in modem.mdt modem.b00 wlanmdsp.mbn; do [ -s "$N/modem/$f" ] || { echo "no $f in modem_$slot (try SLOT=a or SLOT=b)" >&2; exit 1; }; done
if rd "bluetooth_$slot" "$W/bt.img" && python3 "$S/fat16x.py" "$W/bt.img" "$W/bt" image >/dev/null; then
	for f in "$W"/bt/*/*; do [ ! -f "$f" ] || cp "$f" "$N/bt/$(lc "$(basename "$f")")"; done
fi || true
[ -n "$(ls "$N/bt")" ] || echo "  WARNING: no Bluetooth firmware found" >&2
for f in a630_sqe.fw a640_gmu.bin a640_zap.mdt a640_zap.b00 a640_zap.b01 a640_zap.b02; do
	root "cat /vendor/firmware/$f 2>/dev/null" > "$N/gpu/$f" || true; [ -s "$N/gpu/$f" ] || { rm -f "$N/gpu/$f"; echo "  WARNING: no /vendor/firmware/$f (graphics)" >&2; }
done
for d in /odm/firmware /odm/etc /vendor/firmware /vendor/etc; do
	root "cat $d/tfa98xx.cnt 2>/dev/null" > "$N/tfa98xx.cnt" || true; [ ! -s "$N/tfa98xx.cnt" ] || break
done
[ -s "$N/tfa98xx.cnt" ] || { rm -f "$N/tfa98xx.cnt"; echo "  WARNING: no tfa98xx.cnt found: no sound from the speaker" >&2; }
mkdir -p "$F"; cp -R "$N/." "$F/"; chmod -R go-rwx "$F"
echo "PHONE FIRMWARE COPIED: $F ($(find "$F" -type f | wc -l | tr -d ' ') files). Private: it holds this phone's IMEI"
