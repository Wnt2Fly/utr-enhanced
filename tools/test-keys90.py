#!/usr/bin/env python3
"""authorized_keys is rebuilt, and the uplink passphrase stays off argv."""
from pathlib import Path
import subprocess, tempfile, os
ROOT = Path(__file__).resolve().parents[1]

V06 = r'''#!/bin/sh
# Restore persistent developer public keys to Dropbear's runtime location.
K=/etc/persistent/.ssh/authorized_keys
if [ -s "$K" ]; then
 mkdir -p /etc/dropbear
 umask 077
 touch /etc/dropbear/authorized_keys
 while IFS= read -r key; do
  [ -n "$key" ] || continue
  grep -Fqx "$key" /etc/dropbear/authorized_keys || printf '%s\n' "$key" >> /etc/dropbear/authorized_keys
 done < "$K"
 chmod 600 /etc/dropbear/authorized_keys
fi
echo kept
'''
V20 = r'''#!/bin/sh
echo apply
# Retry key restoration after native initialization; never replace unrelated keys.
K=/etc/persistent/.ssh/authorized_keys
if [ -s "$K" ]; then
 umask 077
 mkdir -p /etc/dropbear
 touch /etc/dropbear/authorized_keys
 while IFS= read -r key; do
  [ -n "$key" ] || continue
  grep -Fqx "$key" /etc/dropbear/authorized_keys || printf '%s\n' "$key" >> /etc/dropbear/authorized_keys
 done < "$K"
 chmod 600 /etc/dropbear/authorized_keys
fi
'''
SERVICE = r'''#!/bin/sh
B=/etc/persistent/utr-enhanced/v05
while true; do
 "$B/apply.sh"
 # Listener is additionally bound to br-lan; if firewall setup fails, stop it.
 sleep 5
done
'''
CONNECT = r'''#!/bin/sh
set -eu
if [ -n "$psk" ]; then
 timeout 15 syswrapper.sh utr-api wireless-uplink-connect-64 "$ssid" "$psk" >/dev/null 2>&1
else
 timeout 15 syswrapper.sh utr-api wireless-uplink-connect-64 "$ssid" >/dev/null 2>&1
fi
'''

def run(cmd, **kw):
    r = subprocess.run(cmd, capture_output=True, text=True, **kw)
    assert r.returncode == 0, (cmd, r.returncode, r.stdout, r.stderr)
    return r

with tempfile.TemporaryDirectory() as d:
    d = Path(d)
    keys = ROOT / 'web/patch-keys90.py'
    svc = d / 'service.sh'
    svc.write_text(V06)
    run(['python3', str(keys), str(svc)])
    text = svc.read_text()
    assert '>> /etc/dropbear/authorized_keys' not in text
    assert 'mv "$tmp" /etc/dropbear/authorized_keys' in text
    assert text.count('echo kept') == 1
    again = text
    run(['python3', str(keys), str(svc)])
    assert svc.read_text() == again
    run(['sh', '-n', str(svc)])
    apply = d / 'apply.sh'
    apply.write_text(V20)
    run(['python3', str(keys), '--append-if-missing', str(apply)])
    assert '>> /etc/dropbear/authorized_keys' not in apply.read_text()
    run(['python3', str(keys), '--append-if-missing', str(apply)])
    assert apply.read_text().count('mv "$tmp"') == 1
    bare = d / 'fresh.sh'
    bare.write_text('#!/bin/sh\necho only\n')
    run(['python3', str(keys), '--prepend-if-missing', str(bare)])
    assert bare.read_text().startswith('#!/bin/sh\n# Replace Dropbear')
    stuck = d / 'stuck.sh'
    stuck.write_text('#!/bin/sh\nprintf "%s\\n" "$key" >> /etc/dropbear/authorized_keys\n')
    bad = subprocess.run(['python3', str(keys), str(stuck)], capture_output=True, text=True)
    assert bad.returncode != 0

    persistent = d / 'persistent-keys'
    dropbear = d / 'dropbear'
    persistent.write_text('ssh-ed25519 AAAA user@one\n\nssh-ed25519 BBBB user@two\n')
    dropbear.mkdir()
    runtime = dropbear / 'authorized_keys'
    runtime.write_text('ssh-ed25519 AAAA user@one\nssh-ed25519 CCCC only-runtime\n')
    restore = (ROOT / 'web/restore-keys.sh').read_text()
    restore = restore.replace('/etc/persistent/.ssh/authorized_keys', str(persistent))
    restore = restore.replace('/etc/dropbear', str(dropbear))
    script = d / 'restore.sh'
    script.write_text(restore)
    run(['sh', str(script)])
    assert runtime.read_text() == 'ssh-ed25519 AAAA user@one\nssh-ed25519 CCCC only-runtime\nssh-ed25519 BBBB user@two\n'
    run(['sh', str(script)])
    assert runtime.read_text() == 'ssh-ed25519 AAAA user@one\nssh-ed25519 CCCC only-runtime\nssh-ed25519 BBBB user@two\n'
    runtime.write_text('ssh-ed25519 CCCC only-runtime\nssh-ed25519 CCCC only-runtime\n')
    persistent.write_text('ssh-ed25519 BBBB user@two\n')
    run(['sh', str(script)])
    assert runtime.read_text() == 'ssh-ed25519 CCCC only-runtime\nssh-ed25519 BBBB user@two\n'
    persistent.write_text('')
    runtime.write_text('ssh-ed25519 CCCC only-runtime\n')
    run(['sh', str(script)])
    assert runtime.read_text() == 'ssh-ed25519 CCCC only-runtime\n'

    connect = d / 'connect20.sh'
    connect.write_text(CONNECT)
    run(['python3', str(ROOT / 'web/patch-connect20.py'), str(connect)])
    body = connect.read_text()
    assert 'syswrapper.sh utr-api wireless-uplink-connect-64 "$ssid" "$psk"' not in body
    assert '. /usr/bin/syswrapper.sh' in body
    assert 'timeout 15 syswrapper.sh utr-api wireless-uplink-connect-64 "$ssid"' in body
    run(['python3', str(ROOT / 'web/patch-connect20.py'), str(connect)])
    assert connect.read_text() == body
    run(['sh', '-n', str(connect)])

    service = d / 'watchdog.sh'
    service.write_text(SERVICE)
    run(['python3', str(ROOT / 'web/patch-service90.py'), str(service)])
    patched = service.read_text()
    assert patched.count('UTR_RC3_BOOT_BEGIN') == 1
    assert '--guard-only' in patched
    run(['python3', str(ROOT / 'web/patch-service90.py'), str(service)])
    assert service.read_text() == patched
    run(['sh', '-n', str(service)])
    other = d / 'other.sh'
    other.write_text('#!/bin/sh\necho no-anchor\n')
    warned = subprocess.run(['python3', str(ROOT / 'web/patch-service90.py'), str(other)], capture_output=True, text=True)
    assert warned.returncode == 0 and 'early-boot guard not inserted' in warned.stderr
    assert other.read_text() == '#!/bin/sh\necho no-anchor\n'

    for name in ['utr-v05-install.sh', 'utr-v06-install.sh', 'utr-v20-install.sh', 'utr-v90-install.sh', 'guard93.sh', 'restore-keys.sh']:
        run(['bash', '-n', str(ROOT / 'web' / name)])
    v05 = (ROOT / 'web/utr-v05-install.sh').read_text()
    assert 'UTR_RC3_BOOT_BEGIN' in v05 and '--guard-only' in v05
    v20 = (ROOT / 'web/utr-v20-install.sh').read_text()
    assert 'syswrapper.sh utr-api wireless-uplink-connect-64 "$ssid" "$psk"' not in v20
    assert '. /usr/bin/syswrapper.sh' in v20
    v90 = (ROOT / 'web/utr-v90-install.sh').read_text()
    assert 'X-UTR-Auth' in v90 and 'loop90_ok' in v90 and 'patch-service90.py' in v90
    assert 'guard93 apply >/tmp/utr93-guard.log 2>&1 || true' not in (ROOT / 'web/guard93.sh').read_text()
    token_re = r'''[[ "$TOKEN" =~ ^[A-Za-z0-9+/]{40,100}={0,2}$ || "$TOKEN" =~ ^(s1|p2)\$[0-9a-f]{32}\$[0-9a-f]{64}$ ]]'''
    token = 's1$' + ('ab' * 16) + '$' + ('cd' * 32)
    check = subprocess.run(['bash', '-c', 'TOKEN=$1; '+token_re, 'bash', token])
    assert check.returncode == 0, token
    hashed = 'p2$' + ('ab' * 16) + '$' + ('cd' * 32)
    assert subprocess.run(['bash', '-c', 'TOKEN=$1; '+token_re, 'bash', hashed]).returncode == 0
    bad_token = subprocess.run(['bash', '-c', 'TOKEN=$1; '+token_re, 'bash', 's1$not-a-hash'])
    assert bad_token.returncode != 0
    legacy = 'A' * 44
    assert subprocess.run(['bash', '-c', 'TOKEN=$1; '+token_re, 'bash', legacy]).returncode == 0
    assert '^(s1|p2)\\$[0-9a-f]{32}\\$[0-9a-f]{64}$' in v90

print('PASS key rebuild, passphrase helper, and early-boot guard')
