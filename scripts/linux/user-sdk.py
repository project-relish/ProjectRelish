#!/usr/bin/env python3
"""The SDK that Relish's own programs are built with on Linux, without Apple's (scripts/linux/setup.sh runs this):
     user-sdk.py --keep ZIG_WHEEL FOLDER      the Darwin headers of the package, into FOLDER
     user-sdk.py FOLDER OUT                   -> OUT/iPhoneOS.sdk and OUT/MacOSX.sdk
   The C library's headers and the list of libSystem's functions are the ones the Zig compiler ships for Darwin (from PyPI). The framework headers
   are Relish's own (sdk/), only what our programs use. What a framework exports is listed in sdk/exports.txt: names, no code."""
import json, os, re, shutil, sys, zipfile
from pathlib import Path

HERE = Path(__file__).resolve().parent
INC, DARWIN = 'lib/libc/include/any-darwin-any/', 'lib/libc/darwin/'
keep = sys.argv[1:2] == ['--keep']
src, out = map(Path, sys.argv[1 + keep:3 + keep])
if keep:        # only what is needed from the package, into a folder
    with zipfile.ZipFile(src) as z:
        for i in z.infolist():
            rel = i.filename.split(INC, 1)[1] if INC in i.filename else 'libSystem.tbd' if i.filename.endswith(DARWIN + 'libSystem.tbd') else ''
            if rel and not i.is_dir():
                assert '..' not in rel.split('/')
                p = out / ('' if rel == 'libSystem.tbd' else 'include') / rel
                p.parent.mkdir(parents=True, exist_ok=True)
                p.write_bytes(z.read(i))
    sys.exit(0)
system = (src / 'libSystem.tbd').read_text()

# library path, then the names it exports; a line "@macos" / "@ios": the library is only there
libs, cur = [], None
for line in (HERE / 'sdk/exports.txt').read_text().splitlines():
    line = line.split('#')[0].rstrip()
    if not line:
        continue
    if not line[0].isspace():
        path, *only = line.split()
        cur = (path, only[0][1:] if only else '', [])
        libs.append(cur)
    else:
        cur[2].extend(line.split())


def tbd(path, targets, names, again=()):
    cls = sorted(n[6:] for n in names if n.startswith('class:'))
    sym = sorted("'" + n + "'" if '$' in n else n for n in ('_' + n for n in names if not n.startswith('class:')))
    t = ', '.join(targets)
    more = ''
    if again:       # as Foundation has CoreFoundation's and the Objective-C runtime's names too
        more = f"reexported-libraries:\n  - targets:         [ {t} ]\n    libraries:       [ {', '.join(repr(a) for a in again)} ]\n"
    s = f"--- !tapi-tbd\ntbd-version:     4\ntargets:         [ {t} ]\ninstall-name:    '{path}'\ncurrent-version: 1\n{more}exports:\n  - targets:         [ {t} ]\n"
    if sym:
        s += '    symbols:         [ ' + ', '.join(sym) + ' ]\n'
    if cls:
        s += '    objc-classes:    [ ' + ', '.join(cls) + ' ]\n'
    return s + '...\n'


for sdk, plat in (('iPhoneOS', 'ios'), ('MacOSX', 'macos')):
    root = out / (sdk + '.sdk')
    if root.exists():
        shutil.rmtree(root)
    inc, lib, fw = root / 'usr/include', root / 'usr/lib', root / 'System/Library/Frameworks'
    lib.mkdir(parents=True)
    shutil.copytree(src / 'include', inc)
    shutil.copytree(HERE / 'sdk/include', inc, dirs_exist_ok=True)
    targets = [f'arm64-{plat}', f'arm64e-{plat}']
    # Zig's list names macOS only; iOS's libSystem has the same functions for all that our programs use
    s = system
    if plat == 'ios':
        s = re.sub(r'targets:\s*\[[^\]]*\]', lambda m: 'targets: [ arm64-ios, arm64e-ios ]' if 'arm64e-macos' in m[0] else 'targets: [ ]', s)
    else:
        s = re.sub(r'\barm64e-macos\b', 'arm64-macos, arm64e-macos', s)
    # what a program says it was built with (iOS and macOS go by it)
    version = os.environ.get('RELISH_SDK_VERSION', '27.2')
    (root / 'SDKSettings.json').write_text(json.dumps({'CanonicalName': sdk.lower() + version, 'Version': version, 'MaximumDeploymentTarget': version + '.99'}))
    (lib / 'libSystem.tbd').write_text(s)
    (lib / 'libSystem.B.tbd').write_text(s)
    for path, only, names in libs:
        if only and only != plat:
            continue
        base = Path(path).name
        if '.framework' in path:
            d = fw / (base + '.framework')
            d.mkdir(parents=True, exist_ok=True)
            if plat == 'macos' and '/Versions/' not in path:
                path = path.replace(base + '.framework/', base + '.framework/Versions/' + ('C' if base == 'Foundation' else 'A') + '/')
            cf = '/System/Library/Frameworks/CoreFoundation.framework/' + ('Versions/A/' if plat == 'macos' else '') + 'CoreFoundation'
            text = tbd(path, targets, names, (cf, '/usr/lib/libobjc.A.dylib') if base == 'Foundation' else ())
            for f in {d / (base + '.tbd'), root / (path[1:] + '.tbd')}:      # by name, and where the library itself would be
                f.parent.mkdir(parents=True, exist_ok=True)
                f.write_text(text)
            if (HERE / 'sdk/Frameworks' / base).is_dir():
                shutil.copytree(HERE / 'sdk/Frameworks' / base, d / 'Headers')
        else:
            for f in {re.sub(r'(\.[A-Z0-9])?\.dylib$', '.tbd', base), base[:-6] + '.tbd'}:
                (lib / f).write_text(tbd(path, targets, names))
    if (HERE / 'sdk/Frameworks/CoreAudioTypes').is_dir():
        shutil.copytree(HERE / 'sdk/Frameworks/CoreAudioTypes', fw / 'CoreAudioTypes.framework/Headers', dirs_exist_ok=True)
(out / 'ready').write_text('')
print(f'user-sdk.py: iPhoneOS and MacOSX, {len(libs)} libraries of ours -> {out}')
