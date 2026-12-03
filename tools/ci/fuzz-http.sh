#!/usr/bin/env bash
# Bounded libFuzzer run of the host HTTP parsers. Not a hardware test.
set -euo pipefail
ROOT=$(cd "$(dirname "$0")/../.." && pwd)
cd "$ROOT"
command -v clang >/dev/null
command -v python3 >/dev/null
major=$(clang -dumpversion | cut -d. -f1)
stdlib=$(find /usr/lib/gcc -name 'libstdc++.so' -printf '%h\n' 2>/dev/null | head -1 || true)
if ! dpkg -s "libclang-rt-${major}-dev" >/dev/null 2>&1 || [[ -z "$stdlib" ]]; then
  sudo apt-get update
  sudo apt-get install -y "libclang-rt-${major}-dev" g++
  stdlib=$(find /usr/lib/gcc -name 'libstdc++.so' -printf '%h\n' | head -1)
fi
if [[ -z "$stdlib" ]]; then
  echo "libstdc++.so not found; HTTP parser fuzz cannot link" >&2
  exit 1
fi
out=$ROOT/build/fuzz
rm -rf "$out"
mkdir -p "$out"
python3 "$ROOT/tools/ci/prepare-http-fuzz.py" "$out"
clang -O1 -g -std=gnu11 --gcc-install-dir="$stdlib" \
  -Wall -Wextra -Wformat=2 -Wformat-security \
  -Wno-unused-function -Wno-misleading-indentation \
  -fsanitize=fuzzer,address,undefined -fno-omit-frame-pointer \
  -I "$out" -I "$ROOT/web" \
  "$ROOT/tools/fuzz/http_parser_fuzz.c" -o "$out/http_parser_fuzz"
rm -rf "$out/corpus"
cp -a "$ROOT/tools/fuzz/corpus" "$out/corpus"
"$out/http_parser_fuzz" "$out/corpus" \
  -dict="$ROOT/tools/fuzz/http.dict" \
  -max_len=8192 \
  -max_total_time=20 \
  -timeout=10 \
  -rss_limit_mb=1024
echo "HTTP parser fuzz finished (20 second budget, ASan, UBSan)."
