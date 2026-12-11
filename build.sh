#!/bin/bash
# Project Relish build.
#
#   ./build.sh -device hotdogg -os macOS -bootonly [-nokernel] [-console] [-ram 12g] [-name v1]
#
#   -device NAME   a manifest in manifests/ (hotdogg, guacamole)
#   -os LIST       macOS, iOS, or both (macOS,iOS); auto = ask the phone (not yet)
#   -bootonly      kernel(s) + payload(s) + boot image, no OS roots
#   -rootonly      OS roots only (not yet)
#   -nokernel      reuse the last kernel built (or KERNEL=/path/kernel.development.sweet): boot-args/ADT/shim changes
#   -console       verbose boot with the kernel console on screen (-v keepsyms=1 sweetquiet=0)
#   -ram NNg       RAM size passed to the device tree (default: the tree's own default)
#   -name vN       image version name (default: date-time)
#
# Your own inputs (Apple KDK, stock boot image, phone firmware...) are set in local.conf (see local.conf.example).
# The repos are cloned next to each other: ../relish-xnu-sm8150, ../relish-shim, ../relish-device-<device>, ...
# Builds go to ../build, images to ../out (RELISH_BUILD, RELISH_OUT in local.conf). Writes nothing to the phone.
#
# 2026-12-11 (testing): macOS boot images (-bootonly) are wired, the same steps as the old
# tools/hotdogg-macos-boot.sh. Not yet: iOS, roots, several OSes in one image, -os auto, building the shim.
# Env for checks: KERNEL=, KERNEL_SYMS= (with -nokernel), RELISH_TIME= (fixed sweettime), EXTRA_ARGS= (boot-args).
set -euo pipefail
here="$(cd "$(dirname "$0")" && pwd)"; top="$(dirname "$here")"
die() { echo "build.sh: $*" >&2; exit 1; }
step() { printf '\n\033[1m== %s\033[0m\n' "$*"; }
usage() { sed -n '4,14p' "$0" | sed 's/^# \{0,1\}//'; exit 1; }

DEV= OSN= RAM= VNAME= BOOTONLY=0 ROOTONLY=0 NOKERNEL=0 CONSOLE=0
while [ $# -gt 0 ]; do
	case "$1" in
	-device) DEV=${2:?}; shift 2 ;;
	-os) OSN=${2:?}; shift 2 ;;
	-ram) RAM=${2%[gG]}; shift 2 ;;
	-name) VNAME=${2:?}; shift 2 ;;
	-bootonly) BOOTONLY=1; shift ;;
	-rootonly) ROOTONLY=1; shift ;;
	-nokernel) NOKERNEL=1; shift ;;
	-console) CONSOLE=1; shift ;;
	*) usage ;;
	esac
done
[ -n "$DEV" ] && [ -n "$OSN" ] || usage
M=$here/manifests/$DEV.conf
[ -f "$M" ] || die "no manifest for $DEV (have: $(ls "$here/manifests" | sed 's/\.conf//' | tr '\n' ' '))"
. "$M"
[ -f "$here/local.conf" ] || die "no local.conf: copy local.conf.example to local.conf and set the paths to your files"
. "$here/local.conf"
VNAME=${VNAME:-$(date +%Y%m%d-%H%M)}   # not NAME: the manifest sets NAME (the phone's name)
BUILD=${RELISH_BUILD:-$top/build}; OUT=${RELISH_OUT:-$top/out}
XNU=$top/$KERNEL_REPO; SHIMR=$top/relish-shim; DEVR=$top/$DEVICE_REPO
for r in "$XNU" "$SHIMR" "$DEVR"; do [ -d "$r" ] || die "missing repo $r (clone it next to ProjectRelish)"; done
mkdir -p "$BUILD" "$OUT"

[ "$OSN" != auto ] || die "-os auto: not wired yet; name the OSes (-os macOS)"
OSES=$(echo "$OSN" | tr ',' ' ')
for o in $OSES; do case " $OS " in *" $o "*) ;; *) die "$DEV supports: $OS (asked for $o)";; esac; done
[ "$ROOTONLY" = 0 ] || die "-rootonly: not wired yet (use the old mkmacos27root-mac.sh / mkios27root-mac.sh)"
[ "$BOOTONLY" = 1 ] || die "building roots is not wired yet: add -bootonly"
[ "$OSES" = macOS ] || die "only -os macOS is wired so far (iOS and multi-OS images come next)"
need() { for v in "$@"; do [ -n "${!v:-}" ] && [ -e "${!v}" ] || die "local.conf: $v is not set or does not exist (${!v:-})"; done; }

# ---------------------------------------------------------------- macOS kernel
macos_kernel() {
	local obj=$BUILD/obj-macos27
	if [ "$NOKERNEL" = 1 ]; then
		K=${KERNEL:-$obj/DEVELOPMENT_ARM64_SWEET/kernel.development.sweet}
		[ -f "$K" ] || die "-nokernel: no kernel at $K (build one first, or KERNEL=...)"
		KS=${KERNEL_SYMS:-$(dirname "$K")/mach.development.sweet}
		[ -f "$KS" ] || KS=$K
		step "macOS kernel: reusing $K"
	else
		need KERNEL_SDK_BOOTSTRAP MACOS_FIREHOSE
		step "macOS kernel ($KERNEL_REPO, build log $BUILD/xnu-macos27-build.log)"
		local ksdk=$BUILD/sdk-macos27
		# the bootstrap kernel SDK's headers and cc_kext, with the macOS 27.2 firehose archive instead of the iOS one
		[ -f "$ksdk/usr/local/lib/kernel/libcc_kext.a" ] || ditto "$KERNEL_SDK_BOOTSTRAP" "$ksdk"
		mkdir -p "$ksdk/usr/local/lib/kernel"
		cp "$MACOS_FIREHOSE" "$ksdk/usr/local/lib/kernel/libfirehose_kernel.a"
		export XNU_AVAILABILITY_PL="${XNU_AVAILABILITY_PL:-$here/scripts/macos/macos27-availability-versions.py}"
		(cd "$XNU" && make -j4 MAKEJOBS=-j4 \
			SDKROOT="$(xcrun --sdk macosx --show-sdk-path)" KERNEL_SDKROOT="$ksdk" \
			OBJROOT="$obj" SYMROOT="$obj" \
			KERNEL_CONFIGS=DEVELOPMENT ARCH_CONFIGS=ARM64 MACHINE_CONFIGS=SWEET \
			BUILD_WERROR=0 BUILD_LTO=0 BUILD_DSYM=0 DO_CTFMERGE=0 MEMORY_SIZE=34359738368 \
			SYSCTL_HW_PHYSICALCPU=8 SYSCTL_HW_LOGICALCPU=8 RC_DARWIN_KERNEL_VERSION=25.5.0) \
			2>&1 | tee "$BUILD/xnu-macos27-build.log"
		K=$obj/DEVELOPMENT_ARM64_SWEET/kernel.development.sweet
		KS=$obj/DEVELOPMENT_ARM64_SWEET/mach.development.sweet
		[ -f "$K" ] || die "no kernel: see $BUILD/xnu-macos27-build.log"
		[ -f "$KS" ] || KS=$K
	fi
	# plain arm64 only: the Kryo 485 has no pointer authentication, an arm64e kernel faults on its first PAC instruction
	python3 - "$K" <<'PY'
import struct, sys
magic, cputype, cpusub = struct.unpack_from('<III', open(sys.argv[1], 'rb').read(12))
sub = cpusub & 0xff
print('kernel cputype %#x cpusubtype %d (%s)' % (cputype, sub, 'arm64e' if sub == 2 else 'arm64'))
sys.exit(1 if sub == 2 else 0)
PY
	shasum -a 256 "$K"
	KOBJ=$(dirname "$(dirname "$K")")     # .../obj-macos27: EXPORT_HDRS for our kexts
}

# ---------------------------------------------------------------- macOS payload + boot image
macos_boot() {
	need KDK STOCK_BOOT SHIM_IMAGE MACOS_MAP RELISH_RESEARCH RELISH_DTB
	grep -aq "this boot image was built for $SHIM_BOARD" "$SHIM_IMAGE" || die "$SHIM_IMAGE is not a BOARD=$SHIM_BOARD shim"
	local w=$BUILD/$DEV-macos-$VNAME
	rm -rf "$w"; mkdir -p "$w"

	step "our kexts ($MACOS_KEXTS_BUILD)"
	export SWEETKEXTS=$w/kexts            # kext lists name them as $SWEETKEXTS/NAME.kext
	mkdir -p "$SWEETKEXTS"
	for k in $MACOS_KEXTS_BUILD; do
		XNU=$XNU XNU_EXPORT_HDRS=$KOBJ/EXPORT_HDRS bash "$DEVR/macos/kexts/$k/build.sh" "$SWEETKEXTS"
	done

	step "prelink the KDK's kexts into the kernel ($MACOS_KEXT_LIST)"
	python3 "$SHIMR/tools/kext-prelink.py" --kernel "$KS" --kdk "$KDK" --kexts "$DEVR/macos/kexts/$MACOS_KEXT_LIST" \
		--patches "$DEVR/macos/kexts/patches.txt" --lower-script "$SHIMR/tools/pac/lower-macho.py" --outdir "$w/prelink"
	local pk=$w/prelink/mach.development.sweet.kexts
	[ -f "$pk" ] || die "the prelink made no kernel in $w/prelink"

	step "device tree"
	local ramflag=; [ -z "$RAM" ] || ramflag="--ram $RAM"
	# shellcheck disable=SC2086
	RELISH_RESEARCH=$RELISH_RESEARCH RELISH_DTB=$RELISH_DTB \
		python3 "$SHIMR/tools/mkadt.py" "$w/macos.adt" $MACOS_ADT_FLAGS $ramflag --rootfile-map "$MACOS_MAP"
	python3 "$SHIMR/tools/adt-set-socname.py" "$w/macos.adt" "$SOC_NAME"

	step "boot-args"
	local args
	args=$(sed 's/#.*//' "$DEVR/$MACOS_BOOTARGS" | tr -s ' \n\t' ' ' | sed 's/^ //; s/ $//')
	args=${args//@TIME@/${RELISH_TIME:-$(date +%s)}}
	[ -z "${EXTRA_ARGS:-}" ] || args="$args $EXTRA_ARGS"
	if [ "$CONSOLE" = 1 ]; then
		args="$args -v keepsyms=1 sweetquiet=0"
	else
		# console/debug arguments paint kernel text over the macOS UI
		for f in -v keepsyms=1 debug=0xc serial=3 diag=1 sweetfb_noconsole=1; do
			case " $args " in *" $f "*) die "forbidden boot-arg $f in a macOS image without -console";; esac
		done
	fi
	[ ${#args} -le 607 ] || die "boot-args are ${#args} bytes; maximum is 607"
	echo "boot-args (${#args} bytes): $args"

	step "payload + boot image"
	python3 "$SHIMR/tools/mkpayload.py" "$pk" "$w/macos.adt" "$w/payload-macos.bin" --cmdline "$args" \
		--extra-segments "$w/prelink/extra-segments.json"
	IMG=$OUT/$DEV-boot_b-macos-$VNAME.img
	python3 "$SHIMR/tools/mkguacboot.py" "$STOCK_BOOT" "$SHIM_IMAGE" "$IMG" --ramdisk "$w/payload-macos.bin"
	ls -l "$IMG"; shasum -a 256 "$IMG"
}

macos_kernel
macos_boot

step "flash"
cat <<EOF
ssh guacmac rebootbl
fastboot flash $BOOT_SLOT $IMG
fastboot reboot
EOF
