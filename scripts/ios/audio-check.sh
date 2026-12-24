#!/bin/bash
# iOS sound: is the clock right, and does sound flow at 48000 frames a second? Play music or a video, then on the Mac:
#   bash scripts/ios/audio-check.sh PHONE_IP
# Changes nothing on the phone.
[ $# -eq 1 ] || { sed -n 2,4p "$0"; exit 2; }
p() { ssh -o LogLevel=ERROR -o ConnectTimeout=8 -o HostName="$ip" guac "$@" </dev/null; }
ip=$1
p true || { echo "phone not reached at $ip"; exit 1; }
p '
echo "== clock"; sysctl hw.tbfrequency kern.sweet_tb24 kern.sweet_tb_user kern.sweet_tb24_traps kern.sweet_fast_abstime 2>&1
echo "== programs"; ps ax -o pid,etime,time,comm | grep -E "audiomxd|adspd|mediaserverd" | grep -v grep
echo "== plug-in"; ls -l /System/Library/Audio/Plug-Ins/HAL/HakiosAudio.driver/ 2>&1; ls /var/mobile/Library/Logs/CrashReporter/audiomxd-* 2>/dev/null | tail -3
q() { echo "pcm stats" > /var/local/adspd.cmd; sleep 1; grep -a "^pcm: open" /var/local/adspd.out | tail -1; }
[ -p /var/local/adspd.cmd ] || { echo "adspd is not up yet: no sound path"; tail -5 /var/local/adspd.out; exit 0; }
echo "== 20 seconds of playback"
a=$(q); s=$(date +%s); sleep 19; b=$(q); e=$(date +%s)
echo "$a"; echo "$b"
w() { echo "$1" | sed "s/.*$2 \([0-9]*\).*/\1/"; }
n=$((e - s)); [ $n -gt 0 ] || n=1
echo "from apps: $((($(w "$b" wpos) - $(w "$a" wpos)) / n)) frames a second, to the speaker: $((($(w "$b" rpos) - $(w "$a" rpos)) / n)) (48000 is right, 38400 is the 19.2 MHz clock, 0 is nothing playing)"
echo "underruns and skips in all: see the two lines above"
echo "== clock reads trapped, again"; sysctl kern.sweet_tb24_traps
echo "== audio daemon, end of the log"; grep -aE "^(serve|boot|afe|asm|adm|pcm|amp)" /var/local/adspd.out | tail -12
'
