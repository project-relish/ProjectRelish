#!/bin/bash
# 7T Pro 5G: one more file for the 5G modem, from this phone's own backup (private: never in a repo). On the Mac:
#   bash scripts/ios/modem-file.sh PHONE_IP FILE NAME      FILE into /var/local/fw/sdx55m/NAME
set -euo pipefail
[ $# -eq 3 ] && [ -f "$2" ] || { sed -n 2,3p "$0"; exit 2; }
p() { ssh -o LogLevel=ERROR -o ConnectTimeout=8 -o HostName="$1" guac "$2"; }
d=/private/var/local/fw/sdx55m
p "$1" "[ -d $d ] && cat > $d/$3.new" < "$2"
[ "$(cksum < "$2")" = "$(p "$1" "cksum < $d/$3.new" </dev/null)" ] || { echo "it did not arrive whole: nothing changed"; exit 1; }
p "$1" "mv $d/$3.new $d/$3; sync; ls -l $d/$3" </dev/null
echo "MODEM FILE IN PLACE"
