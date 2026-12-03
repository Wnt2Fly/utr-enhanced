#!/usr/bin/env bash
# Re-run the host C suites with ASan and UBSan by wrapping cc.
# The Python tests keep their own assertions and compiler flags.
set -euo pipefail
ROOT=$(cd "$(dirname "$0")/../.." && pwd)
cd "$ROOT"
command -v gcc >/dev/null
wrap=$(mktemp -d)
trap 'rm -rf "$wrap"' EXIT
cat > "$wrap/cc" << 'EOF'
#!/bin/bash
exec gcc -fsanitize=address,undefined -fno-omit-frame-pointer -g "$@"
EOF
chmod 755 "$wrap/cc"
export ASAN_OPTIONS=halt_on_error=1:detect_leaks=1
export UBSAN_OPTIONS=halt_on_error=1:print_stacktrace=1
PATH="$wrap:$PATH" python3 tools/test-session90.py
PATH="$wrap:$PATH" python3 tools/test-loop90.py
echo "Host sanitizer suites finished."
