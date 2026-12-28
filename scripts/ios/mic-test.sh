#!/bin/bash
# The microphone in iOS (relish-userland/ios/adsp/mic.h, the audio plug-in). On the Mac:
#   bash scripts/ios/mic-test.sh PHONE_IP           builds and installs the sound daemon and the audio plug-in, then tests; no reboot
#   bash scripts/ios/mic-test.sh PHONE_IP --again   only the test: talk to the phone for its 25 seconds
#   bash scripts/ios/mic-test.sh PHONE_IP --apps    builds and installs the same, then records the way apps do (rectest); no input test
#   bash scripts/ios/mic-test.sh PHONE_IP --check   after recording in an app: what the microphone said
# The test tries all eleven inputs and records 5 seconds of the best: ProjectRelish/research/mic/mic-TIME.wav. Once it has heard something,
# apps get the microphone (/var/local/mic.enable). Sound stops for some seconds while the daemon is replaced.
set -euo pipefail
[ $# -ge 1 ] || { sed -n 2,8p "$0"; exit 2; }
ip=$1
top=$(cd "$(dirname "$0")/../../.." && pwd); U=$top/relish-userland/ios; D=$top/ProjectRelish/research/mic
p() { ssh -o LogLevel=ERROR -o ConnectTimeout=8 -o ServerAliveInterval=3 -o ServerAliveCountMax=3 -o HostName="$ip" guac "$@"; }
step() { printf '\n== %s\n' "$*"; }
L=/var/local/adspd.out
SHOW='^mic|^slim|SLIMbus|^afe|no answer|^serve:|port 0x4001'
p true </dev/null || { echo "phone not reached at $ip"; exit 1; }

if [ "${2:-}" = --check ]; then
	p "echo 'mic stats' > /var/local/adspd.cmd; sleep 1; ls -l /var/local/mic.*; ps ax -o pid,etime,time,comm | grep -E 'adspd|audiomxd' | grep -v grep
		grep -aE '$SHOW' $L | tail -45; ls -t /var/mobile/Library/Logs/CrashReporter/ 2>/dev/null | grep -iE 'audiomxd|adspd|mediaserverd' | head -3" </dev/null
	exit 0
fi

if [ "${2:-}" != --again ]; then
	W=$(mktemp -d /tmp/mic.XXXXXX); trap 'rm -rf "$W"' EXIT
	step "build"
	SDK=$(xcrun --sdk iphoneos --show-sdk-path)
	cd "$U"
	xcrun --sdk iphoneos clang -arch arm64 -mios-version-min=16.0 -isysroot "$SDK" -O2 -Wall -Wextra -Wno-unused-parameter -Wno-unused-function \
		-Iwland -o "$W/adspd" adsp/adspd.c adsp/edge.c wland/smem.c wland/qmi.c wland/pmem.c
	codesign -f -s - "$W/adspd"
	sh audio/build.sh
	put() {	# FILE PATH: whole or not at all
		p "cat > $2.new && chmod 755 $2.new" < "$1"
		[ "$(cksum < "$1")" = "$(p "cksum < $2.new" </dev/null)" ] || { echo "$2 did not arrive whole: not used"; exit 1; }
	}
	step "install"
	H=/System/Library/Audio/Plug-Ins/HAL/HakiosAudio.driver/HakiosAudio
	put "$W/adspd" /var/local/bin/adspd
	put out/HakiosAudio.driver/HakiosAudio $H
	if [ "${2:-}" = --apps ]; then
		xcrun --sdk iphoneos clang -arch arm64 -mios-version-min=16.0 -isysroot "$SDK" -O1 -Wall -fobjc-arc -o "$W/rectest" audio/rectest.m \
			-framework Foundation -framework AVFoundation -framework AVFAudio
		codesign -f -s - --entitlements audio/rectest-ents.plist "$W/rectest"
		put "$W/rectest" /var/local/bin/rectest
		p "mv /var/local/bin/rectest.new /var/local/bin/rectest" </dev/null
	fi
	p "[ -p /var/local/adspd.cmd ] && ps ax -o comm | grep -q '[a]dspd'" </dev/null || { echo "the sound daemon is not up (30 s after a boot): try again then; nothing changed"; exit 1; }
	p "cd /var/local/bin && mv adspd.new adspd && mv $H.new $H && sync
		n=\$(wc -l < $L); echo quit > /var/local/adspd.cmd
		for i in \$(seq 40); do sleep 1; tail -n +\$((n + 1)) $L | grep -aq 'adspd.boot done' && break; done
		tail -n +\$((n + 1)) $L | grep -aE '^quit|^serve|^adsp already|adspd.boot done|^pcm: playing'
		killall audiomxd 2>/dev/null || true" </dev/null
	p "tail -40 $L | grep -aq 'adspd.boot done'" </dev/null || { echo "the new sound daemon did not take over; the end of its log:"; p "tail -25 $L" </dev/null; exit 1; }
fi

mkdir -p "$D"
if [ "${2:-}" = --apps ]; then
	out=$D/apps-$(date +%m%d-%H%M%S); mkdir "$out"
	(p "for t in /var/local/bin/oslog /usr/local/bin/oslog; do [ -x \$t ] && exec \$t -t 65 -l audiomxd mediaserverd; done" </dev/null > "$out/oslog.txt" || true) &
	sleep 2
	p "killall audiomxd" </dev/null || true		# so that what it says of the devices when it takes them is in the log
	sleep 9
	step "test: TALK TO THE PHONE until it says done (about 30 seconds)"
	# the microphone on all four channels of the codec, then on the first only: iOS mixes them in ways of its own
	p "[ -e /var/local/mic.enable ] || echo 'the microphone is off: run this script once without --apps'
		for l in all one; do echo \$l > /var/local/mic.layout; echo \"channels: \$l\"
			for m in default measurement voicechat; do /var/local/bin/rectest /var/tmp/rec-\$l-\$m.wav 3 \$m 2>&1; sleep 1; done; done
		echo all > /var/local/mic.layout; echo done
		echo 'mic stats' > /var/local/adspd.cmd; sleep 1; tail -400 $L | grep -aE '$SHOW' | tail -8
		ls -t /var/mobile/Library/Logs/CrashReporter/ 2>/dev/null | grep -iE 'audiomxd|adspd|mediaserverd|rectest' | head -3" </dev/null 2>&1 | tee "$out/result.txt" || true
	for f in all-default all-measurement all-voicechat one-default one-measurement one-voicechat; do
		p "cat /var/tmp/rec-$f.wav 2>/dev/null; rm -f /var/tmp/rec-$f.wav" </dev/null > "$out/$f.wav" || true
	done
	wait
	step "what iOS's audio server said"
	grep -aE 'hakios: audio: (the micro|asked of object)|Codec specified|could not get input|Received Channel Mask|EXCEPTION|route change failed|Route change failed|sub-port set inquiry' "$out/oslog.txt" |
		cut -c14-330 | sort | uniq -c | sort -rn | head -25 || true
	echo; echo "all of it: $out"
	for f in all-default all-voicechat; do [ -s "$out/$f.wav" ] && { echo "playing $f"; afplay "$out/$f.wav"; } || true; done
	exit 0
fi
step "test: TALK TO THE PHONE until it says test done (about 25 seconds)"
out=$D/mic-$(date +%m%d-%H%M%S)
p "n=\$(wc -l < $L); echo 'mic test 5' > /var/local/adspd.cmd
	s=\$((n + 1)); for i in \$(seq 140); do sleep 0.5; e=\$(wc -l < $L)
		[ \$e -ge \$s ] && sed -n \"\${s},\${e}p\" $L | grep -aE '$SHOW'; s=\$((e + 1))
		tail -n +\$((n + 1)) $L | grep -aq '^mic: test done' && exit 0; done; echo 'mic: the test did not finish in 70 s'" </dev/null 2>&1 | tee "$out.log" || true
grep -q "test done\|did not finish" "$out.log" || echo "THE PHONE WENT AWAY during the test (the last line above is how far it got)"
if grep -q "test done: SOUND" "$out.log"; then
	p "cat /var/local/mic.wav" </dev/null > "$out.wav"
	p "cat /var/local/mic-all.wav" </dev/null > "$out-all.wav"	# a second of each input
	echo; echo "recording: $out.wav (playing it)"
	afplay "$out.wav" || true
	echo "Now try Voice Memos on the phone, then: bash $0 $ip --check"
fi
