#!/bin/bash
# Project Relish build.
#
#   ./build.sh -device hotdogg -os macOS,iOS,Android -bootonly [-nokernel] [-console] [-ram 12g] [-gpuum] [-name v1]
#
#   -device NAME   a manifest in manifests/ (hotdogg, guacamole, hotdog)
#   -os LIST       any of macOS, iOS, Android (comma separated): one boot image with a menu entry for each;
#                  auto = ask the phone (not yet)
#   -bootonly      kernel(s) + payload(s) + boot image, no OS roots
#   -rootonly      OS roots only (not yet)
#   -kernelonly    just compile the kernel(s): on Linux this needs no local.conf and no files of your own
#   -nokernel      reuse the last kernel built (or KERNEL=/path/kernel.development.sweet): boot-args/ADT/shim changes
#   -console       verbose boot with the kernel console on screen (-v keepsyms=1 sweetquiet=0)
#   -ram NNg       RAM size passed to the device tree (default: the tree's own default)
#   -gpuum         unified GPU memory test: the GPU pool's high range goes to XNU (10 GiB on 12 GB) and GPU buffers
#                  come from system RAM (device tree, as sweetgpuum=2 would); the pool keeps only its low ranges
#   -iosroot KIND  where iOS's root is: partition (HFS+ on a partition of its own), file (APFS in a file on userdata) or hfsfile
#                  (HFS+ in that file: no part of Apple's APFS is needed); default: the manifest's IOS_ROOT
#   -name vN       image version name (default: date-time)
#
# On a Mac with Xcode, or on Linux (x86_64, arm64) after running `bash scripts/linux/setup.sh` once.
# Your own inputs (Apple KDK, stock boot image, phone firmware...) are set in local.conf (see local.conf.example);
# local.DEVICE.conf, when there is one, is read after it: what differs for that phone (its boot image, firmware, output).
# The repos are cloned next to each other: ../relish-xnu-sm8150, ../relish-shim, ../relish-device-<device>, ...
# Builds go to ../build, images to ../out (RELISH_BUILD, RELISH_OUT in local.conf). Writes nothing to the phone.
#
# 2026-12-11 (testing): boot images (-bootonly) for macOS and iOS, alone or together, compressed (RELISHZ1) behind
# the boot menu, with the image's settings (menu titles, Android on/off, the Options screen's boot options from
# boot-options.conf). The shim: SHIM_IMAGE from local.conf, or SHIM_BUILD=1 to build it (aarch64-linux-gnu-gcc) with
# your menu pictures. Not yet: roots, -os auto.
# Env for checks: KERNEL=, KERNEL_SYMS=, IOS_KERNEL= (with -nokernel), RELISH_TIME= (fixed sweettime),
# EXTRA_ARGS= / IOS_EXTRA_ARGS= (boot-args).
set -euo pipefail
here="$(cd "$(dirname "$0")" && pwd)"; top="$(dirname "$here")"
die() { echo "build.sh: $*" >&2; exit 1; }
step() { printf '\n\033[1m== %s\033[0m\n' "$*"; }
usage() { sed -n '4,19p' "$0" | sed 's/^# \{0,1\}//'; exit 1; }

DEV= OSN= RAM= VNAME= IOSROOT= BOOTONLY=0 ROOTONLY=0 NOKERNEL=0 KERNELONLY=0 CONSOLE=0 GPUUM=0
while [ $# -gt 0 ]; do
	case "$1" in
	-device) DEV=${2:?}; shift 2 ;;
	-os) OSN=${2:?}; shift 2 ;;
	-ram) RAM=${2%[gG]}; shift 2 ;;
	-iosroot) IOSROOT=${2:?}; shift 2 ;;
	-name) VNAME=${2:?}; shift 2 ;;
	-bootonly) BOOTONLY=1; shift ;;
	-rootonly) ROOTONLY=1; shift ;;
	-nokernel) NOKERNEL=1; shift ;;
	-kernelonly) KERNELONLY=1; shift ;;
	-console) CONSOLE=1; shift ;;
	-gpuum) GPUUM=1; shift ;;
	*) usage ;;
	esac
done
[ -n "$DEV" ] && [ -n "$OSN" ] || usage
M=$here/manifests/$DEV.conf
[ -f "$M" ] || die "no manifest for $DEV (have: $(ls "$here/manifests" | sed 's/\.conf//' | tr '\n' ' '))"
. "$M"
if [ -f "$here/local.conf" ]; then . "$here/local.conf"
elif [ "$KERNELONLY" = 0 ] || [ "$(uname -s)" != Linux ]; then die "no local.conf: copy local.conf.example to local.conf and set the paths to your files"; fi
[ ! -f "$here/local.$DEV.conf" ] || . "$here/local.$DEV.conf"
VNAME=${VNAME:-$(date +%Y%m%d-%H%M)}   # not NAME: the manifest sets NAME (the phone's name)
BUILD=${RELISH_BUILD:-$top/build}; OUT=${RELISH_OUT:-$top/out}
XNU=$top/$KERNEL_REPO; SHIMR=$top/relish-shim; DEVR=$top/$DEVICE_REPO
for r in "$XNU" "$SHIMR" "$DEVR"; do [ -d "$r" ] || die "missing repo $r (clone it next to ProjectRelish)"; done
mkdir -p "$BUILD" "$OUT"
XNU_MAKE_ARGS=() LINUX=0
[ "$(uname -s)" != Linux ] || LINUX=1
[ "$LINUX" = 0 ] || . "$here/scripts/linux/env.sh"      # our xcrun, clang ... instead of Xcode's (scripts/linux/setup.sh)

[ "$OSN" != auto ] || die "-os auto: not wired yet; name the OSes (-os macOS,iOS,Android)"
WANT_IOS=0 WANT_MACOS=0 WANT_ANDROID=0
for o in $(echo "$OSN" | tr ',' ' '); do
	case "$(echo "$o" | tr 'A-Z' 'a-z')" in
	ios) WANT_IOS=1 ;;
	macos) WANT_MACOS=1 ;;
	android) WANT_ANDROID=1 ;;
	*) die "unknown OS $o (macOS, iOS, Android)" ;;
	esac
	case " $OS Android " in *" $o "*) ;; *) die "$DEV supports: $OS Android (asked for $o)";; esac
done
[ $((WANT_IOS + WANT_MACOS)) -gt 0 ] || die "-os needs macOS and/or iOS (Android alone is the phone's own boot)"
[ "$ROOTONLY" = 0 ] || die "-rootonly: not wired yet (use the old mkmacos27root-mac.sh / mkios27root-mac.sh)"
[ "$BOOTONLY" = 1 ] || [ "$KERNELONLY" = 1 ] || die "building roots is not wired yet: add -bootonly"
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
		[ "$LINUX" = 1 ] || need KERNEL_SDK_BOOTSTRAP MACOS_FIREHOSE
		step "macOS kernel ($KERNEL_REPO, build log $BUILD/xnu-macos27-build.log)"
		local ksdk=$BUILD/sdk-macos27
		# the bootstrap kernel SDK's headers and cc_kext, with the macOS 27.2 firehose archive instead of the iOS one
		if [ "$LINUX" = 1 ]; then
			ksdk=$BUILD/linux-sdk-macos27
		else
			[ -f "$ksdk/usr/local/lib/kernel/libcc_kext.a" ] || ditto "$KERNEL_SDK_BOOTSTRAP" "$ksdk"
			mkdir -p "$ksdk/usr/local/lib/kernel"
			cp "$MACOS_FIREHOSE" "$ksdk/usr/local/lib/kernel/libfirehose_kernel.a"
		fi
		export XNU_AVAILABILITY_PL="${XNU_AVAILABILITY_PL:-$here/scripts/macos/macos27-availability-versions.py}"
		local mk=(make -j4 MAKEJOBS=-j4 ${XNU_MAKE_ARGS[@]+"${XNU_MAKE_ARGS[@]}"}
			SDKROOT="$(xcrun --sdk macosx --show-sdk-path)" KERNEL_SDKROOT="$ksdk"
			OBJROOT="$obj" SYMROOT="$obj"
			KERNEL_CONFIGS=DEVELOPMENT ARCH_CONFIGS=ARM64 MACHINE_CONFIGS=SWEET
			BUILD_WERROR=0 BUILD_LTO=0 BUILD_DSYM=0 DO_CTFMERGE=0 MEMORY_SIZE=34359738368
			SYSCTL_HW_PHYSICALCPU=8 SYSCTL_HW_LOGICALCPU=8 RC_DARWIN_KERNEL_VERSION=25.5.0)
		[ "$LINUX" = 0 ] || linux_kernel_sdk macos "$ksdk" "$obj" "${mk[@]}"
		(cd "$XNU" && "${mk[@]}") \
			2>&1 | tee "$BUILD/xnu-macos27-build.log"
		K=$obj/DEVELOPMENT_ARM64_SWEET/kernel.development.sweet
		KS=$obj/DEVELOPMENT_ARM64_SWEET/mach.development.sweet
		[ -f "$K" ] || die "no kernel: see $BUILD/xnu-macos27-build.log"
		sh "$here/scripts/check-cpu-insns.sh" "$K.unstripped" || die "the macOS kernel would stop this phone: no image made"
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
# MACOS_ROOT (manifest), as IOS_ROOT below: file (APFS on userdata, the default) or partition (ufsroot= in the boot-args).
# MACOS_KEXTS_REPO: the repo whose macos/kexts to use (default DEVICE_REPO).
macos_boot() {
	need KDK RELISH_RESEARCH RELISH_DTB
	local map=() KX=$top/${MACOS_KEXTS_REPO:-$DEVICE_REPO}/macos/kexts
	[ -d "$KX" ] || die "no kext lists at $KX"
	if [ "${MACOS_ROOT:-file}" = partition ]; then
		grep -q "ufsroot=userdata" "$DEVR/$MACOS_BOOTARGS" && die "$DEV: MACOS_ROOT=partition, but $MACOS_BOOTARGS says ufsroot=userdata"
	else
		need MACOS_MAP; map=(--rootfile-map "$MACOS_MAP")
	fi
	local w=$BUILD/$DEV-macos-$VNAME
	rm -rf "$w"; mkdir -p "$w"

	step "our kexts ($MACOS_KEXTS_BUILD)"
	export SWEETKEXTS=$w/kexts            # kext lists name them as $SWEETKEXTS/NAME.kext
	mkdir -p "$SWEETKEXTS"
	for k in $MACOS_KEXTS_BUILD; do
		XNU=$XNU XNU_EXPORT_HDRS=$KOBJ/EXPORT_HDRS bash "$KX/$k/build.sh" "$SWEETKEXTS"
	done

	step "prelink the KDK's kexts into the kernel ($MACOS_KEXT_LIST)"
	python3 "$SHIMR/tools/kext-prelink.py" --kernel "$KS" --kdk "$KDK" --kexts "$KX/$MACOS_KEXT_LIST" \
		--patches "$KX/patches.txt" --lower-script "$SHIMR/tools/pac/lower-macho.py" --outdir "$w/prelink"
	local pk=$w/prelink/mach.development.sweet.kexts
	[ -f "$pk" ] || die "the prelink made no kernel in $w/prelink"

	step "device tree"
	local ramflag=; [ -z "$RAM" ] || ramflag="--ram $RAM"
	local umflag=; [ "$GPUUM" = 0 ] || umflag=--gpuum
	# shellcheck disable=SC2086
	RELISH_RESEARCH=$RELISH_RESEARCH RELISH_DTB=$RELISH_DTB \
		python3 "$SHIMR/tools/mkadt.py" "$w/macos.adt" $MACOS_ADT_FLAGS $ramflag $umflag ${map[@]+"${map[@]}"}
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

	step "macOS payload"
	python3 "$SHIMR/tools/mkpayload.py" "$pk" "$w/macos.adt" "$w/payload-macos.bin" --cmdline "$args" \
		--extra-segments "$w/prelink/extra-segments.json"
	PAYLOADS="$PAYLOADS macos=$w/payload-macos.bin"
}

# ---------------------------------------------------------------- iOS kernel
ios_kernel() {
	local obj=$BUILD/obj-ios27
	if [ "$NOKERNEL" = 1 ]; then
		IK=${IOS_KERNEL:-$obj/DEVELOPMENT_ARM64_SWEET/mach.development.sweet}
		[ -f "$IK" ] || die "-nokernel: no iOS kernel at $IK (build one first, or IOS_KERNEL=...)"
		step "iOS kernel: reusing $IK"
	else
		local isdk=$BUILD/linux-sdk-ios27
		[ "$LINUX" = 1 ] || { need KERNEL_SDK_BOOTSTRAP; isdk=$KERNEL_SDK_BOOTSTRAP; }
		step "iOS kernel ($KERNEL_REPO, build log $BUILD/xnu-ios27-build.log)"
		local mk=(make -j8 MAKEJOBS=-j8 ${XNU_MAKE_ARGS[@]+"${XNU_MAKE_ARGS[@]}"}
			SDKROOT="$(xcrun --sdk iphoneos --show-sdk-path)" KERNEL_SDKROOT="$isdk"
			OBJROOT="$obj" SYMROOT="$obj" KERNEL_CONFIGS=DEVELOPMENT ARCH_CONFIGS=ARM64 MACHINE_CONFIGS=SWEET
			BUILD_WERROR=0 BUILD_LTO=0 BUILD_DSYM=0 DO_CTFMERGE=0 MEMORY_SIZE=34359738368
			SYSCTL_HW_PHYSICALCPU=8 SYSCTL_HW_LOGICALCPU=8 RC_DARWIN_KERNEL_VERSION=25.5.0)
		[ "$LINUX" = 0 ] || linux_kernel_sdk ios "$isdk" "$obj" "${mk[@]}"
		(cd "$XNU" && "${mk[@]}") \
			2>&1 | tee "$BUILD/xnu-ios27-build.log"
		IK=$obj/DEVELOPMENT_ARM64_SWEET/mach.development.sweet
		[ -f "$IK" ] || die "no iOS kernel: see $BUILD/xnu-ios27-build.log"
		sh "$here/scripts/check-cpu-insns.sh" "$IK.unstripped" || die "the iOS kernel would stop this phone: no image made"
	fi
	shasum -a 256 "$IK"
}

# ---------------------------------------------------------------- iOS payload
# IOS_ROOT (manifest, or -iosroot): file = an APFS root file on userdata (default); partition = an HFS+ root on its own partition
# (the boot-args' ufsroot=, else IOS_PARTITION, else ios27): no extent map, and no APFS to prelink; hfsfile = HFS+ in the root file: the map, no APFS.
# The boot-args follow it: ufsroot=, and sweetapfstest=1 only with APFS.
ios_boot() {
	need RELISH_RESEARCH RELISH_DTB
	local w=$BUILD/$DEV-ios-$VNAME pk map=()
	rm -rf "$w"; mkdir -p "$w/prelink"
	local root=${IOSROOT:-${IOS_ROOT:-file}}
	case "$root" in partition | file | hfsfile) ;; *) die "iOS root \"$root\": partition, file or hfsfile" ;; esac
	if [ "$root" != partition ]; then need IOS_MAP; map=(--rootfile-map "$IOS_MAP"); fi
	if [ "$root" != file ]; then
		pk=$IK
	else
	need IOS_APFS_RESEARCH
	step "iOS: APFS + corecrypto prelink (from iOS 27.2's own kernelcache, $IOS_APFS_RESEARCH)"
	python3 "$here/scripts/ios/apfs-prelink.py" --kernel "$IK" --symbols "$IK" \
		--kernelcache "$IOS_APFS_RESEARCH/24B119__iPhone15,2/kernelcache.release.iPhone15,2" \
		--research "$IOS_APFS_RESEARCH" --outdir "$w/prelink" --lower-script "$SHIMR/tools/pac/lower-macho.py"
	pk=$w/prelink/mach.development.sweet.apfstest
	[ -f "$pk" ] || die "the iOS prelink made no kernel in $w/prelink"
	fi

	step "Relish Recovery"
	python3 "$top/relish-userland/recovery/mkrecovery.py" "$w/recovery.bin"

	step "iOS device tree"
	local ramflag=; [ -z "$RAM" ] || ramflag="--ram $RAM"
	local umflag=; [ "$GPUUM" = 0 ] || umflag=--gpuum
	# shellcheck disable=SC2086
	RELISH_RESEARCH=$RELISH_RESEARCH RELISH_DTB=$RELISH_DTB \
		python3 "$SHIMR/tools/mkadt.py" "$w/ios.adt" $IOS_ADT_FLAGS $ramflag $umflag ${map[@]+"${map[@]}"} --recovery "$w/recovery.bin"

	step "iOS boot-args"
	local args
	args=$(sed 's/#.*//' "$DEVR/$IOS_BOOTARGS" | tr -s ' \n\t' ' ' | sed 's/^ //; s/ $//')
	args=${args//@TIME@/${RELISH_TIME:-$(date +%s)}}
	local where; where=$(echo " $args " | sed -n 's/.* ufsroot=\([^ ]*\) .*/\1/p')
	if [ "$root" != partition ]; then where=userdata; elif [ "$where" = userdata ] || [ -z "$where" ]; then where=${IOS_PARTITION:-ios27}; fi
	args=$(echo " $args " | sed 's/ ufsroot=[^ ]*//g; s/ sweetapfstest=[^ ]*//g; s/^ //; s/ $//')" ufsroot=$where"
	[ "$root" != file ] || args="$args sweetapfstest=1"
	echo "iOS root: $root ($where)"
	[ -z "${IOS_EXTRA_ARGS:-}" ] || args="$args $IOS_EXTRA_ARGS"
	[ ${#args} -le 607 ] || die "iOS boot-args are ${#args} bytes; maximum is 607"
	echo "boot-args (${#args} bytes): $args"

	step "iOS payload"
	local extra=()
	[ "$root" != file ] || extra=(--extra-segments "$w/prelink/extra-segments.json")
	python3 "$SHIMR/tools/mkpayload.py" "$pk" "$w/ios.adt" "$w/payload-ios.bin" --cmdline "$args" ${extra[@]+"${extra[@]}"}
	PAYLOADS="ios=$w/payload-ios.bin $PAYLOADS"     # iOS first, like the menu
}

# ---------------------------------------------------------------- shim (prebuilt, or built with your pictures)
shim_image() {
	if [ "${SHIM_BUILD:-0}" != 1 ]; then
		need SHIM_IMAGE
		SHIM=$SHIM_IMAGE
		return
	fi
	command -v aarch64-linux-gnu-gcc >/dev/null || die "SHIM_BUILD=1 needs aarch64-linux-gnu-gcc (or set SHIM_IMAGE)"
	step "shim (BOARD=$SHIM_BOARD)"
	local sb=$BUILD/shim-$DEV
	rm -rf "$sb"; mkdir -p "$sb/tools"; cp -R "$SHIMR/shim" "$sb/"; cp "$SHIMR/tools/"*.py "$sb/tools/"
	mkdir -p "$sb/shim/out"
	# menu pictures from local.conf: a .bin (already converted) or a picture file (tools/mkmenuart.py, needs Pillow)
	local kv
	for kv in "ios:${MENU_ART_IOS:-}" "macos:${MENU_ART_MACOS:-}" "android:${MENU_ART_ANDROID:-}"; do
		local name=${kv%%:*} src=${kv#*:}
		[ -n "$src" ] || continue
		[ -f "$src" ] || die "local.conf: MENU_ART for $name: no $src"
		case "$src" in
		*.bin) cp "$src" "$sb/shim/out/$name-icon.bin" ;;
		*) python3 -c "import sys; sys.path.insert(0, '$sb/tools'); import importlib; m = importlib.import_module('mkmenuart'); m.convert('$src', '$sb/shim/out/$name-icon.bin')" ;;
		esac
	done
	[ -z "${BOOT_PICTURE:-}" ] || cp "$BOOT_PICTURE" "$sb/shim/out/bootpic.bin"
	(cd "$sb/shim" && BOARD=$SHIM_BOARD bash build.sh) 2>&1 | tail -3
	SHIM=$sb/shim/out/Image
}

# ---------------------------------------------------------------- pack
pack() {
	shim_image
	grep -aq "this boot image was built for $SHIM_BOARD" "$SHIM" || die "$SHIM is not a BOARD=$SHIM_BOARD shim"
	local cfg=$BUILD/$DEV-settings-$VNAME.txt tag=
	{
		echo "android=$WANT_ANDROID"
		[ -z "${TITLE_IOS:-}" ] || echo "title.ios=$TITLE_IOS"
		[ -z "${DETAIL_IOS:-}" ] || echo "detail.ios=$DETAIL_IOS"
		[ -z "${TITLE_MACOS:-}" ] || echo "title.macos=$TITLE_MACOS"
		[ -z "${DETAIL_MACOS:-}" ] || echo "detail.macos=$DETAIL_MACOS"
		# the menu's Recovery button: iOS's kernel with these words (relish-xnu-sm8150 bsd/dev/sweet_recovery.c); -v: its text until the menu is there
		[ "$WANT_IOS" = 0 ] || echo "recovery=-v sweetrecovery=1 sweetgpu=0 sweetcamhw=0 sweetabp=0 sweetmailbox=0 sweetboxroot=0 !sweetaudio !sweetpasscode !tu-cb"
		grep -v '^[[:space:]]*#' "$here/boot-options.conf" | grep -v '^[[:space:]]*$' || true
	} > "$cfg"
	[ "$WANT_IOS" = 0 ] || tag=${tag}ios-
	[ "$WANT_MACOS" = 0 ] || tag=${tag}macos-
	[ "$WANT_ANDROID" = 0 ] || tag=${tag}android-
	IMG=$OUT/$DEV-boot_b-$tag$VNAME.img
	local args=() p
	for p in $PAYLOADS; do args+=(--payload "$p"); done
	step "boot image (compressed payloads + settings)"
	if grep -aq RELISHZ1 "$SHIM" && grep -aq RELISHC1 "$SHIM"; then
		python3 "$SHIMR/tools/mkrelishboot.py" "$STOCK_BOOT" "$SHIM" "$IMG" "${args[@]}" --config "$cfg"
	else
		echo "note: $SHIM predates compressed payloads and settings: packing them plain, no Options screen"
		python3 "$SHIMR/tools/mkrelishboot.py" "$STOCK_BOOT" "$SHIM" "$IMG" "${args[@]}" --no-compress
	fi
	ls -l "$IMG"; shasum -a 256 "$IMG"
}

if [ "$KERNELONLY" = 1 ]; then
	[ "$WANT_IOS" = 0 ] || ios_kernel
	[ "$WANT_MACOS" = 0 ] || macos_kernel
	step "kernels"
	[ "$WANT_IOS" = 0 ] || ls -l "$IK"
	[ "$WANT_MACOS" = 0 ] || ls -l "$K"
	exit 0
fi
need STOCK_BOOT
PAYLOADS=
if [ "$WANT_MACOS" = 1 ]; then macos_kernel; macos_boot; fi
if [ "$WANT_IOS" = 1 ]; then ios_kernel; ios_boot; fi
pack

step "flash"
cat <<EOF
# $NAME only: the boot menu of this image refuses to run on another phone
# into the bootloader: ssh guac rebootbl (iOS), ssh guacmac rebootbl (macOS), or hold the volume keys + power
fastboot flash $BOOT_SLOT $IMG
fastboot reboot
EOF
