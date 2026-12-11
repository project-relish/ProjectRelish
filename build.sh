#!/bin/bash
# Project Relish build: ./build.sh -device hotdogg -ram 12g -os macOS
# 2026-12-10: reads the manifest and checks the repos; the build steps are not wired to the new layout yet.
set -euo pipefail
here="$(cd "$(dirname "$0")" && pwd)"; top="$(dirname "$here")"
DEV= RAM= OSN=
while [ $# -gt 0 ]; do
	case "$1" in
	-device) DEV=$2; shift 2 ;;
	-ram) RAM=${2%[gG]}; shift 2 ;;
	-os) OSN=$2; shift 2 ;;
	*) echo "usage: $0 -device NAME -ram NNg -os macOS|iOS" >&2; exit 1 ;;
	esac
done
[ -n "$DEV" ] && [ -n "$OSN" ] || { echo "usage: $0 -device NAME -ram NNg -os macOS|iOS" >&2; exit 1; }
M=$here/manifests/$DEV.conf
[ -f "$M" ] || { echo "no manifest for $DEV (have: $(ls "$here/manifests" | sed 's/\.conf//' | tr '\n' ' '))" >&2; exit 1; }
. "$M"
case " $OS " in *" $OSN "*) ;; *) echo "$DEV supports: $OS" >&2; exit 1 ;; esac
RAM=${RAM:-${RAM_GB%% *}}
echo "device  $NAME ($DEVICE, $SOC), ${RAM} GB, $OSN, flash to $BOOT_SLOT"
for r in "$KERNEL_REPO" relish-shim relish-userland "$DEVICE_REPO"; do
	[ -d "$top/$r" ] && echo "repo    $r: found" || echo "repo    $r: MISSING (clone it next to relish)"
done
echo
echo "Not wired up yet: the build steps still live in scripts/macos and scripts/ios and expect the old layout."
exit 2
