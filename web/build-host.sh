#!/usr/bin/env bash
# Cross-compile utr-web and utr-gateway-lan from tracked sources.
# Replays the local compile section of web/utr-v90-install.sh, then replays
# the checked-in shell-script installers. Does not SSH and does not read auth.h.
set -euo pipefail
umask 077

WEB=$(cd "$(dirname "$0")" && pwd)
REPO=$(cd "$WEB/.." && pwd)
OUT=$REPO/build/host
INSTALLER=$WEB/utr-v90-install.sh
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

python3 - "$INSTALLER" "$OUT/compile.sh" <<'PY'
import sys
from pathlib import Path
src = Path(sys.argv[1]).read_text()
start_mark = 'cp "$ROOT/gateway.c" "$ROOT/gateway-stub.c" .\n'
end_mark = "cat > display30.sh <<'DISPLAY'\n"
start = src.find(start_mark)
end = src.find(end_mark)
if start < 0 or end < 0 or end <= start:
    raise SystemExit('utr-v90-install.sh compile section not found')
body = src[start:end]
if 'ssh ' in body or 'scp ' in body or '../original' in body or 'utr:' in body:
    raise SystemExit('refusing compile section that reaches the router')
needles = (
    'CC=arm-linux-gnueabihf-gcc\n',
    '-o utr-web backend.c\n',
    '-o utr-gateway-lan gateway.c gateway-stub.so\n',
    'python3 "$ROOT/patch-gateway90.py" gateway.c\n',
)
for needle in needles:
    if needle not in body:
        raise SystemExit('compile section is missing expected step: ' + needle.strip())
Path(sys.argv[2]).write_text(body)
PY

export ROOT="$WEB"
cd "$OUT"
bash -euo pipefail compile.sh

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
