#!/usr/bin/env bash
# Existing host suites. Does not weaken them and does not talk to a router.
set -euo pipefail
ROOT=$(cd "$(dirname "$0")/../.." && pwd)
cd "$ROOT"
if grep -RInE 'action-gh-release|softprops/action-gh-release|gh release create|actions/create-release' .github/workflows; then
  echo "a workflow publishes a GitHub release" >&2
  exit 1
fi
fail=0
for t in tools/test-*.py; do
  echo "== $t"
  python3 "$t" || fail=1
done
exit "$fail"
