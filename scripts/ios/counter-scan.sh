#!/bin/bash
# Does an app read the CPU's counter directly (CNTVCT/CNTPCT/CNTFRQ) instead of asking the system for the time? With the
# 24 MHz system clock over the 19.2 MHz counter (relish65) such code can mix two rates. On the Mac:
#   bash scripts/ios/counter-scan.sh PHONE_IP /Applications/YouTube.app
# Reads the app's programs over ssh, keeps none of them; changes nothing on the phone. Prints how many such reads there are and
# the few instructions around each (also in research/counter/NAME.txt, gitignored).
set -u
[ $# -eq 2 ] || { sed -n 2,7p "$0"; exit 2; }
R=$(cd "$(dirname "$0")/../.." && pwd); mkdir -p "$R/research/counter"
O=$R/research/counter/$(basename "$2" .app).txt
p() { ssh -o LogLevel=ERROR -o ConnectTimeout=8 -o HostName="$ip" guac "$@" 2>/dev/null </dev/null; }
ip=$1
n=$(basename "$2" .app)
p "ls $2/$n; find $2/Frameworks $2/PlugIns -type f -size +64k 2>/dev/null | grep -E '\.framework/[^/.]*$|\.dylib$|\.appex/[^/.]*$'" | sort -u | while IFS= read -r f; do
	p "cat '$f'" | python3 -c '
import sys, struct, array
d = sys.stdin.buffer.read(); name = sys.argv[1]
if d[:4] != b"\xcf\xfa\xed\xfe":
    print(name, "- not a 64-bit program, skipped"); sys.exit()
w = array.array("I"); w.frombytes(d[:len(d) & ~3])
what = {0xd53be000: "CNTFRQ", 0xd53be020: "CNTPCT", 0xd53be040: "CNTVCT", 0xd53be0a0: "CNTPCTSS", 0xd53be0c0: "CNTVCTSS"}
hit = [(i, what[x & 0xffffffe0]) for i, x in enumerate(w) if (x & 0xffffffe0) in what]
print("%s: %d bytes, %d direct counter reads" % (name, len(d), len(hit)), {k: sum(1 for _, h in hit if h == k) for k in what.values() if any(h == k for _, h in hit)})
for i, k in hit[:60]:
    print("  %s +%#x : %s" % (k, i * 4, " ".join("%08x" % x for x in w[max(0, i - 6):i + 18])))
' "$f"
done | tee "$O" | cut -c1-150
echo "saved in $O"
