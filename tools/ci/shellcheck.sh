#!/usr/bin/env bash
# ShellCheck warning ratchet. Errors always fail. New warnings fail.
# The baseline is pre-existing findings, not a clean result for those lines.
set -euo pipefail
ROOT=$(cd "$(dirname "$0")/../.." && pwd)
cd "$ROOT"
command -v shellcheck >/dev/null
command -v python3 >/dev/null
out=$(mktemp)
trap 'rm -f "$out"' EXIT
while IFS= read -r f; do
  [[ -f "$f" ]] || continue
  if head -n 1 "$f" | grep -q '^#!'; then
    shellcheck --severity=warning -f gcc "$f" >>"$out" || true
  else
    shellcheck -s sh --severity=warning -f gcc "$f" >>"$out" || true
  fi
done < <(git ls-files '*.sh')
python3 - "$out" "$ROOT/tools/ci/shellcheck-baseline.txt" << 'PY'
import sys
from collections import Counter
from pathlib import Path
findings = Path(sys.argv[1]).read_text().splitlines()
baseline_path = Path(sys.argv[2])
errors = []
counts = Counter()
for line in findings:
    if not line.strip():
        continue
    try:
        meta, rest = line.rsplit("[", 1)
        code = rest.rstrip("]")
        path, _line, _col, severity, _msg = meta.split(":", 4)
    except ValueError:
        raise SystemExit("unparsed shellcheck line: " + line)
    severity = severity.strip()
    if severity == "error":
        errors.append(line)
    elif severity == "warning":
        counts[(path, code)] += 1
    else:
        raise SystemExit("unexpected shellcheck severity: " + line)
baseline = {}
for raw in baseline_path.read_text().splitlines():
    raw = raw.strip()
    if not raw or raw.startswith("#"):
        continue
    path, code, count = raw.split()
    baseline[(path, code)] = int(count)
failed = False
if errors:
    failed = True
    print("ShellCheck errors:")
    print("\n".join(errors))
for key, count in sorted(counts.items()):
    allowed = baseline.get(key, 0)
    if count > allowed:
        failed = True
        print(f"new ShellCheck warning {key[0]} {key[1]}: {count} > baseline {allowed}")
if failed:
    raise SystemExit(1)
print(f"ShellCheck: {len(errors)} errors, {sum(counts.values())} baselined warnings, no new warnings.")
PY
