#!/bin/bash
# iOS opens its Setup Assistant again after a change of version ("update finished" pages); here it only shows black, over everything else. This says what iOS
# noted for it, marks Setup as done again, and restarts the Home Screen. Apps and data stay. On the Mac, the phone in iOS (the screen may be black):
#   bash scripts/ios/setup-done.sh PHONE_IP
set -euo pipefail
[ $# -eq 1 ] || { sed -n 2,4p "$0"; exit 2; }
S=$(cd "$(dirname "$0")" && pwd); ip=$1; P=/private/var/mobile/Library/Preferences; W=$(mktemp -d /tmp/setupdone.XXXXXX); trap 'rm -rf "$W"' EXIT
p() { ssh -o LogLevel=ERROR -o ConnectTimeout=8 -o HostName="$ip" guac "PATH=\$PATH:/usr/sbin:/sbin; $1" 2> >(grep -v '^debug1:' >&2); }
p true </dev/null || { echo "phone not reached at $ip"; exit 1; }
p 'sw_vers; ps ax -o pid,etime,command | grep "Setup.app/[S]etup" || echo "Setup is not running now"' </dev/null
for d in com.apple.purplebuddy com.apple.purplebuddy.notbackedup; do
	p "cat $P/$d.plist 2>/dev/null || true" </dev/null > "$W/$d.old"
	python3 - "$W/$d.old" "$S/ios27root/$d.plist" "$W/$d.new" "$d" <<'PY'
import os, plistlib, sys
old, ours, out, name = sys.argv[1:5]
d = plistlib.load(open(old, 'rb')) if os.path.getsize(old) else {}
want = plistlib.load(open(ours, 'rb'))
say = lambda v: repr(v)[:70]
print('== %s: %d entries' % (name, len(d)))
for k in sorted(d):                                     # what iOS has added or changed since the root was made
    if k not in want or d[k] != want[k]:
        print('   iOS noted  %s = %s' % (k, say(d[k])))
for k in [k for k in d if k.startswith('ShouldRun') and d[k]] + [k for k in d if k.endswith('NeedsToRun') and d[k]]:
    print('   taken out  ' + k); del d[k]
for k, v in want.items():
    if d.get(k) != v:
        print('   set        %s = %s (was %s)' % (k, say(v), say(d.get(k)))); d[k] = v
plistlib.dump(d, open(out, 'wb'), fmt=plistlib.FMT_BINARY)
PY
done
# cfprefsd keeps its own copy and would write it back: both files first, then it is stopped hard, and again in case it was quick
for d in com.apple.purplebuddy com.apple.purplebuddy.notbackedup; do
	p "cat > $P/$d.plist.new && chown 501:501 $P/$d.plist.new && chmod 600 $P/$d.plist.new" < "$W/$d.new"
	[ "$(cksum < "$W/$d.new")" = "$(p "cksum < $P/$d.plist.new" </dev/null)" ] || { echo "$d did not arrive whole: nothing changed"; exit 1; }
done
p "killall -9 Setup budd 2>/dev/null; for d in com.apple.purplebuddy com.apple.purplebuddy.notbackedup; do mv $P/\$d.plist.new $P/\$d.plist; done; killall -9 cfprefsd; sync; /var/local/bin/relish-settingsd do respring || killall -9 backboardd" </dev/null || true
echo "== the Home Screen restarts; 25 s"; sleep 25
p 'ps ax -o pid,etime,command | grep -E "Setup.app/[S]etup|[S]pringBoard.app/SpringBoard" ' </dev/null || true
for d in com.apple.purplebuddy com.apple.purplebuddy.notbackedup; do
	p "cat $P/$d.plist" </dev/null > "$W/$d.now"
	python3 -c "
import plistlib, sys
a, b = (plistlib.load(open(x, 'rb')) for x in sys.argv[1:3]); d = [k for k in sorted({*a, *b}) if a.get(k) != b.get(k)]
print('$d: ' + ('as it was set' if not d else 'iOS changed it again: ' + ', '.join('%s = %r' % (k, b.get(k)) for k in d)))" "$W/$d.new" "$W/$d.now"
done
echo "SETUP DONE: if \"Setup.app\" is not in the list above, the lock screen or Home Screen must be there now"
