#!/usr/bin/env bash
# Host C warnings and cppcheck. Does not cross-compile and does not claim the
# freestanding gateway is warning-clean under a host libc.
set -euo pipefail
ROOT=$(cd "$(dirname "$0")/../.." && pwd)
cd "$ROOT"
command -v gcc >/dev/null
command -v cppcheck >/dev/null
command -v python3 >/dev/null

strict=(
  -std=gnu11
  -Wall -Wextra -Wformat=2 -Wformat-security
  -Werror
  -fsyntax-only
)
for src in web/utr-web.c web/test.c; do
  echo "warnings $src"
  gcc "${strict[@]}" "$src"
done

out=$ROOT/build/fuzz-analyze
rm -rf "$out"
mkdir -p "$out"
python3 "$ROOT/tools/ci/prepare-http-fuzz.py" "$out"
echo "warnings HTTP parser translation unit"
gcc "${strict[@]}" \
  -Wno-unused-function -Wno-misleading-indentation \
  -I "$out" -I "$ROOT/web" \
  "$ROOT/tools/fuzz/http_parser_fuzz.c"

# Cppcheck inlines the short S90_TOKEN literal and then reports an
# out-of-bounds index on the general path-length check. The three ids below
# are that false positive. Any other warning still fails this job.
echo "cppcheck"
cppcheck --std=c11 --enable=warning,portability,performance \
  --error-exitcode=1 \
  --suppress=missingIncludeSystem \
  --suppress=missingInclude \
  --suppress=arrayIndexOutOfBoundsCond:web/session90.h:92 \
  --suppress=arrayIndexOutOfBoundsCond:web/session90.h:93 \
  --suppress=arrayIndexThenCheck:web/session90.h:92 \
  web/*.c web/*.h
echo "C analysis finished."
