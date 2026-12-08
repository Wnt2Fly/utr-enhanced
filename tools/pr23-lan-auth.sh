#!/usr/bin/env bash
# Remaining PR 23 HMAC checks from Office WSL.
#
# A bare invocation refuses to run. --preflight only reads provenance and the
# router baseline. --run swaps one gateway, runs the authentication checks
# that checkpoint 3.4 did not reach, and restores the main gateway on the way
# out. Neither mode is a hardware result by itself.
#
# HTTPS stays on this machine. The script does not call cfgmtd, reboot, or an
# installer, and it does not edit firewall rules. It does replace
# utr-gateway-lan for the run and it does stage auth-token during the two
# token checks. The exit trap puts both back.
#
# The stored password and the stored verifier are never printed. set +x is
# the first command so an outer trace cannot continue through them.
set +x
set -euo pipefail
umask 077

CONNECT_TIMEOUT=5
MAX_TIME=25
MAIN=551682b6412854482f50fae5c162ece73a701fa5eb0860bbd98fcb4d190b2c60
PR23=f2c8b3756d347754efc53c7cf3086d577fae0eaafa36721ec9563090db607d26
SERVICE=1be2827595c85996d412e8fffee522d953acdd86352d1c296c4f4266630f969a
APPLY=b75a222fcd95227e1e6583ce0cb235382c3f30a2a8c5e2a11af70f4657210603
WEB=a30ac551409e8c3a20066eaa2c53e5aef164acbc5858813dae3924ac8aa7fd57
ORIG_GW=30ade31e56c932e3b017366e824947707837a97bddbb45fe5066d564f6b4f235
ORIG_WEB=bd41bb3e57c9c8f08489f4c97a4ea1dba4b2a0e65f9b9bb804c8e673f406803a
TAR_HASH=631fd8190a659a3f0f938e84b6cc63dbb121fcc6d9f813e4e336b325c21afddc
COMMIT=20cca615b980296e1fcdae9a10288608d25335ff
PLAIN='ZZabcdefghijklmnopqrstuvwxyzABCDEFGHIJKLMNOPQRSTUVWXYZ'

ROOT=${HOME}/utr-hw
PR23_DIR=$ROOT/pr23
BACKUP=$ROOT/existing
SRC=$PR23_DIR/utr-enhanced-candidate/runtime/v05/utr-gateway-lan
MAIN_GW=$ROOT/main/utr-enhanced-candidate/runtime/v05/utr-gateway-lan
CFG=$BACKUP/.curl-cfg
TOK=$BACKUP/.tok
EXTRACT=
MODE=
out=
CODE=
TESTS_STARTED=0
SWAP_ATTEMPTED=0
declare -A passed=()
AUTH_REQUIRED=(
  basic_token
  login_token
  migrate
  migrated_shape
  migrated_basic
  basic_after_migrate
  malformed_basic
  malformed_unchanged
  basic_final
)

fail() {
  printf 'FAIL: %s\n' "$1" >&2
  exit 1
}

pass() {
  printf 'PASS %s\n' "$1"
}

mark() {
  passed[$1]=1
  pass "$1"
}

sha256_file() {
  sha256sum "$1" | awk 'NR==1 { print $1 }'
}

need_line() {
  local needle=$1
  printf '%s\n' "$out" | grep -Fqx -- "$needle"
}

need_fake_tool() {
  local tool path
  tool=$1
  path=$(command -v "$tool") || fail "host test $tool"
  case "$path" in
    /tmp/*) ;;
    *) fail "host test $tool" ;;
  esac
}

apply_host_test_overrides() {
  local resolved
  case "${UTR_PR23_HOST_TEST:-}" in
    1) ;;
    *) return 0 ;;
  esac
  case "$ROOT" in
    *..*) fail "host test path" ;;
  esac
  [ -d "$ROOT" ] || fail "host test path"
  resolved=$(cd "$ROOT" && pwd -P) || fail "host test path"
  case "$resolved" in
    /tmp/*) ;;
    *) fail "host test path" ;;
  esac
  need_fake_tool ssh
  need_fake_tool scp
  need_fake_tool curl
  need_fake_tool gh
  MAIN=${UTR_PR23_MAIN_HASH:?}
  PR23=${UTR_PR23_PR23_HASH:?}
  SERVICE=${UTR_PR23_SERVICE_HASH:?}
  APPLY=${UTR_PR23_APPLY_HASH:?}
  WEB=${UTR_PR23_WEB_HASH:?}
  ORIG_GW=${UTR_PR23_ORIG_GW_HASH:?}
  ORIG_WEB=${UTR_PR23_ORIG_WEB_HASH:?}
  TAR_HASH=${UTR_PR23_TAR_HASH:?}
  COMMIT=${UTR_PR23_COMMIT:?}
}

run_ssh() {
  local op
  op=$1
  ssh -o BatchMode=yes -o LogLevel=ERROR utr sh -s -- \
    "$MAIN" "$PR23" "$SERVICE" "$APPLY" "$WEB" "$ORIG_GW" "$ORIG_WEB" - "$op" <<'REMOTE'
set -e
MAIN=$1
PR23=$2
SERVICE=$3
APPLY=$4
WEB=$5
ORIG_GW=$6
ORIG_WEB=$7
R=$8
op=$9
if [ "$R" = - ]; then
  R=
fi
B=$R/etc/persistent/utr-enhanced/v05
TOP=$R/etc/persistent/utr-enhanced
stage=

rm_stage() {
  if [ -n "$stage" ]; then
    rm -f "$stage"
    stage=
  fi
}
trap rm_stage EXIT

sum_of() {
  _sum=$(sha256sum "$1") || return 1
  printf '%s\n' "${_sum%% *}"
}

require_sum() {
  _got=$(sum_of "$1") || exit 1
  if [ "$_got" != "$2" ]; then
    echo "FAIL: hash" >&2
    exit 1
  fi
}

token_shape() {
  _f=$B/auth-token
  _mode=$(ls -l "$_f" | awk '{print $1}')
  _bytes=$(wc -c < "$_f" | tr -d ' ')
  _flat=$(tr -d '\n' < "$_f" | wc -c | tr -d ' ')
  _prefix=$(dd if="$_f" bs=1 count=3 2>/dev/null)
  [ "$_mode" = "-rw-------" ]
  [ "$_bytes" = 100 ]
  [ "$_flat" = 100 ]
  [ "$_prefix" = 'p2$' ]
}

wait_listener() {
  _ok=0
  _i=0
  while [ "$_i" -lt 15 ]; do
    if netstat -lnt 2>/dev/null | grep -q '192.168.29.1:8443' && pidof utr-gateway-lan >/dev/null; then
      _ok=1
      break
    fi
    _i=$((_i + 1))
    sleep 1
  done
  [ "$_ok" = 1 ]
}

write_token() {
  cp -a "$B/auth-token" "$R/tmp/utr-hw-token-backup"
  chmod 600 "$R/tmp/utr-hw-token-backup"
  stage=$(mktemp "$B/auth-token.stage.XXXXXX")
  printf '%s' "$1" > "$stage"
  chmod 600 "$stage"
  mv -f "$stage" "$B/auth-token"
  stage=
}

restore_token() {
  stage=$(mktemp "$B/auth-token.stage.XXXXXX")
  cp -a "$R/tmp/utr-hw-token-backup" "$stage"
  chmod 600 "$stage"
  mv -f "$stage" "$B/auth-token"
  stage=
  cmp -s "$R/tmp/utr-hw-token-backup" "$B/auth-token"
  _bytes=$(wc -c < "$B/auth-token" | tr -d ' ')
  _prefix=$(dd if="$B/auth-token" bs=1 count=3 2>/dev/null)
  [ "$_bytes" = 100 ]
  [ "$_prefix" = 'p2$' ]
  rm -f "$R/tmp/utr-hw-token-backup"
  echo "token_restored bytes=$_bytes prefix=$_prefix"
}

stage_gateway() {
  _src=$1
  _expect=$2
  stage=$(mktemp "$B/utr-gateway-lan.stage.XXXXXX")
  cp "$_src" "$stage"
  chmod 700 "$stage"
  _got=$(sum_of "$stage") || {
    rm_stage
    exit 1
  }
  if [ "$_got" != "$_expect" ]; then
    rm_stage
    echo stage-rejected
    exit 1
  fi
  mv -f "$stage" "$B/utr-gateway-lan"
  stage=
  killall utr-gateway-lan || true
  wait_listener
  require_sum "$B/utr-gateway-lan" "$_expect"
  pidof utr-gateway-lan >/dev/null
  netstat -lnt | grep -q '192.168.29.1:8443'
  netstat -lnt | grep -q '127.0.0.1:8080'
}

baseline_files() {
  require_sum "$B/utr-gateway-lan" "$MAIN"
  require_sum "$B/utr-web.gz" "$WEB"
  require_sum "$TOP/service.sh" "$SERVICE"
  require_sum "$B/service.sh" "$SERVICE"
  require_sum "$B/apply.sh" "$APPLY"
  require_sum "$R/tmp/utr-hw-orig-gateway" "$ORIG_GW"
  require_sum "$R/tmp/utr-hw-orig-web.gz" "$ORIG_WEB"
  require_sum "$R/tmp/utr-gw-main" "$MAIN"
  grep -q BZ.6.6.118 "$R/etc/version"
  token_shape
  netstat -lnt | grep -q '192.168.29.1:8443'
  netstat -lnt | grep -q '127.0.0.1:8080'
  iptables -L UTR_RC3 -n >/dev/null
  ip6tables -L UTR_RC3 -n >/dev/null
}

case "$op" in
  baseline)
    baseline_files
    echo baseline_ok
    ;;
  snapshot)
    cp -a "$R/etc/dropbear/authorized_keys" "$R/tmp/utr-hw-keys-runtime.new"
    cp -a "$R/etc/persistent/.ssh/authorized_keys" "$R/tmp/utr-hw-keys-persistent.new"
    chmod 600 "$R/tmp/utr-hw-keys-runtime.new" "$R/tmp/utr-hw-keys-persistent.new"
    sha256sum "$B/settings" > "$R/tmp/utr-hw-settings-sum.new"
    mv -f "$R/tmp/utr-hw-keys-runtime.new" "$R/tmp/utr-hw-keys-runtime"
    mv -f "$R/tmp/utr-hw-keys-persistent.new" "$R/tmp/utr-hw-keys-persistent"
    mv -f "$R/tmp/utr-hw-settings-sum.new" "$R/tmp/utr-hw-settings-sum"
    echo snapshots_ok
    ;;
  swap)
    baseline_files
    stage_gateway "$R/tmp/utr-gw-pr23" "$PR23"
    echo gateway_swapped
    ;;
  migrate)
    write_token 'ZZabcdefghijklmnopqrstuvwxyzABCDEFGHIJKLMNOPQRSTUVWXYZ'
    _bytes=$(wc -c < "$B/auth-token" | tr -d ' ')
    _prefix=$(dd if="$B/auth-token" bs=1 count=3 2>/dev/null)
    [ "$_bytes" = 54 ]
    [ "$_prefix" = ZZa ]
    echo "plaintext bytes=$_bytes prefix=$_prefix"
    ;;
  migrated)
    _mode=$(ls -l "$B/auth-token" | awk '{print $1}')
    _bytes=$(wc -c < "$B/auth-token" | tr -d ' ')
    _prefix=$(dd if="$B/auth-token" bs=1 count=3 2>/dev/null)
    if cmp -s "$B/auth-token" "$R/tmp/utr-hw-token-backup"; then
      _same=yes
    else
      _same=no
    fi
    [ "$_mode" = "-rw-------" ]
    [ "$_bytes" = 100 ]
    [ "$_prefix" = 'p2$' ]
    [ "$_same" = no ]
    echo "migrated mode=$_mode bytes=$_bytes prefix=$_prefix same_as_backup=$_same"
    ;;
  restoretok)
    restore_token
    ;;
  malform)
    write_token 'p2$not-a-valid-hash-line-but-long-enough-to-pass-length'
    sha256sum "$B/auth-token" > "$R/tmp/utr-hw-malformed-sum"
    _prefix=$(dd if="$B/auth-token" bs=1 count=3 2>/dev/null)
    [ "$_prefix" = 'p2$' ]
    echo "malformed prefix=$_prefix"
    ;;
  malform2)
    sha256sum "$B/auth-token" > "$R/tmp/utr-hw-malformed-now"
    cmp -s "$R/tmp/utr-hw-malformed-now" "$R/tmp/utr-hw-malformed-sum"
    echo token_unchanged:yes
    restore_token
    rm -f "$R/tmp/utr-hw-malformed-sum" "$R/tmp/utr-hw-malformed-now"
    ;;
  restore)
    if [ -f "$R/tmp/utr-hw-token-backup" ]; then
      restore_token
    fi
    stage_gateway "$R/tmp/utr-gw-main" "$MAIN"
    echo "gateway_pid:$(pidof utr-gateway-lan)"
    echo gateway_restored
    require_sum "$TOP/service.sh" "$SERVICE"
    require_sum "$B/service.sh" "$SERVICE"
    require_sum "$B/apply.sh" "$APPLY"
    require_sum "$B/utr-web.gz" "$WEB"
    cmp -s "$R/tmp/utr-hw-keys-runtime" "$R/etc/dropbear/authorized_keys"
    cmp -s "$R/tmp/utr-hw-keys-persistent" "$R/etc/persistent/.ssh/authorized_keys"
    rm -f "$R/tmp/utr-hw-keys-runtime" "$R/tmp/utr-hw-keys-persistent" "$R/tmp/utr-gw-pr23"
    echo keys_unchanged:yes
    sha256sum "$B/settings" > "$R/tmp/utr-hw-settings-now"
    cmp -s "$R/tmp/utr-hw-settings-now" "$R/tmp/utr-hw-settings-sum"
    rm -f "$R/tmp/utr-hw-settings-now" "$R/tmp/utr-hw-settings-sum"
    echo settings_unchanged:yes
    iptables -L UTR_RC3 -n >/dev/null
    echo v4-guard-present
    ip6tables -L UTR_RC3 -n >/dev/null
    echo v6-guard-present
    ;;
  *)
    echo "FAIL: remote op" >&2
    exit 1
    ;;
esac
REMOTE
}

restore_all() {
  local out
  if ! out=$(run_ssh restore); then
    printf '%s\n' "$out"
    printf 'FAIL: restore\n' >&2
    return 1
  fi
  printf '%s\n' "$out"
  need_line 'gateway_restored' || return 1
  need_line 'keys_unchanged:yes' || return 1
  need_line 'settings_unchanged:yes' || return 1
  need_line 'v4-guard-present' || return 1
  need_line 'v6-guard-present' || return 1
  printf '%s\n' "$out" | grep -q '^gateway_pid:[0-9]' || return 1
  passed[restore]=1
  pass restore
}

on_exit() {
  local status=$?
  local name
  trap - EXIT INT TERM
  rm -f "$CFG" "$TOK"
  if [ -n "${EXTRACT:-}" ]; then
    rm -rf "$EXTRACT"
    EXTRACT=
  fi
  if [ "$SWAP_ATTEMPTED" = 1 ]; then
    restore_all || status=1
  fi
  if [ "$TESTS_STARTED" = 1 ]; then
    for name in "${AUTH_REQUIRED[@]}"; do
      if [ "${passed[$name]:-0}" != 1 ]; then
        printf 'FAIL: skipped %s\n' "$name" >&2
        status=1
      fi
    done
    if [ "$SWAP_ATTEMPTED" = 1 ] && [ "${passed[restore]:-0}" != 1 ]; then
      printf 'FAIL: skipped restore\n' >&2
      status=1
    fi
  fi
  if [ "$MODE" = run ] && [ "$status" -eq 0 ]; then
    printf '%s\n' 'PASS pr23_lan_auth'
  elif [ "$MODE" = run ] && [ "$status" -ne 0 ]; then
    printf '%s\n' 'FAIL: pr23 lan auth' >&2
  fi
  exit "$status"
}

check_member() {
  case "$1" in
    utr-enhanced-candidate/*) ;;
    *) fail "tar member" ;;
  esac
  case "$1" in
    *..*) fail "tar member" ;;
  esac
}

prove_archive() {
  local tar_file listed actual members name count loose extracted
  tar_file=$PR23_DIR/utr-enhanced-candidate.tar.gz
  [ -f "$tar_file" ] || fail "tar missing"
  [ -f "$PR23_DIR/SHA256SUMS" ] || fail "SHA256SUMS missing"
  [ -f "$SRC" ] || fail "pr23 gateway missing"
  [ -f "$MAIN_GW" ] || fail "main gateway missing"
  listed=$(awk '$2=="utr-enhanced-candidate.tar.gz" { print $1; exit }' "$PR23_DIR/SHA256SUMS")
  [ "$listed" = "$TAR_HASH" ] || fail "checksum list"
  actual=$(sha256_file "$tar_file") || fail "tar hash"
  [ "$actual" = "$TAR_HASH" ] || fail "tar hash"
  (
    cd "$PR23_DIR"
    sha256sum -c SHA256SUMS >/dev/null
  ) || fail "checksum"
  (
    cd "$PR23_DIR"
    gh attestation verify utr-enhanced-candidate.tar.gz --repo Wnt2Fly/utr-enhanced >/dev/null
    gh attestation verify SHA256SUMS --repo Wnt2Fly/utr-enhanced >/dev/null
  ) || fail "attestation"
  members=$(tar -tzf "$tar_file") || fail "tar list"
  while IFS= read -r name; do
    [ -n "$name" ] || continue
    check_member "$name"
  done <<EOF
$members
EOF
  EXTRACT=$(mktemp -d "${TMPDIR:-/tmp}/pr23-lan-auth.XXXXXX")
  tar -xzf "$tar_file" -C "$EXTRACT"
  loose=$PR23_DIR/utr-enhanced-candidate
  extracted=$EXTRACT/utr-enhanced-candidate
  [ -f "$extracted/CANDIDATE.txt" ] || fail "candidate record"
  [ -f "$loose/CANDIDATE.txt" ] || fail "candidate record"
  grep -Fxq "commit: $COMMIT" "$extracted/CANDIDATE.txt" || fail "candidate commit"
  grep -Fxq "commit: $COMMIT" "$loose/CANDIDATE.txt" || fail "candidate commit"
  [ -f "$extracted/runtime/SHA256SUMS" ] || fail "runtime manifest"
  count=$(grep -cve '^$' "$extracted/runtime/SHA256SUMS" || true)
  [ "$count" = 14 ] || fail "runtime manifest"
  (
    cd "$extracted/runtime"
    sha256sum -c SHA256SUMS >/dev/null
  ) || fail "runtime manifest"
  [ -f "$extracted/runtime/v05/utr-gateway-lan" ] || fail "extracted gateway"
  [ ! -L "$extracted/runtime/v05/utr-gateway-lan" ] || fail "extracted gateway"
  cmp -s "$extracted/runtime/v05/utr-gateway-lan" "$SRC" || fail "gateway copy"
  actual=$(sha256_file "$SRC") || fail "pr23 gateway hash"
  [ "$actual" = "$PR23" ] || fail "pr23 gateway hash"
  actual=$(sha256_file "$extracted/runtime/v05/utr-web.gz") || fail "archive web hash"
  [ "$actual" = "$WEB" ] || fail "archive web hash"
  actual=$(sha256_file "$extracted/runtime/service.sh") || fail "archive service hash"
  [ "$actual" = "$SERVICE" ] || fail "archive service hash"
  actual=$(sha256_file "$extracted/runtime/v05/apply.sh") || fail "archive apply hash"
  [ "$actual" = "$APPLY" ] || fail "archive apply hash"
  actual=$(sha256_file "$MAIN_GW") || fail "main gateway hash"
  [ "$actual" = "$MAIN" ] || fail "main gateway hash"
  rm -rf "$EXTRACT"
  EXTRACT=
  pass provenance
}

local_secrets() {
  local mode
  [ -s "$BACKUP/admin-password" ] || fail "password file missing or empty"
  mode=$(stat -c %a "$BACKUP/admin-password") || fail "password file mode"
  [ "$mode" = 600 ] || fail "password file mode"
  [ -s "$BACKUP/utr.crt" ] || fail "certificate missing"
}

expect_remote() {
  local op needle
  op=$1
  needle=$2
  if ! out=$(run_ssh "$op"); then
    printf '%s\n' "$out"
    fail "$op"
  fi
  printf '%s\n' "$out"
  if ! need_line "$needle"; then
    fail "$op output"
  fi
}

write_cfg() {
  rm -f "$CFG"
  umask 077
  : > "$CFG"
  chmod 600 "$CFG"
}

basic_cfg() {
  write_cfg
  {
    printf 'user = "admin:'
    tr -d '\n' < "$BACKUP/admin-password"
    printf '"\nheader = "X-UTR-API: 1"\n'
  } > "$CFG"
}

login_cfg() {
  local value
  value=$1
  write_cfg
  printf '%s\n' 'header = "X-UTR-Action: 1"' "header = \"X-UTR-Login: ${value}\"" > "$CFG"
}

token_cfg() {
  local mode
  mode=$1
  write_cfg
  if [ "$mode" = basic ]; then
    {
      printf 'header = "Authorization: Basic '
      tr -d '\n' < "$TOK"
      printf '"\nheader = "X-UTR-API: 1"\n'
    } > "$CFG"
  else
    {
      printf 'header = "X-UTR-Action: 1"\nheader = "X-UTR-Login: '
      tr -d '\n' < "$TOK"
      printf '"\n'
    } > "$CFG"
  fi
}

curl_code() {
  local method code url
  method=$1
  if [ "$method" = GET ]; then
    url=https://192.168.29.1:8443/
  else
    url=https://192.168.29.1:8443/login
  fi
  if [ "$method" = GET ]; then
    code=$(curl --silent --show-error --cacert "$BACKUP/utr.crt" --config "$CFG" \
      --output /dev/null --write-out '%{http_code}' \
      --connect-timeout "$CONNECT_TIMEOUT" --max-time "$MAX_TIME" \
      "$url") || code=000
  else
    code=$(curl --silent --show-error --cacert "$BACKUP/utr.crt" --config "$CFG" \
      --output /dev/null --write-out '%{http_code}' \
      --request POST \
      --connect-timeout "$CONNECT_TIMEOUT" --max-time "$MAX_TIME" \
      "$url") || code=000
  fi
  rm -f "$CFG"
  printf '%s' "$code"
}

read_token() {
  local n pre
  rm -f "$TOK"
  umask 077
  : > "$TOK"
  chmod 600 "$TOK"
  if ! ssh -o BatchMode=yes -o LogLevel=ERROR utr \
    'tr -d "\n" < /etc/persistent/utr-enhanced/v05/auth-token' > "$TOK"; then
    rm -f "$TOK"
    fail "token read"
  fi
  n=$(wc -c < "$TOK" | tr -d ' ')
  pre=$(dd if="$TOK" bs=1 count=3 2>/dev/null || true)
  if [ "$n" != 100 ] || [ "$pre" != 'p2$' ]; then
    rm -f "$TOK"
    fail "token shape"
  fi
}

require_code() {
  local got want label
  got=$1
  want=$2
  label=$3
  printf '%s code=%s\n' "$label" "$got"
  [ "$got" = "$want" ] || fail "$label"
  mark "$label"
}

basic_password_code() {
  basic_cfg
  CODE=$(curl_code GET)
}

login_value_code() {
  login_cfg "$1"
  CODE=$(curl_code POST)
}

token_http_code() {
  local mode
  mode=$1
  read_token
  token_cfg "$mode"
  rm -f "$TOK"
  if [ "$mode" = basic ]; then
    CODE=$(curl_code GET)
  else
    CODE=$(curl_code POST)
  fi
}

case "${1:-}" in
  --preflight) MODE=preflight ;;
  --run) MODE=run ;;
  *)
    printf '%s\n' 'usage: pr23-lan-auth.sh --preflight | --run' >&2
    exit 2
    ;;
esac
if [ "$#" -ne 1 ]; then
  printf '%s\n' 'usage: pr23-lan-auth.sh --preflight | --run' >&2
  exit 2
fi
if [ "${BASH_VERSINFO[0]}" -lt 4 ]; then
  fail "bash 4 or newer"
fi
[ "$CONNECT_TIMEOUT" = 5 ] || fail "connect timeout"
[ "$MAX_TIME" = 25 ] || fail "max time"

apply_host_test_overrides
trap on_exit EXIT INT TERM
local_secrets
prove_archive
expect_remote baseline 'baseline_ok'
pass baseline
if [ "$MODE" = preflight ]; then
  pass preflight
  exit 0
fi

TESTS_STARTED=1
expect_remote snapshot 'snapshots_ok'
pass snapshots
if ! scp -O -o BatchMode=yes -o LogLevel=ERROR "$SRC" utr:/tmp/utr-gw-pr23; then
  ssh -o BatchMode=yes -o LogLevel=ERROR utr 'rm -f /tmp/utr-gw-pr23' || true
  fail "scp"
fi
SWAP_ATTEMPTED=1
expect_remote swap 'gateway_swapped'
pass gateway_swapped

token_http_code basic
require_code "$CODE" 401 basic_token
token_http_code login
require_code "$CODE" 401 login_token
sleep 31
expect_remote migrate 'plaintext bytes=54 prefix=ZZa'
login_value_code "$PLAIN"
printf 'migrate code=%s\n' "$CODE"
[ "$CODE" = 204 ] || fail "migrate"
mark migrate
expect_remote migrated 'migrated mode=-rw------- bytes=100 prefix=p2$ same_as_backup=no'
mark migrated_shape
token_http_code basic
require_code "$CODE" 401 migrated_basic
expect_remote restoretok 'token_restored bytes=100 prefix=p2$'
basic_password_code
require_code "$CODE" 200 basic_after_migrate
expect_remote malform 'malformed prefix=p2$'
basic_password_code
require_code "$CODE" 401 malformed_basic
expect_remote malform2 'token_unchanged:yes'
mark malformed_unchanged
if ! need_line 'token_restored bytes=100 prefix=p2$'; then
  fail "malform2 token"
fi
basic_password_code
require_code "$CODE" 200 basic_final
exit 0
