#!/bin/bash
# sound-fix.sh PHONE_IP [--check]   (relish122; on the Mac, the phone in macOS)
# Builds our speaker driver with the fix for the end of a sound (relish-userland/macos/macos/audio-stop-fix.c says what macOS does wrong there), puts it
# on the phone, starts macOS's sound again and plays three short sounds: the driver's process has to be the same one after them. No restart needed.
# --check: the sounds only. --report: only macOS's report of the last crash there was, to research/sound (gitignored); plays nothing.
set -o pipefail
ip=${1:?usage: sound-fix.sh PHONE_IP [--check]}
cd "$(dirname "$0")/../../.." || exit 1
p() { ssh -o HostName="$ip" -o ConnectTimeout=10 -o ServerAliveInterval=5 -o ServerAliveCountMax=6 guacmac "$@"; }
report() {	# the newest two by the date in their names: macOS touches older files again
	mkdir -p ProjectRelish/research/sound
	for k in 1 2; do
		o=ProjectRelish/research/sound/crash-$(date +%m%d-%H%M)-$k.ips
		p 'cd /Library/Logs/DiagnosticReports && f=$(ls | grep "Core-Audio-Driver.*ips$" | sort | tail -'$k' | head -1) && echo "report $f" >&2 && cat "$f"' > "$o"
	done
	echo "in ProjectRelish/research/sound"
}
if [ "${2:-}" = --report ]; then report; exit; fi
if [ "${2:-}" != --check ]; then
	sh relish-userland/macos/macos/build-hal.sh || { echo "NOT BUILT, nothing sent"; exit 1; }
	COPYFILE_DISABLE=1 tar -C relish-userland/macos/out/macos -cf - HakiosAudio.driver | p 'set -e
		H=/Library/Audio/Plug-Ins/HAL; N=/var/local/hal-new
		rm -rf $N; mkdir -p $N; tar -C $N -xf -; [ -f $N/HakiosAudio.driver/Contents/MacOS/HakiosAudio ]
		rm -rf $H/HakiosAudio.driver; mv $N/HakiosAudio.driver $H/; rmdir $N; chown -R 0:0 $H/HakiosAudio.driver
		F=/System/Library/FeatureFlags/Domain/AudioHAL.plist	# relish121 wrote a switch here that did nothing
		if [ -f $F.apple ]; then mv $F.apple $F; elif [ -f $F ]; then rm $F; fi
		sync; killall coreaudiod; sleep 4; echo "the driver is on the phone"' || { echo "NOT INSTALLED"; exit 1; }
fi
out=$(mktemp)
p 'sh -s' <<'P' | tee "$out"
who() { ps -axo pid=,args= | grep '[H]akiosAudio.driver)' | awk '{print $1; exit}'; }
S=/System/Library/Sounds/Glass.aiff; [ -f $S ] || S=$(ls /System/Library/Sounds/*.aiff | head -1)
n=0; while [ -z "$(who)" ] && [ $n -lt 15 ]; do sleep 1; n=$((n+1)); done
a=$(who); [ -n "$a" ] || { echo "SOUND: the driver's process is not there"; exit 1; }
bad=0
for i in 1 2 3; do
	afplay -t 2 $S </dev/null || { echo "sound $i: afplay failed ($?)"; bad=2; }
	sleep 3; b=$(who)
	echo "sound $i: driver's process $a -> ${b:-gone}"
	[ "$a" = "$b" ] || { [ $bad = 2 ] || bad=1; a=$b; }
done
log show --last 1m --style compact --predicate 'eventMessage CONTAINS "end of a sound"' 2>/dev/null | grep -Eo '(the )?end of a sound: .*' | sort -u | tail -4
case $bad in 0) echo "SOUND OK: the driver outlives the end of a sound";; 1) echo "SOUND STILL BREAKS";; *) echo "SOUND NOT TESTED: nothing played";; esac
P
if grep -q "STILL BREAKS" "$out"; then sleep 5; report; fi
