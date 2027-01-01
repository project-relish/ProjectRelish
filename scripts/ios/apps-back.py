#!/usr/bin/env python3
"""iOS's own apps (Calculator, Notes, Maps, ...) show as "to be downloaded" after an update: brings them back. On the Mac, the phone in iOS:
  python3 scripts/ios/apps-back.py PHONE_IP           (--look: only says what it would do)

After a change of version iOS's SystemAppMigrator looks for these apps in /private/var/staged_system_apps, where a restore puts them. Ours are in /Applications
(mkios27root-mac.sh says why), so it takes them for missing and installs an empty stand-in for each, which hides the real one. This takes away only stand-ins: no
program in them, and the same app, by its identifier, whole in /Applications. What the apps keep (notes, messages, ...) is in other folders and is not touched.
SystemAppMigrator's program is put aside (/var/local/apps-back/; its folder stays, so that "Undo the update" still works), ios-update.py does that by itself for later updates."""
import io
import plistlib
import subprocess
import sys
import tarfile

BUNDLES = '/private/var/containers/Bundle/Application'
MIGRATOR = '/System/Library/DataClassMigrators/SystemAppMigrator.migrator'
L = '/var/local/bin/lsreg'


def main():
    look = '--look' in sys.argv
    args = [a for a in sys.argv[1:] if a != '--look']
    if len(args) != 1 or args[0].startswith('-'):
        sys.exit(__doc__)
    ssh = ['ssh', '-o', 'LogLevel=ERROR', '-o', 'ConnectTimeout=8', '-o', 'ServerAliveInterval=15', '-o', 'HostName=' + args[0], 'guac']

    def phone(cmd):
        r = subprocess.run([*ssh, 'PATH=$PATH:/usr/sbin:/sbin; ' + cmd], stdin=subprocess.DEVNULL, stdout=subprocess.PIPE, stderr=subprocess.DEVNULL)
        if r.returncode == 255:
            sys.exit('the phone does not answer at ' + args[0])
        return r.stdout

    def infos(folder, depth):
        """APP folder -> its Info.plist, and the names of the files in it"""
        out = {}
        with tarfile.open(fileobj=io.BytesIO(phone("cd %s && find . -mindepth %d -maxdepth %d -path '*.app/Info.plist' | tar -cf - -T -" % (folder, depth, depth)))) as t:
            for m in t:
                if m.isfile():
                    try:
                        out[folder + '/' + m.name[2:].rsplit('/', 1)[0]] = plistlib.load(t.extractfile(m))
                    except Exception:
                        print('  not readable: ' + m.name)
        return out
    print(phone('sw_vers -productVersion 2>/dev/null || sw_vers').decode().strip())
    apps = {d.get('CFBundleIdentifier'): (p, d) for p, d in infos('/Applications', 2).items()}
    placed = infos(BUNDLES, 3)
    files = set(phone("find %s /Applications -maxdepth 3 -type f -size +0" % BUNDLES).decode(errors='replace').split('\n'))
    known = {}
    for l in phone('LSREG_UID=501 %s -l' % L).decode(errors='replace').split('\n'):
        w = l.split(None, 2)
        if len(w) == 3:
            known.setdefault(w[0], []).append((w[1], w[2]))
    print('%d apps in /Applications, %d in the folder for installed ones, iOS lists %d' % (len(apps), len(placed), len(known)))
    gone, back = [], []
    for p, d in sorted(placed.items()):
        i = d.get('CFBundleIdentifier')
        if i not in apps or not i.startswith('com.apple.'):
            continue
        real, r = apps[i]
        if '%s/%s' % (p, d.get('CFBundleExecutable')) in files:
            print('  left alone: %s has a program of its own in %s' % (i, p))
        elif '%s/%s' % (real, r.get('CFBundleExecutable')) not in files:
            print('  left alone: %s is not whole in %s' % (i, real))
        else:
            gone.append(i)
            back.append(real)
            print('  stand-in  %-36s %s' % (i, real))
    for i, (real, _) in sorted(apps.items(), key=lambda a: str(a[0])):
        said = known.get(i, [])
        if i and real not in back and any('AppPlaceholders' in w or '(placeholder)' in w for _, w in said):
            back.append(real)
            print('  to register %-34s %s' % (i, '; '.join(w for _, w in said)))
    there = phone('[ -f %s/SystemAppMigrator ] && echo yes' % MIGRATOR).strip() == b'yes'
    print('%d stand-ins, %d apps to register again; SystemAppMigrator is %s' % (len(gone), len(back), 'there' if there else 'put aside already'))
    if not back:
        print('what iOS says of a few: ' + '; '.join('%s %s' % (i, known.get(i, 'not listed')) for i in ('com.apple.calculator', 'com.apple.mobilenotes', 'com.apple.Maps', 'com.apple.weather')))
    if look:
        return
    if there:
        phone('mkdir -p /var/local/apps-back && mv %s/SystemAppMigrator %s/Info.plist /var/local/apps-back/; sync' % (MIGRATOR, MIGRATOR))
    if not back:
        sys.exit('nothing to bring back: nothing changed')
    quoted = ' '.join("'%s'" % b for b in back)
    for i in gone:
        r = phone("%s -D '%s' 2>&1" % (L, i)).decode(errors='replace').strip()
        if r:
            print('  %s: %s' % (i, r[:200]))
    print('registering (up to a minute)...', flush=True)
    phone('%s %s; LSREG_UID=501 %s %s' % (L, quoted, L, quoted))
    phone('LSREG_UID=501 %s -s; %s -r; LSREG_UID=501 %s -r; sync; sleep 4' % (L, L, L))
    now = {}
    for l in phone('LSREG_UID=501 %s -l' % L).decode(errors='replace').split('\n'):
        w = l.split(None, 2)
        if len(w) == 3:
            now.setdefault(w[0], []).append(w[2])
    names = {v[0]: k for k, v in apps.items()}
    bad = [b for b in back if b not in now.get(names[b], [])]
    left = [p for p in infos(BUNDLES, 3) if placed.get(p, {}).get('CFBundleIdentifier') in gone]
    print('%d of %d are the real ones now' % (len(back) - len(bad), len(back)))
    for b in bad:
        print('  NOT YET  %s: iOS says %s' % (names[b], now.get(names[b], 'not listed')))
    for p in left:
        print('  STILL THERE  ' + p)
    phone('/var/local/bin/relish-settingsd do respring || killall -9 SpringBoard')
    print('APPS BACK DONE: the Home Screen restarts')


if __name__ == '__main__':
    main()
