#!/bin/bash
# macOS: which GPU driver is on the phone, which one each program runs, what it refused, and the pixels of both screens (screen-pixels.c). Reads only. On the Mac, with the
# corruption in sight on a screen (nothing private open: the pictures are kept in research/gpu, gitignored):
#   bash scripts/macos/gpu-look.sh PHONE_IP      -> research/gpu/MMDD-HHMM/ and the short lines here, about 30 s
set -u
[ $# -eq 1 ] || { sed -n 2,4p "$0"; exit 2; }
R=$(cd "$(dirname "$0")/../.." && pwd); D=$R/research/gpu/$(date +%m%d-%H%M); mkdir -p "$D"
B=$R/../relish-gpu/out/m5-plugin/NativeAdrenoMetal.bundle/Contents/MacOS
H="-o LogLevel=ERROR -o ConnectTimeout=10 -o ServerAliveInterval=5 -o ServerAliveCountMax=6 -o HostName=$1"
T=$(mktemp -d) && xcrun --sdk macosx clang -arch arm64 -mmacos-version-min=14.0 -O2 -Wall -o "$T/screen-pixels" "$R/../relish-userland/macos/dock/screen-pixels.c" &&
	codesign -f -s - "$T/screen-pixels" 2>/dev/null && scp -q $H "$T/screen-pixels" guacmac:/tmp/screen-pixels || echo "  * screen-pixels not built or not sent: no pictures"
sum() { shasum -a 256 "$1" 2>/dev/null | cut -c1-16; }
{ echo "a='$(sum "$B/NativeAdrenoMetal")' b='$(sum "$B/librelish_nmb.dylib")'"; cat <<'PHONE'
# the pictures first: what is wrong may be gone in half a minute
rm -rf /tmp/gpulook; mkdir -p /tmp/gpulook; /tmp/screen-pixels /tmp/gpulook
echo "== pictures taken"
E=/System/Library/Extensions/NativeAdrenoMetal.bundle/Contents/MacOS; L=/var/local/relish-metal.log
s() { shasum -a 256 "$1" 2>/dev/null | cut -c1-16; }
pa=$(s $E/NativeAdrenoMetal); pb=$(s $E/librelish_nmb.dylib)
echo "== the driver on the phone: $pa $pb, installed $(stat -f %Sm $E/librelish_nmb.dylib)"
if [ "$pa" = "$a" ] && [ "$pb" = "$b" ]; then echo "  * the same as the newest one built on the Mac for macOS"; else echo "  * NOT the one last built on the Mac ($a $b)"; fi
for n in WindowServer Dock Finder; do for p in $(pgrep -x $n); do
	echo "  * $n: started $(ps -o lstart= -p $p), driver loaded from: $(vmmap $p 2>/dev/null | grep -aoE '/[^ ]*(librelish_nmb.dylib|AppleParavirt[^ ]*|AGXMetal[^ ]*)' | sort -u | head -2 | tr '\n' ' ')"
done; done
echo "== settings"; ls -d /var/local/relish-* 2>/dev/null | sed 's/^/  * /'; { sysctl kern.sweet_fb_again kern.sweet_fb_dp_gpu; sysctl -n kern.sweet_try | head -1; } 2>&1 | sed 's/^/  * /'
echo "== what the driver refused or lost, last 20000 lines of its log, by program"
tail -20000 $L | grep -av 'stall thread' | grep -aiE 'refus|unsupported|error|fail|lost|fault|not found|missing' > /tmp/gl.txt
sed -E 's/^[^ ]* //; s/0x[0-9a-f]+/#/g; s/\[[0-9]+ /[/; s/[0-9]{3,}/N/g' /tmp/gl.txt | cut -c1-200 | sort | uniq -c | sort -rn | head -14 | sed 's/^/  * /'
echo "== GPU resets since the start (relish124: whose job, what was missing)"; sysctl -n kern.sweet_gpu_stuck 2>&1 | tail -34 | sed 's/^/  * /'
echo "== the GPU in the kernel"; dmesg | grep -aE 'SWEET (GPU|SMMU)|gpu fault|hang' | grep -avE 'governor|hfi id' | tail -8 | cut -c1-200 | sed 's/^/  * /'
echo "-- log"; tail -400 $L | grep -av 'stall thread'; echo "-- all refusals"; tail -400 /tmp/gl.txt
echo "== pictures"; ls -l /tmp/gpulook | awk 'NR > 1 {print "  * " $NF ": " $5 " bytes"}'
PHONE
} | ssh $H guacmac 'bash -s' 2>&1 | tee "$D/log.txt" | grep --line-buffered -E '^(==|  \*)' | cut -c1-300
scp -q $H "guacmac:/tmp/gpulook/*" "$D/" 2>/dev/null
ssh $H guacmac 'rm -rf /tmp/gpulook'
echo "whole: $D"; ls "$D"
