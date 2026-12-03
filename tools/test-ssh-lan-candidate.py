#!/usr/bin/env python3
"""Host checks for the LAN SSH listen candidate. No router and no Dropbear."""
import os
import subprocess
import tempfile
from pathlib import Path

ROOT = Path(__file__).resolve().parents[1]
SCRIPT = ROOT / 'tools' / 'ssh-lan-candidate.sh'

WILD = {
    '22', ':22', '*:22', '0.0.0.0:22', '::22', ':::22',
    '[::]:22', '[::0]:22', '0.0.0.0', '::', '[::]', '[::0]', '*',
}

# Host fixture. The on-device argv is not in this tree. Only the listen
# token is the stock form the candidate is allowed to change. The host-key
# path is an input token, preserved, not a captured UTR path.
BASELINE = """/bin/dropbear
-F
-r
/var/run/dropbear_rsa_host_key
-p
22
"""

CANDIDATE = """/bin/dropbear
-F
-r
/var/run/dropbear_rsa_host_key
-p
br-lan:22
"""


def require(cond, message):
    if not cond:
        raise SystemExit(message)


def run(args, stdin='', env=None):
    merged = os.environ.copy()
    for key in ('SSH_LAN_SESSION', 'SSH_STOCK_LISTENER', 'SSH_LAN_SYSFS', 'SSH_LAN_IFACE'):
        merged.pop(key, None)
    if env:
        merged.update(env)
    return subprocess.run(
        ['sh', str(SCRIPT), *args],
        input=stdin,
        capture_output=True,
        text=True,
        env=merged,
        check=False,
    )


def assert_no_wild(text, label):
    lines = text.splitlines()
    for i, line in enumerate(lines):
        require(line not in WILD, label + ' emitted wildcard ' + line)
        if line == '-p' and i + 1 < len(lines):
            require(lines[i + 1] not in WILD, label + ' emitted wildcard listen')
    for token in ('0.0.0.0:22', ':::22', '*:22', '[::]:22', '\n22\n', '-p 22'):
        require(token not in '\n' + text + '\n', label + ' contains ' + token)


def test_diff():
    got = run(['generate'], BASELINE)
    require(got.returncode == 0, got.stderr)
    require(got.stdout == CANDIDATE, 'baseline/candidate mismatch:\n' + got.stdout)
    require('192.168.29.1' not in got.stdout, 'candidate hardcoded a LAN address')
    assert_no_wild(got.stdout, 'candidate')
    print('--- baseline')
    print('+++ candidate')
    for old, new in zip(BASELINE.splitlines(), CANDIDATE.splitlines()):
        if old == new:
            print(' ' + old)
        else:
            print('-' + old)
            print('+' + new)
    print('PASS baseline vs candidate')


def test_preserve_other_args():
    stock = """/bin/dropbear
-F
-E
-r
/var/run/dropbear_rsa_host_key
-s
-g
-a
/etc/dropbear/authorized_keys
-p
22
-p
22222
"""
    want = """/bin/dropbear
-F
-E
-r
/var/run/dropbear_rsa_host_key
-s
-g
-a
/etc/dropbear/authorized_keys
-p
br-lan:22
-p
22222
"""
    got = run(['generate'], stock)
    require(got.returncode == 0 and got.stdout == want, got.stdout + got.stderr)
    print('PASS other arguments, host key, and auth flags preserved')


def test_idempotent():
    once = run(['generate'], BASELINE)
    twice = run(['generate'], once.stdout)
    attached = run(['generate'], BASELINE.replace('-p\n22\n', '-p22\n'))
    again = run(['generate'], attached.stdout)
    require(once.returncode == 0 and twice.returncode == 0, once.stderr + twice.stderr)
    require(once.stdout == twice.stdout == CANDIDATE, 'second generate changed the candidate')
    require(attached.stdout == again.stdout == CANDIDATE, 'attached -p22 was not idempotent')
    print('PASS idempotent generation')


def test_no_wildcard_fallback():
    with tempfile.TemporaryDirectory() as d:
        missing = run(['generate', '--require-bind'], BASELINE, {'SSH_LAN_SYSFS': d})
        require(missing.returncode != 0, 'missing br-lan was accepted')
        require(missing.stdout == '', 'missing br-lan printed a listen:\n' + missing.stdout)
        assert_no_wild(missing.stdout, 'missing bind')
        require('br-lan:22' not in missing.stdout, 'bind failure still emitted a listen')
        os.mkdir(os.path.join(d, 'br-lan'))
        present = run(['generate', '--require-bind'], BASELINE, {'SSH_LAN_SYSFS': d})
        require(present.returncode == 0 and present.stdout == CANDIDATE, present.stderr)
        check = run(['check-bind'], env={'SSH_LAN_SYSFS': d})
        require(check.returncode == 0 and check.stdout == 'bind=br-lan\n', check.stdout + check.stderr)
        absent = run(['check-bind'], env={'SSH_LAN_SYSFS': os.path.join(d, 'nope')})
        require(absent.returncode != 0 and absent.stdout == '', absent.stdout)
    forms = ['22', ':22', '*:22', '0.0.0.0:22', ':::22', '[::]:22', '192.168.29.1:22', 'br-lan:22']
    for form in forms:
        got = run(['generate'], '/bin/dropbear\n-p\n' + form + '\n')
        require(got.returncode == 0 and got.stdout == '/bin/dropbear\n-p\nbr-lan:22\n', form + '\n' + got.stdout + got.stderr)
        assert_no_wild(got.stdout, form)
        require('192.168.29.1' not in got.stdout, form)
    both = run(['generate'], '/bin/dropbear\n-p\n22\n-p\nbr-lan:22\n-p\n0.0.0.0:22\n')
    require(both.returncode == 0 and both.stdout == '/bin/dropbear\n-p\nbr-lan:22\n', both.stdout)
    addr = run(['generate'], env={'SSH_LAN_IFACE': '192.168.29.1'})
    require(addr.returncode != 0 and addr.stdout == '', addr.stdout)
    none = run(['generate'], '/bin/dropbear\n-F\n')
    require(none.returncode != 0 and none.stdout == '', 'missing port 22 added a listen:\n' + none.stdout)
    truncated = run(['generate'], '/bin/dropbear\n-p\n')
    require(truncated.returncode != 0 and truncated.stdout == '', truncated.stdout)
    print('PASS no wildcard fallback')


def test_firewall_drop_remains():
    guard = (ROOT / 'web' / 'guard93.sh').read_text()
    script = SCRIPT.read_text()
    rule = '-A UTR_RC3 -p tcp -m tcp --dport 22 -j DROP'
    require(rule in guard, 'WAN SSH drop missing from guard93.sh')
    require(rule in script, 'candidate no longer points at the existing WAN SSH drop')
    require('iptables' not in script.split('set -eu', 1)[1], 'candidate edits iptables itself')
    require("for g93 in iptables ip6tables" in guard, 'guard lost a family')
    require('-i br-lan -j RETURN' in guard and '-i lo -j RETURN' in guard, 'guard returns changed')
    print('PASS firewall WAN SSH drop still present')


def test_rollback():
    refused = run(['rollback'])
    require(refused.returncode != 0 and refused.stdout == '', refused.stdout + refused.stderr)
    no_stock = run(['rollback'], env={'SSH_LAN_SESSION': 'open'})
    require(no_stock.returncode != 0 and no_stock.stdout == '', no_stock.stdout)
    assert_no_wild(no_stock.stdout, 'refused rollback')
    ok = run(['rollback'], env={'SSH_LAN_SESSION': 'open', 'SSH_STOCK_LISTENER': 'running'})
    require(ok.returncode == 0, ok.stderr)
    require(ok.stdout == 'action=remove-candidate-only\nlisten=\nexec=\n', ok.stdout)
    assert_no_wild(ok.stdout, 'rollback')
    require('dropbear' not in ok.stdout, 'rollback starts dropbear')
    require('br-lan:22' not in ok.stdout, 'rollback starts a replacement listener')
    print('PASS rollback does not leave a wildcard listener')


if __name__ == '__main__':
    require(SCRIPT.is_file(), 'missing generator')
    test_diff()
    test_preserve_other_args()
    test_idempotent()
    test_no_wildcard_fallback()
    test_firewall_drop_remains()
    test_rollback()
    print('PASS ssh lan candidate')
