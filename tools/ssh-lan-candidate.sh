#!/bin/sh
# Candidate Dropbear listen configuration.
#
# Rewrites a port-22 listen argument to "-p br-lan:22". Every other argument
# is copied. The interface name is fixed. An address is not written.
#
# This script does not execute Dropbear, does not replace that binary, and
# does not write system.cfg, sshd keys, or a system.ssh value. It does not
# signal a running listener.
#
# LAN binding is not the WAN drop. web/guard93.sh still has
# "-A UTR_RC3 -p tcp -m tcp --dport 22 -j DROP" for iptables and ip6tables,
# after returning lo and br-lan. This script does not edit those rules.
#
# If br-lan cannot be confirmed, the script exits and prints no listen line.
# It never prints a wildcard port-22 listen as a fallback.
set -eu

IFACE=br-lan
LISTEN=$IFACE:22

if [ -n "${SSH_LAN_IFACE:-}" ] && [ "$SSH_LAN_IFACE" != "$IFACE" ]; then
  printf '%s\n' "ssh-lan-candidate: listen interface is fixed to $IFACE" >&2
  exit 1
fi

die() {
  printf '%s\n' "ssh-lan-candidate: $*" >&2
  exit 1
}

port22() {
  case "$1" in
    22|*:22) return 0 ;;
    *) return 1 ;;
  esac
}

wild22() {
  case "$1" in
    22|:22|0.0.0.0:22|::22|:::22|'[::]:22'|'[::0]:22') return 0 ;;
  esac
  [ "$1" = '*:22' ] && return 0
  return 1
}

bare_wild() {
  [ "$1" = '*' ] && return 0
  [ "$1" = '0.0.0.0' ] && return 0
  [ "$1" = '::' ] && return 0
  [ "$1" = '[::]' ] && return 0
  [ "$1" = '[::0]' ] && return 0
  return 1
}

require_bind() {
  root=${SSH_LAN_SYSFS:-/sys/class/net}
  [ -d "$root/$IFACE" ] || die "LAN interface $IFACE is absent; refusing a wildcard listen"
}

emit_listen() {
  if [ "$wrote" -eq 0 ]; then
    printf '%s\n' -p "$LISTEN" >> "$out"
    wrote=1
  fi
}

generate() {
  if [ "${1:-}" = --require-bind ]; then
    require_bind
  fi
  out=$(mktemp "${TMPDIR:-/tmp}/ssh-lan-candidate.XXXXXX")
  trap 'rm -f "$out"' EXIT
  : > "$out"
  pending=0
  saw=0
  wrote=0
  while IFS= read -r arg || [ -n "$arg" ]; do
    if [ "$pending" -eq 1 ]; then
      pending=0
      if port22 "$arg"; then
        saw=1
        emit_listen
      elif bare_wild "$arg" || wild22 "$arg"; then
        die "refusing a wildcard listen"
      else
        printf '%s\n' -p "$arg" >> "$out"
      fi
      continue
    fi
    case "$arg" in
      -p)
        pending=1
        ;;
      -p?*)
        rest=${arg#-p}
        if port22 "$rest"; then
          saw=1
          emit_listen
        elif bare_wild "$rest" || wild22 "$rest"; then
          die "refusing a wildcard listen"
        else
          printf '%s\n' "$arg" >> "$out"
        fi
        ;;
      *)
        printf '%s\n' "$arg" >> "$out"
        ;;
    esac
  done
  [ "$pending" -eq 0 ] || die "truncated -p; refusing a wildcard listen"
  [ "$saw" -eq 1 ] || die "stock arguments have no port 22 listen; not adding one"
  while IFS= read -r line || [ -n "$line" ]; do
    if wild22 "$line" || bare_wild "$line"; then
      die "refusing to emit a wildcard listen"
    fi
  done < "$out"
  cat "$out"
}

rollback() {
  [ "${SSH_LAN_SESSION:-}" = open ] || die "rollback refused without a confirmed open LAN SSH session"
  [ "${SSH_STOCK_LISTENER:-}" = running ] || die "rollback refused while the stock listener is not running; a wildcard listen will not be started"
  printf '%s\n' 'action=remove-candidate-only' 'listen=' 'exec='
}

cmd=${1:-}
[ $# -gt 0 ] && shift
case "$cmd" in
  generate) generate "$@" ;;
  check-bind) require_bind; printf '%s\n' "bind=$IFACE" ;;
  rollback) rollback ;;
  *) die "usage: ssh-lan-candidate.sh generate [--require-bind] | check-bind | rollback" ;;
esac
