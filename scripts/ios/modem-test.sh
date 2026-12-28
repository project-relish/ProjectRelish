#!/bin/bash
# 7T Pro 5G: starts the 5G modem's own firmware, puts it to rest (its link off) and looks whether it lives on (needs relish92, and a start after
# `helpers-install.sh PHONE_IP --modem-test`: once per start). It goes on by itself if Wi-Fi drops. On the Mac:
#   bash scripts/ios/modem-test.sh PHONE_IP          runs it and shows the result
#   bash scripts/ios/modem-test.sh PHONE_IP --log    only the last result (after Wi-Fi came back, or a restart)
set -euo pipefail
[ $# -ge 1 ] || { sed -n 2,6p "$0"; exit 2; }
L=/var/local/modem-test.log
p() { ssh -o LogLevel=ERROR -o ConnectTimeout=8 -o ServerAliveInterval=5 -o ServerAliveCountMax=3 -o HostName="$ip" guac "$@" </dev/null; }
ip=$1
if [ "${2:-}" != --log ]; then
	p '/bin/zsh -c "(/var/local/bin/wland mdm-fw && sleep 2 && /var/local/bin/wland pcie1-off; sleep 5; echo after 5 s:; /var/local/bin/wland mdm-lines; sleep 55; echo after 60 s:; /var/local/bin/wland mdm-lines; echo kernel:; grep -a \"SWEET PCIE1\" /var/local/flame-kmsg.log | grep -v \"BDF-to-SID\|RC cfg\|Sahara DL\|SAHARA [UD]L\" | tail -40; echo MODEM TEST OVER) > '$L' 2>&1 < /dev/null &!"'
	echo "running (about 2 minutes; more if the modem hands out its memory)"
	for ((i = 0; i < 120; i++)); do
		sleep 5; printf . >&2
		p "grep -q 'MODEM TEST OVER' $L" 2>/dev/null && break
	done
	echo >&2
fi
p "cat $L" || { echo "The phone does not answer: once it does again (or after a restart): bash scripts/ios/modem-test.sh $ip --log"; exit 1; }
