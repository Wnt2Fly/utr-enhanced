#!/usr/bin/env python3
"""High-confidence secret scan of the tracked tree.

Prints the path and the pattern name, never the matched text.
This is not tools/audit-beta.py and it is not a history or image review.
"""
import re
import subprocess
import sys
from pathlib import Path

ROOT = Path(__file__).resolve().parents[2]
PATTERNS = (
    ("private key", re.compile(rb"-----BEGIN (?:[A-Z0-9 ]+ )?PRIVATE KEY-----")),
    ("GitHub token", re.compile(rb"(?:gh[pousr]_[A-Za-z0-9]{30,}|github_pat_[A-Za-z0-9_]{40,})")),
    ("cloud key", re.compile(rb"AKIA[A-Z0-9]{16}")),
    ("encoded admin credential", re.compile(rb"YWRtaW46[A-Za-z0-9+/]{24,}")),
)
NAME = re.compile(
    r"(?i)(?:^|/)(?:auth-token|admin-password|system\.cfg|[^/]+\.key|[^/]+\.pem|"
    r"profiles\.json|persistent\.tar\.gz)$"
)
SKIP_SUFFIX = {
    ".png", ".jpg", ".jpeg", ".gif", ".webp", ".gz", ".xz", ".so", ".o",
}


def tracked():
    out = subprocess.check_output(["git", "ls-files", "-z"], cwd=ROOT)
    return [p for p in out.decode().split("\0") if p]


def main() -> None:
    hits = 0
    for rel in tracked():
        path = ROOT / rel
        if not path.is_file():
            continue
        if NAME.search(rel):
            print("REVIEW sensitive filename", rel)
            hits += 1
        if path.suffix.lower() in SKIP_SUFFIX:
            continue
        data = path.read_bytes()
        if b"\0" in data[:8192]:
            continue
        for label, pattern in PATTERNS:
            if pattern.search(data):
                print("REVIEW", label, rel)
                hits += 1
    if hits:
        print(f"Working-tree secret scan: {hits} findings.")
        sys.exit(1)
    print("Working-tree secret scan: no high-confidence findings.")


if __name__ == "__main__":
    main()
