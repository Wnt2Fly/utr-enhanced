#!/usr/bin/env bash
# Checkpoint 4a. PR 26 PIE gateway only.
#
# A bare invocation refuses to run. --preflight reads provenance, the ELF, and
# the router baseline. --run swaps that one gateway, checks the load address,
# one unauthenticated request, one password request, and one loopback request,
# then restores the main gateway. This file does not authorize either mode.
# It does not start the immediate-binding swap.
set +x
set -euo pipefail
umask 077

HW_LIB_HASH=4b29e3c867b45d8898b8c5ba06e35b91806ffca3db26389dd199511e3e90e393
HW_NAME=pie
HW_PASS=pr26_pie
HW_DIR=pr26
HW_GW_HASH=192f5612aba2e636ad264b62c3825ee142487a9a945b7849d1e5c7e2e85552e1
HW_GW_BYTES=17624
HW_TAR_HASH=da3d3491ae76e1fc9663dc6d5c70a27432194e983ddea71bc72e469237b1e05b
HW_COMMIT=dc003b2fe25c4cd452b51ec879131a602c10116a
HW_SOURCE_REF=refs/pull/26/merge
HW_REMOTE_TMP=utr-gw-pie
HW_ELF='pie'
HW_MAP=1
HW_STACK=0
HW_REJECT='a06a06cab836097ebbdc8f8fbc36c5ae6eb434d1a3adc1664db80f798fd9de5c ae80b79a6497bbc1af4ec11acc623abc71a7a135075ef3ca7741c2ff2f69de3e f2c8b3756d347754efc53c7cf3086d577fae0eaafa36721ec9563090db607d26'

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
