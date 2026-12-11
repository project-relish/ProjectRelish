#!/bin/sh
# Add process names to spinwatch's list in the phone's launchd.plist (job com.sweet.spinwatch), e.g.
#   sh tools/spinwatch-add.sh ResolverService
# 2026-12-07: FileProviderResolver's ResolverService spins a whole core after every boot (dir-stats fsctl ENOTSUP ->
# openat of the volume name "iOSRoot27" ENOENT, in a loop; a fresh one started later behaves). Takes effect at the next
# boot (the running spinwatch keeps its old list until then). Keeps launchd.plist.pre-spinwatch (first run).
set -eu
cd "$(dirname "$0")/.."
H="-o HostName=192.168.0.69 guac"
P=/System/Library/xpc/launchd.plist
W=$(mktemp -d /tmp/spinwatch.XXXXXX)
ssh $H "[ -f $P.pre-spinwatch ] || cp -p $P $P.pre-spinwatch; cat $P" > "$W/launchd.plist"
python3 - "$W/launchd.plist" "$@" <<'PYEOF'
import plistlib, sys
p, names = sys.argv[1], sys.argv[2:]
pl = plistlib.load(open(p, 'rb'))
for section in pl.values():
    if isinstance(section, dict):
        for job in section.values():
            if isinstance(job, dict) and job.get('Label') == 'com.sweet.spinwatch':
                args = job['ProgramArguments']
                args += [n for n in names if n not in args]
                print('spinwatch now watches:', ' '.join(args[1:]))
                plistlib.dump(pl, open(p, 'wb'), fmt=plistlib.FMT_BINARY)
                sys.exit(0)
sys.exit('no com.sweet.spinwatch job in launchd.plist')
PYEOF
ssh $H "cat > $P.new && chown root:wheel $P.new && chmod 644 $P.new && mv $P.new $P" < "$W/launchd.plist"
echo "launchd.plist updated; spinwatch picks the list up at the next boot"
