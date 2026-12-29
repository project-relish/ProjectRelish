#!/bin/bash
# The overlay tars mkios27root-mac.sh lays over Apple's files: every program and both shared caches of iOS 27.2 without pointer authentication, which this
# processor does not have (relish-shim/tools/pac; NOTES of 2026-11-13). On a Mac or Linux, after ios27-source-tars.sh:
#   bash scripts/ios/ios27-overlays.sh
# Reads and writes in IOS27_RESEARCH (default research/ios27.2). About 20 minutes and 25 GB free. Stopped halfway: run it again, it goes on where it was.
# DSC_ONLY=1: only the shared caches; LOWER=FOLDER: other lowering tools.
set -euo pipefail
S=$(cd "$(dirname "$0")" && pwd)
P=${LOWER:-$S/../../../relish-shim/tools/pac}; P=$(cd "$P" && pwd)
cd "${IOS27_RESEARCH:-$S/../../research/ios27.2}"
for f in os-root.tar systemos-cryptex.tar appos-cryptex.tar; do [ -f $f ] || { echo "missing $PWD/$f (scripts/ios/ios27-source-tars.sh makes it)" >&2; exit 1; }; done
mkdir -p overlay
if [ -z "${DSC_ONLY:-}" ]; then
	for n in os-root systemos-cryptex appos-cryptex; do
		[ ! -f overlay/$n-lowered.tar ] || { echo "== $n: there"; continue; }
		echo "== $n"
		python3 "$P/lower-tar.py" $n.tar low-$n lower 1000000
		python3 "$P/lower-tar.py" $n.tar low-$n overlay overlay/$n-lowered.part
		mv overlay/$n-lowered.part overlay/$n-lowered.tar
	done
fi
# some of the tools stop after a while and want to be run again
again() {
	local out
	while :; do
		out=$("$@" 2>&1) || { echo "$out" >&2; echo "stopped: $*" >&2; exit 1; }
		echo "$out" | tail -3
		case "$out" in *'run again'*) ;; *) return 0 ;; esac
	done
}
# unpack FOLDER PREFIX: the files of one shared cache, flat
unpack() {
	[ ! -f "$1/.whole" ] || return 0
	mkdir -p "$1"
	python3 - "$1" "$2" <<'PY'
import os, shutil, sys, tarfile
n = 0
with tarfile.open('systemos-cryptex.tar') as t:
    for m in t:
        name = m.name[2:] if m.name.startswith('./') else m.name
        d, _, b = name.rpartition('/')
        if m.isfile() and d == sys.argv[2] and b.startswith('dyld_shared_cache_'):
            with t.extractfile(m) as i, open(os.path.join(sys.argv[1], b), 'wb') as o:
                shutil.copyfileobj(i, o, 1 << 22)
            n += 1
sys.exit(0 if n else 'no shared cache at %s in systemos-cryptex.tar' % sys.argv[2])
PY
	: > "$1/.whole"
}
echo "== the system's shared cache"
unpack dsc-system System/Library/Caches/com.apple.dyld
D=dsc-system-arm64
if [ ! -f $D/.lowered ]; then
	python3 "$P/lower-dsc.py" dsc-system $D copy
	python3 "$P/lower-dsc.py" dsc-system $D lower 0 1000000
	python3 "$P/lower-stubs.py" $D apply
	again python3 "$P/lower-dsc.py" dsc-system $D sign
	: > $D/.lowered
fi
again python3 "$P/dsc-overlay.py" systemos-cryptex.tar $D overlay/dsc-lowered
if [ ! -f overlay/driverkit-dsc-lowered.tar ]; then
	echo "== DriverKit's shared cache"
	K=System/DriverKit/System/Library/dyld
	unpack dsc-driverkit $K
	python3 "$P/lower-dsc.py" dsc-driverkit dsc-driverkit-arm64 copy
	python3 "$P/lower-dsc.py" dsc-driverkit dsc-driverkit-arm64 lower 0 1000000
	again python3 "$P/lower-dsc.py" dsc-driverkit dsc-driverkit-arm64 sign
	python3 - $K <<'PY'
import os, sys, tarfile
with tarfile.open('systemos-cryptex.tar') as t, tarfile.open('overlay/driverkit.part', 'w', format=tarfile.PAX_FORMAT) as o:
    for m in t:
        p = os.path.join('dsc-driverkit-arm64', m.name.rpartition('/')[2])
        if m.isfile() and os.path.dirname(m.name).endswith(sys.argv[1]) and os.path.exists(p):
            i = tarfile.TarInfo(m.name)
            i.size, i.mode, i.uid, i.gid, i.uname, i.gname, i.mtime = os.path.getsize(p), m.mode, m.uid, m.gid, m.uname, m.gname, m.mtime
            with open(p, 'rb') as f:
                o.addfile(i, f)
PY
	mv overlay/driverkit.part overlay/driverkit-dsc-lowered.tar
fi
ls -l overlay
echo "OVERLAYS DONE. What was made on the way (low-*, dsc-*) can be deleted. Next: scripts/ios/mkios27root-mac.sh"
