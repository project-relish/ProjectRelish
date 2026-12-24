#!/bin/sh
# Keyboard lag on iOS 27: record what the phone does while typing lags. Run on the Mac WHILE IT LAGS (no reboot or
# respring first), with Notes open and the keyboard up:
#   sh scripts/ios/keyboard-lag.sh PHONE_IP
# The recording runs on the phone by itself, so a Wi-Fi drop does not lose it; this script waits and fetches it.
# (The phone's login shell is zsh: no globs in the ssh commands, an unmatched one stops the line.)
# Changes nothing on the phone except its own files in /var/root/kblag. Output: research/keyboard/TIME/
#   ptop.txt               CPU per process and per core while typing
#   notes.txt, inputui.txt what the main threads of Notes and the keyboard (InputUI) run or WAIT for (tsample)
#   notes.prof             kernel profiler: Notes' CPU time, all threads
#   state.txt              tap-to-picture times (kern.sweet_touch_lag, relish51+), uptime, scaler and writeback counters, wland's link lines
# dsc-sym-report.py names the functions (from the 27.2 shared cache's own symbols; no ipsw).
# 2026-12-23: the first version wrote "Offline Dictation Status" (OneiOS's keyboard loop): hotdogg already has it and
# runs assistantd, so that is not the cause here.
set -eu
H=${1:?usage: keyboard-lag.sh PHONE_IP}
here=$(cd "$(dirname "$0")/../.." && pwd)
O=$here/research/keyboard/$(date +%m%d-%H%M)
UL=$here/../relish-userland/ios
LOWER=${LOWER_MACHO:-$here/../relish-shim/tools/pac/lower-macho.py}
mkdir -p "$O"
W=$(mktemp -d /tmp/kblag.XXXXXX)
SSH="ssh -o ConnectTimeout=5 -o HostName=$H guac"
SDK=$(xcrun --sdk iphoneos --show-sdk-path)
for t in ptop tsample; do
	xcrun --sdk iphoneos clang -arch arm64e -mios-version-min=17.0 -isysroot "$SDK" -O2 "$UL/jb/$t.c" -o "$W/$t"
	codesign -f -s - --entitlements "$UL/jb/tsample.plist" "$W/$t"
	python3 "$LOWER" "$W/$t" > /dev/null
done
cat > "$W/rec.sh" <<'PH'
trap '' HUP
cd /var/root/kblag
sleep 8
{ date; sysctl kern.boottime; echo "-- before"; sysctl kern.sweet_mdpwb; sysctl kern.sweet_scaler_stats; sysctl kern.sweet_gpu_stuck; } > state.txt 2>&1
./ptop 26 25 > ptop.txt 2>&1 &
sysctl kern.sweet_profile="MobileNotes 24" > /dev/null 2>&1
./tsample MobileNotes 2500 8000 0 > notes.txt 2>&1 &
./tsample InputUI 2500 8000 0 > inputui.txt 2>&1 &
wait
sysctl -n kern.sweet_profile > notes.prof 2>&1
{ date; echo "-- tap to picture"; sysctl kern.sweet_touch_lag; echo "-- after"; sysctl kern.sweet_mdpwb; sysctl kern.sweet_scaler_stats; sysctl kern.sweet_gpu_stuck; echo "-- wland"
  grep -aE "link lost|rejoin|beacon miss|roam event|link down|bridge: (leave|join)|scan done" /var/local/wland.out | tail -30; } >> state.txt 2>&1
: > done
PH
$SSH 'mkdir -p /var/root/kblag && cd /var/root/kblag && rm -f done state.txt ptop.txt notes.txt inputui.txt notes.prof rec.out && cat > ptop && chmod 755 ptop' < "$W/ptop"
$SSH 'cd /var/root/kblag && cat > tsample && chmod 755 tsample' < "$W/tsample"
$SSH 'cd /var/root/kblag && cat > rec.sh' < "$W/rec.sh"
$SSH -n 'cd /var/root/kblag && (sh rec.sh < /dev/null > rec.out 2>&1 &)'
echo ">>> Type in Notes NOW and keep typing for 45 seconds"
sleep 45
echo ">>> STOP typing; fetching (waits for the phone if Wi-Fi dropped)"
i=0
until $SSH -n '[ -f /var/root/kblag/done ]' 2>/dev/null; do
	i=$((i + 1))
	[ $i -le 60 ] || { echo "no finished recording after 5 minutes (rebooted, or Wi-Fi still gone)"; exit 1; }
	sleep 5
done
[ $i -eq 0 ] || echo "(the phone answered after $i tries)"
for f in state.txt ptop.txt notes.txt inputui.txt notes.prof rec.out; do
	$SSH -n "cat /var/root/kblag/$f" > "$O/$f" 2>/dev/null || echo "$f missing"
done
cat "$O/state.txt" "$O/ptop.txt"
for f in notes inputui; do
	echo "== $f main thread"
	python3 "$here/scripts/ios/dsc-sym-report.py" "$O/$f.txt" --top 45 \
		--dsc "$here/../../ios-sweet-latest/research/ios27.2/dsc-system" | tee "$O/$f-report.txt"
done
echo "== done: $O"
