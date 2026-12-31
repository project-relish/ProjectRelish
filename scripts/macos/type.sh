#!/bin/bash
# Types on the phone's screen as a keyboard would (macOS, the login screen too), then presses Return. What you type is asked for here, not shown, and
# is in no command, history or file. Letters, digits and spaces only, 62 at most (kern.sweet_hid_type). On the Mac:
#   bash scripts/macos/type.sh PHONE_IP             asks for the text, types it and presses Return
#   bash scripts/macos/type.sh PHONE_IP --stay      without Return
set -u
[ $# -ge 1 ] || { sed -n 2,5p "$0"; exit 2; }
IFS= read -rs -p "Text to type on the phone (not shown), then Return: " t; echo
case $t in
'') echo "nothing typed"; exit 1 ;;
*[!a-zA-Z0-9\ ]*) echo "NOT SENT: only letters, digits and spaces can be typed this way"; exit 1 ;;
esac
[ ${#t} -le 62 ] || { echo "NOT SENT: 62 characters at most"; exit 1; }
nl='
'; [ "${2:-}" = --stay ] && nl=
if printf '%s\n' "$t" | ssh -o LogLevel=ERROR -o ConnectTimeout=8 -o HostName="$1" guacmac "IFS= read -r t; /usr/sbin/sysctl -w kern.sweet_hid_type=\"\$t$nl\" > /dev/null"; then
	echo "TYPED on the phone"
else
	echo "NOT TYPED (is the phone on macOS, at $1?)"; exit 1
fi
