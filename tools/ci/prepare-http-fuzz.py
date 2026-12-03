#!/usr/bin/env python3
"""Stage host-only HTTP fuzz sources under build/fuzz. Does not edit tracked sources."""
import sys
from pathlib import Path

ROOT = Path(__file__).resolve().parents[2]
INSTALLER = ROOT / "web" / "utr-v90-install.sh"
MARKER = "static int length20("
END = "return len;}"


def main() -> None:
    if len(sys.argv) != 2:
        raise SystemExit("usage: prepare-http-fuzz.py BUILD_DIR")
    out = Path(sys.argv[1])
    out.mkdir(parents=True, exist_ok=True)
    text = INSTALLER.read_text()
    start = text.find(MARKER)
    if start < 0 or text.find(MARKER, start + 1) >= 0:
        raise SystemExit("length20 splice is missing or not unique")
    end = text.find(END, start)
    if end < 0:
        raise SystemExit("length20 splice has no return len;")
    func = text[start : end + len(END)]
    if "content-length:" not in func or "len>256" not in func:
        raise SystemExit("length20 splice does not match the expected parser")
    (out / "length20.inc").write_text(func + "\n")
    secret = out / "auth-secret"
    loop = (ROOT / "web" / "loop90.h").read_text()
    old = '"/etc/persistent/utr-enhanced/v05/auth-secret"'
    if loop.count(old) != 1:
        raise SystemExit("loop90 token path is missing or not unique")
    new = '"' + secret.as_posix() + '"'
    (out / "loop90.h").write_text(loop.replace(old, new, 1))


if __name__ == "__main__":
    main()
