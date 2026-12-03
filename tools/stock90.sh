#!/usr/bin/env bash
# Experimental clean installation on a separate, stock UTR only.
set -Eeuo pipefail
# Requires Bash, OpenSSH, Python 3, curl and OpenSSL; no compiler.
TARGET=${UTR_TARGET:-utr}
[[ "$TARGET" =~ ^[a-zA-Z0-9_][a-zA-Z0-9_.@-]*$ ]] || { echo "Invalid SSH target" >&2; exit 2; }
for cmd in ssh scp python3 curl openssl gzip cmp; do command -v "$cmd" >/dev/null || { echo "Missing dependency: $cmd" >&2; exit 2; }; done
umask 077
ROOT=$(cd "$(dirname "$0")/.." && pwd)
. "$ROOT/tools/storage-budget.sh"
MODE=${1:-help}; B=/etc/persistent/utr-enhanced
r(){ ssh -T -o BatchMode=yes -o ConnectTimeout=5 "$TARGET" "$@"; }
S=$(mktemp -d); trap 'rm -rf "$S"' EXIT
fail(){ echo "$*" >&2; exit 1; }
preflight(){
 r 'set -e; test "$(id -u)" = 0; test "$(cat /etc/version)" = BZ.6.6.118; grep -Eq "^mtd10: 00100000 00010000 .cfg.$" /proc/mtd; ip -4 addr show dev br-lan | grep -q "192.168.29.1/24"; test -x /usr/etc/utr_api.sh; test -c /dev/fb0; command -v cmp >/dev/null; command -v gzip >/dev/null; command -v cfgmtd >/dev/null; command -v iptables >/dev/null; command -v nohup >/dev/null'
}
owned(){ r 'test -f /etc/persistent/utr-enhanced/stock90-owner && test "$(cat /etc/persistent/utr-enhanced/stock90-owner)" = utr-stock-candidate-1'; }
stock_display(){
 if r 'pidof utr40-render utr40-guard utr94-boot >/dev/null'; then
   owned || fail 'Custom display active on an unowned installation; refusing to modify it'
   r 'touch /tmp/utr94-boot-once; : > /tmp/utr40-display.stop'
 fi
 for ((i=0;i<30;i++)); do
   if r 'for n in lcm-display ulcmd; do p=$(pidof "$n"); [ -n "$p" ] || exit 1; for i in $p; do grep -Eq "^State:[[:space:]]+[RSDI]" /proc/$i/status || exit 1; done; done; ! pidof utr40-render utr40-guard utr94-boot >/dev/null'; then return 0; fi
   sleep 2
 done
 fail 'Native LCD recovery not verified'
}
stop_owned(){
 r 'set -e; B=/etc/persistent/utr-enhanced; test "$(cat "$B/stock90-owner")" = utr-stock-candidate-1; if [ -x "$B/service.sh" ]; then mv "$B/service.sh" "$B/service.sh.disabled"; fi; P=/var/run/utr-enhanced.pid; if [ -r "$P" ]; then p=$(cat "$P"); case "$p" in ""|*[!0-9]*) exit 1;; esac; if [ -r /proc/$p/cmdline ] && tr "\000" " " < /proc/$p/cmdline | grep -Fq /etc/persistent/utr-enhanced/service.sh; then kill "$p"; fi; fi; sleep 7; if grep -q UTR_RC3_GUARD_BEGIN "$B/v05/health09.sh"; then /bin/sh "$B/v05/health09.sh" --guard-remove; fi; killall utr-web utr-gateway-lan 2>/dev/null || true; rm -f "$P"; while iptables -C INPUT -p tcp --dport 8443 -j UTR_V05 2>/dev/null; do iptables -D INPUT -p tcp --dport 8443 -j UTR_V05; done; if iptables -L UTR_V05 -n >/dev/null 2>&1; then iptables -F UTR_V05; iptables -X UTR_V05; fi'
}
sizecheck(){
  local n
  n=$(r 'set -e; umask 077; T=$(mktemp /tmp/utr90-size.XXXXXX); trap '\''rm -f "$T"'\'' EXIT; tar -czf "$T" -C /etc persistent; n=$(wc -c < "$T"); c=$(wc -c < /tmp/system.cfg); rm -f "$T"; echo $((n+c))')
  storage_fits "$n" 'before flash was written'
}
verify_web(){
 scp -q -O "$TARGET:$B/v05/utr.crt" "$S/cert"
 local url=https://192.168.29.1:8443
 local opts=(--silent --show-error --max-time 30 --cacert "$S/cert")
 local ready=0 code
 for ((i=0;i<30;i++)); do
   if [[ $(curl "${opts[@]}" --connect-timeout 3 --max-time 5 -o /dev/null -w '%{http_code}' "$url/" 2>/dev/null) == 303 ]]; then ready=1; break; fi
   sleep 2
 done
 ((ready)) || fail "Certificate-verified HTTPS did not become ready"
 # auth-token is a p2$ verifier after the gateway reads a legacy bearer.
 # It is not a Basic credential. The dashboard page is fetched on the router
 # from 127.0.0.1:8080 with X-UTR-Auth. auth-secret is not copied here and is
 # not sent to the LAN listener.
 code=$(r 'set -euo pipefail
umask 077
B=/etc/persistent/utr-enhanced/v05
cat "$B/auth-secret" | grep -Eq "^[0-9a-f]{40,100}$"
cfg=$(mktemp /tmp/utr90-loop.XXXXXX)
printf "header = \"X-UTR-Auth: " > "$cfg"
cat "$B/auth-secret" >> "$cfg"
printf "\"\n" >> "$cfg"
chmod 600 "$cfg"
code=$(curl --silent --show-error --max-time 30 -K "$cfg" -o /tmp/utr90-page -w "%{http_code}" http://127.0.0.1:8080/)
rm -f "$cfg"
printf "%s\n" "$code"
test "$code" = 200
') || fail 'Loopback dashboard authentication failed'
 [[ "$code" == 200 ]] || fail 'Loopback dashboard authentication failed'
 scp -q -O "$TARGET:/tmp/utr90-page" "$S/page"
 r 'rm -f /tmp/utr90-page'
 grep -q '0.9 Beta 2' "$S/page"
 r 'netstat -lnt | grep -q "192.168.29.1:8443" && netstat -lnt | grep -q "127.0.0.1:8080"'
 echo 'PASS certificate-verified HTTPS, loopback dashboard, and listener bindings'
}
case "$MODE" in
 check) preflight; r 'test ! -e /etc/persistent/utr-enhanced && ! iptables -L UTR_V05 -n >/dev/null 2>&1 && ! iptables -L UTR_RC3 -n >/dev/null 2>&1 && ! ip6tables -L UTR_RC3 -n >/dev/null 2>&1 && ! netstat -lnt | grep -Eq ":(8443|8080)[[:space:]]" && ! grep -Fq /etc/persistent/utr-enhanced /tmp/system.cfg && { [ ! -f /etc/persistent/profile ] || ! grep -Fq /etc/persistent/utr-enhanced /etc/persistent/profile; }'; echo 'PASS stock preflight';;
 trial)
  preflight; stock_display
  [[ $# == 3 && $3 == --confirm-stock ]] || fail 'Usage: stock90.sh trial RUNTIME_DIRECTORY --confirm-stock'
  "$0" check
  D=$(python3 -c 'import pathlib,sys; print(pathlib.Path(sys.argv[1]).resolve(strict=True))' "$2"); [[ -d "$D/v05" ]] || fail 'Missing runtime bundle'
  # Exactly the allowlisted files; no tar extraction from untrusted archive.
  files=(utr-web.gz utr-gateway-lan status.sh action.sh apply.sh health09.sh scan11.sh recovery11.sh connect20.sh scan20.sh display30.sh tools30.sh)
  mkdir "$S/v05"
  for f in "${files[@]}"; do [[ -f "$D/v05/$f" && ! -L "$D/v05/$f" ]] || fail "Missing $f"; cp "$D/v05/$f" "$S/v05/"; done
  [[ -f "$D/v05/lcd-recover40.sh" && ! -L "$D/v05/lcd-recover40.sh" ]] || fail 'Missing lcd-recover40.sh'
  cp "$D/v05/lcd-recover40.sh" "$S/v05/"
  [[ -f "$D/service.sh" && ! -L "$D/service.sh" ]] || fail 'Missing service'; cp "$D/service.sh" "$S/"
  # Compare against manifest without executing arbitrary manifest paths.
  (cd "$S" && python3 "$ROOT/tools/runtime-manifest.py") > "$S/calculated"
  cmp -s "$S/calculated" "$D/SHA256SUMS" || fail 'Manifest mismatch'
  gzip -t "$S/v05/utr-web.gz"; for f in "$S/service.sh" "$S/v05/"*.sh; do sh -n "$f"; done
  # Preserve current radio and GRO state; never copy developer settings.
  r 'set -e; for pair in "ath0 hide24" "ath1 hide5"; do set -- $pair; v=$(iwpriv "$1" get_hide_ssid | sed -n "s/.*get_hide_ssid:[[:space:]]*\([01]\).*/\1/p"); case "$v" in 0|1) echo "$2=$v";; *) exit 1;; esac; done; for pair in "eth0 gro0" "eth1 gro1"; do set -- $pair; v=$(ethtool -k "$1" | awk '\''$1=="generic-receive-offload:" {print $2}'\''); case "$v" in on) echo "$2=1";; off) echo "$2=0";; *) exit 1;; esac; done; echo recovery=0' > "$S/v05/settings"
  openssl rand -hex 24 > "$S/password"
  printf 'admin:%s' "$(cat "$S/password")" | openssl base64 -A > "$S/v05/auth-token"
  openssl req -x509 -newkey rsa:2048 -nodes -days 365 -subj '/CN=UTR Enhanced Local' -addext 'subjectAltName=IP:192.168.29.1' -keyout "$S/v05/utr.key" -out "$S/v05/utr.crt" >/dev/null 2>&1
  printf 'utr-stock-candidate-1\n' > "$S/stock90-owner"
  OUT="$HOME/utr-private-backups/stock90-$(date +%Y%m%d-%H%M%S)-$$"; mkdir -p "$OUT"; chmod 700 "$OUT"
  r 'cat /tmp/system.cfg' > "$OUT/system.cfg"; r 'tar -czf - -C /etc persistent' > "$OUT/persistent.tar.gz"; gzip -t "$OUT/persistent.tar.gz"
  cp "$S/password" "$OUT/admin-password"; cp "$S/v05/utr.crt" "$OUT/utr.crt"
  # Stage directly into a new, exclusively owned directory. No flash write in trial.
  r 'umask 077; mkdir /etc/persistent/utr-enhanced; printf "utr-stock-candidate-1\n" > /etc/persistent/utr-enhanced/stock90-owner; mkdir /etc/persistent/utr-enhanced/v05'
  trap 'echo "Trial failed. Do not save or reboot until checking the private backup and running stock90.sh remove --confirm-remove if the owned directory exists." >&2' ERR
  scp -q -O "$S/stock90-owner" "$S/service.sh" "$TARGET:$B/"
  scp -q -O "$S/v05/"* "$TARGET:$B/v05/"
  r 'set -e; B=/etc/persistent/utr-enhanced; chmod 700 "$B" "$B/v05" "$B/service.sh" "$B/v05/"*.sh "$B/v05/utr-gateway-lan"; chmod 600 "$B/v05/auth-token" "$B/v05/utr.key"; cp "$B/service.sh" "$B/v05/service.sh"'
  sizecheck
  r 'nohup /etc/persistent/utr-enhanced/service.sh >/tmp/utr-enhanced.log 2>&1 </dev/null &'
  ready=0; for ((i=0;i<45;i++)); do
    if r 'netstat -lnt | grep -q "192.168.29.1:8443" && netstat -lnt | grep -q "127.0.0.1:8080"'; then ready=1; break; fi
    sleep 2
  done
  ((ready)) || fail 'Application listeners did not start'
  if grep -q UTR_RC3_GUARD_BEGIN "$S/v05/health09.sh"; then r "/bin/sh $B/v05/health09.sh --guard-only && /bin/sh $B/v05/health09.sh --guard-check"; fi; verify_web
  echo "Trial running; password and private backup: $OUT"; echo 'Do not click Save settings to flash during trial. Commit or discard using this tool. Reboot normally discards trial unless another native operation saves flash.';;
 commit)
  [[ ${2:-} == --confirm-flash ]] || fail 'Usage: stock90.sh commit --confirm-flash'
  preflight; owned; stock_display; verify_web
  r 'test ! -e /etc/persistent/utr-enhanced/stock90-cron && test ! -e /tmp/utr90-removed'
  r 'cat /tmp/system.cfg' > "$S/before"
  old=$(python3 "$ROOT/tools/stock-config90.py" add "$S/before" "$S/after")
  # Only commit if native configuration is unchanged since snapshot.
  scp -q -O "$S/before" "$TARGET":/tmp/utr90-before.cfg
  scp -q -O "$S/after" "$TARGET":/tmp/utr90-after.cfg
  printf '%s\n' "$old" | r 'umask 077; cat > /etc/persistent/utr-enhanced/stock90-cron'
  sizecheck
  r 'set -e; cmp -s /tmp/system.cfg /tmp/utr90-before.cfg; cp /tmp/utr90-after.cfg /tmp/system.cfg; if ! cfgmtd -f /tmp/system.cfg -w -p /etc/; then cp /tmp/utr90-before.cfg /tmp/system.cfg; exit 1; fi; rm -f /tmp/utr90-before.cfg /tmp/utr90-after.cfg'
  r 'set -e; umask 077; V=$(mktemp -d /tmp/utr90-verify.XXXXXX); trap '\''rm -rf "$V"'\'' EXIT; cfgmtd -r -f "$V/system.cfg" -p "$V/" >/dev/null; grep -Fx "cron.1.job.1.cmd=/etc/persistent/utr-enhanced/service.sh" "$V/system.cfg"; for f in service.sh stock90-owner stock90-cron v05/utr-web.gz v05/utr-gateway-lan v05/lcd-recover40.sh v05/auth-token v05/auth-secret v05/utr.key; do cmp -s "/etc/persistent/utr-enhanced/$f" "$V/persistent/utr-enhanced/$f"; done'
  echo 'PASS flash readback. Reboot validation still required.';;
 remove)
  [[ ${2:-} == --confirm-remove ]] || fail 'Usage: stock90.sh remove --confirm-remove'
  preflight; owned; stock_display
  r 'test ! -e /tmp/utr90-removed'
  # Refuse legacy installs and unrelated cron modifications.
  if r 'test -f /etc/persistent/utr-enhanced/stock90-cron'; then
    old=$(r 'cat /etc/persistent/utr-enhanced/stock90-cron'); r 'cat /tmp/system.cfg' > "$S/before"
    python3 "$ROOT/tools/stock-config90.py" remove "$S/before" "$S/after" "$old"
    scp -q -O "$S/before" "$TARGET":/tmp/utr90-before.cfg; scp -q -O "$S/after" "$TARGET":/tmp/utr90-after.cfg
    r 'cmp -s /tmp/system.cfg /tmp/utr90-before.cfg'
    stop_owned
    r 'set -e; cmp -s /tmp/system.cfg /tmp/utr90-before.cfg; cp /tmp/utr90-after.cfg /tmp/system.cfg; mv /etc/persistent/utr-enhanced /tmp/utr90-removed; if ! cfgmtd -f /tmp/system.cfg -w -p /etc/; then mv /tmp/utr90-removed /etc/persistent/utr-enhanced; mv /etc/persistent/utr-enhanced/service.sh.disabled /etc/persistent/utr-enhanced/service.sh; cp /tmp/utr90-before.cfg /tmp/system.cfg; exit 1; fi; rm -f /tmp/utr90-before.cfg /tmp/utr90-after.cfg'
    r 'set -e; umask 077; V=$(mktemp -d /tmp/utr90-verify.XXXXXX); trap '\''rm -rf "$V"'\'' EXIT; cfgmtd -r -f "$V/system.cfg" -p "$V/" >/dev/null; test ! -e "$V/persistent/utr-enhanced"; ! grep -Fq "/etc/persistent/utr-enhanced/service.sh" "$V/system.cfg"'
  else
    # A native operation may have persisted the trial. Detect this before removing it.
    saved=$(r 'set -e; umask 077; V=$(mktemp -d /tmp/utr90-verify.XXXXXX); trap '\''rm -rf "$V"'\'' EXIT; cfgmtd -r -f "$V/system.cfg" -p "$V/" >/dev/null; if [ -e "$V/persistent/utr-enhanced" ]; then test "$(cat "$V/persistent/utr-enhanced/stock90-owner")" = utr-stock-candidate-1; if grep -Fq "/etc/persistent/utr-enhanced/service.sh" "$V/system.cfg"; then exit 1; fi; echo yes; else echo no; fi')
    [[ "$saved" == yes || "$saved" == no ]] || fail 'Unrecognized flash readback'
    stop_owned; r 'test ! -e /tmp/utr90-removed; mv /etc/persistent/utr-enhanced /tmp/utr90-removed'
    if [[ "$saved" == yes ]]; then
      r 'set -e; if ! cfgmtd -f /tmp/system.cfg -w -p /etc/; then mv /tmp/utr90-removed /etc/persistent/utr-enhanced; exit 1; fi; umask 077; V=$(mktemp -d /tmp/utr90-verify.XXXXXX); trap '\''rm -rf "$V"'\'' EXIT; cfgmtd -r -f "$V/system.cfg" -p "$V/" >/dev/null; test ! -e "$V/persistent/utr-enhanced"'
    fi
    echo 'Trial removed; flash readback checked.' 
  fi
  r '! netstat -lnt | grep -Eq ":(8443|8080)[[:space:]]"'; echo 'PASS listeners removed. Native configuration changes explicitly made during usage are not reverted. Reboot to reset runtime driver settings.';;
 *) echo 'Usage: stock90.sh check | trial RUNTIME_DIRECTORY --confirm-stock | commit --confirm-flash | remove --confirm-remove'; exit 2;;
esac
