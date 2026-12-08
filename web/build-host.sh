#!/usr/bin/env bash
# Cross-compile utr-web and utr-gateway-lan from src/shipped.
# The compiler lines are the tail of web/utr-v90-install.sh, unchanged.
# Shell scripts still come from web/replay-runtime.py.
# Does not SSH and does not read auth.h.
set -euo pipefail
umask 077

WEB=$(cd "$(dirname "$0")" && pwd)
REPO=$(cd "$WEB/.." && pwd)
OUT=$REPO/build/host
CC_BIN=${CC:-arm-linux-gnueabihf-gcc}

if ! command -v "$CC_BIN" >/dev/null 2>&1; then
  echo "Missing $CC_BIN." >&2
  echo "Install the Debian/Ubuntu package gcc-arm-linux-gnueabihf, then run ./web/build-host.sh from the repository root." >&2
  exit 1
fi
command -v python3 >/dev/null
command -v gzip >/dev/null

mkdir -p "$OUT"
find "$OUT" -mindepth 1 -maxdepth 1 -exec rm -rf {} +

python3 - "$REPO" "$OUT" <<'PY'
import sys
from pathlib import Path
repo = Path(sys.argv[1])
sys.path.insert(0, str(repo / 'tools'))
import shipped_sources
shipped_sources.compile_canonical(Path(sys.argv[2]))
PY

cd "$OUT"
test -f utr-web
test -f utr-web.gz
test -f utr-gateway-lan
gzip -t utr-web.gz
# The 9.0 gateway rewrite removes the gitignored credential header.
grep -q 'auth-token' gateway.c
if grep -q 'ADMIN_AUTH' gateway.c || grep -q '#include "auth.h"' gateway.c; then
  echo 'gateway rewrite still depends on auth.h' >&2
  exit 1
fi

python3 "$WEB/replay-runtime.py" "$OUT"

echo "arm-linux-gnueabihf-gcc: $($CC_BIN --version | head -1)"
echo "Built $OUT/utr-web"
echo "Built $OUT/utr-web.gz"
echo "Built $OUT/utr-gateway-lan"
