#!/bin/sh
# Has a kernel instructions that the Snapdragon 855's cores (Kryo 485: ARMv8.2, no SHA3, SHA512, SM3/4, FlagM, RCpc2, JSCVT, FCMA, I8MM, BF16, MTE ...) do not know?
# The compiler takes them by itself for ordinary loops when a flag allows it: an eor3 in the display's GPU path reset the phone without a trace (12-30).
#   sh scripts/check-cpu-insns.sh KERNEL.unstripped...      0: none; 1: some, with the functions they are in. About 10 s a kernel; build.sh runs it.
bad=0
for k in "$@"; do
	[ -f "$k" ] || { echo "check-cpu-insns.sh: no $k"; bad=1; continue; }
	xcrun llvm-objdump -d --no-show-raw-insn "$k" | awk -v k="$k" '
		/^[0-9a-f]+ <.*>:$/ { f = $2; n++; next }
		{ i = $2; sub(/\..*/, "", i) }
		i ~ /^(eor3|bcax|rax1|xar|sha512(h|h2|su0|su1)|sm3.*|sm4.*|cfinv|rmif|setf8|setf16|axflag|xaflag|stlur[bh]?|ldapur(b|h|sb|sh|sw)?|fjcvtzs|fcmla|fcadd|usdot|sudot|smmla|ummla|usmmla|bfdot|bfmmla|bfmlal[bt]|bfcvtn?|frint(32|64)[xz]|irg|gmi|st[z2]*g|ldg|wfet|wfit|cpy(f?[pme].*)|set[pme].*)$/ { c[i " in " f]++; t++ }
		END { if (n < 1000) { print "check-cpu-insns.sh: " k ": not taken apart (" n+0 " functions)"; exit 1 }
			for (x in c) print "   " x " (" c[x] ")"; if (t) { print "check-cpu-insns.sh: " k ": " t " instructions this phone does not have"; exit 1 } }' || bad=1
done
exit $bad
