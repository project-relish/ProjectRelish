#!/bin/bash
# What the phone uses with the display off, what uses the processor, and Wi-Fi and storage awake and asleep (relish-userland/ios/jb/sleeptest.c; needs relish95). On the Mac:
#   bash scripts/ios/sleep-test.sh PHONE_IP          installs and starts it; then unplug the phone, lock it and leave it for 8 minutes
#   bash scripts/ios/sleep-test.sh PHONE_IP --log    afterwards, once you unlocked it: the results (also kept in research/sleep/, not in the repo)
set -euo pipefail
[ $# -ge 1 ] || { sed -n 2,4p "$0"; exit 2; }
ip=$1; S=$(cd "$(dirname "$0")" && pwd); U=$(cd "$S/../../../relish-userland/ios" && pwd); R=$S/../../research/sleep
p() { ssh -o LogLevel=ERROR -o ConnectTimeout=8 -o HostName="$ip" guac "$@"; }
if [ "${2:-}" = --log ]; then
	mkdir -p "$R"; f=$R/sleep-$(date +%m%d-%H%M).txt
	p 'cat /var/local/sleeptest.log; echo "== do the helpers wait for interrupts?"; for f in wland adspd slpid; do echo "$f: $(grep -aE "^irq:|interrupts on|^sound:|^vote .*(5|4) |^pcie1:|^daemon: .*Hz|power save" /var/local/$f.out | tail -8 | tr "\n" ";")"; done; echo "== kernel"; dmesg | grep -E "SWEET (PANEL|UFS|GPU: (asleep|wake|it did)|IDLE|TOUCH|GIC|PMEM: pid|CPU: cpu=0|FB: display)" | tail -30; grep -a "SWEET PCIE1" /var/local/flame-kmsg.log | grep -av "BDF-to-SID\|RC cfg" | tail -4; sysctl kern.sweet_idle_stats kern.sweet_quiet kern.sweet_idle kern.sweet_gpu_sleep_stats kern.sweet_mdss kern.sweet_mdss_stats' </dev/null | tee "$f"
	exit 0
fi
W=$(mktemp -d /tmp/sleeptest.XXXXXX); trap 'rm -rf "$W"' EXIT
cc() { xcrun --sdk iphoneos clang -arch arm64 -mios-version-min=16.0 -isysroot "$(xcrun --sdk iphoneos --show-sdk-path)" -O2 -Wall "$@"; }
cc -framework CoreFoundation -o "$W/sleeptest" "$U/jb/sleeptest.c"
codesign -f -s - --entitlements "$U/jb/tsample.plist" "$W/sleeptest"
p 'killall sleeptest 2>/dev/null; true' </dev/null
for b in sleeptest; do
	p "cat > /var/local/bin/$b.new && chmod 755 /var/local/bin/$b.new" < "$W/$b"
	[ "$(cksum < "$W/$b")" = "$(p "cksum < /var/local/bin/$b.new" </dev/null)" ] || { echo "$b did not arrive whole: not started"; exit 1; }
	p "mv /var/local/bin/$b.new /var/local/bin/$b" </dev/null
done
p '/bin/zsh -c "/var/local/bin/sleeptest /var/local/sleeptest.log > /dev/null 2>&1 < /dev/null &!"; sleep 2; cat /var/local/sleeptest.log' </dev/null
echo "Now unplug the phone, lock it, and leave it alone for 8 minutes."
