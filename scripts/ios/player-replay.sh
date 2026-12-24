#!/bin/bash
# The lock screen player's captured drawing (player-capture.sh), again on the phone: the whole frame, then its parts, then
# the smallest part that hangs the GPU with the shader compiler's and the driver's switches. On the Mac:
#   bash scripts/ios/player-replay.sh PHONE_IP [CAPTURE_FOLDER]     (default: the newest research/player/ folder)
# Builds relish-gpu/tools/m5/relish_chain.m, copies it and the captures to /var/tmp/chain on the phone, runs, removes them.
# The phone stays usable; a hang drops a frame or two on the screen. Keep it unlocked, on the home screen, no video.
set -eu
[ $# -ge 1 ] || { sed -n 2,7p "$0"; exit 2; }
R=$(cd "$(dirname "$0")/../.." && pwd)
G=$R/../relish-gpu
ip=$1
C=${2:-$(ls -d "$R"/research/player/*/ | tail -1)}
C=${C%/}
LOWER=${LOWER_MACHO:-$R/../relish-shim/tools/pac/lower-macho.py}
B=$R/research/player/relish-chain
xcrun --sdk iphoneos clang -arch arm64e -mios-version-min=17.0 -isysroot "$(xcrun --sdk iphoneos --show-sdk-path)" -O2 -Wall \
	-fobjc-arc "$G/tools/m5/relish_chain.m" -framework Foundation -framework Metal -framework CoreGraphics -o "$B"
codesign -f -s - "$B"
python3 "$LOWER" "$B"
codesign --verify --strict "$B"
echo "built; captures: $C"
p() { ssh -C -o LogLevel=ERROR -o ConnectTimeout=8 -o HostName="$ip" guac "$@"; }
p 'rm -rf /var/tmp/chain; mkdir -p /var/tmp/chain' </dev/null
cp "$B" "$C/relish-chain"
( cd "$C" && COPYFILE_DISABLE=1 tar -cf - relish-chain relish-lib-*.metallib $(grep -lE '"(D8F18V|D8F18H|D4F10V|D4F10H|F7V|F7H|U32P3F3H|U32P3F3V|blended_fragment|rotation_fragment|pinch_fragment)"' relish-capture-*/capture.json | sed 's#/.*##') ) |
	p 'tar -xf - -C /var/tmp/chain'
p 'cat > /var/tmp/chain/run.sh; sh /var/tmp/chain/run.sh; rm -rf /var/tmp/chain' <<'P'
cd /var/tmp/chain || exit 1
export RELISH_METAL=1
d() { grep -l "\"$1\"" relish-capture-*/capture.json | head -1 | sed 's#/.*##'; }
B=$(d blended_fragment); R=$(d rotation_fragment); P=$(d pinch_fragment)
C="$(d D8F18V) $(d D8F18H) $(d D4F10V) $(d D4F10H) $(d F7V) $(d F7H) $(d U32P3F3H) $(d U32P3F3V)"
N=${FRAMES:-60}
# r NAME IR3_FLAGS FD_FLAGS CAPTURES...   (a run that hung sets last=HUNG)
r() {
	_n=$1 _i=$2 _f=$3; shift 3
	_o=$(IR3_SHADER_DEBUG=$_i FD_MESA_DEBUG=$_f ./relish-chain . $N "$@" 2>&1 | grep -v "^debug" | tail -1)
	case "$_o" in HUNG*) last=HUNG ;; *) last=ok ;; esac
	printf '%-34s %s\n' "$_n" "${_o:-no answer (crashed?)}"
}
echo "== resets before: $(sysctl -n kern.sweet_gpu_stuck | head -1)"
echo "== the whole frame, as the player draws it"
r "whole frame" "" inorder $B $R $C $P; whole=$last
export CHAIN_INFLIGHT=3; r "whole frame, 3 in flight" "" inorder $B $R $C $P; [ $last = HUNG ] && whole=HUNG
export CHAIN_INFLIGHT=1; r "whole frame, 1 in flight" "" inorder $B $R $C $P
unset CHAIN_INFLIGHT; export CHAIN_OWN=1; r "whole frame, captured pictures" "" inorder $B $R $C $P
unset CHAIN_OWN
echo "== parts"
r "blended" "" inorder $B; b=$last
r "rotation" "" inorder $R; o=$last
r "pinch" "" inorder $P; p=$last
r "blur" "" inorder $C
r "blended + rotation" "" inorder $B $R; br=$last
r "rotation + blur" "" inorder $R $C; rc=$last
r "blur + pinch" "" inorder $C $P; cp=$last
r "blended + rotation + pinch" "" inorder $B $R $P
r "blended + rotation + blur" "" inorder $B $R $C
r "rotation + blur + pinch" "" inorder $R $C $P
# the smallest part that hangs, with every switch
S= T=
if [ $p = HUNG ]; then S=$P T=pinch; elif [ $o = HUNG ]; then S=$R T=rotation; elif [ $b = HUNG ]; then S=$B T=blended
elif [ $br = HUNG ]; then S="$B $R" T="blended+rotation"; elif [ $rc = HUNG ]; then S="$R $C" T="rotation+blur"
elif [ $cp = HUNG ]; then S="$C $P" T="blur+pinch"; elif [ $whole = HUNG ]; then S="$B $R $C $P" T="whole frame"; fi
if [ -n "$S" ]; then
	echo "== $T, switches"
	for x in inorder noubwc notile nobin sysmem gmem nolrz nolrzfc nosbin direct ddraw flush noblit noscis serialc noindirect; do r "$T $x" "" "inorder,$x" $S; done
	for x in thread64 nopreamble noearlypreamble fullsync fullnop expandrpt nouboopt nodescprefetch nofp16 spillall; do r "$T $x" "nocache,$x" inorder $S; done
else
	echo "== nothing hung: switches skipped"
fi
echo "== resets after: $(sysctl -n kern.sweet_gpu_stuck | head -1)"
dmesg | grep -aE "SWEET GPU: (HANG: (>>|RBBM|IB1)|RECOVER #[0-9]+: (job|smmu))" | cut -c1-190 | tail -80
P
mv "$C/relish-chain" "$R/research/player/relish-chain" 2>/dev/null || true
echo "player-replay.sh: done"
