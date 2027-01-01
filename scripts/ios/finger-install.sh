#!/bin/bash
# The fingerprint sensor under the screen in iOS (7T Pro 5G): its helper, which starts with the phone, the lock screen's part and the pages in the Relish app
# and in iOS's Settings (Touch ID & Passcode).
#   bash scripts/ios/finger-install.sh PHONE_IP [FOLDER]     on the Mac; needs a kernel from relish138 on, and once before: fp-probe.sh PHONE_IP
#   bash scripts/ios/finger-install.sh PHONE_IP --log        what the helper, SpringBoard and the kernel said
# FOLDER: the phone's own files, see fp-start.sh. Then restart the phone, give the passcode once, and add a finger: Relish > Fingerprint.
set -euo pipefail
[ $# -ge 1 ] || { sed -n 2,6p "$0"; exit 2; }
ip=$1; S=$(cd "$(dirname "$0")" && pwd)
p() { ssh -o LogLevel=ERROR -o ConnectTimeout=8 -o HostName="$ip" guac "PATH=\$PATH:/usr/sbin:/sbin; $1"; }
if [ "${2:-}" = --log ]; then
	O=$S/../../research/fingerprint/log-$(date +%m%d-%H%M).txt; mkdir -p "${O%/*}"
	p 'echo "== helper"; ps ax -o pid,etime,command | grep "[r]elish-fpd"; tail -40 /var/local/relish-fpd.out; /var/local/bin/relish-fpd ask status
		echo "== SpringBoard"; grep "finger:" /var/local/gl.log | tail -12; echo "== Settings"; grep -E "PREFS\[|ENROLL\[" /var/local/gl.log | tail -60
		echo "== kernel"; sysctl kern.sweet_passcode_state kern.sweet_fp; dmesg | grep -aE "SWEET PASSCODE|SWEET PANEL" | tail -15' </dev/null 2>&1 | tee "$O"
	exit 0
fi
W=$(mktemp -d /tmp/finger.XXXXXX); trap 'rm -rf "$W"' EXIT
echo "== 1 of 6: the helper"
bash "$S/fp-start.sh" "$ip" install ${2:+"$2"}
echo "== 2 of 6: it starts with the phone"
L=/System/Library/xpc/launchd.plist
p "cat $L" </dev/null > "$W/a.plist"
python3 "$S/launchd-add-job.py" "$W/a.plist" "$W/b.plist" fpd
p "cat > $L.new && chmod 644 $L.new" < "$W/b.plist"
[ "$(cksum < "$W/b.plist")" = "$(p "cksum < $L.new" </dev/null)" ] || { echo "launchd's list did not arrive whole: nothing changed"; exit 1; }
p "mv $L.new $L; sync; killall relish-fpd 2>/dev/null; true" </dev/null
echo "== 3 of 6: the Relish app"
bash "$S/app-install.sh" "$ip"
echo "== 4 of 6: Settings"
bash "$S/prefs-install.sh" "$ip"
echo "== 5 of 6: the lock screen"
bash "$S/sbkeep-install.sh" "$ip"
echo "== 6 of 6: Touch ID in apps"
bash "$S/touchid-install.sh" "$ip"
p 'grep "finger:" /var/local/gl.log | tail -3; sysctl kern.sweet_passcode_finger >/dev/null 2>&1 && echo "kernel: fits" || echo "kernel: too old, needs relish138"' </dev/null
echo "FINGERPRINT INSTALLED: restart the phone, give the passcode once, then Relish > Fingerprint > Add a finger"
