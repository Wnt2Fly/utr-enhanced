#!/usr/bin/env bash
set -Eeuo pipefail
umask 077
ROOT=$(cd "$(dirname "$0")/.." && pwd)
cd "$ROOT/web"
OUT="$HOME/utr-test-results/$(date +%Y%m%d-%H%M%S)-$$"
VENV="$HOME/.local/share/utr-dev/venv"
case "${1:-all}" in
 setup) sudo apt-get install -y python3-venv unzip openssl; python3 -m venv "$VENV"; "$VENV/bin/pip" install 'playwright==1.51.0'; "$VENV/bin/python" -m playwright install --with-deps chromium;;
 test) ./utr-v80-test.sh;;
 display) ./utr-v80-test.sh --display;;
 controls) ./utr-v80-test.sh --controls;;
 backup) "$ROOT/tools/backup80.sh";;
 native) "$ROOT/tools/native80.sh";;
 gallery|crash)
   mkdir -p "$OUT"; args=(); [[ "$1" != crash ]] || args+=(--crash)
   rc=0; "$VENV/bin/python" "$ROOT/tools/lcd-gallery.py" "$OUT" "${args[@]}" | tee "$OUT/lcd-report.txt" || rc=1
   mkdir -p /mnt/d/utr-test-results; cp -r "$OUT" /mnt/d/utr-test-results/
   echo "Private results: $OUT"; exit "$rc";;
 browser|screenshots|all)
   mkdir -p "$OUT"; rc=0
   if [[ ${1:-all} == all ]]; then ./utr-v80-test.sh | tee "$OUT/api-report.txt" || rc=1; fi
   "$VENV/bin/python" "$ROOT/tools/browser.py" "$OUT" | tee "$OUT/browser-report.txt" || rc=1
   echo "Private results: $OUT"
   mkdir -p /mnt/d/utr-test-results
   cp -r "$OUT" /mnt/d/utr-test-results/
   echo "Windows results: D:\\utr-test-results\\${OUT##*/}"
   exit "$rc";;
 *) echo 'Usage: utr-dev.sh setup|test|display|controls|backup|native|browser|screenshots|all|gallery|crash'; exit 2;;
esac
