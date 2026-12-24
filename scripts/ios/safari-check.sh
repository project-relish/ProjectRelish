#!/bin/bash
# Why a video app hangs or stays black, or sound is missing: records about a minute of the phone while you try it. On the Mac:
#   bash scripts/ios/safari-check.sh PHONE_IP
#   bash scripts/ios/safari-check.sh PHONE_IP --log    only fetch the system log again for the newest recording
# Changes nothing on the phone. Result: research/safari/MMDD-HHMM/ (gitignored: system logs, page addresses included)
set -u
[ $# -ge 1 ] || { sed -n 2,5p "$0"; exit 2; }
R=$(cd "$(dirname "$0")/../.." && pwd)
O=$R/research/safari/$(date +%m%d-%H%M)
U=$R/research/safari/uuidtext          # the log's format strings: big, fetched once, then only what is new
D=/private/var/db
ip=$1
p() { ssh -C -o LogLevel=ERROR -o ConnectTimeout=8 -o HostName="$ip" guac "$@" 2>/dev/null </dev/null; }
again=${2:-}
[ "$again" = --log ] && O=$(ls -d "$R"/research/safari/[0-9]*-[0-9]* | tail -1)
p true || { echo "phone not reached at $ip"; exit 1; }
mkdir -p "$O/crashes" "$U"
if [ "$again" != --log ]; then
W=$(mktemp -d /tmp/tsample.XXXXXX); trap 'rm -rf "$W"' EXIT
J=$R/../relish-userland/ios/jb
xcrun --sdk iphoneos clang -arch arm64 -mios-version-min=16.0 -isysroot "$(xcrun --sdk iphoneos --show-sdk-path)" -O1 -w \
	-o "$W/tsample" "$J/tsample.c" && codesign -f -s - --entitlements "$J/tsample.plist" "$W/tsample" || exit 1
ssh -o LogLevel=ERROR -o HostName="$ip" guac 'cat > /var/local/bin/tsample.new && chmod 755 /var/local/bin/tsample.new && mv /var/local/bin/tsample.new /var/local/bin/tsample' < "$W/tsample"
echo "== NOW: open the YouTube app, leave it on the logo for 15 s, then go to the Safari page and press play; recording for a minute"
p 'q() { ps axo pid,etime,time,rss,comm | grep -E "WebKit|MobileSafari|audiomxd|videocodecd|mediaplaybackd|mediaserverd|adspd|YouTube|backboardd|SpringBoard" | grep -v grep; }
s() { [ -p /var/local/adspd.cmd ] && { echo "pcm stats" > /var/local/adspd.cmd; sleep 1; grep -a "^pcm: open" /var/local/adspd.out | tail -1; }; }
date; uptime; sysctl hw.tbfrequency kern.sweet_tb24 kern.sweet_tb_user kern.sweet_tb24_traps kern.version
mkdir -p /var/tmp/st; rm -f /var/tmp/st/*
st() { for x in $(ps axo pid,comm | grep -E "/YouTube$|WebKit.GPU|audiomxd|mediaplaybackd|videocodecd" | grep -v grep | sed "s/^ *\([0-9]*\) .*\/\([^\/]*\)$/\1:\2/"); do
	/var/local/bin/tsample ${x%%:*} 2 5000 -1 > "/var/tmp/st/$1-${x#*:}-${x%%:*}.txt" 2>&1; done; }
for i in 1 2 3 4 5 6; do echo "== $(date +%T)"; q; s; st $i; sleep 7; done
echo "== busiest"; ps axo pcpu,pid,etime,comm | sort -rn | head -14
echo "== audio daemon"; tail -8 /var/local/adspd.out | cut -c1-200
echo "== display and GPU"; sysctl kern.sweet_fb_refresh kern.sweet_fb_compose_stats kern.sweet_gpufreq_stats kern.sweet_gpu_um_stats kern.sweet_gpu_surfgen_stats 2>/dev/null | cut -c1-500
ls -l /var/local/gl.log; tail -c 6000 /var/local/gl.log | cut -c1-220 | tail -40
echo "== end"; sysctl kern.sweet_tb24_traps kern.sweet_venus_order' | tee "$O/processes.txt"
p 'cd /var/tmp && tar -cf - st' | tar -xf - -C "$O"; echo "stacks: $(ls "$O/st" | wc -l) files"
fi
echo "== fetching the logs (the first time takes a minute or two)"
p "cd $D/diagnostics && tar -cf - version.plist timesync \$(for d in Persist Special HighVolume; do ls -t \$d/*.tracev3 2>/dev/null | head -5; done)" > "$O/diag.tar"
if [ -e "$U/.done" ]; then new=$(p "cd $D/uuidtext && find . -type f -mtime -2"); else new=.; fi
[ -z "$new" ] || p "cd $D/uuidtext && tar -cf - $(echo $new)" | tar -xf - -C "$U" && touch "$U/.done"
[ "$again" = --log ] || p 'sysctl -n kern.sweet_log 2>/dev/null || dmesg' | tail -3000 > "$O/kernel.txt"
p 'cd /private/var && find mobile/Library/Logs/CrashReporter root/Library/Logs/CrashReporter -type f -mmin -30 -size -4096k 2>/dev/null | tar -cf - -T -' | tar -xf - -C "$O/crashes" 2>/dev/null
A=$O/phone.logarchive
mkdir -p "$A"; tar -xf "$O/diag.tar" -C "$A" 2>/dev/null; cp -Rc "$U/." "$A/" 2>/dev/null || cp -R "$U/." "$A/"
plutil -create xml1 "$A/Info.plist"; plutil -insert OSArchiveVersion -integer 4 "$A/Info.plist"
t0=$(date -j -f "%a %b %d %T %Z %Y" "$(head -1 "$O/processes.txt")" +%s)
f() { date -j -r "$1" "+%Y-%m-%d %H:%M:%S"; }
log show --archive "$A" --style compact --info --debug --start "$(f $((t0 - 20)))" --end "$(f $((t0 + 130)))" > "$O/log.txt" 2> "$O/log.err"
if [ "$(wc -l < "$O/log.txt")" -lt 100 ]; then
	echo "(no time range in this archive: decoding all of it)"; head -2 "$O/log.err"
	log show --archive "$A" --style compact --info --debug > "$O/log.txt" 2>> "$O/log.err"
fi
echo "== crash reports of the last 30 minutes"; find "$O/crashes" -type f | sed 's#.*/##' | sort
echo "== log: $(wc -l < "$O/log.txt") lines"; head -3 "$O/log.err"
echo "== errors around media"
grep -aE "YouTube|WebKit|MobileSafari|audiomxd|videocodecd|mediaplaybackd|mediaserverd" "$O/log.txt" | grep -aE " (E|F|Ef|Er|Ft) |[Ff]ail|[Ee]rror|denied|unsupported|terminat|crash" | cut -c1-230 | tail -45
grep -a "SWEET VENUS" "$O/kernel.txt" | cut -c1-170 | tail -25
grep -aiE "sandbox|WebKit|jetsam|memorystatus: kill|SWEET TB24|venus.*(err|fail)" "$O/kernel.txt" | cut -c1-200 | tail -15
[ "$(wc -l < "$O/log.txt")" -lt 100 ] || rm -rf "$A" "$O/diag.tar"
echo "saved in $O"
