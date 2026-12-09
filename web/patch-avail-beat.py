#!/usr/bin/env python3
"""Stall backstop for utr-gateway-lan. Does not shorten the 25s request alarm.

The accept loop writes /tmp/utr-gateway-lan.beat before each accept. This block
kills that pid only after the beat value has changed and then stayed still for
90 seconds. One write, a missing file, a symlink, a second pid, or a different
comm is not a stall. pidof still starts a dead gateway and still leaves a live
pid alone when this block does not fire.
"""
from pathlib import Path
import sys

MARK = '# UTR_BEAT_BEGIN'
ANCHOR = '   if ! pidof utr-gateway-lan >/dev/null; then "$B/utr-gateway-lan" >/tmp/utr-gateway-lan.log 2>&1 </dev/null & fi\n'
SNIP = r'''   # UTR_BEAT_BEGIN
   # Armed only after the beat value changes. 90s is past the 25s request
   # alarm and the 5s accept timeout. A missing or unchanged first beat does
   # not kill. A symlink is ignored.
   _beatf=/tmp/utr-gateway-lan.beat
   _now=$(cut -d. -f1 /proc/uptime 2>/dev/null || echo 0)
   case "$_now" in ''|*[!0-9]*) _now=0;; esac
   _val=
   if [ -f "$_beatf" ] && [ ! -L "$_beatf" ]; then
    _line=
    IFS= read -r _line < "$_beatf" || true
    case "$_line" in
     ''|*[!0-9]*) _val=;;
     *) [ "${#_line}" -le 10 ] && _val=$_line;;
    esac
   fi
   if [ -n "$_val" ]; then
    if [ -z "${_gw_beat_val:-}" ]; then
     _gw_beat_val=$_val
     _gw_beat_at=$_now
     _gw_beat_armed=0
    elif [ "$_val" != "$_gw_beat_val" ]; then
     _gw_beat_val=$_val
     _gw_beat_at=$_now
     _gw_beat_armed=1
    elif [ "${_gw_beat_armed:-0}" = 1 ] && [ "$_now" -ge "$((_gw_beat_at + 90))" ]; then
     _pid=$(pidof utr-gateway-lan 2>/dev/null || true)
     case "$_pid" in
      ''|*' '*|*[!0-9]*) ;;
      *)
       _comm=
       IFS= read -r _comm < "/proc/${_pid}/comm" || true
       if [ "$_comm" = utr-gateway-lan ]; then
        command kill "$_pid" 2>/dev/null || true
        rm -f "$_beatf"
        _gw_beat_val=
        _gw_beat_at=
        _gw_beat_armed=0
       fi
       ;;
     esac
    fi
   fi
   # UTR_BEAT_END
'''

path = Path(sys.argv[1])
text = path.read_text()
if MARK in text:
    raise SystemExit(0)
if text.count(ANCHOR) != 1:
    raise SystemExit('service.sh has no single gateway pidof start')
path.write_text(text.replace(ANCHOR, SNIP + ANCHOR, 1))
