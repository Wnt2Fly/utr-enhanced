#!/bin/sh
# Print bytes of a staged persistent archive plus system.cfg.
# Copies the live persistent tree, overlays the upgrade files from
# /tmp/utr-proj-new, and measures tar -czf. Does not call cfgmtd.
# Tests may set UTR_PERSISTENT_SRC, UTR_CFG_FILE, UTR_OVERLAY, and
# UTR_PROJECT_DUMP (a directory under /tmp). UTR_PROJECT_KEEP=1 leaves
# the overlay in place.
set -eu
umask 077
SRC=${UTR_PERSISTENT_SRC:-/etc/persistent}
CFG=${UTR_CFG_FILE:-/tmp/system.cfg}
N=${UTR_OVERLAY:-/tmp/utr-proj-new}
D=$(mktemp -d /tmp/utr-proj.XXXXXX)
cleanup() {
  rm -rf "$D"
  if [ -z "${UTR_PROJECT_KEEP:-}" ]; then
    rm -rf "$N"
  fi
}
trap cleanup EXIT
parent=$(dirname "$SRC")
base=$(basename "$SRC")
tar -C "$parent" -cf - "$base" | tar -C "$D" -xf -
if [ "$base" != persistent ]; then
  mv "$D/$base" "$D/persistent"
fi
B=$D/persistent/utr-enhanced/v05
E=$D/persistent/utr-enhanced
mkdir -p "$B" "$E"
for f in utr-web.gz utr-gateway-lan status.sh action.sh health09.sh display30.sh tools30.sh apply.sh connect20.sh lcd-recover40.sh; do
  cp "$N/$f" "$B/$f"
done
cp "$N/service.sh" "$E/service.sh"
cp "$N/service.sh" "$B/service.sh"
if [ ! -f "$B/auth-token" ] || ! grep -Eq '^p2\$[0-9a-f]{32}\$[0-9a-f]{64}$' "$B/auth-token"; then
  head -c 100 /dev/urandom > "$B/auth-token"
fi
if [ ! -s "$B/auth-secret" ]; then
  head -c 64 /dev/urandom > "$B/auth-secret"
fi
if [ -n "${UTR_PROJECT_DUMP:-}" ]; then
  case "$UTR_PROJECT_DUMP" in
    /tmp/*) ;;
    *) echo 'UTR_PROJECT_DUMP must be under /tmp' >&2; exit 1 ;;
  esac
  rm -rf "$UTR_PROJECT_DUMP"
  mkdir -p "$UTR_PROJECT_DUMP"
  tar -C "$D" -cf - persistent | tar -C "$UTR_PROJECT_DUMP" -xf -
fi
T=$(mktemp /tmp/utr-proj-size.XXXXXX)
tar -czf "$T" -C "$D" persistent
n=$(wc -c < "$T")
c=$(wc -c < "$CFG")
rm -f "$T"
echo $((n + c))
