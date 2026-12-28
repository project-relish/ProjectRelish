#!/bin/bash
# The tools a Linux machine (x86_64 or arm64) needs for ./build.sh: run once, no root needed, about 2 GB.
#   bash scripts/linux/setup.sh
# They go to ../build/linux-tools next to the repos (RELISH_LINUX_TOOLS changes that). Nothing from Xcode is used:
#   - clang, Apple's own open source linker and object tools (ld64, cctools), bison, flex ...: conda-forge packages
#   - mig: built here from Apple's bootstrap_cmds (APSL)
#   - libdispatch's source (Apache-2.0): kernel-sdk.sh makes the kernel's firehose library from it
# Needs from the distribution: bash, curl, git, make, a C compiler, python3, perl, tar, bzip2, xz
# (Debian/Ubuntu: sudo apt install build-essential curl git python3 perl bzip2 xz-utils).
set -euo pipefail
here="$(cd "$(dirname "$0")" && pwd)"; top="$(cd "$here/../../.." && pwd)"
T=${RELISH_LINUX_TOOLS:-$top/build/linux-tools}
LLVM=21                                                      # the clang Xcode 27's is based on
MIG_COMMIT=c71d2d72f48995baaea76148f61002e5299841de          # bootstrap_cmds
DISPATCH_COMMIT=2361ffb78a76f7ee488cd052eb0bc5c767118bf9     # libdispatch-1542.0.4
[ "$(uname -s)" = Linux ] || { echo "setup.sh: only for Linux" >&2; exit 1; }
for t in curl git make cc python3 perl tar bzip2 xz; do command -v $t >/dev/null || { echo "setup.sh: install $t first" >&2; exit 1; }; done
case "$(uname -m)" in x86_64) sub=linux-64 ;; aarch64 | arm64) sub=linux-aarch64 ;; *) echo "setup.sh: x86_64 or arm64 only" >&2; exit 1 ;; esac
mkdir -p "$T"; T=$(cd "$T" && pwd)

if [ ! -x "$T/micromamba" ]; then
	echo "== micromamba (conda-forge's installer)"
	mkdir -p "$T/mm"
	curl -fsSL "https://conda.anaconda.org/conda-forge/$sub/micromamba-2.10.0-1.tar.bz2" | tar -xj -C "$T/mm" bin/micromamba
	mv "$T/mm/bin/micromamba" "$T/micromamba"
fi
want="clang $LLVM, ld64, cctools, tcsh"
if [ "$(cat "$T/env/relish-tools" 2>/dev/null)" != "$want" ]; then
	echo "== $want"
	MAMBA_ROOT_PREFIX=$T/mamba "$T/micromamba" create -y -q -p "$T/env" -c conda-forge --override-channels \
		"clang=$LLVM" "clangxx=$LLVM" "llvm-tools=$LLVM" cctools_osx-arm64 ld64_osx-arm64 unifdef flex bison m4 lzfse tcsh
	rm -rf "$T/mamba"                                    # the downloads
	echo "$want" > "$T/env/relish-tools"
fi

echo "== mig"
rm -rf "$T/mig-src"
git init -q "$T/mig-src"
git -C "$T/mig-src" fetch -q --depth 1 https://github.com/apple-oss-distributions/bootstrap_cmds "$MIG_COMMIT"
git -C "$T/mig-src" checkout -q FETCH_HEAD
mkdir -p "$T/migroot/bin" "$T/migroot/libexec"
(
	cd "$T/mig-src/migcom.tproj"      # handler.c is a leftover: Apple's project does not build it either
	export M4=$T/env/bin/m4
	"$T/env/bin/bison" -y -d parser.y
	"$T/env/bin/flex" lexxer.l
	cc -O1 -w -std=gnu11 -D_GNU_SOURCE -DMIG_VERSION='"relish-linux"' -I. -I"$here/include" -include "$here/include/relish-host.h" \
		-o "$T/migroot/libexec/migcom" $(ls *.c | grep -v "^handler.c$")
	cp mig.sh "$T/migroot/bin/mig"; chmod +x "$T/migroot/bin/mig"
)
echo "== libdispatch"
rm -rf "$T/libdispatch"
git init -q "$T/libdispatch"
git -C "$T/libdispatch" fetch -q --depth 1 https://github.com/apple-oss-distributions/libdispatch "$DISPATCH_COMMIT"
git -C "$T/libdispatch" checkout -q FETCH_HEAD
printf '%s\n' "$LLVM" > "$T/ready"
echo "setup.sh: done ($T). Now ./build.sh works as on a Mac."
