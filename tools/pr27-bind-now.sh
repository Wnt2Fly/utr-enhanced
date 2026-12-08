#!/usr/bin/env bash
# Checkpoint 4b. PR 27 immediate binding only.
#
# A bare invocation refuses to run. --preflight reads provenance, the ELF, and
# the router baseline. The baseline requires the live gateway to already be the
# main candidate, so this does not stack on the PIE gateway. --run swaps that
# one gateway, checks one unauthenticated request, one password request, and
# one loopback request, then restores the main gateway. This file does not
# authorize either mode. It does not start the PIE swap.
set +x
set -euo pipefail
umask 077

HW_LIB_HASH=45bbc070b18516232bff09d6083f76b28f62c7f98ecb8a5782f07e2c10e249d2
HW_NAME=bindnow
HW_PASS=pr27_bind_now
HW_DIR=pr27
HW_GW_HASH=ae80b79a6497bbc1af4ec11acc623abc71a7a135075ef3ca7741c2ff2f69de3e
HW_GW_BYTES=17260
HW_TAR_HASH=26c2b3475eb14fbb0580d4b7f28be12a796517bded1180a99737a502b7b59e7e
HW_COMMIT=ba7ae4c9d79f2b1d28f74bc8b08f84dbaaed873d
HW_SOURCE_REF=refs/pull/27/merge
HW_REMOTE_TMP=utr-gw-now
HW_ELF='exec'
HW_MAP=0
HW_STACK=1
HW_REJECT='192f5612aba2e636ad264b62c3825ee142487a9a945b7849d1e5c7e2e85552e1 a06a06cab836097ebbdc8f8fbc36c5ae6eb434d1a3adc1664db80f798fd9de5c f2c8b3756d347754efc53c7cf3086d577fae0eaafa36721ec9563090db607d26'

: "$HW_NAME" "$HW_PASS" "$HW_DIR" "$HW_GW_HASH" "$HW_GW_BYTES" "$HW_TAR_HASH" \
  "$HW_COMMIT" "$HW_SOURCE_REF" "$HW_REMOTE_TMP" "$HW_ELF" "$HW_MAP" "$HW_STACK" \
  "$HW_REJECT"
_dir=$(dirname -- "${BASH_SOURCE[0]}")
_lib=$(cd -- "$_dir" >/dev/null && pwd)/hw-gateway-swap.sh
[ -f "$_lib" ] || {
  printf 'FAIL: library missing\n' >&2
  exit 1
}
_got=$(sha256sum "$_lib" | awk 'NR==1 { print $1 }')
[ "$_got" = "$HW_LIB_HASH" ] || {
  printf 'FAIL: library hash\n' >&2
  exit 1
}
# shellcheck source=hw-gateway-swap.sh
source "$_lib"
hw_gateway_main "$@"
