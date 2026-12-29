#!/usr/bin/env python3
"""relish-server against a pretend phone, with pretend images, driver, IPAs and builds. No network but this computer's own. python3 server/tests/server-test.py"""
import hashlib, http.client, importlib.machinery, importlib.util, json, os, secrets, socket, sys, tempfile, threading, time
from pathlib import Path

T = Path(tempfile.mkdtemp())
os.environ['RELISH_SERVER_HOME'] = str(T / 'home')
f = Path(__file__).resolve().parent.parent / 'relish-server'
l = importlib.machinery.SourceFileLoader('rs', str(f))
rs = importlib.util.module_from_spec(importlib.util.spec_from_loader('rs', l))
sys.dont_write_bytecode = True
l.exec_module(rs)
rs.time.sleep = lambda s, real=time.sleep: real(min(s, 0.01))
rs.say = lambda *a: None
bad = 0


def check(what, ok):
    global bad
    bad += not ok
    print('ok  ' if ok else 'FAIL', what)


def image(model, name, extra=b''):
    p = T / 'img' / name
    p.parent.mkdir(exist_ok=True)
    p.write_bytes(b'ANDROID!' + bytes(28) + (4096).to_bytes(4, 'little') + (2).to_bytes(4, 'little') + bytes(4964) + b'this boot image was built for ' + model + b'\0' + os.urandom(300000) + extra)
    return p


image(b'hotdogg', 'hotdogg-boot_b-ios-macos-android-relish104.img')
os.utime(T / 'img/hotdogg-boot_b-ios-macos-android-relish104.img', (1e9, 1e9))
image(b'hotdogg', 'hotdogg-boot_b-ios-relish105.img')
image(b'guacamole', 'hotdog-boot_b-ios-wrong.img')
image(b'hotdogg', 'hotdog-boot_b-ios-wrong2.img')           # a longer name than the phone's
b = T / 'NativeAdrenoMetal.bundle'
b.mkdir()
for n in ('NativeAdrenoMetal', 'librelish_nmb.dylib'):
    (b / n).write_bytes(os.urandom(70000))
    (b / n).chmod(0o755)
(b / 'gpu-build.json').write_text(json.dumps({'target': 'ios27'}))
(T / 'ipas').mkdir()
(T / 'ipas/My Game (1.2).ipa').write_bytes(b'PK' + bytes(100))
(T / 'ipas/.hidden.ipa').write_bytes(b'x')
os.symlink('/etc/passwd', T / 'ipas/link.ipa')
s = socket.socket(); s.bind(('127.0.0.1', 0)); port = s.getsockname()[1]; s.close()
(T / 'home').mkdir()
(T / 'home/server.conf').write_text('[server]\nport=%d\nname=Test Mac\nimages=%s\ndriver=%s\nipas=%s\n' % (port, T / 'img', b, T / 'ipas'))

code = rs.new_code()
key = rs.key_of(code)
check('the code survives lower case, spaces and O for 0', rs.plain_code(code.lower().replace('-', ' ')) == rs.plain_code(code) and rs.plain_code('OI' * 8) == '01' * 8)
ph = rs.Phones()
ph.save({'phone': {'id': rs.id_of(key), 'key': rs.base64.b64encode(key).decode(), 'since': 0}})
check('the keys are readable by their owner only', (T / 'home/phones.json').stat().st_mode & 0o77 == 0)
fw = {'firmwares': [{'version': '27.1', 'buildid': '24A1', 'signed': True}, {'version': '27.10', 'buildid': '24X9', 'signed': True}, {'version': '27.2', 'buildid': '24B119', 'signed': True},
                    {'version': '28.0', 'buildid': '25A1', 'signed': False}]}
srv = rs.Server(rs.Settings(), '127.0.0.1', get=lambda u: json.dumps(fw))
threading.Thread(target=srv.serve_forever, daemon=True).start()


def raw(body, headers, path='/1'):
    c = http.client.HTTPConnection('127.0.0.1', port, timeout=20)
    c.request('POST', path, body, headers)
    r = c.getresponse()
    return r.status, dict(r.getheaders()), r.read()


def head(body, k=key, when=None, nonce=None):
    when, nonce = int(when or time.time()), nonce or secrets.token_hex(16)
    return {'X-Relish': '%s %d %s %s' % (rs.id_of(k), when, nonce, rs.sign(k, 'ask', when, nonce, hashlib.sha256(body).hexdigest()))}, nonce


def ask(k=key, **q):
    body = ''.join('%s=%s\n' % x for x in q.items()).encode()
    h, nonce = head(body, k)
    st, hs, data = raw(body, h)
    if 'X-Relish-File' in hs:
        sha, mac = hs['X-Relish-File'].split()
        assert mac == rs.sign(key, 'file', nonce, sha, len(data)) and hashlib.sha256(data).hexdigest() == sha
        return data
    if st == 200:
        assert hs['X-Relish'] == rs.sign(key, 'answer', nonce, hashlib.sha256(data).hexdigest())
    return data.decode().splitlines()


r = ask(what='status', model='hotdogg')
boots = [x for x in r if x.startswith('boot=')]
check('images: the newest first, with their systems', len(boots) == 2 and boots[0].startswith('boot=relish105\tiOS\t') and boots[1].startswith('boot=relish104\tiOS,macOS,Android\t'))
check('the driver is offered', any(x.startswith('driver=built ') for x in r) and r[-1] == 'ok' and r[0] == 'server=Test Mac')
check('an image comes whole', ask(what='fetch', kind='boot', model='hotdogg', name='relish105') == (T / 'img/hotdogg-boot_b-ios-relish105.img').read_bytes())
for n in ('wrong', 'wrong2'):
    check('an image for another phone is refused: ' + n, ask(what='fetch', kind='boot', model='hotdog', name=n) == ['error This image is for another phone.'])
for n in ('../img/x', '/etc/passwd', '', 'relish105.img', '*'):
    check('no file by path or pattern: %r' % n, ask(what='fetch', kind='boot', model='hotdogg', name=n)[0].startswith('error ') and ask(what='fetch', kind='ipa', name=n)[0].startswith('error '))
check('IPAs: only real ones', ask(what='ipas')[:-1] == ['ipa=My Game (1.2).ipa\t102'])
t = ask(what='fetch', kind='driver')
import io, tarfile
check('the driver is a plain tar', tarfile.open(fileobj=io.BytesIO(t)).getnames() == ['NativeAdrenoMetal.bundle/' + x for x in ('NativeAdrenoMetal', 'gpu-build.json', 'librelish_nmb.dylib')])
check('iOS: 27.10 is newer than 27.2, unsigned ones do not count', 'newest=27.10 (24X9)' in ask(what='ios', product='iPhone15,2', ios='27.2') and 'state=unknown' in ask(what='ios', product='iPhone15,2'))
check('iOS: no odd product', ask(what='ios', product='../x')[0].startswith('error '))
check('unknown requests', ask(what='sh')[0].startswith('error ') and ask(what='__init__')[0].startswith('error ') and ask()[0].startswith('error '))

# who may ask
check('another code: refused', ask(rs.key_of(rs.new_code()), what='status', model='hotdogg')[0].startswith('error The code'))
body = b'what=ipas\n'
h, n = head(body)
check('a changed request: refused', raw(b'what=ipaz\n', h)[0] == 403)
check('the same request twice: refused', raw(body, h)[0] == 200 and raw(body, h)[0] == 403)
check('two hours old: refused', raw(body, head(body, when=time.time() - 7200)[0])[0] == 403)
check('no signature, too long, another path: refused', raw(body, {})[0] == 400 and raw(bytes(5000), head(bytes(5000))[0])[0] == 400 and raw(body, head(body)[0], '/2')[0] == 400)
for i in range(300):
    raw(os.urandom(40), {'X-Relish': os.urandom(20).hex() + ' ' * (i % 5)})
check('300 of nonsense later it still answers', ask(what='ipas')[-1] == 'ok')

# builds
seen = []
def fake(argv):
    seen.append(argv)
    if argv[1].endswith('build.sh'):
        out = T / 'img' / ('hotdogg-boot_b-ios-macos-%s.img' % argv[argv.index('-name') + 1])
        return [sys.executable, '-c', 'import shutil,time\nprint("\\033[1m== iOS kernel (x)\\033[0m",flush=True)\ntime.sleep(.3)\nshutil.copy(%r,%r)' % (str(T / 'img/hotdogg-boot_b-ios-relish105.img'), str(out))]
    return ['/bin/sh', '-c', 'echo "== build"; echo "wland.c:7:3: error: no such thing"; exit 1']
srv.relish.fake_build = fake
check('a build of nothing or of odd systems: refused', all(ask(what='build', kind='boot', model='hotdogg', os=o)[0].startswith('error ') for o in ('', 'Android', 'iOS;reboot', 'iOS,iOS')) and not seen)


def wait(j):
    for _ in range(200):
        d = dict(x.split('=', 1) for x in ask(what='job', id=j) if '=' in x)
        if d['state'] != 'running':
            return d
        time.sleep(0.05) if False else threading.Event().wait(0.05)


j = ask(what='build', kind='boot', model='hotdogg', os='macOS,iOS', console='1')[0][4:]
check('the command is ours', seen[0][:7] == ['/bin/bash', str(rs.TOP / 'build.sh'), '-device', 'hotdogg', '-os', 'iOS,macOS', '-bootonly'] and seen[0][-1] == '-console')
check('one build at a time', 'busy' in ask(what='build', kind='boot', model='hotdogg', os='iOS')[0])
check('status shows the running one', any(x.startswith('job=' + j) for x in ask(what='status', model='hotdogg')))
d = wait(j)
check('it ends with an image to fetch', d['state'] == 'done' and d['percent'] == '100' and len(ask(what='fetch', kind='boot', model='hotdogg', name=d['result'])) > 300000)
d = wait(ask(what='build', kind='helpers', model='hotdogg')[0][4:])
check('a failed build says why', d['state'] == 'failed' and 'no such thing' in d['line'])
check('an unknown job', ask(what='job', id='0' * 16)[0].startswith('error '))
print('%s' % ('ALL OK' if not bad else '%d FAILED' % bad))
sys.exit(bad != 0)
