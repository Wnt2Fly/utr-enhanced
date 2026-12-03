#!/usr/bin/env python3
"""Credential split: storage projection, rollback, and mode 0600."""
from pathlib import Path
import re, subprocess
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
assert 'project-storage.sh' in install
assert 'PRE-DEPLOYMENT ABORT' in install
assert 'cfgmtd -n' not in install
assert 'curl-verifier.conf' in install
assert 'Stored password verifier is not a login credential' in install
assert "check 'stored verifier on dashboard' 401 -K curl-verifier.conf" in install
assert "printf '%s: HTTP %s expected %s\\n'" in install
assert not re.search(r'^check [0-9]', install, re.M)
assert 'mode 0600 required on $f' in install
for name in ('auth-token', 'auth-secret', 'utr.key', 'curl-auth.conf', 'persistent.tar.gz'):
    assert name in install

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
