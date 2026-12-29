#!/bin/bash
# Is iOS short of memory, who holds it, and what did it end to get some back? On the Mac:
#   bash scripts/ios/mem-look.sh PHONE_IP              only reads, but for its own small tool
#   bash scripts/ios/mem-look.sh PHONE_IP --respring   the same, then a respring and a second look: does the memory in no process come back?
# Result: research/mem/MMDD-HHMMSS/ (gitignored: names of apps)   mem.txt  who.txt  JetsamEvent*.ips
set -u
[ $# -ge 1 ] || { sed -n 2,5p "$0"; exit 2; }
R=$(cd "$(dirname "$0")/../.." && pwd); O=$R/research/mem/$(date +%m%d-%H%M%S)
p() { ssh -C -o LogLevel=ERROR -o ConnectTimeout=8 -o HostName="$ip" guac "$@" </dev/null; }
ip=$1
p true || { echo "phone not reached at $ip"; exit 1; }
mkdir -p "$O"
# relish-userland/ios/flame/memwho.c, built here and copied to the phone (/var/local/bin/memwho)
S=$R/../relish-userland/ios/flame; W=$(mktemp -d /tmp/memwho.XXXXXX)
xcrun --sdk iphoneos clang -arch arm64 -mios-version-min=16.0 -isysroot "$(xcrun --sdk iphoneos --show-sdk-path)" -O2 -Wall -Wextra -framework CoreFoundation -o "$W/memwho" "$S/memwho.c" || exit 1
codesign -f -s - --entitlements "$S/../jb/tsample.plist" "$W/memwho" 2>/dev/null
ssh -o LogLevel=ERROR -o HostName="$ip" guac 'cat > /var/local/bin/memwho.new && chmod 755 /var/local/bin/memwho.new && mv /var/local/bin/memwho.new /var/local/bin/memwho' < "$W/memwho" || exit 1
rm -rf "$W"
p '/var/local/bin/memwho 400' > "$O/who.txt" 2>&1
p 'setopt nonomatch 2>/dev/null; date
sysctl hw.memsize hw.pagesize vm.pages vm.page_free_count vm.page_free_wanted vm.page_pageable_internal_count vm.page_pageable_external_count vm.page_purgeable_count vm.swapusage vm.compressor_mode vm.memory_pressure kern.memorystatus_level kern.memorystatus_vm_pressure_level kern.sweet_gpu_pool 2>/dev/null
sysctl -a 2>/dev/null | grep -E "memorystatus|vm\.(compressor|page_|vm_page|wire)|jetsam"
echo "--- vm_stat"; vm_stat 2>/dev/null
echo "--- largest (KB)"; ps -axo rss,pid,comm | sort -rn | head -40
echo "--- GPU buffers"; grep -a "MB of system memory" /var/local/relish-metal.log | tail -400 | sed "s/^.*RELISH-NMB//" | tail -40
echo "--- kernel log"; sysctl -n kern.sweet_gpu_um_stats; dmesg | grep -a -iE "SWEET MTL.*(opened|closed)|memorystatus|jetsam|killing|low swap|zone map" | tail -80' > "$O/mem.txt" 2>&1
p 'cd /var/mobile/Library/Logs/CrashReporter && tar -cf - $(ls -t | grep -E "^JetsamEvent.*ips" | head -3)' | tar -xf - -C "$O" 2>/dev/null
grep -aE 'hw.memsize|memorystatus_level|pressure_level|swapusage|page_free_count' "$O/mem.txt"
echo "$(grep -aic 'killing' "$O/mem.txt") ended processes in the kernel log, $(ls "$O" | grep -c Jetsam) reports"
sum() { grep -aE '^pages|in no process|all [0-9]+ processes' "$1"; sed -n '/^-- kernel zones/,$p' "$1"; }
head -12 "$O/who.txt"; sum "$O/who.txt"
p '/var/local/bin/memwho -m' > "$O/maps.txt" 2>&1; cat "$O/maps.txt"
p 'df -k 2>/dev/null; mount' > "$O/mounts.txt" 2>&1
if [ "${2:-}" = --respring ]; then
	echo "== respring, then 45 s for it to settle: leave the phone alone"
	p '/var/local/bin/relish-settingsd do respring' >/dev/null 2>&1
	sleep 45
	p '/var/local/bin/memwho 400' > "$O/who-after.txt" 2>&1
	sum "$O/who-after.txt"
fi
echo "MEM LOOK DONE: $O"
