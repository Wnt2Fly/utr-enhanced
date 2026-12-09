#!/usr/bin/env bash
# Checkpoint 1.4. Put back the original gateway and web binaries.
#
# A bare invocation refuses to run. --preflight checks the saved originals,
# the live main-candidate files, and both guards. --run stages those originals
# and restarts the two listeners. It does not call cfgmtd, reboot, or an
# installer, and it does not edit firewall rules. The service scripts must
# already be the main copies. This file does not authorize either mode.
set +x
set -euo pipefail
umask 077

ORIG_GW=30ade31e56c932e3b017366e824947707837a97bddbb45fe5066d564f6b4f235
ORIG_WEB=bd41bb3e57c9c8f08489f4c97a4ea1dba4b2a0e65f9b9bb804c8e673f406803a
MAIN=551682b6412854482f50fae5c162ece73a701fa5eb0860bbd98fcb4d190b2c60
SERVICE=1be2827595c85996d412e8fffee522d953acdd86352d1c296c4f4266630f969a
APPLY=b75a222fcd95227e1e6583ce0cb235382c3f30a2a8c5e2a11af70f4657210603
WEB=a30ac551409e8c3a20066eaa2c53e5aef164acbc5858813dae3924ac8aa7fd57
CONNECT_TIMEOUT=5
MAX_TIME=25

ROOT=${HOME}/utr-hw
BACKUP=$ROOT/existing
MODE=
out=
SWAP_ATTEMPTED=0
passed_restore=0
passed_unauth=0

fail() {
  printf 'FAIL: %s\n' "$1" >&2
  exit 1
}

pass() {
  printf 'PASS %s\n' "$1"
}

need_line() {
  printf '%s\n' "$out" | grep -Fqx -- "$1"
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
  case "${UTR_HW_HOST_TEST:-}" in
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
  need_fake_tool curl
  ORIG_GW=${UTR_HW_ORIG_GW_HASH:?}
  ORIG_WEB=${UTR_HW_ORIG_WEB_HASH:?}
  MAIN=${UTR_HW_MAIN_HASH:?}
  SERVICE=${UTR_HW_SERVICE_HASH:?}
  APPLY=${UTR_HW_APPLY_HASH:?}
  WEB=${UTR_HW_WEB_HASH:?}
}

run_ssh() {
  local op
  op=$1
  case "$op" in
    preflight|restore) ;;
    *) fail "remote op" ;;
  esac
  ssh -o BatchMode=yes -o LogLevel=ERROR utr sh -s -- \
    "$ORIG_GW" "$ORIG_WEB" "$MAIN" "$SERVICE" "$APPLY" "$WEB" - "$op" <<'REMOTE'
set -e
ORIG_GW=$1
ORIG_WEB=$2
MAIN=$3
SERVICE=$4
APPLY=$5
WEB=$6
R=$7
op=$8
if [ "$R" = - ]; then
  R=
fi
case "$op" in
  preflight|restore) ;;
  *)
    echo "FAIL: remote op" >&2
    exit 1
    ;;
esac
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
trap 'exit 130' INT
trap 'exit 143' TERM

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

stage_named() {
  _src=$1
  _dest=$2
  _expect=$3
  _mode=$4
  stage=$(mktemp "$R/tmp/utr-stage.XXXXXX")
  cp "$_src" "$stage"
  chmod "$_mode" "$stage"
  _got=$(sum_of "$stage") || {
    rm_stage
    exit 1
  }
  if [ "$_got" != "$_expect" ]; then
    rm_stage
    echo stage-rejected
    exit 1
  fi
  mv -f "$stage" "$_dest"
  stage=
  require_sum "$_dest" "$_expect"
}

wait_listener() {
  _ok=0
  _i=0
  while [ "$_i" -lt 15 ]; do
    if netstat -lnt 2>/dev/null | grep -q '192.168.29.1:8443' \
      && netstat -lnt 2>/dev/null | grep -q '127.0.0.1:8080' \
      && pidof utr-gateway-lan >/dev/null \
      && pidof utr-web >/dev/null; then
      _ok=1
      break
    fi
    _i=$((_i + 1))
    sleep 1
  done
  [ "$_ok" = 1 ]
}

guard_check() {
  _guard=$(/bin/sh "$B/health09.sh" --guard-check 2>&1) && _grc=0 || _grc=$?
  printf '%s\n' "$_guard"
  [ "$_grc" = 0 ] || exit 1
  printf '%s\n' "$_guard" | grep -Fxq 'iptables=protected' || exit 1
  printf '%s\n' "$_guard" | grep -Fxq 'ip6tables=protected' || exit 1
}

originals_ready() {
  require_sum "$R/tmp/utr-hw-orig-gateway" "$ORIG_GW"
  require_sum "$R/tmp/utr-hw-orig-web.gz" "$ORIG_WEB"
  require_sum "$TOP/service.sh" "$SERVICE"
  require_sum "$B/service.sh" "$SERVICE"
  require_sum "$B/apply.sh" "$APPLY"
  grep -q BZ.6.6.118 "$R/etc/version"
}

preflight_files() {
  originals_ready
  require_sum "$B/utr-gateway-lan" "$MAIN"
  require_sum "$B/utr-web.gz" "$WEB"
  netstat -lnt | grep -q '192.168.29.1:8443'
  netstat -lnt | grep -q '127.0.0.1:8080'
  guard_check
}

case "$op" in
  preflight)
    preflight_files
    echo preflight_ok
    ;;
  restore)
    originals_ready
    cp -a "$R/etc/dropbear/authorized_keys" "$R/tmp/utr-hw-keys-runtime.new"
    cp -a "$R/etc/persistent/.ssh/authorized_keys" "$R/tmp/utr-hw-keys-persistent.new"
    chmod 600 "$R/tmp/utr-hw-keys-runtime.new" "$R/tmp/utr-hw-keys-persistent.new"
    sha256sum "$B/settings" > "$R/tmp/utr-hw-settings-sum.new"
    mv -f "$R/tmp/utr-hw-keys-runtime.new" "$R/tmp/utr-hw-keys-runtime"
    mv -f "$R/tmp/utr-hw-keys-persistent.new" "$R/tmp/utr-hw-keys-persistent"
    mv -f "$R/tmp/utr-hw-settings-sum.new" "$R/tmp/utr-hw-settings-sum"
    stage_named "$R/tmp/utr-hw-orig-gateway" "$B/utr-gateway-lan" "$ORIG_GW" 700
    stage_named "$R/tmp/utr-hw-orig-web.gz" "$B/utr-web.gz" "$ORIG_WEB" 644
    killall utr-gateway-lan || true
    killall utr-web || true
    wait_listener
    echo "gateway_pid:$(pidof utr-gateway-lan)"
    echo "web_pid:$(pidof utr-web)"
    require_sum "$B/utr-gateway-lan" "$ORIG_GW"
    require_sum "$B/utr-web.gz" "$ORIG_WEB"
    require_sum "$R/tmp/utr-hw-orig-gateway" "$ORIG_GW"
    require_sum "$R/tmp/utr-hw-orig-web.gz" "$ORIG_WEB"
    require_sum "$TOP/service.sh" "$SERVICE"
    require_sum "$B/service.sh" "$SERVICE"
    require_sum "$B/apply.sh" "$APPLY"
    if ! cmp -s "$R/tmp/utr-hw-keys-runtime" "$R/etc/dropbear/authorized_keys"; then
      echo "FAIL: keys" >&2
      exit 1
    fi
    if ! cmp -s "$R/tmp/utr-hw-keys-persistent" "$R/etc/persistent/.ssh/authorized_keys"; then
      echo "FAIL: keys" >&2
      exit 1
    fi
    echo keys_unchanged:yes
    sha256sum "$B/settings" > "$R/tmp/utr-hw-settings-now"
    if ! cmp -s "$R/tmp/utr-hw-settings-now" "$R/tmp/utr-hw-settings-sum"; then
      echo "FAIL: settings" >&2
      exit 1
    fi
    rm -f "$R/tmp/utr-hw-settings-now" "$R/tmp/utr-hw-settings-sum" \
      "$R/tmp/utr-hw-keys-runtime" "$R/tmp/utr-hw-keys-persistent"
    echo settings_unchanged:yes
    guard_check
    echo originals_restored
    ;;
  *)
    echo "FAIL: remote op" >&2
    exit 1
    ;;
esac
REMOTE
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

unauth_code() {
  code=$(curl -q --silent --show-error --cacert "$BACKUP/utr.crt" \
    --output /dev/null --write-out '%{http_code}' \
    --connect-timeout "$CONNECT_TIMEOUT" --max-time "$MAX_TIME" \
    "https://192.168.29.1:8443/") || code=000
}

restore_all() {
  if ! out=$(run_ssh restore); then
    printf '%s\n' "$out"
    printf 'FAIL: restore\n' >&2
    return 1
  fi
  printf '%s\n' "$out"
  need_line 'originals_restored' || return 1
  need_line 'keys_unchanged:yes' || return 1
  need_line 'settings_unchanged:yes' || return 1
  need_line 'iptables=protected' || return 1
  need_line 'ip6tables=protected' || return 1
  printf '%s\n' "$out" | grep -q '^gateway_pid:[0-9]' || return 1
  printf '%s\n' "$out" | grep -q '^web_pid:[0-9]' || return 1
  passed_restore=1
  pass restore
}

on_exit() {
  local status=$?
  trap - EXIT INT TERM
  if [ "$SWAP_ATTEMPTED" = 1 ] && [ "$passed_restore" != 1 ]; then
    restore_all || status=1
  fi
  if [ "$MODE" = run ] && [ "$passed_unauth" != 1 ]; then
    printf 'FAIL: skipped unauth\n' >&2
    status=1
  fi
  if [ "$MODE" = run ] && [ "$status" -eq 0 ]; then
    printf 'PASS checkpoint_1_4\n'
  elif [ "$MODE" = run ] && [ "$status" -ne 0 ]; then
    printf 'FAIL: checkpoint 1.4\n' >&2
  fi
  exit "$status"
}

main() {
  case "${1:-}" in
    --preflight) MODE=preflight ;;
    --run) MODE=run ;;
    *)
      printf '%s\n' 'usage: checkpoint-14-restore.sh --preflight | --run' >&2
      exit 2
      ;;
  esac
  if [ "$#" -ne 1 ]; then
    printf '%s\n' 'usage: checkpoint-14-restore.sh --preflight | --run' >&2
    exit 2
  fi
  if [ "${BASH_VERSINFO[0]}" -lt 4 ]; then
    fail "bash 4 or newer"
  fi
  [ "$CONNECT_TIMEOUT" = 5 ] || fail "connect timeout"
  [ "$MAX_TIME" = 25 ] || fail "max time"
  [ -s "$BACKUP/utr.crt" ] || fail "certificate missing"
  apply_host_test_overrides
  trap on_exit EXIT
  trap 'exit 130' INT
  trap 'exit 143' TERM
  expect_remote preflight 'preflight_ok'
  need_line 'iptables=protected' || fail "preflight guard"
  need_line 'ip6tables=protected' || fail "preflight guard"
  pass preflight
  if [ "$MODE" = preflight ]; then
    exit 0
  fi
  SWAP_ATTEMPTED=1
  restore_all
  unauth_code
  printf 'unauth code=%s\n' "$code"
  [ "$code" = 303 ] || fail "unauth"
  passed_unauth=1
  pass unauth
  exit 0
}

main "$@"
