#!/bin/bash
# Fingerprint sensor, step 1: does TrustZone start the sensor's program for iOS? On the Mac, the phone in iOS:
#   bash scripts/ios/fp-probe.sh PHONE_IP [FOLDER NAME]
# FOLDER: the phone's own firmware (modem partition, image/), NAME: gfp9608 (7T Pro 5G), gfp9508 (7 Pro). These files are OnePlus's: they go from your backup
# to your phone and into no repo. It loads the program, says what came back and ends it; nothing is written to the phone's flash but the files in /var/local/fp.
set -euo pipefail
[ $# -ge 1 ] || { sed -n 2,5p "$0"; exit 2; }
S=$(cd "$(dirname "$0")" && pwd); top=$(cd "$S/../../.." && pwd); U=$top/relish-userland/ios/fp; ip=$1
F=${2:-$top/../ios-hotdogg/backup/edl-a12/modem_a-fat/image}; N=${3:-gfp9608}
[ -f "$F/$N.mdt" ] || { echo "no $N.mdt in $F"; exit 1; }
W=$(mktemp -d /tmp/fpprobe.XXXXXX); trap 'rm -rf "$W"' EXIT
p() { ssh -C -o LogLevel=ERROR -o ConnectTimeout=8 -o HostName="$ip" guac "PATH=\$PATH:/usr/sbin:/sbin; $1" 2> >(grep -v '^debug1:' >&2); }
xcrun --sdk iphoneos clang -arch arm64 -mios-version-min=16.0 -isysroot "$(xcrun --sdk iphoneos --show-sdk-path)" -O2 -Wall -Wextra -o "$W/tzprobe" "$U/tzprobe.c" "$U/tz.c"
codesign -f -s - "$W/tzprobe"
p true </dev/null || { echo "phone not reached at $ip"; exit 1; }
echo "== the sensor's program goes to the phone"
p 'mkdir -p /var/local/fp/image && chmod 700 /var/local/fp' </dev/null
(cd "$F" && tar -cf - "$N".mdt "$N".b[0-9][0-9]) | p 'tar -xf - -C /var/local/fp/image'
[ "$(cat "$F/$N".mdt "$F/$N".b[0-9][0-9] | cksum)" = "$(p "cat /var/local/fp/image/$N.mdt /var/local/fp/image/$N.b[0-9][0-9] | cksum" </dev/null)" ] || { echo "the files did not arrive whole"; exit 1; }
p 'cat > /var/local/bin/tzprobe.new && chmod 755 /var/local/bin/tzprobe.new && mv /var/local/bin/tzprobe.new /var/local/bin/tzprobe; sync' < "$W/tzprobe"
mkdir -p "$top/ProjectRelish/research/fingerprint"; O=$top/ProjectRelish/research/fingerprint/probe-$(date +%m%d-%H%M).txt
echo "== the test"
p "/var/local/bin/tzprobe /var/local/fp/image $N; echo \"exit \$?\"" </dev/null 2>&1 | tee "$O"
p 'dmesg | grep -a "SWEET PMEM" | tail -12' </dev/null | tee -a "$O"
echo "FP PROBE DONE: ${O#"$top"/}"
