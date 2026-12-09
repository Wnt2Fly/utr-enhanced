#!/usr/bin/env bash
# UTR Enhanced local integration tests. No credential values or raw status output in report.
set -Eeuo pipefail
umask 077
MODE=${1:-read-only}
case "$MODE" in read-only|--display|--controls) ;; *) echo 'Usage: utr-v90-test.sh [--display|--controls]'; exit 2;; esac
T=$(mktemp -d)
REPORT=/mnt/d/utr-v90-test-${MODE#--}-report.txt
: > "$REPORT"
chmod 600 "$REPORT" 2>/dev/null || true
B=/etc/persistent/utr-enhanced/v05
URL=https://192.168.29.1:8443
PASS=0; FAIL=0; SKIP=0; OWN_DISPLAY=0; SAVED_PLAYLIST=0; RESTORE_TOKEN=0; TEST_ALIAS=0; MAC=
log(){ printf '%s\n' "$*" | tee -a "$REPORT"; }
result(){ local name=$1; shift; if "$@" >/dev/null 2>&1; then log "PASS $name"; PASS=$((PASS+1)); else log "FAIL $name"; if [[ -s "$T/http-status" ]]; then cat "$T/http-status" | tee -a "$REPORT"; : > "$T/http-status"; fi; FAIL=$((FAIL+1)); fi; }
skip(){ log "SKIP $*"; SKIP=$((SKIP+1)); }
restore_token(){ ssh -T -o BatchMode=yes utr 'set -e; umask 077; B=/etc/persistent/utr-enhanced/v05; t=$(mktemp "$B/.restore80.XXXXXX"); cat > "$t"; chmod 600 "$t"; mv "$t" "$B/auth-token"' < "$T/original-token"; }
verifier_rejected(){
  local ver
  ver=$(ssh -T -o BatchMode=yes utr "cat '$B/auth-token'")
  [[ "$ver" =~ ^p2\$[0-9a-f]{32}\$[0-9a-f]{64}$ ]] || return 1
  printf 'header = "Authorization: Basic %s"\n' "$ver" > "$T/verifier"
  printf 'header = "X-UTR-Login: %s"\nheader = "X-UTR-Action: 1"\n' "$ver" > "$T/verifier-login"
  chmod 600 "$T/verifier" "$T/verifier-login"
  unset ver
  http 401 -H 'X-UTR-API: 1' -K "$T/verifier" "$URL/" && http 401 -X POST -K "$T/verifier-login" "$URL/login"
}
cleanup(){
 if (( RESTORE_TOKEN )); then
   if restore_token; then RESTORE_TOKEN=0; else log "WARNING: password restoration failed. Original token retained privately at $T/original-token. Do not save to flash."; return 1; fi
 fi
 if (( TEST_ALIAS )); then
   printf 'alias\n%s\n-\n' "$MAC" > "$T/alias-delete"
   if ! curl -H "X-UTR-API: 1" -sS --fail --max-time 20 --cacert "$T/cert" -K "$T/auth" -X POST -H 'X-UTR-Action: 1' --data-binary "@$T/alias-delete" "$URL/action/device30" >/dev/null; then log 'WARNING: temporary test alias could not be removed'; fi
 fi
 if (( OWN_DISPLAY )); then
   curl -H "X-UTR-API: 1" -sS --max-time 10 --cacert "$T/cert" -K "$T/auth" -X POST -H 'X-UTR-Action: 1' "$URL/action/screen40-stock" >/dev/null 2>&1 || true
   if (( SAVED_PLAYLIST )); then ssh -T utr 'umask 077; t=$(mktemp /etc/persistent/utr-enhanced/v05/.restore79.XXXXXX); cat > "$t" && mv "$t" /etc/persistent/utr-enhanced/v05/playlist79' < "$T/playlist" >/dev/null 2>&1 || log 'WARNING: could not restore prior playlist'; else ssh utr 'rm -f /etc/persistent/utr-enhanced/v05/playlist79' >/dev/null 2>&1 || log 'WARNING: could not remove temporary playlist'; fi
 fi
 rm -rf "$T"
}
trap cleanup EXIT
trap 'exit 130' INT TERM HUP
log 'UTR Enhanced 0.9 Beta 4 (not a published release) local integration test'
log "UTC $(date -u +%FT%TZ) | mode $MODE"
ssh -o BatchMode=yes utr 'test "$(id -u)" = 0' >/dev/null 2>&1 || { log 'FAIL passwordless root SSH'; exit 1; }
log 'PASS passwordless root SSH'; PASS=$((PASS+1))
fw=$(ssh utr 'cat /etc/version'); log "Firmware $fw"
scp -q -O "utr:$B/utr.crt" "$T/cert"
token=$(ssh utr "cat '$B/auth-token'")
printf '%s' "$token" > "$T/original-token"; chmod 600 "$T/original-token"
if [[ "$token" =~ ^[A-Za-z0-9+/]{40,100}={0,2}$ ]]; then bearer=$token
elif [[ "$token" =~ ^(s1|p2)\$[0-9a-f]{32}\$[0-9a-f]{64}$ ]]; then
  [[ -n ${UTR_ADMIN_PASSWORD:-} ]] || { log 'FAIL stored verifier is not a login credential; set UTR_ADMIN_PASSWORD'; exit 1; }
  bearer=$(printf 'admin:%s' "$UTR_ADMIN_PASSWORD" | base64 | tr -d '\n')
else log 'FAIL invalid auth token format'; exit 1; fi
[[ "$bearer" =~ ^[A-Za-z0-9+/]{40,100}={0,2}$ ]] || { log 'FAIL login credential is not a usable bearer'; exit 1; }
printf 'header = "Authorization: Basic %s"\n' "$bearer" > "$T/auth"
printf 'header = "X-UTR-Login: %s"\nheader = "X-UTR-Action: 1"\n' "$bearer" > "$T/login"
chmod 600 "$T/auth" "$T/login"
unset token bearer
C=(curl --silent --show-error --max-time 30 --cacert "$T/cert")
http(){ local expected=$1 code=000; shift; : > "$T/http-status"; code=$("${C[@]}" -o "$T/body" -D "$T/headers" -w '%{http_code}' "$@") || true; if [[ "$code" == "$expected" ]]; then return 0; fi; printf 'HTTP %s expected %s\n' "$code" "$expected" > "$T/http-status"; return 1; }
auth(){ http "$1" -H 'X-UTR-API: 1' -K "$T/auth" "${@:2}"; }
# A failed HTTPS prerequisite must not generate dozens of dependent failures.
ready=0
for ((attempt=1;attempt<=12;attempt++)); do
  if auth 200 "$URL/"; then ready=1; break; fi
  log "Waiting for certificate-verified authenticated HTTPS ($attempt/12)"
  sleep 3
done
if (( ! ready )); then
  log 'FAIL HTTPS prerequisite; dependent checks not run. Inspect connection errors above.'
  exit 1
fi
log 'PASS certificate and authenticated dashboard'; PASS=$((PASS+1))
result 'version marker' grep -q '0.9 Beta 4' "$T/body"
result 'unauthenticated dashboard redirected to login' http 303 "$URL/"
result 'login page available' http 200 "$URL/login"
result 'login form present' grep -q 'id="login90"' "$T/body"
result 'no Basic browser challenge' sh -c '! grep -qi ^WWW-Authenticate "$1"' sh "$T/headers"
result 'incorrect API password denied' http 401 -H 'X-UTR-API: 1' -u admin:incorrect "$URL/status"
result 'unauthenticated framebuffer denied' http 401 "$URL/screen40"
result 'unauthenticated status denied' http 401 "$URL/status"
result 'login without action header denied' http 401 -X POST "$URL/login"
result 'invalid login rejected' http 401 -X POST -H 'X-UTR-Action: 1' -H 'X-UTR-Login: invalid' "$URL/login"
result 'valid login accepted' http 204 -K "$T/login" -X POST -c "$T/cookie" "$URL/login"
# verifier_rejected calls http, which replaces $T/headers. Read the login cookie before that.
result 'cookie security attributes' grep -Eiq '^Set-Cookie: __Host-utr90=[0-9a-f]{64}; Max-Age=28800; Path=/; Secure; HttpOnly; SameSite=Strict' "$T/headers"
result 'stored verifier cannot authenticate' verifier_rejected
result 'credential and key modes 0600' ssh utr 'B=/etc/persistent/utr-enhanced/v05; for f in auth-token auth-secret utr.key; do m=$(stat -c %a "$B/$f"); [ "$m" = 600 ] || exit 1; done'
result 'local credential files are mode 0600' bash -c 'for f in "$1" "$2" "$3"; do m=$(stat -c %a "$f"); [ "$m" = 600 ] || exit 1; done' bash "$T/original-token" "$T/auth" "$T/login"
result 'session authenticates dashboard' http 200 -b "$T/cookie" "$URL/"
result 'session authenticates status' http 200 -b "$T/cookie" "$URL/status"
result 'session action requires CSRF header' http 404 -b "$T/cookie" -X POST "$URL/action/save"
result 'logout without CSRF header denied' http 404 -b "$T/cookie" -X POST "$URL/logout"
result 'session logout accepted' http 204 -b "$T/cookie" -X POST -H 'X-UTR-Action: 1' "$URL/logout"
result 'logged out cookie rejected' http 401 -b "$T/cookie" "$URL/status"

result 'status request' auth 200 "$URL/status"
for block in lcm30 queue30 lan50 vpnsite50 diag50 playlist79 tunnel80 alias80 guard93 lcdboot94; do result "status section $block" grep -q "^@@ $block" "$T/body"; done
result 'IPv4 management protection' grep -qx 'iptables=protected' "$T/body"
result 'IPv6 management protection' grep -qx 'ip6tables=protected' "$T/body"
result 'Teleport status section' grep -q '^@@ vpn$' "$T/body"
result 'tunnel status fields' grep -q '^address=' "$T/body"
result 'native LCD config request' auth 200 "$URL/lcm40"
result 'native LCD config schema' python3 -c 'import json,sys; x=json.load(open(sys.argv[1])); assert 1<=x["brightness"]<=100 and 20<=x["screen_timeout"]<=300 and x["theme"] in ["blue","aqua","green","pink","yellow","orange","purple"]' "$T/body"
result 'framebuffer request' auth 200 "$URL/screen40"
result 'framebuffer length 64800' test "$(wc -c < "$T/body")" -eq 64800
result 'framebuffer mode header' grep -Eiq '^X-UTR-Display: (stock|custom)' "$T/headers"
result 'action without CSRF header rejected' auth 404 -X POST "$URL/action/screen40-cycle"
for payload in $'9:6\n' $'A\n9:6\n' $'B:ZZZZZZ\n1:6\n' $'1:2\n' $'1:6\n1:6\n'; do result 'malformed playlist rejected' auth 400 -X POST -H 'X-UTR-Action: 1' --data-binary "$payload" "$URL/action/playlist40"; done
result 'invalid boot policy rejected' auth 400 -X POST -H 'X-UTR-Action: 1' --data-binary $'lcdboot94\n2\n' "$URL/action/device30"
result 'short password rejected' auth 400 -X POST -H 'X-UTR-Action: 1' --data-binary $'password\nshort\n' "$URL/action/device30"
result 'invalid client MAC rejected' auth 400 -X POST -H 'X-UTR-Action: 1' --data-binary $'alias\ninvalid\nTest\n' "$URL/action/device30"
result 'invalid client label rejected' auth 400 -X POST -H 'X-UTR-Action: 1' --data-binary $'alias\n02:00:00:00:00:01\nBad;Name\n' "$URL/action/device30"
result 'invalid display config rejected' auth 400 -X POST -H 'X-UTR-Action: 1' --data-binary $'invalid\ninvalid\n' "$URL/action/display30"
result 'invalid VPN profile rejected' auth 400 -X POST -H 'X-UTR-Action: 1' --data-binary $'!\n!\n' "$URL/action/profile30"
result 'invalid diagnostics rejected' auth 400 -X POST -H 'X-UTR-Action: 1' --data-binary $'diagnostic\n;\nexample.com\n' "$URL/action/bench30"
result 'unrecognized operation rejected' auth 400 -X POST -H 'X-UTR-Action: 1' "$URL/action/not-allowed"
result 'HTTPS bound to LAN address' ssh utr 'netstat -lnt | grep -q "192.168.29.1:8443"'
result 'backend bound to loopback' ssh utr 'netstat -lnt | grep -q "127.0.0.1:8080"'
result 'persistent application gzip intact' ssh utr "gzip -t '$B/utr-web.gz'"
result 'persistent shell syntax' ssh utr "for f in '$B'/status.sh '$B'/action.sh '$B'/health09.sh '$B'/display30.sh '$B'/tools30.sh; do sh -n \"\$f\" || exit 1; done"
# Verify actual saved flash image without changing it or disclosing its contents.
result 'persistent flash readback' ssh utr 'set -e; umask 077; V=$(mktemp -d /tmp/utr79-check.XXXXXX); trap '\''rm -rf "$V"'\'' EXIT; cfgmtd -r -f "$V/system.cfg" -p "$V/" >/dev/null 2>&1; for f in utr-web.gz utr-gateway-lan status.sh action.sh health09.sh display30.sh tools30.sh; do a=$(sha256sum "/etc/persistent/utr-enhanced/v05/$f" | cut -d" " -f1); b=$(sha256sum "$V/persistent/utr-enhanced/v05/$f" | cut -d" " -f1); [ "$a" = "$b" ] || exit 1; done'
mode_is(){ auth 200 "$URL/screen40" && grep -Eiq "^X-UTR-Display: $1" "$T/headers"; }
wait_mode(){ local m=$1; for _ in {1..10}; do mode_is "$m" && return 0; sleep 1; done; return 1; }
if [[ "$MODE" == --display ]]; then
 if mode_is stock; then
   if ssh utr "test -f '$B/playlist79'"; then ssh -T utr "cat '$B/playlist79'" > "$T/playlist"; SAVED_PLAYLIST=1; fi
   OWN_DISPLAY=1
   log 'Starting continuous LCD test (roughly 135 seconds); existing playlist will be restored; no flash write.'
   result 'continuous playlist accepted' auth 200 -X POST -H 'X-UTR-Action: 1' --data-binary $'A\nB:000000\n1:5\n2:5\n' "$URL/action/playlist40"
   result 'custom mode becomes active' wait_mode custom
   if mode_is custom; then cp "$T/body" "$T/frame1"; sleep 5; result 'second framebuffer capture' auth 200 "$URL/screen40"; if cmp -s "$T/frame1" "$T/body"; then log 'FAIL framebuffer changes across playlist interval'; FAIL=$((FAIL+1)); else log 'PASS framebuffer changes across playlist interval'; PASS=$((PASS+1)); fi; fi
   sleep 125
   result 'custom mode survives old 120-second limit' mode_is custom
   result 'restore stock accepted' auth 200 -X POST -H 'X-UTR-Action: 1' "$URL/action/screen40-stock"
   result 'stock mode restored' wait_mode stock
   result 'native processes present and not stopped' ssh utr 'for n in lcm-display ulcmd; do p=$(pidof "$n"); [ -n "$p" ] || exit 1; for i in $p; do grep -Eq "^State:[[:space:]]+[RSDI]" /proc/$i/status || exit 1; done; done'
   # Cleanup restores the original playlist, including absence of a playlist.
   cleanup; OWN_DISPLAY=0; trap - EXIT
 else skip 'display currently custom; restore stock first'; fi
else skip 'active display and recovery tests (run with --display)'; fi
if [[ "$MODE" == --controls ]]; then
 if (( FAIL )); then log 'FAIL baseline checks; refusing mutation tests'; exit 1; fi
 log 'Controlled client label and password rotation tests; no flash writes. Do not edit settings during this run.'
 MAC=$(python3 -c 'import secrets; print("02:"+":".join(f"{x:02x}" for x in secrets.token_bytes(5)))')
 # Reserve a random local MAC and never touch existing entries.
 if ssh utr "test -r '$B/aliases80' && grep -qi '^${MAC}[[:space:]]' '$B/aliases80'"; then skip 'test MAC collision'; else
   printf 'alias\n%s\nUTR Test Label\n' "$MAC" > "$T/alias-add"
   printf 'alias\n%s\n-\n' "$MAC" > "$T/alias-delete"
   TEST_ALIAS=1
   result 'create temporary client label' auth 200 -X POST -H 'X-UTR-Action: 1' --data-binary "@$T/alias-add" "$URL/action/device30"
   result 'client labels status refresh' auth 200 "$URL/status"
   result 'new client label appears in status' grep -Fq "$MAC"$'\tUTR Test Label' "$T/body"
   result 'remove temporary client label' auth 200 -X POST -H 'X-UTR-Action: 1' --data-binary "@$T/alias-delete" "$URL/action/device30"
   result 'client labels status refresh after removal' auth 200 "$URL/status"
   absent(){ ! grep -Fq "$MAC"$'\t' "$T/body"; }
   result 'client label removed from status' absent
   if absent; then TEST_ALIAS=0; fi
 fi
 if (( FAIL )); then log 'FAIL label checks; refusing password mutation'; exit 1; fi
 # New password and Basic token remain in private temp files, not shell arguments or report.
 python3 - "$T" <<'PYCODE'
import base64,secrets,sys,pathlib
p=pathlib.Path(sys.argv[1]); pw=secrets.token_hex(20); t=base64.b64encode(('admin:'+pw).encode()).decode()
(p/'password-body').write_text('password\n'+pw+'\n'); (p/'new-auth').write_text('header = "Authorization: Basic '+t+'"\n'); (p/'new-login').write_text('header = "X-UTR-Login: '+t+'"\nheader = "X-UTR-Action: 1"\n')
PYCODE
 chmod 600 "$T/password-body" "$T/new-auth" "$T/new-login"
 result 'session created before password mutation' http 204 -K "$T/login" -X POST -c "$T/cookie" "$URL/login"
 RESTORE_TOKEN=1
 result 'temporary web password accepted' auth 200 -X POST -H 'X-UTR-Action: 1' --data-binary "@$T/password-body" "$URL/action/device30"
 result 'new password authenticates' http 200 -H 'X-UTR-API: 1' -K "$T/new-auth" "$URL/"
 result 'rotated verifier cannot authenticate' verifier_rejected
 result 'old password rejected' auth 401 "$URL/"
 result 'old password cannot start a browser session' http 401 -X POST -K "$T/login" "$URL/login"
 result 'old browser session invalidated' http 401 -b "$T/cookie" "$URL/status"
 if restore_token; then RESTORE_TOKEN=0; log 'PASS original password restored over SSH'; PASS=$((PASS+1)); else log 'FAIL original password restoration'; FAIL=$((FAIL+1)); exit 1; fi
 result 'original password authenticates again' auth 200 "$URL/"
 result 'restored verifier cannot authenticate' verifier_rejected
 result 'temporary password rejected' http 401 -H 'X-UTR-API: 1' -K "$T/new-auth" "$URL/"
 result 'temporary password cannot start a browser session' http 401 -X POST -K "$T/new-login" "$URL/login"
else skip 'valid client label and password mutation tests (run with --controls)'; fi
skip 'native network changes, reboot, WAN ingress and crash injection require controlled tests' 
log "SUMMARY PASS=$PASS FAIL=$FAIL SKIP=$SKIP"
log "Report: $REPORT"
(( FAIL == 0 ))
