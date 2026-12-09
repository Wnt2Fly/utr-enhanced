#!/usr/bin/env bash
# Integrated candidate. HMAC bounds, the authorized_keys reconciler, and one
# gateway linked as PIE with immediate binding.
#
# A bare invocation refuses to run. --preflight reads provenance, the ELF, and
# the router baseline. --run swaps that gateway, checks the load address, one
# unauthenticated request, one correct password, one invalid password, one
# loopback request, and two reconciliation intervals, then restores the main
# gateway and the main service scripts. This file does not authorize either
# mode. It does not repeat the earlier independent suites.
set +x
set -euo pipefail
umask 077

HW_LIB_HASH=7394b4438e30e78ada5548e42db933908627b02f447626c1ef1c8f3d93e41f77
HW_NAME=combined
HW_PASS=combined_four
HW_DIR=combined
# Product commit 20314caaa227b43ed1d5d20fb2ca750a592a4c64.
# Attested archive is candidate-build run 48192459319.
# HW_COMMIT is that run's merge commit, refs/pull/33/merge.
# A later candidate build of a script-only commit is not this archive.
HW_GW_HASH=0e18a2a115360b7e669e0b6482ea622eddf8d025b98e2bfab5c0464560ce397d
HW_GW_BYTES=17508
HW_TAR_HASH=b8679d31d5b31264b869a38e743d56cfa5da9e39c706ba08a0465421466c7444
HW_COMMIT=f26f5e65bd69aea6e30ae9eee0cfd78f1b587c19
HW_SOURCE_REF=refs/pull/33/merge
HW_REMOTE_TMP=utr-gw-combined
HW_ELF=both
HW_MAP=1
HW_STACK=1
HW_BAD=1
HW_RECONCILE=1
HW_ARCHIVE_SERVICE=bf44b073ca226f3f95f16c506011f365424b404bb966f92885275b7a44ddbb62
HW_ARCHIVE_APPLY=304c020dcb06b664fbad76fadb36d49f597160d64195935d2bb1c4ace01b0bae
HW_REJECT='551682b6412854482f50fae5c162ece73a701fa5eb0860bbd98fcb4d190b2c60 192f5612aba2e636ad264b62c3825ee142487a9a945b7849d1e5c7e2e85552e1 ae80b79a6497bbc1af4ec11acc623abc71a7a135075ef3ca7741c2ff2f69de3e f2c8b3756d347754efc53c7cf3086d577fae0eaafa36721ec9563090db607d26 a06a06cab836097ebbdc8f8fbc36c5ae6eb434d1a3adc1664db80f798fd9de5c'

: "$HW_NAME" "$HW_PASS" "$HW_DIR" "$HW_GW_HASH" "$HW_GW_BYTES" "$HW_TAR_HASH" \
  "$HW_COMMIT" "$HW_SOURCE_REF" "$HW_REMOTE_TMP" "$HW_ELF" "$HW_MAP" "$HW_STACK" \
  "$HW_BAD" "$HW_RECONCILE" "$HW_ARCHIVE_SERVICE" "$HW_ARCHIVE_APPLY" "$HW_REJECT"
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
