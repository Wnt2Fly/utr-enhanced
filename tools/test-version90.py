#!/usr/bin/env python3
"""The dashboard page and verify_web agree on 0.9 Beta 4.

Source-level only. An exported RC4 utr-web.gz is a different binary.
This test does not compile it and does not talk to a router.
"""
import json
from pathlib import Path

ROOT = Path(__file__).resolve().parents[1]
LABEL = '0.9 Beta 4'
OLD = '9.0 release candidate RC4'


def heredoc(name, marker):
    text = (ROOT / 'web' / 'utr-v90-install.sh').read_text()
    opener = f"cat > {name} <<'{marker}'\n"
    start = text.find(opener)
    if start < 0:
        raise SystemExit(f'missing {name}')
    start += len(opener)
    end = text.find(f'\n{marker}\n', start)
    if end < 0:
        raise SystemExit(f'unterminated {name}')
    return text[start:end]


def require(cond, message):
    if not cond:
        raise SystemExit(message)


html = heredoc('index.html', 'HTML')
for needle in (
    '<title>UTR Enhanced 0.9 Beta 4</title>',
    'Local administration · 0.9 Beta 4',
    '<h3>About UTR Enhanced</h3><p>0.9 Beta 4</p>',
):
    require(needle in html, 'dashboard missing ' + needle)
require(OLD not in html and 'RC4' not in html, 'dashboard still contains the RC4 label')
require('0.9 Beta 3' not in html, 'dashboard still says 0.9 Beta 3')
require('GNU C Library' in html, 'About does not name the GNU C Library')
require('GNU Lesser General Public License' in html, 'About does not name the LGPL')
require('as LGPL-2.1' in html, 'About does not point at the distributed LGPL-2.1 text')
require('not a published release' in html, 'About does not say this label is unpublished')
require('reverse engineer it to debug such modifications' in html, 'About lost the modification notice')

login = (ROOT / 'web' / 'login90.html').read_text()
require('UTR Enhanced 0.9 Beta 4' in login, 'login footer lost 0.9 Beta 4')
require('0.9 Beta 3' not in login, 'login footer still says 0.9 Beta 3')
require('RC4' not in login, 'login footer still contains RC4')

# The installer writes this C string into the binary. Check those bytes.
page_h = (
    'static const char page[] =\n'
    + '\n'.join(
        json.dumps(line, ensure_ascii=True).replace('?', r'\?')
        for line in html.splitlines(keepends=True)
    )
    + ';\n'
)
require(LABEL in page_h and 'RC4' not in page_h, 'embedded page string drifted')
require('GNU C Library' in page_h, 'embedded page lost the GNU C Library notice')

stock = (ROOT / 'tools' / 'stock90.sh').read_text()
verify = stock.split('verify_web(){', 1)[1].split('\ncase ', 1)[0]
require("grep -q '0.9 Beta 4' \"$S/page\"" in verify, 'verify_web no longer requires 0.9 Beta 4')
require(verify.count("grep -q '0.9 Beta 4'") == 1, 'verify_web version check was duplicated or dropped')
require('0.9 Beta 3' not in verify, 'verify_web still accepts the old label')
require('== 303' in verify and '== 200' in verify, 'verify_web lost the 303 or 200 check')
require('|| true' not in verify.split("grep -q '0.9 Beta 4'", 1)[0][-40:], 'verify_web version grep is optional')
require('set -Eeuo pipefail' in stock, 'stock installer lost pipefail')

release = (ROOT / 'tools' / 'release90.sh').read_text()
require("assert b'0.9 Beta 4' in b and b'about91' in b" in release, 'release export dropped the version assert')

installer = (ROOT / 'web' / 'utr-v90-install.sh').read_text()
require("grep -q '0.9 Beta 4' response.txt" in installer, 'developer install dropped the version check')
test = (ROOT / 'web' / 'utr-v90-test.sh').read_text()
require("grep -q '0.9 Beta 4'" in test, 'integration test dropped the version marker')

print('PASS dashboard, About, login, and verify_web agree on 0.9 Beta 4 and name the GNU C Library')
