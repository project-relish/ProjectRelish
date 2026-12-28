#!/bin/bash
# On a Mac, after a kernel build: keep what Apple's iig made of XNU's .iig files in the kernel repo, for Linux builds
# (scripts/linux/bin/iig). Only needed when a .iig file has changed.
#   bash scripts/linux/iig-save.sh [OBJROOT]        default ../build/obj-ios27
set -euo pipefail
top="$(cd "$(dirname "$0")/../../.." && pwd)"; O=${1:-$top/build/obj-ios27}/DEVELOPMENT_ARM64_SWEET/iokit; X=$top/relish-xnu-sm8150/iokit
save() {        # SOURCES GENERATED
	mkdir -p "$1/iig"
	(cd "$1" && for f in *.iig; do
		b=${f%.iig}
		# without iig's build date, so that nothing changes when nothing changed
		for g in "$b.h" "$b.iig.cpp"; do sed '1,3s|iig(\(DriverKit-[0-9.]*\)[^)]*)|iig(\1)|' "$2/$g" > "iig/$g"; done
		if command -v sha256sum >/dev/null; then sha256sum "$f"; else shasum -a 256 "$f"; fi
	done > iig/SOURCES.sha256)
	echo "$1/iig"
}
save "$X/DriverKit" "$O/DriverKit"
save "$X/Tests/TestServices" "$O/DEVELOPMENT/Tests/TestServices"
