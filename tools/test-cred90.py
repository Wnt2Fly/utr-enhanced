#!/usr/bin/env python3
"""Credential split: storage projection, rollback, and mode 0600."""
from pathlib import Path
import re, subprocess, tempfile, os
ROOT = Path(__file__).resolve().parents[1]

def run(cmd, **kw):
    r = subprocess.run(cmd, capture_output=True, text=True, **kw)
    assert r.returncode == 0, (cmd, r.returncode, r.stdout, r.stderr)
    return r

install = (ROOT / 'web/utr-v90-install.sh').read_text()
assert install.count('chmod 600 "$B/auth-token.restore"') == 2
assert install.count('rm -f /tmp/auth-token "$B/auth-secret"') == 2
assert install.count('cp /tmp/service.sh "$E/service.sh.restore"') == 2
assert install.count('cp /tmp/service.sh "$B/service.sh.restore"') == 2
assert 'service-v05.sh' in install
assert 'NEW=$((NEW + $(wc -c < service.sh)))' in install
assert 'service.sh service-v05.sh' in install
assert 'curl-verifier.conf' in install
assert 'Stored password verifier is not a login credential' in install
assert "check 'stored verifier on dashboard' 401 -K curl-verifier.conf" in install
assert "printf '%s: HTTP %s expected %s\\n'" in install
assert not re.search(r'^check [0-9]', install, re.M)
assert 'mode 0600 required on $f' in install
for name in ('auth-token', 'auth-secret', 'utr.key', 'curl-auth.conf', 'persistent.tar.gz'):
    assert name in install

# The seven-file set plus apply.sh, connect20.sh, lcd-recover40.sh, and both service.sh copies.
with tempfile.TemporaryDirectory() as d:
    d = Path(d)
    build, old = d / 'build', d / 'original'
    build.mkdir(); old.mkdir()
    names = ['utr-web.gz','utr-gateway-lan','status.sh','action.sh','health09.sh','display30.sh','tools30.sh']
    for i, name in enumerate(names):
        (build/name).write_bytes(b'N' * (100 + i))
        (old/name).write_bytes(b'O' * (80 + i))
    (build/'service.sh').write_bytes(b'S' * 100)
    (build/'apply.sh').write_bytes(b'A' * 50)
    (build/'connect20.sh').write_bytes(b'C' * 30)
    (build/'lcd-recover40.sh').write_bytes(b'L' * 10)
    (old/'service.sh').write_bytes(b's' * 90)
    (old/'service-v05.sh').write_bytes(b'')
    (old/'apply.sh').write_bytes(b'a' * 40)
    (old/'connect20.sh').write_bytes(b'c' * 20)
    (old/'auth-token').write_bytes(b'L' * 44)
    script = r'''
set -euo pipefail
cd "$1"
FILES=(utr-web.gz utr-gateway-lan status.sh action.sh health09.sh display30.sh tools30.sh)
NEW=$(wc -c "${FILES[@]}" apply.sh connect20.sh service.sh lcd-recover40.sh | awk 'END{print $1}')
NEW=$((NEW + $(wc -c < service.sh)))
OLD=$(cd ../original && wc -c "${FILES[@]}" apply.sh connect20.sh service.sh service-v05.sh | awk 'END{print $1}')
OLD_TOKEN=$(wc -c < ../original/auth-token); NEW_TOKEN=$OLD_TOKEN
if ! grep -Eq '^p2\$[0-9a-f]{32}\$[0-9a-f]{64}$' ../original/auth-token; then NEW_TOKEN=100; fi
OLD_SECRET=0; NEW_SECRET=64
NEW=$((NEW + NEW_TOKEN + NEW_SECRET)); OLD=$((OLD + OLD_TOKEN + OLD_SECRET))
echo $((NEW-OLD))
'''
    out = run(['bash', '-c', script, 'bash', str(build)])
    files_new = sum(100 + i for i in range(7))
    files_old = sum(80 + i for i in range(7))
    expect = (files_new + 100 + 100 + 50 + 30 + 10 + 100 + 64) - (files_old + 90 + 0 + 40 + 20 + 44 + 0)
    assert int(out.stdout.strip()) == expect, (out.stdout, expect)

run(['bash', '-c', r'''
set -euo pipefail
mode600(){ local mode; mode=$(stat -c %a "$1" 2>/dev/null || stat -f %OLp "$1"); [[ "$mode" == 600 ]]; }
d=$(mktemp -d); trap 'rm -rf "$d"' EXIT
umask 077
: > "$d/cred"; chmod 600 "$d/cred"
: > "$d/open"; chmod 644 "$d/open"
tmp=$(mktemp "$d/.cred.XXXXXX"); chmod 600 "$tmp"
mode600 "$d/cred"
mode600 "$tmp"
if mode600 "$d/open"; then exit 1; fi
'''])
for name in ('utr-v90-install.sh', 'utr-v90-test.sh'):
    run(['bash', '-n', str(ROOT / 'web' / name)])
run(['bash', '-n', str(ROOT / 'tools/reboot90.sh')])
integration = (ROOT / 'web/utr-v90-test.sh').read_text()
login_at = integration.index("result 'valid login accepted'")
cookie_at = integration.index("result 'cookie security attributes'")
reject_at = integration.index("result 'stored verifier cannot authenticate'")
assert login_at < cookie_at < reject_at
assert "grep -Eiq '^Set-Cookie: __Host-utr90=[0-9a-f]{64}; Max-Age=28800; Path=/; Secure; HttpOnly; SameSite=Strict' \"$T/headers\"" in integration
assert '-D "$T/headers"' in integration
assert "auth(){ http \"$1\" -H 'X-UTR-API: 1' -K \"$T/auth\"" in integration
assert "result 'old password rejected' auth 401 \"$URL/\"" in integration
assert "result 'temporary password rejected' http 401 -H 'X-UTR-API: 1' -K \"$T/new-auth\" \"$URL/\"" in integration
assert "result 'old password cannot start a browser session' http 401 -X POST -K \"$T/login\" \"$URL/login\"" in integration
assert "result 'temporary password cannot start a browser session' http 401 -X POST -K \"$T/new-login\" \"$URL/login\"" in integration
assert "printf 'HTTP %s expected %s\\n'" in integration
assert 'auth 303' not in integration
run(['bash', '-c', r'''
set -euo pipefail
T=$(mktemp -d)
trap 'rm -rf "$T"' EXIT
http(){ printf '%s\n' "$1" > "$T/headers"; }
http $'HTTP/1.1 204 No Content\nSet-Cookie: __Host-utr90=0123456789abcdef0123456789abcdef0123456789abcdef0123456789abcdef; Max-Age=28800; Path=/; Secure; HttpOnly; SameSite=Strict'
cp "$T/headers" "$T/login-headers"
http $'HTTP/1.1 401 Unauthorized'
if grep -Eiq '^Set-Cookie: __Host-utr90=[0-9a-f]{64}; Max-Age=28800; Path=/; Secure; HttpOnly; SameSite=Strict' "$T/headers"; then exit 1; fi
grep -Eiq '^Set-Cookie: __Host-utr90=[0-9a-f]{64}; Max-Age=28800; Path=/; Secure; HttpOnly; SameSite=Strict' "$T/login-headers"
'''])
print('PASS credential projection, rollback, and modes')
