#!/bin/sh
# What SpringBoard, Core Animation and the widgets do during played swipes, a sample every half millisecond with its time. Not a score: the sampling itself costs time. On the Mac:
#   sh scripts/ios/swipe-prof.sh PHONE_IP [ROUTE] [NAME:b|m ...]     default: SpringBoard:m backboardd:b WidgetRenderer_D:m
# Then: python3 scripts/ios/swipe-prof.py DIR [--swipe N] [--from MS] [--to MS] [--who NAME] [--min PERCENT]       Output: research/swipe/TIME-ROUTE-prof/
set -eu
[ $# -ge 1 ] || { sed -n 2,5p "$0"; exit 2; }
here=$(cd "$(dirname "$0")/../.." && pwd); ip=$1; route=${2:-pages}; shift; [ $# = 0 ] || shift
[ $# -gt 0 ] || set -- SpringBoard:m backboardd:b WidgetRenderer_D:m
P="ssh -o LogLevel=ERROR -o ConnectTimeout=10 -o ServerAliveInterval=3 -o ServerAliveCountMax=4 -o HostName=$ip guac"
R="s 260 1700 1240 1700 130; w 870; "; L="s 1180 1700 200 1700 130; w 870; "
case $route in pages) c="$R$L$L$L$R$R"; n=4;; widgets) c="$R$L"; n=12;; cc) c="s 1330 8 1330 1500 180; w 1100; s 720 3112 720 1300 140; w 1100; "; n=10;; *) exit 2;; esac
all=; i=0; while [ $i -lt $n ]; do all="$all$c"; i=$((i + 1)); done
home="p; s 720 3112 720 1300 140; w 1500; s 720 3112 720 1300 140; w 1500; "
W=$(mktemp -d); trap 'rm -rf "$W"' EXIT; U=$here/../relish-userland/ios/jb
xcrun --sdk iphoneos clang -arch arm64 -mios-version-min=16.0 -isysroot "$(xcrun --sdk iphoneos --show-sdk-path)" -O2 -Wall -o "$W/swprof" "$U/swprof.c"
codesign -f -s - --entitlements "$U/tsample.plist" "$W/swprof" 2>/dev/null
$P 'cat > /var/local/bin/swprof.new && chmod 755 /var/local/bin/swprof.new && mv /var/local/bin/swprof.new /var/local/bin/swprof' < "$W/swprof"
O=$here/research/swipe/$(date +%m%d-%H%M%S)-$route-prof; mkdir -p "$O"
$P "sysctl 'kern.sweet_touch_play=$home$c' > /dev/null"; sleep 12
# the sampler starts within the first swipe; one login for all
$P "sysctl 'kern.sweet_touch_play=$all' > /dev/null; /var/local/bin/swprof 25 500 $* > /var/tmp/swprof.txt; sysctl -n kern.sweet_touch_play > /var/tmp/swplay.txt"
ssh -C -o LogLevel=ERROR -o ConnectTimeout=10 -o HostName=$ip guac 'cat /var/tmp/swprof.txt' | gzip > "$O/prof.txt.gz"; $P 'cat /var/tmp/swplay.txt; rm -f /var/tmp/swprof.txt /var/tmp/swplay.txt' > "$O/play-1.txt"
echo "$route" > "$O/route"; ls -la "$O"; echo "== $O"
