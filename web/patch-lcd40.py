#!/usr/bin/env python3
"""Run independent LCD recovery on every persistent-watchdog pass."""
from pathlib import Path
import sys

MARK = '# UTR_LCD40_BEGIN'
ANCHOR = 'while true; do\n'
SNIP = '''while true; do
 # UTR_LCD40_BEGIN
 # Resume native LCD processes only when the renderer lock is free.
 [ -x "$B/lcd-recover40.sh" ] && "$B/lcd-recover40.sh"
 # UTR_LCD40_END
'''

path = Path(sys.argv[1])
text = path.read_text()
if MARK in text:
    raise SystemExit(0)
if text.count(ANCHOR) != 1:
    raise SystemExit('service.sh has no single watchdog loop')
path.write_text(text.replace(ANCHOR, SNIP, 1))
