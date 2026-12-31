#!/bin/bash
# The "kernel SDK" XNU links against: one header and one small library (firehose, the kernel's end of os_log), made from
# Apple's libdispatch (Apache-2.0, fetched by setup.sh). build.sh runs this on Linux instead of using KERNEL_SDK_BOOTSTRAP.
#   kernel-sdk.sh OUTDIR EXPORT_HDRS ios|macos XNU_SOURCE
set -euo pipefail
here="$(cd "$(dirname "$0")" && pwd)"; T=${RELISH_LINUX_TOOLS:?}; O=$1 H=$2; L=$T/libdispatch
inc=$O/usr/local/include/kernel/os lib=$O/usr/local/lib/kernel
mkdir -p "$inc" "$lib"
r=0; "$T/env/bin/unifdef" -DKERNEL=1 -DOS_FIREHOSE_SPI=1 -DOS_VOUCHER_ACTIVITY_SPI_TYPES=1 -UOS_VOUCHER_ACTIVITY_SPI \
	"$L/os/firehose_buffer_private.h" > "$inc/firehose_buffer_private.h.new" || r=$?
[ $r -le 1 ] || exit $r                                  # 1: it changed something
cmp -s "$inc/firehose_buffer_private.h.new" "$inc/firehose_buffer_private.h" || cp "$inc/firehose_buffer_private.h.new" "$inc/firehose_buffer_private.h"
[ -d "$H" ] || exit 0                                    # first call: the header only
[ ! -f "$lib/libfirehose_kernel.a" ] || exit 0
v=${RELISH_SDK_VERSION:-27.2}
case "$3" in ios) min=-mios-version-min=$v ;; macos) min=-mmacosx-version-min=$v ;; *) exit 2 ;; esac
h=(); for d in osfmk bsd libkern iokit pexpert libsa san security libkern/firehose libkern/os; do h+=(-I"$H/$d"); done
# libdispatch's own flags for this library (xcodeconfig/libfirehose_kernel.xcconfig)
# (what the phone's cores do not have is taken away by name, as in the kernel's MakeInc.def: clang goes by the M1 for macOS and made a stlur of this)
no=(); for f in sha3 rcpc-immo flagm jsconv complxnum fp16fml; do no+=(-Xclang -target-feature -Xclang "-$f"); done
"$here/bin/clang" -arch arm64 $min -march=armv8.2-a+crypto "${no[@]}" -mkernel -nostdlibinc -std=gnu11 -fblocks -O2 -DKERNEL=1 -DPRIVATE=1 \
	-DKERNEL_PRIVATE=1 -DDISPATCH_USE_DTRACE=0 -DOS_FIREHOSE_SPI=1 -DOS_ATOMIC_CONFIG_MEMORY_ORDER_DEPENDENCY=1 \
	-DOS_ATOMIC_CONFIG_STARVATION_FREE_ONLY=0 -I"$L" -I"$L/private" -I"$L/src" "${h[@]}" -I"$4/EXTERNAL_HEADERS" -I"$here/include/kernel" \
	-c "$L/src/firehose/firehose_buffer.c" -o "$O/firehose_buffer.o"
"$here/bin/libtool" -static -o "$lib/libfirehose_kernel.a" "$O/firehose_buffer.o"
