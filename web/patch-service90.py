#!/usr/bin/env python3
"""Apply the WAN drop before the admin UI is started."""
from pathlib import Path
import sys
MARK='UTR_RC3_BOOT_BEGIN'
ANCHOR=' # Listener is additionally bound to br-lan; if firewall setup fails, stop it.\n'
SNIP=''' # UTR_RC3_BOOT_BEGIN
 # Drop WAN SSH, 8080 and 8443 before the admin UI listens.
 # Native Dropbear is already started by firmware init. Minute cron starts this loop later.
 if [ ! -s /tmp/utr93-boot-order ]; then
  _sshd=no
  if command -v netstat >/dev/null 2>&1 && netstat -lnt 2>/dev/null | grep -Eq ':22[[:space:]]'; then _sshd=yes; fi
  _up=$(cut -d. -f1 /proc/uptime 2>/dev/null || echo unknown)
  printf 'before-guard ssh22=%s uptime=%s\n' "$_sshd" "$_up" > /tmp/utr93-boot-order
 fi
 if [ -f "$B/health09.sh" ] && grep -q UTR_RC3_GUARD_BEGIN "$B/health09.sh"; then
  if ! /bin/sh "$B/health09.sh" --guard-only >/tmp/utr93-boot.log 2>&1; then
   killall utr-web utr-gateway-lan 2>/dev/null || true
   sleep 5
   continue
  fi
 fi
 # UTR_RC3_BOOT_END
'''
path=Path(sys.argv[1]); text=path.read_text()
if MARK not in text:
 if ANCHOR not in text:
  print('service.sh has no v0.5 listener loop; early-boot guard not inserted',file=sys.stderr)
 else:
  text=text.replace(ANCHOR,SNIP+ANCHOR,1)
path.write_text(text)
