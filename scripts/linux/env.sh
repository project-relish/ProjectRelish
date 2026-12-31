# Sourced by build.sh on Linux: puts scripts/linux/bin (xcrun, clang, ditto ... as the build expects them) in front of PATH.
export RELISH_LINUX=$here/scripts/linux
export RELISH_LINUX_TOOLS=${RELISH_LINUX_TOOLS:-$top/build/linux-tools}
[ -f "$RELISH_LINUX_TOOLS/ready" ] || die "Linux: run 'bash scripts/linux/setup.sh' once first"
export LC_ALL=C                          # sort(1) in the order macOS has
export RELISH_SDK_VERSION=${RELISH_SDK_VERSION:-27.2}      # what the kernels say they were built for
export PATH=$RELISH_LINUX/bin:$PATH
export XNU_AVAILABILITY_PL=${XNU_AVAILABILITY_PL:-$RELISH_LINUX/bin/availability}
# what XNU's makefiles name by a macOS path or ask macOS for
XNU_MAKE_ARGS=(XCRUN="$RELISH_LINUX/bin/xcrun" PLUTIL="$RELISH_LINUX/bin/plutil" HOST_OS_VERSION=27.0
	HOST_CC="$RELISH_LINUX/bin/host-cc" HOST_CODESIGN=true HOST_CODESIGN_ALLOCATE=true DOCONF_SHELL="$RELISH_LINUX_TOOLS/env/bin/tcsh -f" RM="$(command -v rm) -f" DO_CTFCONVERT=0)

# ios|macos SDKDIR OBJROOT MAKE...: the kernel SDK (kernel-sdk.sh). Its library needs the kernel's exported headers, so those are made first.
linux_kernel_sdk() {
	local os=$1 sdk=$2 obj=$3; shift 3
	local lib=$sdk/usr/local/lib/kernel/libfirehose_kernel.a
	[ ! "$lib" -nt "$RELISH_LINUX/kernel-sdk.sh" ] || return 0
	rm -rf "$lib" "${obj:?}"/DEVELOPMENT_ARM64_SWEET/{kernel,mach}.development.sweet*	# made another way before: make does not see that the kernel has to be linked anew
	echo "kernel SDK for $os: $sdk"
	bash "$RELISH_LINUX/kernel-sdk.sh" "$sdk" /nonexistent "$os" "$XNU"
	(cd "$XNU" && "$@" exporthdrs) > "$sdk/exporthdrs.log" 2>&1 || { tail -20 "$sdk/exporthdrs.log"; die "exporting the kernel's headers failed: $sdk/exporthdrs.log"; }
	bash "$RELISH_LINUX/kernel-sdk.sh" "$sdk" "$obj/EXPORT_HDRS" "$os" "$XNU"
}
