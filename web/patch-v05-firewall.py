#!/usr/bin/env python3
"""Make the legacy UTR_V05 chain and INPUT jump idempotent.

iptables -C without -m tcp does not see the saved rule
`-A INPUT -p tcp -m tcp --dport 8443 -j UTR_V05`, so every service pass
inserted another copy. Reconcile that exact jump instead.

The chain setup beside that jump calls iptables directly. -N and -C hide
stderr, and -L, -I, and -A do not, so a busy xtables lock is printed on the
service log and treated as a missing chain or a missing rule. The same three
rules now go through v05_ipt. Lock exhaustion does not insert.
"""
from pathlib import Path
import sys

MARK = '# UTR_V05_JUMP_BEGIN'
OLD = '   (iptables -C INPUT -p tcp --dport 8443 -j UTR_V05 2>/dev/null || iptables -I INPUT 1 -p tcp --dport 8443 -j UTR_V05); then\n'
NEW = '   v05_input_jump; then\n'
CHAIN_OLD = (
    ' if (iptables -N UTR_V05 2>/dev/null || iptables -L UTR_V05 -n >/dev/null) &&\n'
    '    (iptables -C UTR_V05 -i br-lan -s 192.168.29.0/24 -j ACCEPT 2>/dev/null || iptables -I UTR_V05 1 -i br-lan -s 192.168.29.0/24 -j ACCEPT) &&\n'
    '    (iptables -C UTR_V05 -j DROP 2>/dev/null || iptables -A UTR_V05 -j DROP) &&\n'
)
CHAIN_NEW = ' if v05_chain &&\n'
FUNC = r'''# UTR_V05_JUMP_BEGIN
# One exact UTR_V05 jump, directly after UTR_RC3 when that jump exists.
# Delete only that saved rule. Leave every other INPUT rule alone.
v05_ipt() {
 _i=0
 while [ "$_i" -lt 5 ]; do
  _e=$(mktemp /tmp/utr-v05fw.XXXXXX) || return 1
  iptables "$@" 2>"$_e"
  _r=$?
  if [ "$_r" -eq 0 ]; then rm -f "$_e"; return 0; fi
  if ! grep -q 'xtables lock' "$_e"; then rm -f "$_e"; return "$_r"; fi
  rm -f "$_e"
  _i=$((_i + 1))
  [ "$_i" -lt 5 ] || return 4
  sleep 1
 done
 return 4
}
# Same three UTR_V05 rules as the legacy chain setup. Stdout stays off the
# service log. A busy xtables lock is retried inside v05_ipt. Status 4 means
# the lock was still busy: do not insert.
v05_chain() {
 _s=0
 v05_ipt -N UTR_V05 >/dev/null || _s=$?
 if [ "$_s" -ne 0 ]; then
  [ "$_s" -eq 4 ] && return 1
  v05_ipt -L UTR_V05 -n >/dev/null || return 1
 fi
 _s=0
 v05_ipt -C UTR_V05 -i br-lan -s 192.168.29.0/24 -j ACCEPT >/dev/null || _s=$?
 if [ "$_s" -ne 0 ]; then
  [ "$_s" -eq 4 ] && return 1
  v05_ipt -I UTR_V05 1 -i br-lan -s 192.168.29.0/24 -j ACCEPT >/dev/null || return 1
 fi
 _s=0
 v05_ipt -C UTR_V05 -j DROP >/dev/null || _s=$?
 if [ "$_s" -ne 0 ]; then
  [ "$_s" -eq 4 ] && return 1
  v05_ipt -A UTR_V05 -j DROP >/dev/null || return 1
 fi
}
v05_input_jump() {
 _in=$(v05_ipt -S INPUT) || return 1
 _plan=$(printf '%s\n' "$_in" | awk '
BEGIN { v = "-A INPUT -p tcp -m tcp --dport 8443 -j UTR_V05"; r = "-A INPUT -j UTR_RC3" }
/^-A INPUT / { lines[++n] = $0 }
END {
 m = 0; rc = 0; c = 0
 for (i = 1; i <= n; i++) {
  if (lines[i] == v) { c++; continue }
  kept[++m] = lines[i]
  if (lines[i] == r && rc == 0) rc = m
 }
 d = 0
 if (rc > 0) {
  for (i = 1; i <= rc; i++) want[++d] = kept[i]
  want[++d] = v
  for (i = rc + 1; i <= m; i++) want[++d] = kept[i]
 } else {
  want[++d] = v
  for (i = 1; i <= m; i++) want[++d] = kept[i]
 }
 same = d == n
 if (same) for (i = 1; i <= n; i++) if (lines[i] != want[i]) same = 0
 if (same) print "ok"
 else print "fix " c
}') || return 1
 case "$_plan" in
  ok) return 0;;
  fix\ *) _c=${_plan#fix };;
  *) return 1;;
 esac
 case "$_c" in
  ''|*[!0-9]*) return 1;;
 esac
 while [ "$_c" -gt 0 ]; do
  v05_ipt -D INPUT -p tcp -m tcp --dport 8443 -j UTR_V05 || return 1
  _c=$((_c - 1))
 done
 _in=$(v05_ipt -S INPUT) || return 1
 _at=$(printf '%s\n' "$_in" | awk '
/^-A INPUT / { n++; if ($0 == "-A INPUT -j UTR_RC3") { print n + 1; e = 1; exit } }
END { if (!e) print 1 }
') || return 1
 case "$_at" in
  ''|*[!0-9]*) return 1;;
 esac
 v05_ipt -I INPUT "$_at" -p tcp -m tcp --dport 8443 -j UTR_V05 || return 1
 _in=$(v05_ipt -S INPUT) || return 1
 printf '%s\n' "$_in" | awk '
BEGIN { v = "-A INPUT -p tcp -m tcp --dport 8443 -j UTR_V05"; r = "-A INPUT -j UTR_RC3" }
/^-A INPUT / { lines[++n] = $0 }
END {
 m = 0; rc = 0
 for (i = 1; i <= n; i++) {
  if (lines[i] == v) continue
  kept[++m] = lines[i]
  if (lines[i] == r && rc == 0) rc = m
 }
 d = 0
 if (rc > 0) {
  for (i = 1; i <= rc; i++) want[++d] = kept[i]
  want[++d] = v
  for (i = rc + 1; i <= m; i++) want[++d] = kept[i]
 } else {
  want[++d] = v
  for (i = 1; i <= m; i++) want[++d] = kept[i]
 }
 if (d != n) exit 1
 for (i = 1; i <= n; i++) if (lines[i] != want[i]) exit 1
}'
}
# UTR_V05_JUMP_END
'''

path = Path(sys.argv[1])
text = path.read_text()
if MARK in text and OLD not in text:
    if CHAIN_OLD in text:
        raise SystemExit('jump patched but UTR_V05 chain setup still calls iptables directly')
    raise SystemExit(0)
if MARK in text or text.count(OLD) != 1 or text.count(CHAIN_OLD) != 1 or 'while true; do\n' not in text:
    raise SystemExit('service.sh has no single legacy UTR_V05 jump')
path.write_text(
    text.replace('while true; do\n', FUNC + 'while true; do\n', 1)
    .replace(CHAIN_OLD, CHAIN_NEW, 1)
    .replace(OLD, NEW, 1)
)
