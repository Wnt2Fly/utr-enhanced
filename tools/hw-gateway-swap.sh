#!/usr/bin/env bash
# Shared provenance, baseline, deployment, restore, and verification for the
# checkpoint 4 gateway swaps and the combined candidate. pr26-pie-gateway.sh,
# pr27-bind-now.sh, and combined-candidate.sh source this file. Running this
# file does nothing on the router.
#
# Neither wrapper is a hardware authorization. HTTPS for the dashboard stays
# on the workstation. The loopback request stays on the router and is the
# dlopen check. The script does not call cfgmtd, reboot, or an installer, and
# it does not edit firewall rules. It calls health09.sh --guard-check before
# the swap and after restore. The exit trap puts the main gateway back.
set +x
set -euo pipefail
umask 077

if [ "${BASH_SOURCE[0]}" = "$0" ]; then
  printf '%s\n' 'usage: pr26-pie-gateway.sh, pr27-bind-now.sh, or combined-candidate.sh --preflight | --run' >&2
  exit 2
fi

CONNECT_TIMEOUT=5
MAX_TIME=25
MAIN=551682b6412854482f50fae5c162ece73a701fa5eb0860bbd98fcb4d190b2c60
SERVICE=1be2827595c85996d412e8fffee522d953acdd86352d1c296c4f4266630f969a
APPLY=b75a222fcd95227e1e6583ce0cb235382c3f30a2a8c5e2a11af70f4657210603
WEB=a30ac551409e8c3a20066eaa2c53e5aef164acbc5858813dae3924ac8aa7fd57
ORIG_GW=30ade31e56c932e3b017366e824947707837a97bddbb45fe5066d564f6b4f235
ORIG_WEB=bd41bb3e57c9c8f08489f4c97a4ea1dba4b2a0e65f9b9bb804c8e673f406803a

ROOT=${HOME}/utr-hw
BACKUP=$ROOT/existing
MAIN_GW=
CFG=
EXTRACT=
MODE=
out=
SWAP_ATTEMPTED=0
TESTS_STARTED=0
passed_unauth=0
passed_basic=0
passed_bad=0
passed_loopback=0
passed_maps=0
passed_reconcile=0
passed_restore=0

fail() {
  printf 'FAIL: %s\n' "$1" >&2
  exit 1
}

pass() {
  printf 'PASS %s\n' "$1"
}

sha256_file() {
  sha256sum "$1" | awk 'NR==1 { print $1 }'
}

escape_curl_value() {
  local raw i n c escaped
  raw=$1
  escaped=
  n=${#raw}
  i=0
  while [ "$i" -lt "$n" ]; do
    c=${raw:i:1}
    case "$c" in
      \\) escaped="$escaped\\\\" ;;
      \") escaped="$escaped\\\"" ;;
      $'\n') escaped="$escaped\\n" ;;
      $'\r') escaped="$escaped\\r" ;;
      $'\t') escaped="$escaped\\t" ;;
      *) escaped="$escaped$c" ;;
    esac
    i=$((i + 1))
  done
  printf '%s' "$escaped"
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
  need_fake_tool scp
  need_fake_tool curl
  need_fake_tool gh
  need_fake_tool readelf
  if [ "$HW_STACK" = 1 ]; then
    need_fake_tool nm
  fi
  MAIN=${UTR_HW_MAIN_HASH:?}
  SERVICE=${UTR_HW_SERVICE_HASH:?}
  APPLY=${UTR_HW_APPLY_HASH:?}
  WEB=${UTR_HW_WEB_HASH:?}
  ORIG_GW=${UTR_HW_ORIG_GW_HASH:?}
  ORIG_WEB=${UTR_HW_ORIG_WEB_HASH:?}
  HW_GW_HASH=${UTR_HW_GW_HASH:?}
  HW_GW_BYTES=${UTR_HW_GW_BYTES:?}
  HW_TAR_HASH=${UTR_HW_TAR_HASH:?}
  HW_COMMIT=${UTR_HW_COMMIT:?}
  if [ -n "${HW_ARCHIVE_SERVICE:-}" ]; then
    HW_ARCHIVE_SERVICE=${UTR_HW_ARCHIVE_SERVICE:?}
    HW_ARCHIVE_APPLY=${UTR_HW_ARCHIVE_APPLY:?}
  fi
}

resolve_main_gateway() {
  local path actual found
  found=0
  MAIN_GW=
  for path in \
    "$ROOT/main/extracted/utr-enhanced-candidate/runtime/v05/utr-gateway-lan" \
    "$ROOT/main/utr-enhanced-candidate/runtime/v05/utr-gateway-lan"
  do
    if [ -e "$path" ] || [ -L "$path" ]; then
      if [ -L "$path" ] || [ ! -f "$path" ]; then
        fail "main gateway hash"
      fi
      actual=$(sha256_file "$path") || fail "main gateway hash"
      [ "$actual" = "$MAIN" ] || fail "main gateway hash"
      if [ -z "$MAIN_GW" ]; then
        MAIN_GW=$path
      fi
      found=1
    fi
  done
  [ "$found" = 1 ] || fail "main gateway missing"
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

reject_known_gateway() {
  local actual=$1 item
  for item in $HW_REJECT; do
    if [ "$actual" = "$item" ]; then
      fail "rejected gateway"
    fi
  done
}

elf_flags1() {
  local dyn=$1
  printf '%s\n' "$dyn" | sed -n 's/.*(FLAGS_1).*Flags:[[:space:]]*//p' | tr '\n' ' '
}

elf_has_word() {
  local want=$1 words=$2 word
  for word in $words; do
    [ "$word" = "$want" ] && return 0
  done
  return 1
}

elf_check() {
  local file=$1 bytes actual type_out dyn interp flags needed bind
  file=$1
  [ -f "$file" ] || fail "gateway missing"
  [ ! -L "$file" ] || fail "gateway symlink"
  bytes=$(wc -c < "$file" | tr -d ' ')
  [ "$bytes" = "$HW_GW_BYTES" ] || fail "gateway size"
  actual=$(sha256_file "$file") || fail "gateway hash"
  reject_known_gateway "$actual"
  [ "$actual" = "$HW_GW_HASH" ] || fail "gateway hash"
  command -v readelf >/dev/null || fail "readelf"
  type_out=$(readelf -h "$file") || fail "readelf"
  dyn=$(readelf -d "$file") || fail "readelf"
  interp=$(readelf -l "$file") || fail "readelf"
  printf '%s\n' "$type_out" | grep 'Type:' || fail "elf type"
  printf '%s\n' "$dyn" | grep -E 'NEEDED|FLAGS|BIND' || true
  printf '%s\n' "$interp" | grep interpreter || fail "interpreter"
  case "$HW_ELF" in
    pie)
      printf '%s\n' "$type_out" | grep -q 'DYN (Position-Independent Executable file)' || fail "elf type"
      printf '%s\n' "$type_out" | grep -q 'EXEC (Executable file)' && fail "elf type" || true
      ;;
    exec)
      printf '%s\n' "$type_out" | grep -q 'EXEC (Executable file)' || fail "elf type"
      printf '%s\n' "$type_out" | grep -q 'DYN (Position-Independent Executable file)' && fail "elf type" || true
      ;;
    both)
      printf '%s\n' "$type_out" | grep -q 'DYN (Position-Independent Executable file)' || fail "elf type"
      printf '%s\n' "$type_out" | grep -q 'EXEC (Executable file)' && fail "elf type" || true
      ;;
    *) fail "elf kind" ;;
  esac
  flags=$(elf_flags1 "$dyn")
  [ -n "$flags" ] || fail "elf flags"
  if printf '%s\n' "$dyn" | grep -E '\((FLAGS|BIND_NOW)\)' | grep -q 'BIND_NOW'; then
    bind=yes
  else
    bind=no
  fi
  needed=$(printf '%s\n' "$dyn" | sed -n 's/.*Shared library: \[\([^]]*\)\].*/\1/p')
  [ "$needed" = "libc.so" ] || fail "needed"
  printf '%s\n' "$interp" | grep -q '/lib/ld-musl-arm.so.1' || fail "interpreter"
  printf '%s\n' "$interp" | grep -q 'ld-linux-armhf' && fail "interpreter" || true
  case "$HW_ELF" in
    pie)
      elf_has_word PIE "$flags" || fail "elf flags"
      elf_has_word NOW "$flags" && fail "elf flags" || true
      [ "$bind" = no ] || fail "bind now"
      ;;
    exec)
      elf_has_word NOW "$flags" || fail "elf flags"
      elf_has_word PIE "$flags" && fail "elf flags" || true
      [ "$bind" = yes ] || fail "bind now"
      ;;
    both)
      elf_has_word PIE "$flags" || fail "elf flags"
      elf_has_word NOW "$flags" || fail "elf flags"
      [ "$bind" = yes ] || fail "bind now"
      ;;
  esac
  if [ "$HW_STACK" = 1 ]; then
    if [ "${UTR_HW_HOST_TEST:-}" = 1 ]; then
      need_fake_tool nm
    else
      command -v nm >/dev/null || fail "nm"
    fi
    if nm -D "$file" 2>/dev/null | grep -q stack_chk; then
      fail "stack protector"
    fi
    printf '%s\n' 'no-stack_chk'
  fi
}

prove_archive() {
  local tar_file listed actual members name count loose extracted src
  src=$ROOT/$HW_DIR/utr-enhanced-candidate/runtime/v05/utr-gateway-lan
  tar_file=$ROOT/$HW_DIR/utr-enhanced-candidate.tar.gz
  [ -f "$tar_file" ] || fail "tar missing"
  [ -f "$ROOT/$HW_DIR/SHA256SUMS" ] || fail "SHA256SUMS missing"
  [ -f "$src" ] || fail "gateway missing"
  [ ! -L "$src" ] || fail "gateway symlink"
  listed=$(awk '$2=="utr-enhanced-candidate.tar.gz" { print $1; exit }' "$ROOT/$HW_DIR/SHA256SUMS")
  [ "$listed" = "$HW_TAR_HASH" ] || fail "checksum list"
  actual=$(sha256_file "$tar_file") || fail "tar hash"
  [ "$actual" = "$HW_TAR_HASH" ] || fail "tar hash"
  (
    cd "$ROOT/$HW_DIR"
    sha256sum -c SHA256SUMS >/dev/null
  ) || fail "checksum"
  (
    cd "$ROOT/$HW_DIR"
    gh attestation verify utr-enhanced-candidate.tar.gz --repo Wnt2Fly/utr-enhanced --source-digest "$HW_COMMIT" --source-ref "$HW_SOURCE_REF" >/dev/null
    gh attestation verify SHA256SUMS --repo Wnt2Fly/utr-enhanced --source-digest "$HW_COMMIT" --source-ref "$HW_SOURCE_REF" >/dev/null
  ) || fail "attestation"
  members=$(tar -tzf "$tar_file") || fail "tar list"
  while IFS= read -r name; do
    [ -n "$name" ] || continue
    check_member "$name"
  done <<EOF
$members
EOF
  EXTRACT=$(mktemp -d "${TMPDIR:-/tmp}/hw-gateway.XXXXXX")
  tar -xzf "$tar_file" -C "$EXTRACT"
  loose=$ROOT/$HW_DIR/utr-enhanced-candidate
  extracted=$EXTRACT/utr-enhanced-candidate
  [ -f "$extracted/CANDIDATE.txt" ] || fail "candidate record"
  [ -f "$loose/CANDIDATE.txt" ] || fail "candidate record"
  grep -Fxq "commit: $HW_COMMIT" "$extracted/CANDIDATE.txt" || fail "candidate commit"
  grep -Fxq "commit: $HW_COMMIT" "$loose/CANDIDATE.txt" || fail "candidate commit"
  [ -f "$extracted/runtime/SHA256SUMS" ] || fail "runtime manifest"
  count=$(grep -cve '^$' "$extracted/runtime/SHA256SUMS" || true)
  [ "$count" = 14 ] || fail "runtime manifest"
  (
    cd "$extracted/runtime"
    sha256sum -c SHA256SUMS >/dev/null
  ) || fail "runtime manifest"
  [ -f "$extracted/runtime/v05/utr-gateway-lan" ] || fail "extracted gateway"
  [ ! -L "$extracted/runtime/v05/utr-gateway-lan" ] || fail "extracted gateway"
  cmp -s "$extracted/runtime/v05/utr-gateway-lan" "$src" || fail "gateway copy"
  elf_check "$src"
  actual=$(sha256_file "$extracted/runtime/v05/utr-web.gz") || fail "archive web hash"
  [ "$actual" = "$WEB" ] || fail "archive web hash"
  actual=$(sha256_file "$extracted/runtime/service.sh") || fail "archive service hash"
  [ "$actual" = "${HW_ARCHIVE_SERVICE:-$SERVICE}" ] || fail "archive service hash"
  actual=$(sha256_file "$extracted/runtime/v05/apply.sh") || fail "archive apply hash"
  [ "$actual" = "${HW_ARCHIVE_APPLY:-$APPLY}" ] || fail "archive apply hash"
  resolve_main_gateway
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

run_ssh() {
  local op
  op=$1
  case "$op" in
    baseline|snapshot|swap|maps|loopback|scripts|reconcile|restore) ;;
    *) fail "remote op" ;;
  esac
  case "$HW_REMOTE_TMP" in
    utr-gw-pie|utr-gw-now|utr-gw-combined) ;;
    *) fail "remote name" ;;
  esac
  spec=$op:$HW_REMOTE_TMP
  if [ "${HW_RECONCILE:-0}" = 1 ]; then
    spec=$spec:${HW_ARCHIVE_SERVICE:?}:${HW_ARCHIVE_APPLY:?}
  fi
  ssh -o BatchMode=yes -o LogLevel=ERROR utr sh -s -- \
    "$MAIN" "$HW_GW_HASH" "$SERVICE" "$APPLY" "$WEB" "$ORIG_GW" "$ORIG_WEB" - "$spec" <<'REMOTE'
set -e
MAIN=$1
GW=$2
SERVICE=$3
APPLY=$4
WEB=$5
ORIG_GW=$6
ORIG_WEB=$7
R=$8
spec=$9
if [ "$R" = - ]; then
  R=
fi
op=${spec%%:*}
rest=${spec#*:}
REMOTE_TMP=${rest%%:*}
tail=${rest#"$REMOTE_TMP"}
tail=${tail#:}
ARCH_SERVICE=$SERVICE
ARCH_APPLY=$APPLY
if [ -n "$tail" ]; then
  ARCH_SERVICE=${tail%%:*}
  ARCH_APPLY=${tail#*:}
fi
case "$op" in
  baseline|snapshot|swap|maps|loopback|scripts|reconcile|restore) ;;
  *)
    echo "FAIL: remote op" >&2
    exit 1
    ;;
esac
case "$REMOTE_TMP" in
  utr-gw-pie|utr-gw-now|utr-gw-combined) ;;
  *)
    echo "FAIL: remote tmp" >&2
    exit 1
    ;;
esac
if [ "${#ARCH_SERVICE}" -ne 64 ] || [ "${#ARCH_APPLY}" -ne 64 ]; then
  echo "FAIL: archive hash" >&2
  exit 1
fi
B=$R/etc/persistent/utr-enhanced/v05
TOP=$R/etc/persistent/utr-enhanced
stage=
loop_cfg=

rm_stage() {
  if [ -n "$stage" ]; then
    rm -f "$stage"
    stage=
  fi
}
remote_cleanup() {
  rm_stage
  if [ -n "$loop_cfg" ]; then
    rm -f "$loop_cfg"
    loop_cfg=
  fi
}
trap remote_cleanup EXIT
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

guard_check() {
  _guard=$(/bin/sh "$B/health09.sh" --guard-check 2>&1) && _grc=0 || _grc=$?
  printf '%s\n' "$_guard"
  [ "$_grc" = 0 ] || exit 1
  printf '%s\n' "$_guard" | grep -Fxq 'iptables=protected' || exit 1
  printf '%s\n' "$_guard" | grep -Fxq 'ip6tables=protected' || exit 1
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

stage_named() {
  _src=$1
  _dest=$2
  _expect=$3
  stage=$(mktemp "$R/tmp/utr-stage.XXXXXX")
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
  mv -f "$stage" "$_dest"
  stage=
  require_sum "$_dest" "$_expect"
}

key_inode() {
  ls -id "$R/etc/dropbear/authorized_keys" | awk 'NR==1 { print $1 }'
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
  netstat -lnt | grep -q '192.168.29.1:8443'
  netstat -lnt | grep -q '127.0.0.1:8080'
  guard_check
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
    stage_gateway "$R/tmp/$REMOTE_TMP" "$GW"
    echo gateway_swapped
    ;;
  maps)
    _pid=$(pidof utr-gateway-lan) || exit 1
    echo "gateway_pid:$_pid"
    awk '/utr-gateway-lan/ { print }' "$R/proc/$_pid/maps"
    echo maps_ok
    ;;
  scripts)
    require_sum "$R/tmp/utr-hw-new-service" "$ARCH_SERVICE"
    require_sum "$R/tmp/utr-hw-new-apply" "$ARCH_APPLY"
    cp "$TOP/service.sh" "$R/tmp/utr-hw-live-service"
    cp "$B/service.sh" "$R/tmp/utr-hw-live-service-v05"
    cp "$B/apply.sh" "$R/tmp/utr-hw-live-apply"
    require_sum "$R/tmp/utr-hw-live-service" "$SERVICE"
    require_sum "$R/tmp/utr-hw-live-service-v05" "$SERVICE"
    require_sum "$R/tmp/utr-hw-live-apply" "$APPLY"
    _inode=$(key_inode)
    printf '%s\n' "$_inode" > "$R/tmp/utr-hw-keys-inode"
    stage_named "$R/tmp/utr-hw-new-service" "$TOP/service.sh" "$ARCH_SERVICE"
    stage_named "$R/tmp/utr-hw-new-service" "$B/service.sh" "$ARCH_SERVICE"
    stage_named "$R/tmp/utr-hw-new-apply" "$B/apply.sh" "$ARCH_APPLY"
    echo scripts_staged
    echo "keys_inode:$_inode"
    ;;
  reconcile)
    _saved=$(cat "$R/tmp/utr-hw-keys-inode") || exit 1
    _inode=$(key_inode)
    if [ "$_inode" != "$_saved" ]; then
      echo "FAIL: keys inode" >&2
      exit 1
    fi
    if ! cmp -s "$R/tmp/utr-hw-keys-runtime" "$R/etc/dropbear/authorized_keys"; then
      echo "FAIL: keys" >&2
      exit 1
    fi
    if ! cmp -s "$R/tmp/utr-hw-keys-persistent" "$R/etc/persistent/.ssh/authorized_keys"; then
      echo "FAIL: keys" >&2
      exit 1
    fi
    require_sum "$TOP/service.sh" "$ARCH_SERVICE"
    require_sum "$B/service.sh" "$ARCH_SERVICE"
    require_sum "$B/apply.sh" "$ARCH_APPLY"
    if ! ps w | grep -F '/etc/persistent/utr-enhanced/service.sh' | grep -v grep >/dev/null; then
      echo "FAIL: service" >&2
      exit 1
    fi
    echo reconcile_ok
    echo "keys_inode:$_inode"
    echo keys_unchanged:yes
    ;;
  loopback)
    if ! grep -Eq '^[0-9a-f]{40,100}$' "$B/auth-secret"; then
      echo "FAIL: auth secret shape" >&2
      exit 1
    fi
    loop_cfg=$(mktemp "$R/tmp/utr-hw-cfg.XXXXXX") || exit 1
    chmod 600 "$loop_cfg" || {
      rm -f "$loop_cfg"
      loop_cfg=
      exit 1
    }
    printf 'header = "X-UTR-Auth: ' > "$loop_cfg"
    cat "$B/auth-secret" >> "$loop_cfg"
    printf '"\n' >> "$loop_cfg"
    _code=$(curl -q --silent --show-error --config "$loop_cfg" --output /dev/null --write-out '%{http_code}' --connect-timeout 5 --max-time 25 "http://127.0.0.1:8080/") || _code=000
    rm -f "$loop_cfg"
    loop_cfg=
    echo "loopback code=$_code"
    [ "$_code" = 200 ]
    ;;
  restore)
    stage_gateway "$R/tmp/utr-gw-main" "$MAIN"
    echo "gateway_pid:$(pidof utr-gateway-lan)"
    echo gateway_restored
    if [ -f "$R/tmp/utr-hw-live-service" ]; then
      stage_named "$R/tmp/utr-hw-live-service" "$TOP/service.sh" "$SERVICE"
      stage_named "$R/tmp/utr-hw-live-service-v05" "$B/service.sh" "$SERVICE"
      stage_named "$R/tmp/utr-hw-live-apply" "$B/apply.sh" "$APPLY"
      rm -f "$R/tmp/utr-hw-live-service" "$R/tmp/utr-hw-live-service-v05" \
        "$R/tmp/utr-hw-live-apply" "$R/tmp/utr-hw-new-service" \
        "$R/tmp/utr-hw-new-apply" "$R/tmp/utr-hw-keys-inode"
    fi
    require_sum "$TOP/service.sh" "$SERVICE"
    require_sum "$B/service.sh" "$SERVICE"
    require_sum "$B/apply.sh" "$APPLY"
    require_sum "$B/utr-web.gz" "$WEB"
    cmp -s "$R/tmp/utr-hw-keys-runtime" "$R/etc/dropbear/authorized_keys"
    cmp -s "$R/tmp/utr-hw-keys-persistent" "$R/etc/persistent/.ssh/authorized_keys"
    rm -f "$R/tmp/utr-hw-keys-runtime" "$R/tmp/utr-hw-keys-persistent" "$R/tmp/$REMOTE_TMP"
    echo keys_unchanged:yes
    sha256sum "$B/settings" > "$R/tmp/utr-hw-settings-now"
    cmp -s "$R/tmp/utr-hw-settings-now" "$R/tmp/utr-hw-settings-sum"
    rm -f "$R/tmp/utr-hw-settings-now" "$R/tmp/utr-hw-settings-sum"
    echo settings_unchanged:yes
    guard_check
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

expect_guards() {
  need_line 'iptables=protected' || fail "$1 guard"
  need_line 'ip6tables=protected' || fail "$1 guard"
}

strip_zeros() {
  local value=$1
  value=${value#0x}
  value=${value#0X}
  while [ "${value#0}" != "$value" ]; do
    value=${value#0}
  done
  [ -n "$value" ] || value=0
  printf '%s' "$value"
}

# A load address other than 0x10000 is evidence that this PIE file was
# relocated away from the fixed ET_EXEC base. It is not a measurement of
# ASLR entropy.
check_maps() {
  local line start saw
  saw=0
  while IFS= read -r line || [ -n "$line" ]; do
    case "$line" in
      *' r-xp '*utr-gateway-lan*) ;;
      *) continue ;;
    esac
    saw=1
    start=${line%%-*}
    start=$(strip_zeros "$start")
    if [ "$start" = 10000 ]; then
      fail "pie base"
    fi
    break
  done <<EOF
$out
EOF
  [ "$saw" = 1 ] || fail "map missing"
  passed_maps=1
  pass maps
}

write_cfg() {
  local secret escaped
  if [ -n "$CFG" ]; then
    rm -f "$CFG"
    CFG=
  fi
  CFG=$(mktemp "${TMPDIR:-/tmp}/hw-gateway.XXXXXX") || fail "temp file"
  chmod 600 "$CFG" || {
    rm -f "$CFG"
    CFG=
    fail "temp file"
  }
  secret=$(tr -d '\n' < "$BACKUP/admin-password")
  escaped=$(escape_curl_value "$secret")
  printf 'user = "admin:%s"\nheader = "X-UTR-API: 1"\n' "$escaped" > "$CFG"
}

basic_code() {
  write_cfg
  code=$(curl -q --silent --show-error --cacert "$BACKUP/utr.crt" --config "$CFG" \
    --output /dev/null --write-out '%{http_code}' \
    --connect-timeout "$CONNECT_TIMEOUT" --max-time "$MAX_TIME" \
    "https://192.168.29.1:8443/") || code=000
  rm -f "$CFG"
  CFG=
}

bad_code() {
  local secret escaped
  write_cfg
  secret=$(tr -d '\n' < "$BACKUP/admin-password")
  escaped=$(escape_curl_value "${secret}x")
  printf 'user = "admin:%s"\nheader = "X-UTR-API: 1"\n' "$escaped" > "$CFG"
  code=$(curl -q --silent --show-error --cacert "$BACKUP/utr.crt" --config "$CFG" \
    --output /dev/null --write-out '%{http_code}' \
    --connect-timeout "$CONNECT_TIMEOUT" --max-time "$MAX_TIME" \
    "https://192.168.29.1:8443/") || code=000
  rm -f "$CFG"
  CFG=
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
  need_line 'gateway_restored' || return 1
  need_line 'keys_unchanged:yes' || return 1
  need_line 'settings_unchanged:yes' || return 1
  need_line 'iptables=protected' || return 1
  need_line 'ip6tables=protected' || return 1
  printf '%s\n' "$out" | grep -q '^gateway_pid:[0-9]' || return 1
  passed_restore=1
  pass restore
}

on_exit() {
  local status=$?
  trap - EXIT INT TERM
  if [ -n "$CFG" ]; then
    rm -f "$CFG"
    CFG=
  fi
  if [ -n "${EXTRACT:-}" ]; then
    rm -rf "$EXTRACT"
    EXTRACT=
  fi
  if [ "$SWAP_ATTEMPTED" = 1 ]; then
    restore_all || status=1
  fi
  if [ "$TESTS_STARTED" = 1 ]; then
    [ "$passed_unauth" = 1 ] || {
      printf 'FAIL: skipped unauth\n' >&2
      status=1
    }
    [ "$passed_basic" = 1 ] || {
      printf 'FAIL: skipped basic\n' >&2
      status=1
    }
    if [ "${HW_BAD:-0}" = 1 ] && [ "$passed_bad" != 1 ]; then
      printf 'FAIL: skipped invalid password\n' >&2
      status=1
    fi
    [ "$passed_loopback" = 1 ] || {
      printf 'FAIL: skipped loopback\n' >&2
      status=1
    }
    if [ "$HW_MAP" = 1 ] && [ "$passed_maps" != 1 ]; then
      printf 'FAIL: skipped maps\n' >&2
      status=1
    fi
    if [ "${HW_RECONCILE:-0}" = 1 ] && [ "$passed_reconcile" != 1 ]; then
      printf 'FAIL: skipped reconcile\n' >&2
      status=1
    fi
    if [ "$SWAP_ATTEMPTED" = 1 ] && [ "$passed_restore" != 1 ]; then
      printf 'FAIL: skipped restore\n' >&2
      status=1
    fi
  fi
  if [ "$MODE" = run ] && [ "$status" -eq 0 ]; then
    printf 'PASS %s\n' "$HW_PASS"
  elif [ "$MODE" = run ] && [ "$status" -ne 0 ]; then
    printf 'FAIL: %s gateway\n' "$HW_NAME" >&2
  fi
  exit "$status"
}

hw_gateway_main() {
  case "${HW_NAME:-}" in
    pie|bindnow|combined) ;;
    *) fail "candidate" ;;
  esac
  case "${HW_PASS:-}" in
    pr26_pie|pr27_bind_now|combined_four) ;;
    *) fail "candidate" ;;
  esac
  case "${HW_DIR:-}" in
    pr26|pr27|combined) ;;
    *) fail "candidate" ;;
  esac
  case "${HW_ELF:-}" in
    pie|exec|both) ;;
    *) fail "elf kind" ;;
  esac
  case "${HW_MAP:-}" in
    0|1) ;;
    *) fail "map mode" ;;
  esac
  case "${HW_STACK:-}" in
    0|1) ;;
    *) fail "stack mode" ;;
  esac
  case "${HW_REMOTE_TMP:-}" in
    utr-gw-pie|utr-gw-now|utr-gw-combined) ;;
    *) fail "remote name" ;;
  esac
  case "${HW_SOURCE_REF:-}" in
    refs/pull/26/merge|refs/pull/27/merge|refs/pull/33/merge) ;;
    *) fail "source ref" ;;
  esac
  case "${HW_BAD:-0}" in
    0|1) ;;
    *) fail "invalid password mode" ;;
  esac
  case "${HW_RECONCILE:-0}" in
    0|1) ;;
    *) fail "reconcile mode" ;;
  esac
  [ -n "${HW_GW_HASH:-}" ] || fail "gateway hash"
  [ -n "${HW_GW_BYTES:-}" ] || fail "gateway size"
  [ -n "${HW_TAR_HASH:-}" ] || fail "tar hash"
  [ -n "${HW_COMMIT:-}" ] || fail "candidate commit"
  [ -n "${HW_REJECT:-}" ] || fail "rejected gateway"
  case "${1:-}" in
    --preflight) MODE=preflight ;;
    --run) MODE=run ;;
    *)
      printf '%s\n' "usage: $HW_NAME --preflight | --run" >&2
      exit 2
      ;;
  esac
  if [ "$#" -ne 1 ]; then
    printf '%s\n' "usage: $HW_NAME --preflight | --run" >&2
    exit 2
  fi
  if [ "${BASH_VERSINFO[0]}" -lt 4 ]; then
    fail "bash 4 or newer"
  fi
  [ "$CONNECT_TIMEOUT" = 5 ] || fail "connect timeout"
  [ "$MAX_TIME" = 25 ] || fail "max time"
  if [ "$HW_NAME" = pie ]; then
    [ "$HW_DIR" = pr26 ] || fail "candidate"
    [ "$HW_REMOTE_TMP" = utr-gw-pie ] || fail "remote name"
    [ "$HW_MAP" = 1 ] || fail "map mode"
    [ "$HW_ELF" = pie ] || fail "elf kind"
    [ "${HW_BAD:-0}" = 0 ] || fail "invalid password mode"
    [ "${HW_RECONCILE:-0}" = 0 ] || fail "reconcile mode"
  fi
  if [ "$HW_NAME" = bindnow ]; then
    [ "$HW_DIR" = pr27 ] || fail "candidate"
    [ "$HW_REMOTE_TMP" = utr-gw-now ] || fail "remote name"
    [ "$HW_MAP" = 0 ] || fail "map mode"
    [ "$HW_ELF" = exec ] || fail "elf kind"
    [ "$HW_STACK" = 1 ] || fail "stack mode"
    [ "${HW_BAD:-0}" = 0 ] || fail "invalid password mode"
    [ "${HW_RECONCILE:-0}" = 0 ] || fail "reconcile mode"
  fi
  if [ "$HW_NAME" = combined ]; then
    [ "$HW_DIR" = combined ] || fail "candidate"
    [ "$HW_REMOTE_TMP" = utr-gw-combined ] || fail "remote name"
    [ "$HW_MAP" = 1 ] || fail "map mode"
    [ "$HW_ELF" = both ] || fail "elf kind"
    [ "$HW_STACK" = 1 ] || fail "stack mode"
    [ "${HW_BAD:-0}" = 1 ] || fail "invalid password mode"
    [ "${HW_RECONCILE:-0}" = 1 ] || fail "reconcile mode"
    [ -n "${HW_ARCHIVE_SERVICE:-}" ] || fail "archive service"
    [ -n "${HW_ARCHIVE_APPLY:-}" ] || fail "archive apply"
  fi

  apply_host_test_overrides
  trap on_exit EXIT
  trap 'exit 130' INT
  trap 'exit 143' TERM
  local_secrets
  prove_archive
  expect_remote baseline 'baseline_ok'
  expect_guards baseline
  pass baseline
  if [ "$MODE" = preflight ]; then
    pass preflight
    exit 0
  fi

  TESTS_STARTED=1
  expect_remote snapshot 'snapshots_ok'
  pass snapshots
  if ! scp -O -o BatchMode=yes -o LogLevel=ERROR \
    "$ROOT/$HW_DIR/utr-enhanced-candidate/runtime/v05/utr-gateway-lan" \
    "utr:/tmp/$HW_REMOTE_TMP"; then
    ssh -o BatchMode=yes -o LogLevel=ERROR utr "rm -f /tmp/$HW_REMOTE_TMP" || true
    fail "scp"
  fi
  SWAP_ATTEMPTED=1
  expect_remote swap 'gateway_swapped'
  pass gateway_swapped
  if [ "$HW_MAP" = 1 ]; then
    expect_remote maps 'maps_ok'
    check_maps
  fi
  unauth_code
  printf 'unauth code=%s\n' "$code"
  [ "$code" = 303 ] || fail "unauth"
  passed_unauth=1
  pass unauth
  basic_code
  printf 'basic code=%s\n' "$code"
  [ "$code" = 200 ] || fail "basic"
  passed_basic=1
  pass basic
  if [ "${HW_BAD:-0}" = 1 ]; then
    bad_code
    printf 'invalid code=%s\n' "$code"
    [ "$code" = 401 ] || fail "invalid password"
    passed_bad=1
    pass invalid
  fi
  expect_remote loopback 'loopback code=200'
  passed_loopback=1
  pass loopback
  if [ "${HW_RECONCILE:-0}" = 1 ]; then
    reconcile_pair
  fi
  exit 0
}

reconcile_pair() {
  local delay inode now svc apply
  delay=${UTR_HW_RECONCILE_SLEEP:-16}
  case "$delay" in
    ''|*[!0-9]*) fail "reconcile wait" ;;
  esac
  svc=$ROOT/$HW_DIR/utr-enhanced-candidate/runtime/service.sh
  apply=$ROOT/$HW_DIR/utr-enhanced-candidate/runtime/v05/apply.sh
  if ! scp -O -o BatchMode=yes -o LogLevel=ERROR "$svc" utr:/tmp/utr-hw-new-service; then
    ssh -o BatchMode=yes -o LogLevel=ERROR utr "rm -f /tmp/utr-hw-new-service" || true
    fail "scp"
  fi
  if ! scp -O -o BatchMode=yes -o LogLevel=ERROR "$apply" utr:/tmp/utr-hw-new-apply; then
    ssh -o BatchMode=yes -o LogLevel=ERROR utr "rm -f /tmp/utr-hw-new-service /tmp/utr-hw-new-apply" || true
    fail "scp"
  fi
  expect_remote scripts 'scripts_staged'
  inode=$(printf '%s\n' "$out" | sed -n 's/^keys_inode://p')
  [ -n "$inode" ] || fail "keys inode"
  sleep "$delay"
  expect_remote reconcile 'reconcile_ok'
  now=$(printf '%s\n' "$out" | sed -n 's/^keys_inode://p')
  [ "$now" = "$inode" ] || fail "keys inode"
  need_line 'keys_unchanged:yes' || fail "reconcile keys"
  passed_reconcile=1
  pass reconcile
}
