#!/bin/sh
# What an OpenGL (or Metal) app draws and what the driver says about it, in one run: whole render passes with their pictures, textures,
# buffers and state (one for each kind of draw, up to 14), the driver's log since the start of this run, the kernel's lines about it, new crash
# reports. No reboot, no respring; the switches are taken away again at the end. On the Mac:
#   bash scripts/ios/gl-app.sh PHONE_IP Balatro            (the app's process name, or part of the app's name: geometry)
#   bash scripts/ios/gl-app.sh PHONE_IP geometry minecraft  (one after the other)
# Recording starts at Return, so what is recorded is what you see then.
# Result: research/gl/app/NAME-MMDD-HHMM/ (gitignored: it holds the app's textures). Files over 30 MB stay on the phone's list only.
set -u
[ $# -ge 2 ] || { sed -n 2,10p "$0"; exit 2; }
ip=$1; shift
if [ $# -gt 1 ]; then
	for one in "$@"; do bash "$0" "$ip" "$one"; done
	exit 0
fi
name=$1
here=$(cd "$(dirname "$0")/../.." && pwd)
O=$here/research/gl/app/$name-$(date +%m%d-%H%M)
p() { ssh -C -o LogLevel=ERROR -o ConnectTimeout=8 -o HostName="$ip" guac "$@" 2>/dev/null </dev/null; }
off='rm -f /var/local/relish-nmb-debug /var/local/relish-nmb-capture /var/local/relish-nmb-capture-late'
clean="find /tmp/ -maxdepth 1 -name 'relish-capture-*' -exec rm -rf {} +"
p true || { echo "phone not reached at $ip"; exit 1; }
# part of an app's name: its executable, from its Info.plist
if ! p "killall -0 '$name'"; then
	app=$(p "find /Applications /var/containers/Bundle/Application -maxdepth 2 -name '*.app'" |
		python3 -c 'import sys,re; w=re.sub("[^a-z0-9]","",sys.argv[1].lower()); print(next((l.strip() for l in sys.stdin if w in re.sub("[^a-z0-9]","",l.strip().rsplit("/",1)[-1].lower())),""))' "$name")
	if [ -n "$app" ]; then
		T=$(mktemp /tmp/gl-app.XXXXXX); p "cat '$app/Info.plist'" > "$T"
		exe=$(plutil -extract CFBundleExecutable raw "$T" 2>/dev/null) && [ -n "$exe" ] && name=$exe
		rm -f "$T"
	fi
	O=$here/research/gl/app/$name-$(date +%m%d-%H%M)
fi
echo "== $name"
trap 'p "$off"' EXIT
from=$(p 'wc -c < /var/local/relish-metal.log' | tr -dc 0-9); from=${from:-0}
started=$(p 'date +%s' | tr -dc 0-9)
# an app reads the switches when it starts: it has to be a new process. The capture switch is on from the start with a name nothing has,
# and only its contents change later: a process may not look for a new switch again for a long time (Minecraft never did, 2026-12-26).
# capture-late: the pictures as they are after the pass, so the target shows what was drawn.
p "killall '$name'; $clean; printf %s 'pass:(nothing yet):6' > /var/local/relish-nmb-capture; chmod 644 /var/local/relish-nmb-capture; touch /var/local/relish-nmb-capture-late /var/local/relish-nmb-debug" || { echo "could not set the switches"; exit 1; }
echo ">>> $name was closed. Open it now and wait until it shows what is wrong (it will be slow), then press Return here. Leave it on the screen."
read -r _
# the whole pass of the first draw of each pipeline from now on, whatever the function is called
p "printf %s 'pass:#main|xlatMtl|main|vert|frag|Main|VS|PS:6' > /var/local/relish-nmb-capture; chmod 644 /var/local/relish-nmb-capture"
echo "recording, 25 seconds: take a screenshot on the phone now (side button and volume up)"; sleep 25
mkdir -p "$O"
shot=$(p "find /var/mobile/Media/DCIM -name '*.PNG' -mmin -2 | sort | tail -1")
[ -n "$shot" ] && p "cat '$shot'" > "$O/screen.png" && echo "screenshot: $(basename "$shot")" || echo "no screenshot from the last two minutes"
p "tail -c +$((from + 1)) /var/local/relish-metal.log" > "$O/all.log"
grep -a " $name\]" "$O/all.log" > "$O/driver.log"; mv "$O/all.log" "$O/everyone.log"
p 'dmesg' | grep -a -E "$name|SWEET GPU: (RECOVER|HANG|report)" | tail -300 > "$O/kernel.txt"
p "cd /tmp/ && find . -maxdepth 2 -path '*relish-capture-*' -type f -exec ls -l {} +" > "$O/files.txt"
p "cd /tmp/ && find . -maxdepth 2 -path '*relish-capture-*' -type f -size -30000k -print0 | xargs -0 tar -cf -" > "$O/captures.tar"
( cd "$O" && tar -xf captures.tar 2>/dev/null && rm -f captures.tar )
p "cd /var/mobile/Library/Logs/CrashReporter && find . -maxdepth 1 -name '$name*.ips' -mmin -$(( ( $(p 'date +%s' | tr -dc 0-9) - ${started:-0} ) / 60 + 1 )) -print0 | xargs -0 tar -cf -" > "$O/crash.tar"
( cd "$O" && tar -xf crash.tar 2>/dev/null; rm -f crash.tar )
p "$clean"
# the shaders OpenGL apps were drawn with in the last two days (iOS's converter names them #main) and every pipeline's of the last day (Metal
# games), to go through them on the Mac
p "cd /var/local/relish-shader-cache/air-recipes && { find . -maxdepth 1 -name '*rcp' -exec grep -l '#main' {} +; find . -maxdepth 1 -name '*rcp' -mtime -1; find bc -type f -mtime -21; } | sort -u > /tmp/gl-app.list; tar -cf - -T /tmp/gl-app.list; rm -f /tmp/gl-app.list" > "$O/shaders.tar"
mkdir -p "$O/shaders"; ( cd "$O/shaders" && tar -xf ../shaders.tar 2>/dev/null; rm -f ../shaders.tar )
echo "== the driver about $name (without its timings)"
grep -a -v -E 'device answer|GPU stall|shaderstats|half rounding|drawn rows|BO frees|shader cache:|frame gap|frametimes|pending work|shadow texture|without renderTarget' "$O/driver.log" | cut -c1-300 | awk '{k=$0; sub(/^[^ ]* /,"",k)} !seen[k]++' | head -40
echo "== kernel"; grep -a -i -E "problem|fail|CRASH|smmu CB1" "$O/kernel.txt" | tail -8 | cut -c1-240
# a GPU stop: the address the GPU asked for, and what of this app's was there
python3 - "$O/kernel.txt" "$O/driver.log" "$name" <<'PY'
import re, sys
k = open(sys.argv[1], errors='replace').read(); d = open(sys.argv[2], errors='replace').read()
stops = len(re.findall(r'RECOVER #\d+: job', k)); slow = len(re.findall(r'slow GPU job', d))
print(f'== GPU stops in the kernel log: {stops}; slow GPU jobs of {sys.argv[3]} this run: {slow}')
def ranges(what): return sorted({(int(a, 16), int(n, 16)) for l in re.findall('GPU stall: ' + what + '(.*)', d) for a, n in re.findall(r'([0-9a-f]+)\+([0-9a-f]+)', l)})
live, freed = ranges('buffers'), ranges('freed'); last = []
for m in re.finditer(r'FSR (0x[0-9a-f]+) FSYNR0 (0x[0-9a-f]+) FAR (0x[0-9a-f]+)', k):
    if int(m[3], 16) and m[0] not in last: last.append(m[0])
for t in last[-6:]:
    at = int(t.split()[-1], 16); hit = [f'in a buffer {a:x}+{n:x} at {at - a:x}' for a, n in live if a <= at < a + n] + [f'in a freed one {a:x}+{n:x}' for a, n in freed if a <= at < a + n]
    below = [(a, n) for a, n in live if a + n <= at]; above = [(a, n) for a, n in live if a > at]
    if not hit: hit = ['in none'] + ([f'{at - sum(below[-1]):x} past the end of {below[-1][0]:x}+{below[-1][1]:x}'] if below else []) + ([f'{above[0][0] - at:x} before {above[0][0]:x}+{above[0][1]:x}'] if above else [])
    print('  ', t, ':', ', '.join(hit) if live else 'no buffer list')
PY
echo "== $(ls -d "$O"/relish-capture-* 2>/dev/null | wc -l | tr -d ' ') captures, $(wc -l < "$O/files.txt" | tr -d ' ') files; crash reports: $(ls "$O" | grep -c '\.ips$')"
echo "saved in $O"
