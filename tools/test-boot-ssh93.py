#!/usr/bin/env python3
"""REG-WAN-SSH-BOOT stays open, and public files do not carry a reproduction."""
from pathlib import Path
import os
import re
import subprocess
import tempfile

ROOT = Path(__file__).resolve().parents[1]


def text(path):
    return (ROOT / path).read_text()


def require(cond, message):
    if not cond:
        raise SystemExit(message)


DOC = text('docs/WAN-BOOT-SSH.md')
LOG = text('CHANGELOG.md')
GUARD = text('web/guard93.sh')
PATCH = text('web/patch-service90.py')
V05 = text('web/utr-v05-install.sh')
CRON = text('tools/stock-config90.py')
README = text('README.md')

for needle in (
    'REG-WAN-SSH-BOOT',
    'stays open',
    'responsible disclosure',
    'not a resolved UTR Enhanced bug',
    'before native Dropbear',
    'no pre-Dropbear control',
    'was not sent',
    'docs/WAN-BOOT-SSH.md',
    'not hardware-validated',
    'Boot exposure is not gone',
    'Polling does not prove there is no arbitrarily short window',
    'The cause of the earlier missing native IPv6 configuration was not identified',
    'its cause is still unexplained',
    'This does not resolve `REG-WAN-SSH-BOOT`',
    'Browser authentication passed',
    'hardware-validated as fixed on this run',
    'Unreleased — Release engineering',
    'Merging to `main` does not publish a release',
):
    require(needle in LOG, 'CHANGELOG missing ' + needle)

lcd = LOG.split('## Unreleased — Independent LCD recovery', 1)
require(len(lcd) == 2 and 'SIGKILL of `utr40-render`' in lcd[1], 'LCD changelog entry was dropped')
require('within four seconds' in lcd[1] and 'within ten seconds' in lcd[1], 'LCD hardware note was dropped')
wan = lcd[0]
require('exposure is gone' not in wan.lower(), 'changelog claims the exposure is gone')
require('vulnerability is fixed' not in wan.lower(), 'changelog claims the vulnerability is fixed')
require('window is closed' not in wan.lower(), 'changelog claims the window is closed')
require('is not hardware-validated as a fix' in wan, 'changelog lost the non-validation statement')

for needle in (
    'REG-WAN-SSH-BOOT',
    'stays open',
    'responsible disclosure',
    'not a resolved UTR Enhanced bug',
    'not a reproduction guide',
    'not a measurement log',
    'minute cron',
    'does not close',
    'Boot exposure is not gone',
    'not hardware-validated as a fix',
    'IPv4 boot exposure is not proven closed',
    'IPv6 is not disabled',
    'Polling does not prove there is no arbitrarily short window',
    'not identified',
    'no pre-Dropbear control',
    'not proof of zero IPv4',
    '* * * * *',
    '/etc/persistent/profile',
    'rc.prestart',
    'does not write `sshd.*`',
    'cfgmtd -n',
    'ssh22=yes',
    'was not sent',
    'br-lan',
):
    require(needle in DOC, 'validation doc missing ' + needle)

require('FORWARD' not in GUARD.split('guard93_rules', 1)[1].split('guard93_one', 1)[0], 'guard rules touch FORWARD')
require('disable_ipv6' not in GUARD and 'ip6tables -P' not in GUARD, 'guard disables IPv6 or changes policy')
for rule in ('-i lo -j RETURN', '-i br-lan -j RETURN', '--dport 22', '--dport 8080', '--dport 8443'):
    require(rule in GUARD, 'guard missing ' + rule)
require('for g93 in iptables ip6tables' in GUARD, 'guard does not cover both families')
require('does not run first' in GUARD, 'guard comment lost the Dropbear ordering limit')

require("schedule=* * * * *" in CRON or "'* * * * *'" in CRON, 'cron schedule changed')
require('@reboot' not in CRON, 'cron special time was added as a fake earlier hook')
require('service.sh' in CRON, 'cron no longer starts the watchdog')

boot_v05 = V05.split('# UTR_RC3_BOOT_BEGIN', 1)[1].split('# UTR_RC3_BOOT_END', 1)[0]
boot_patch = PATCH.split('# UTR_RC3_BOOT_BEGIN', 1)[1].split('# UTR_RC3_BOOT_END', 1)[0]
require(boot_v05 == boot_patch, 'v0.5 service boot block and patch-service90 diverged')
require(boot_v05.index('/tmp/utr93-boot-order') < boot_v05.index('--guard-only'), 'order record is not before the guard')
require('already started by firmware init' in boot_v05, 'boot block lost the Dropbear limit')
require('rc.prestart' not in V05 and 'rc.poststart' not in V05, 'installer gained an unproven boot hook')

require('REG-WAN-SSH-BOOT' in README and 'responsible disclosure' in README, 'README lost the disclosure statement')
require('docs/WAN-BOOT-SSH.md' in README, 'README does not point at the boot note')
require('not a resolved UTR Enhanced bug' in README, 'README lost the upstream distinction')
for path in (
    'AGENTS.md',
    'SECURITY.md',
    'THREAT-MODEL.md',
    'docs/SECURITY-TEST-PLAN.md',
    'docs/RELEASE-CHECKLIST.md',
    'docs/SSH-LAN-CANDIDATE.md',
):
    body = text(path)
    require('REG-WAN-SSH-BOOT' in body, path + ' dropped the case id')
    require('remains open' in body or 'stays open' in body or 'Status: open' in body, path + ' no longer says the case is open')
    require('responsible disclosure' in body, path + ' dropped the disclosure statement')
require('within four seconds' in text('AGENTS.md'), 'AGENTS.md dropped the LCD hardware note')
require('while true; do\n' in text('web/patch-lcd40.py'), 'LCD recovery anchor was edited')
for path in ('web/utr-v05-install.sh', 'web/utr-v90-install.sh', 'web/patch-service90.py', 'tools/stock-config90.py', 'web/guard93.sh'):
    body = text(path)
    require('sshd.1.ifname=' not in body, path + ' writes an unproven sshd bind')
    require('cfgmtd -n' not in body, path + ' uses cfgmtd -n')
    require('disable_ipv6' not in body, path + ' disables IPv6')

# Public text must not be a reproduction. Patterns only; measured values are not stored here.
PUBLIC = [p for p in ROOT.rglob('*.md')]
PUBLIC.append(ROOT / 'tools/hardware-regression.sh')
FORBIDDEN = (
    re.compile(r'(?i)(?:[0-9a-f]{1,4}:){3,}[0-9a-f:]*'),
    re.compile(r'\d{2}:\d{2}:\d{2}\.\d+'),
    re.compile(r'\d+\.\d{3}[- ]second'),
    re.compile(r'(?i)\bath5\b'),
    re.compile(r'(?i)WAN interface'),
    re.compile(r'(?i)exposure window'),
)
for path in PUBLIC:
    body = path.read_text(errors='replace')
    for pattern in FORBIDDEN:
        require(pattern.search(body) is None, str(path.relative_to(ROOT)) + ' publishes reproduction detail')

with tempfile.TemporaryDirectory() as d:
    d = Path(d)
    order = d / 'boot-order'
    netstat = d / 'netstat'
    netstat.write_text('#!/bin/sh\nprintf "%s\\n" "tcp 0 0 :::22 :::* LISTEN"\n')
    netstat.chmod(0o755)
    uptime = d / 'uptime'
    uptime.write_text('42.5 10.0\n')
    script = d / 'order.sh'
    body = boot_v05.replace('/tmp/utr93-boot-order', str(order)).replace('/proc/uptime', str(uptime))
    script.write_text('#!/bin/sh\n' + body + '\n')
    env = dict(os.environ, PATH=str(d) + os.pathsep + os.environ['PATH'])
    first = subprocess.run(['sh', str(script)], env=env, capture_output=True, text=True)
    require(first.returncode == 0, 'order record failed: ' + first.stderr)
    require(order.read_text() == 'before-guard ssh22=yes uptime=42\n', order.read_text())
    order.write_text('before-guard ssh22=no uptime=1\n')
    second = subprocess.run(['sh', str(script)], env=env, capture_output=True, text=True)
    require(second.returncode == 0 and order.read_text().endswith('uptime=1\n'), 'order record was rewritten')

    quiet = d / 'quiet'
    quiet.mkdir()
    (quiet / 'netstat').write_text('#!/bin/sh\nexit 0\n')
    (quiet / 'netstat').chmod(0o755)
    order.unlink()
    env['PATH'] = str(quiet) + os.pathsep + env['PATH']
    third = subprocess.run(['sh', str(script)], env=env, capture_output=True, text=True)
    require(third.returncode == 0 and order.read_text() == 'before-guard ssh22=no uptime=42\n', order.read_text())

print('PASS boot SSH limitation stays open without a public reproduction')
