#!/bin/bash
# What happens around locking and waking (for example with a video playing): records 40 s of the phone. On the Mac:
#   bash scripts/ios/lock-check.sh PHONE_IP
# Changes nothing on the phone. Result: research/lock/MMDD-HHMM/ (gitignored: system logs)
#   kernel/  the kernel's log every 4 s     plain/  the system log, unpacked (tracev3-unlzbm.py)     crashes/
set -u
[ $# -eq 1 ] || { sed -n 2,5p "$0"; exit 2; }
R=$(cd "$(dirname "$0")/../.." && pwd)
O=$R/research/lock/$(date +%m%d-%H%M)
ip=$1
p() { ssh -C -o LogLevel=ERROR -o ConnectTimeout=8 -o HostName="$ip" guac "$@" 2>/dev/null </dev/null; }
p true || { echo "phone not reached at $ip"; exit 1; }
mkdir -p "$O/crashes" "$O/logs"
g0=$(p "sysctl -n kern.sweet_gpu_stuck")
echo "== NOW: with a video playing, press the power button, wait 5 s, wake it, look at the lock screen for 5 s, unlock."
echo "        If it goes wrong once, do the same once more. Recording for 40 s."
p 'mkdir -p /var/tmp/lk; rm -f /var/tmp/lk/*
b() { ps axo pid,etime,time,comm | grep -E "SpringBoard.app/SpringBoard|backboardd|audiomxd|mediaplaybackd|videocodecd|slpid|PosterBoard" | grep -v grep; }
date; uptime; b
for i in 01 02 03 04 05 06 07 08 09 10; do dmesg > /var/tmp/lk/$i.txt; echo "== $(date +%T) display off: $(sysctl -n kern.sweet_display_off)"; sleep 4; done
date; b; sysctl kern.sweet_fb_refresh kern.sweet_hid_motion_asked; grep -a "^raise:" /var/local/slpid.out | tail -12' | tee "$O/state.txt"
echo "STOP. Fetching the logs"
p 'cd /var/tmp && tar -cf - lk' | tar -xf - -C "$O" && mv "$O/lk" "$O/kernel"
p "cd /private/var/db/diagnostics && tar -cf - \$(for d in Persist Special; do ls -t \$d/*.tracev3 2>/dev/null | head -2; done)" | tar -xf - -C "$O/logs"
python3 "$R/scripts/ios/tracev3-unlzbm.py" "$O/logs" "$O/plain" | tail -4
p 'cd /private/var && find mobile/Library/Logs/CrashReporter root/Library/Logs/CrashReporter -type f -mmin -10 -size -4096k 2>/dev/null | tar -cf - -T -' | tar -xf - -C "$O/crashes" 2>/dev/null
echo "== crash reports of the last 10 minutes"; find "$O/crashes" -type f | sed 's#.*/##' | sort
echo "== display on and off, power button"
cat "$O"/kernel/*.txt | grep -aE "SWEET FB: display (on|off)|SWEET KEYS|SWEET FB: panel|video layer|SWEET MDP|SWEET VENUS: (client|session)|panic|hang" | sort -u | cut -c1-170 | tail -60
echo "== GPU resets since boot, before and after (the same number = no hang while recording)"
echo "before: $g0"; echo "after:  $(p "sysctl -n kern.sweet_gpu_stuck")"
echo "saved in $O"
