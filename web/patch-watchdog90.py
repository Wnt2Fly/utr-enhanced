#!/usr/bin/env python3
"""Give service.sh one lifetime flock so a stale pid file cannot start a second watchdog."""
from pathlib import Path
import sys
path = Path(sys.argv[1])
text = path.read_text()
old = '''if [ -f "$P" ] && kill -0 "$(cat "$P")" 2>/dev/null; then exit 0; fi
echo $$ > "$P"
trap 'rm -f "$P"; exit 0' TERM INT
'''
new = '''# One watchdog. flock is held until this process exits. A stale pid file is not another instance.
if command -v flock >/dev/null 2>&1; then
 exec 8>>/var/run/utr-enhanced.lock || exit 1
 flock -n 8 || exit 0
else
 for _wd in /proc/[0-9]*; do
  _wd=${_wd#/proc/}
  [ "$_wd" = $$ ] && continue
  [ -r "/proc/$_wd/cmdline" ] || continue
  _cmd=$(tr '\\0' ' ' < "/proc/$_wd/cmdline" 2>/dev/null || true)
  [ "${#_cmd}" -le 180 ] || continue
  case "$_cmd" in
   *"-n "*|*"-c "*|*"-lc "*) continue;;
  esac
  case "$_cmd" in
   *"/etc/persistent/utr-enhanced/service.sh"*|*"/etc/persistent/utr-enhanced/v05/service.sh"*) exit 0;;
  esac
 done
fi
echo $$ > "$P"
trap 'rm -f "$P"; exit 0' TERM INT
'''
if new in text:
    raise SystemExit(0)
if old not in text:
    raise SystemExit('service.sh has no single-instance pid guard')
path.write_text(text.replace(old, new, 1))
