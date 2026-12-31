#!/bin/bash
# mkios27root-mac.sh on Linux from start to end, with made-up stand-ins for Apple's files and our programs (nothing of Apple's is needed): a root for a partition and one for a
# file on userdata, "flashed" into a pretend phone and checked as the kernel would see them. Needs bsdtar, sudo, python3, ssh-keygen, hfsprogs, 2 GB. bash scripts/linux/tests/linux-root-test.sh
set -euo pipefail
export LC_ALL=C.UTF-8
S=${SCRIPTS:-$(cd "$(dirname "$0")/../../ios" && pwd)}
T=$(mktemp -d /tmp/linuxroot.XXXXXX); P=$T/top/ProjectRelish/scripts/ios
mkdir -p "$P/ios27root" "$T/top/relish-userland/ios/jb" "$T/top/relish-userland/ios/adsp" "$T/top/relish-shim/tools/pac" "$T/res/extras" "$T/res/overlay" "$T/e"
cp "$S"/{mkios27root-mac.sh,rootfile-simg.py,hfs2simg.py,mkhfs.py} "$P/"
for f in launchd-fips-noverify patch-bluetool27-profile patch-powerd-battauth patch-bui-battauth patch-wifid-ajrssi sbkeep-springboard; do echo 'import shutil,sys; shutil.copyfile(sys.argv[1],sys.argv[2])' > "$P/$f.py"; done
echo 'print("tb24: stand-in")' > "$P/tb24-patch.py"
for f in com.apple.purplebuddy.plist com.apple.purplebuddy.notbackedup.plist com.apple.backboardd.plist .GlobalPreferences.plist preferences.plist NativeAdrenoMetal.primelist; do echo x > "$P/ios27root/$f"; done
echo '#!/bin/zsh' > "$T/top/relish-userland/ios/jb/sweet-mgfix.sh"; echo x > "$T/top/relish-userland/ios/adsp/adspd.boot"
mkdir -p "$T/out/HakiosAudio.driver" "$T/NativeAdrenoMetal.bundle"
for f in wland netsvc sweet-displayd rebootbl sweet-gnssfeed btbridge mgtool spinwatch oslog adspd tfa relish-settingsd relish-ipa relish-clean relish-update relish-tweaks lsreg mgq panelbright libsweet-tweaks.dylib sbkeep.dylib; do echo $f > "$T/out/$f"; done
mkdir -p "$T/out/Relish.app/_CodeSignature"; for f in Relish Info.plist _CodeSignature/CodeResources; do echo $f > "$T/out/Relish.app/$f"; done
for f in NativeAdrenoMetal librelish_nmb.dylib libvulkan_freedreno.dylib relish-air-warm; do echo $f > "$T/NativeAdrenoMetal.bundle/$f"; done	# old and new bundles
echo > "$T/top/relish-shim/tools/pac/lower-macho.py"
O=$T/os; mkdir -p "$O"/{private/var/staged_system_apps/Safari.app,Applications/Café.app,sbin,usr/sbin,bin,System/Library/{CoreServices/{powerd.bundle,SpringBoard.app},PreferenceBundles/BatteryUsageUI.bundle,xpc,Extensions}}; ln -s private/var "$O/var"
for f in sbin/launchd usr/sbin/BlueTool usr/sbin/wifid System/Library/CoreServices/powerd.bundle/powerd System/Library/CoreServices/SpringBoard.app/SpringBoard System/Library/PreferenceBundles/BatteryUsageUI.bundle/BatteryUsageUI private/var/staged_system_apps/Safari.app/Safari Applications/Café.app/ü; do
	head -c 70000 /dev/urandom > "$O/$f"; chmod 755 "$O/$f"; done
python3 -c "import plistlib,sys;plistlib.dump({'LaunchDaemons':{'/x':{'Label':'com.apple.backboardd'},'/y':{'Label':'com.apple.fairplayd.H2'}}},open(sys.argv[1],'wb'),fmt=plistlib.FMT_BINARY)" "$O/System/Library/xpc/launchd.plist"
Y=$T/sys; mkdir -p "$Y/System/Library/Caches/com.apple.dyld" "$Y/usr/lib"
for i in "" .01 .42; do head -c 3000000 /dev/urandom > "$Y/System/Library/Caches/com.apple.dyld/dyld_shared_cache_arm64e$i"; done; echo l > "$Y/usr/lib/libonly.dylib"
bsdtar -cf "$T/res/os-root.tar" -C "$O" .; bsdtar -cf "$T/res/systemos-cryptex.tar" -C "$Y" .
for f in appos-cryptex overlay/os-root-lowered overlay/systemos-cryptex-lowered overlay/appos-cryptex-lowered overlay/dsc-lowered-0 overlay/driverkit-dsc-lowered; do bsdtar -cf "$T/res/$f.tar" -C "$T/e" .; done
B=$T/bs/var/jb; mkdir -p "$B/usr/sbin" "$B/etc" "$B/bin"; echo s > "$B/usr/sbin/sshd"; chmod 755 "$B/usr/sbin/sshd"; echo z > "$B/bin/sh"
printf 'root:!:0:0::0:0:r:/var/root:/bin/sh\nmobile:hash:501:501::0:0:m:/var/mobile:/bin/sh\n' > "$B/etc/master.passwd"
bsdtar --zstd -cf "$T/res/extras/bootstrap-ssh-iphoneos-arm64.tar.zst" -C "$T/bs" ./var; echo key > "$T/res/extras/authorized_keys"
# a root file of 320 MiB in 5 pieces, not in order, on a userdata of 600 MiB
python3 - "$T" <<'PY'
import struct, sys
n, ub, e, lg = 320 * 256, 600 * 256, [], 0
for k, p in zip([n // 5] * 4 + [n - 4 * (n // 5)], (100000, 3000, 124000, 30000, 60000)):
    e.append((lg, p, k)); lg += k
open(sys.argv[1] + '/apple.img.map', 'wb').write(struct.pack('<8sIIIIIIQQQQ', b'SWRFEXT1', 1, 64, 64 + 24 * 5, 5, 4096, 0, n * 4096, 0, ub, 0) + b''.join(struct.pack('<QQQ', *x) for x in e))
PY
cd "$T/top/ProjectRelish"
export NO_WIFI=1 IOS27_RESEARCH=$T/res OUT_DIR=$T/img USERLAND_OUT=$T/out METAL_BUNDLE=$T/NativeAdrenoMetal.bundle
mkdir "$T/res/extras/ssh_host_keys"; for f in ssh_host_rsa_key ssh_host_rsa_key.pub; do echo k > "$T/res/extras/ssh_host_keys/$f"; done
echo "== a root for a partition"; ROOT_NAME=part bash scripts/ios/mkios27root-mac.sh 300m > "$T/part.log" 2>&1 || { tail -30 "$T/part.log"; exit 1; }
echo "== a root for a file on userdata"; ROOT_NAME=file ROOTFILE_MAP=$T/apple.img.map bash scripts/ios/mkios27root-mac.sh > "$T/file.log" 2>&1 || { tail -30 "$T/file.log"; exit 1; }
[ "$(grep -c 'appears to be OK' "$T/part.log" "$T/file.log" | cut -d: -f2 | tr -d '\n')" = 11 ] || { echo "fsck_hfs found something"; grep -A20 fsck_hfs "$T"/*.log; exit 1; }
python3 - "$T" <<'PY'
import os, struct, subprocess, sys
T = sys.argv[1]
def flash(simg, disk):                              # what fastboot and the bootloader do; the number of blocks written
    f = open(simg, 'rb'); h = struct.unpack('<IHHHHIIII', f.read(28)); pos = wrote = 0
    with open(disk, 'r+b') as d:
        for _ in range(h[7]):
            t, _, n, sz = struct.unpack('<HHII', f.read(12)); data = f.read(sz - 12)
            if t == 0xCAC1: d.seek(pos * 4096); d.write(data); written.update(range(pos, pos + n))
            elif t == 0xCAC2: d.seek(pos * 4096); d.write(data * 1024 * n); written.update(range(pos, pos + n))
            elif t != 0xCAC3: sys.exit('chunk type')
            pos += n
    assert pos * 4096 == os.path.getsize(disk), (pos, os.path.getsize(disk))
def junk(p, n):                                     # a phone's storage is full of old data
    with open(p, 'wb') as f:
        for _ in range(n >> 20): f.write(os.urandom(1 << 20))
def fsck(p, what):
    r = subprocess.run(['fsck.hfsplus', '-n', '-f', p], capture_output=True, text=True)
    print('ok  ' if r.returncode == 0 and 'appears to be OK' in r.stdout else sys.exit('FAIL ' + what + r.stdout), what)
written = set(); junk(T + '/p.disk', 300 << 20); flash(T + '/img/part.simg', T + '/p.disk'); fsck(T + '/p.disk', 'the partition after flashing over old data')
m = open(T + '/apple.img.map', 'rb').read(); ext = [struct.unpack_from('<QQQ', m, 64 + 24 * i) for i in range(5)]
written = set(); junk(T + '/u.disk', 600 << 20); flash(T + '/img/file-userdata.simg', T + '/u.disk')
assert written <= {b for _, p, k in ext for b in range(p, p + k)}, 'wrote outside the root file'
print('ok   nothing outside the root file was written (%d blocks inside)' % len(written))
with open(T + '/u.disk', 'rb') as d, open(T + '/seen', 'wb') as o:       # as sweet_ufs.c shows the file: /dev/ufsroot0
    for _, p, k in sorted(ext): d.seek(p * 4096); o.write(d.read(k * 4096))
fsck(T + '/seen', 'the root file as the kernel sees it')
PY
echo "ALL OK; everything is in $T (sudo rm -r it)"
