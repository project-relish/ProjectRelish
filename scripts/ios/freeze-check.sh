#!/bin/bash
# The screen is frozen or black but the phone still answers: what SpringBoard and backboardd are doing, and what the kernel shows. On the Mac:
#   bash scripts/ios/freeze-check.sh PHONE_IP        while it is frozen; takes about 40 s, changes nothing on the phone
# Result: research/freeze/MMDD-HHMM/ (gitignored: system logs)
set -u
[ $# -eq 1 ] || { sed -n 2,4p "$0"; exit 2; }
S=$(cd "$(dirname "$0")" && pwd); R=$S/../..; U=$S/../../../relish-userland/ios; ip=$1
O=$(cd "$R" && pwd)/research/freeze/$(date +%m%d-%H%M)
p() { ssh -C -o LogLevel=ERROR -o ConnectTimeout=8 -o HostName="$ip" guac "$@" 2>/dev/null </dev/null; }
p true || { echo "phone not reached at $ip"; exit 1; }
mkdir -p "$O/crashes" "$O/logs"
if ! p '[ -x /var/local/bin/tsample ]'; then
	W=$(mktemp -d /tmp/freeze.XXXXXX); trap 'rm -rf "$W"' EXIT
	xcrun --sdk iphoneos clang -arch arm64 -mios-version-min=16.0 -isysroot "$(xcrun --sdk iphoneos --show-sdk-path)" -O2 -o "$W/tsample" "$U/jb/tsample.c" &&
		codesign -f -s - --entitlements "$U/jb/tsample.plist" "$W/tsample" &&
		ssh -o LogLevel=ERROR -o HostName="$ip" guac 'cat > /var/local/bin/tsample && chmod 755 /var/local/bin/tsample' < "$W/tsample"
fi
look='date; uptime; ps axo pid,etime,time,comm | grep -E "SpringBoard.app/SpringBoard|backboardd|PosterBoard|MercuryPoster|chronod|iconservicesagent|ReportCrash|CarouselUI" | grep -v grep
for s in hw.memsize kern.sweet_surface_bytes kern.sweet_surface_refused kern.sweet_gpu_pool kern.sweet_fb_size kern.sweet_display_off kern.sweet_panel_asleep kern.sweet_mdss_stats kern.sweet_gpufreq_stats kern.sweet_gpu_stuck kern.sweet_fb_compose_stats kern.sweet_fb_video; do sysctl $s; done'
echo "== first look"; p "$look" | cut -c1-400 | tee "$O/state1.txt"
p dmesg > "$O/kernel1.txt"
for n in SpringBoard backboardd iconservicesagent; do
	echo "== $n: where its threads are"
	p "/var/local/bin/tsample $n 25 20000 -1" > "$O/$n.sample.txt"
	wc -l < "$O/$n.sample.txt"
done
sleep 5
echo "== second look"; p "$look" | cut -c1-400 | tee "$O/state2.txt"
p dmesg > "$O/kernel2.txt"
p 'tail -c 60000 /var/local/relish-metal.log' > "$O/metal.log"
p 'cd /private/var/mobile/Library/Logs/CrashReporter && tar -cf - $(ls -t | grep -E "\.(ips|panic|synced)$" | head -12)' | tar -xf - -C "$O/crashes" 2>/dev/null
p 'cd /private/var/db/diagnostics && tar -cf - $(for d in Persist Special; do ls -t $d/*.tracev3 2>/dev/null | head -2; done)' | tar -xf - -C "$O/logs" 2>/dev/null
echo "== who holds graphics memory (the last time it ran short)"; cat "$O"/kernel?.txt | grep -a "MTL census" | sort -u | tail -16 | cut -c1-120
echo "== the kernel's last words"; tail -8 "$O/kernel2.txt" | cut -c1-220
echo "== the newest crashes"; ls -t "$O/crashes" | head -12
echo "FREEZE CHECK DONE: ${O#"$(cd "$R/.." && pwd)"/}"
