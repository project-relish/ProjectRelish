#!/bin/bash
# macOS's frames for the dock's monitor are empty: does macOS compose nothing, or does the GPU not write them? And which modes does the monitor take?
#   bash scripts/macos/dock-frame.sh PHONE_IP      -> research/dock/frame-MMDD-HHMM/ (gitignored): log.txt and screenshots of each display
# On the Mac, phone unlocked in macOS, monitor plugged in, about 90 s. WATCH THE MONITOR at A and B: which colour, if any? It ends in 2560x1440 at 60 Hz.
set -u
[ $# -eq 1 ] || { sed -n 2,5p "$0"; exit 2; }
R=$(cd "$(dirname "$0")/../.." && pwd); D=$R/research/dock/frame-$(date +%m%d-%H%M); mkdir -p "$D"; O=$D/log.txt
H="-o LogLevel=ERROR -o ConnectTimeout=10 -o ServerAliveInterval=5 -o ServerAliveCountMax=6 -o HostName=$1"
ssh $H guacmac 'bash -s' <<'PHONE' 2>&1 | tee "$O" | grep --line-buffered -E '^(==|>>|  \*)' | cut -c1-230
D=/var/local/bin/dpaux; S() { sysctl -n "$1" 2>&1; }
pk() { $D peek "$@" 2>/dev/null </dev/null | awk '/ = /{printf "%s ", $3}'; }
po() { $D poke "$1" "$2" >/dev/null 2>&1 </dev/null; }
rm -rf /tmp/dockframe; mkdir -p /tmp/dockframe; chmod 777 /tmp/dockframe
[ "$(S kern.sweet_fb_dp_on)" = 1 ] || { echo "== not docked: nothing to look at"; tail -12 /var/local/dp/dockd.log; exit 1; }
u=$(stat -f %u /dev/console); echo "== the displays macOS has (user $u)"
caffeinate -u -t 100 </dev/null >/dev/null 2>&1 &
launchctl asuser "$u" sudo -u "#$u" /var/local/bin/relish-screens list </dev/null 2>&1 | sed 's/^/  * /'
sleep 3
echo "== screenshots"
for i in 1 2 3; do
	launchctl asuser "$u" sudo -u "#$u" screencapture -x -D $i /tmp/dockframe/user-$i.png </dev/null 2>&1 | sed "s/^/    user $i: /"
	launchctl asuser "$u" screencapture -x -D $i /tmp/dockframe/root-$i.png </dev/null 2>&1 | sed "s/^/    root $i: /"
done
ls -l /tmp/dockframe | awk 'NR > 1 {print "  * " $NF ": " $5 " bytes"}'
echo "== frames since the monitor came"; dmesg | grep -a 'compose swap' | awk '{k = $0; sub(/.*surface [0-9]+ /, "", k); sub(/ fmt.*alpha/, " alpha", k); n[k]++} END {for (k in n) print "  * " n[k] " x " k}'
dmesg | grep -aE 'SWEET (GPU|SMMU)|fault|hang' | grep -avE 'governor|hfi id' | tail -40
for s in kern.sweet_gpu_stuck kern.sweet_gpu_pool; do echo "$s: $(S $s | tail -12)"; done
echo "== WindowServer's driver log"; W=$(pgrep -x WindowServer | head -1)
grep -a "\[$W WindowServer\]" /var/local/relish-metal.log | grep -avE 'stall thread|air.warm' | tail -200 | cut -c1-900
echo "  * lines with refused/error/lost: $(grep -a "\[$W WindowServer\]" /var/local/relish-metal.log | grep -aciE 'refused|error|fail|lost')"
echo "== what WindowServer said when the monitor came (up to 60 s)"
t=$(grep ' docked (' /var/local/dp/dockd.log | tail -1 | cut -c1-19); echo "docked at $t"
s=$(date -j -f '%Y-%m-%d %H:%M:%S' "$t" +%s 2>/dev/null)
[ -z "$s" ] || { log show --start "$(date -r $((s - 45)) '+%Y-%m-%d %H:%M:%S')" --end "$(date -r $((s + 60)) '+%Y-%m-%d %H:%M:%S')" --info --style compact --predicate 'process == "WindowServer"' > /tmp/ws.log 2>&1 </dev/null & l=$!
	i=0; while kill -0 $l 2>/dev/null && [ $i -lt 60 ]; do sleep 1; i=$((i + 1)); done; kill $l 2>/dev/null
	grep -aiE 'display|hotplug|mode|black|blank|fade|mirror|metal|gpu|surface|error' /tmp/ws.log | grep -avE 'TCC|xpc:connection' | head -400 | cut -c1-420; echo "  * $(wc -l < /tmp/ws.log | tr -d ' ') lines"; }
colour() {	# the mixers' own colour instead of the pipes, 8 s, then as before; two mixers when wider than 2560
	a=$(pk 0xae02208); b=$(pk 0xae0220c); two=$(S kern.sweet_fb_dp_mode | awk '{print ($1 > 2560)}')
	po 0xae47008 $1; po 0xae47010 $2; po 0xae02208 0x01000000
	if [ "$two" = 1 ]; then po 0xae48008 $1; po 0xae48010 $2; po 0xae0220c 0x01000000; po 0xae02218 0x00020300; else po 0xae02218 0x00020100; fi
	sleep 8; echo "    layers $(pk 0xae02208 0xae0220c) flush $(pk 0xae02218)"
	po 0xae47008 0; po 0xae47010 0; po 0xae02208 0x${a% }
	if [ "$two" = 1 ]; then po 0xae48008 0; po 0xae48010 0; po 0xae0220c 0x${b% }; po 0xae02218 0x00021b00; else po 0xae02218 0x00020900; fi
}
mode() { $D retime nopause notpg mode=$1 > /var/local/dp/retime-last.log 2>&1 </dev/null; echo "  * $1: dpaux rc $?, docked $(S kern.sweet_fb_dp_on), on the link $(S kern.sweet_fb_dp_mode)"; echo "-- dpaux $1"; tail -c 7000 /var/local/dp/retime-last.log; }
d=$(pgrep -f '[r]elish-dockd.sh' | head -1); [ -z "$d" ] || kill -STOP $d
case "$(S kern.sweet_fb_dp_mode)" in "2560 1440 "*) ;; *) mode 2560x1440@60; sleep 5;; esac
echo ">> A  2560x1440 at 60 Hz, a plain colour for 8 s: does it show?"; colour 0x00ff00ff 0x0
echo ">> B  3840x1080 at 120 Hz (black for about 10 s), then a plain colour for 8 s: does it show?"; mode 3840x1080@120; sleep 5; colour 0x00ff00ff 0x0
echo ">> back to 2560x1440"; mode 2560x1440@60
[ -z "$d" ] || kill -CONT $d
echo "== done: a colour at A? at B? did it fill the monitor?"
PHONE
scp -q $H "guacmac:/tmp/dockframe/*.png" "$D/" 2>/dev/null
echo "whole: $D"; ls "$D"
