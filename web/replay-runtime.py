#!/usr/bin/env python3
"""Replay checked-in installer patches for the 9.0 shell scripts.

Each upgrade script from v0.5 through v9.0 is applied in order. Slices stop
before any SSH or router copy. display30.sh and tools30.sh are the full v9.0
heredocs. service.sh was last rewritten by utr-v06-install.sh; later installers
copy it unchanged.
"""
import os
import shutil
import subprocess
import sys
import tempfile
from pathlib import Path

WEB = Path(__file__).resolve().parent
ORDER = ['05', '06', '09', '10', '11', '20', '30', '40', '50', '60', '79', '80', '90', '90s']
PUBLISH = [
    'status.sh', 'action.sh', 'health09.sh', 'service.sh', 'apply.sh',
    'connect20.sh', 'scan20.sh', 'scan11.sh', 'recovery11.sh', 'settings',
]


def load(ver):
    return (WEB / f'utr-v{ver}-install.sh').read_text()


def cut(text, start, end):
    i = text.find(start)
    j = text.find(end, i if i >= 0 else 0)
    if i < 0 or j < 0 or j <= i:
        raise SystemExit(f'installer slice not found: {start!r} .. {end!r}')
    body = text[i:j]
    if '\nssh ' in body or '\nscp ' in body or ' utr:' in '\n' + body:
        raise SystemExit('refusing a slice that reaches the router')
    return body


def heredoc(text, name, marker):
    opener = f"cat > {name} <<'{marker}'\n"
    i = text.find(opener)
    if i < 0:
        raise SystemExit(f'missing heredoc {name}')
    start = i + len(opener)
    end = text.find(f'\n{marker}\n', start)
    if end < 0:
        raise SystemExit(f'unterminated heredoc {name}')
    return text[start:end + 1]


def slices():
    out = {}
    out['05'] = cut(load('05'), "cat > status.sh <<'SH'\n", "\n# Rollback is retained")
    out['06'] = cut(load('06'), "cp ../original/status.sh status.sh\n", "\ncat > \"$REL/rollback.sh\"")
    out['09'] = cut(load('09'), "cp ../original/status.sh status.sh\n", "\ncat > \"$REL/rollback.sh\"")
    out['10'] = cut(load('10'), "cp ../original/status.sh status.sh\n", "\ncat > \"$REL/rollback.sh\"")
    out['11'] = cut(load('11'), "cp ../original/status.sh status.sh\n", "\n# Rollback helper")
    out['20'] = cut(load('20'), "cp ../original/status.sh status.sh\n", "\n# Private rollback")
    out['30'] = cut(load('30'), "cp ../original/status.sh status.sh\n", "\nfor f in status.sh action.sh health09.sh display30.sh tools30.sh; do sh -n")
    for ver in ['40', '50', '60', '79', '80', '90']:
        out[ver] = cut(load(ver), "cp ../original/", "\nfor f in status.sh action.sh health09.sh display30.sh tools30.sh; do sh -n")
    out['90s'] = cut(load('90'), "cp ../original/service.sh service.sh\n", "\n# Backup and recovery only replace")
    return out


def main():
    if len(sys.argv) != 2:
        raise SystemExit('usage: replay-runtime.py OUTPUT_DIR')
    dest = Path(sys.argv[1])
    dest.mkdir(parents=True, exist_ok=True)
    parts = slices()
    tools30_v30 = heredoc(load('30'), 'tools30.sh', 'TOOLS')
    v90 = load('90')
    state = {}
    env = os.environ.copy()
    env['ROOT'] = str(WEB)
    with tempfile.TemporaryDirectory(prefix='utr-replay-') as tmp:
        root = Path(tmp)
        for ver in ORDER:
            work = root / 'work'
            orig = root / 'original'
            if work.exists():
                shutil.rmtree(work)
            if orig.exists():
                shutil.rmtree(orig)
            work.mkdir()
            orig.mkdir()
            for name, text in state.items():
                (orig / name).write_text(text)
            if ver == '40':
                (orig / 'tools30.sh').write_text(tools30_v30)
            script = parts[ver]
            run = subprocess.run(
                ['bash', '-euo', 'pipefail', '-c', script],
                cwd=work, env=env, text=True, capture_output=True,
            )
            if run.returncode != 0:
                sys.stderr.write(run.stdout)
                sys.stderr.write(run.stderr)
                raise SystemExit(f'installer slice v{ver} failed')
            for path in work.iterdir():
                if path.is_file():
                    state[path.name] = path.read_text()
    missing = [name for name in PUBLISH if name not in state]
    if missing:
        raise SystemExit('replay did not produce ' + ', '.join(missing))
    state['display30.sh'] = heredoc(v90, 'display30.sh', 'DISPLAY')
    state['tools30.sh'] = heredoc(v90, 'tools30.sh', 'TOOLS')
    status = state['status.sh']
    for mark in ('@@ tunnel80', '@@ guard93', '@@ lan50', '@@ lcm30'):
        if status.count(mark) != 1:
            raise SystemExit(f'status.sh marker {mark} count is {status.count(mark)}')
    if 'utr90-save' not in state['action.sh']:
        raise SystemExit('action.sh is missing the v9.0 save path')
    if 'UTR_RC3_GUARD_BEGIN' not in state['health09.sh']:
        raise SystemExit('health09.sh is missing the v9.0 guard')
    if 'UTR_RC3_BOOT_BEGIN' not in state['service.sh']:
        raise SystemExit('service.sh is missing the early-boot guard')
    if 'mv "$tmp" /etc/dropbear/authorized_keys' not in state['service.sh']:
        raise SystemExit('service.sh is missing the key restore')
    names = PUBLISH + ['display30.sh', 'tools30.sh']
    for name in names:
        path = dest / name
        path.write_text(state[name])
        if name.endswith('.sh'):
            subprocess.run(['bash', '-n', str(path)], check=True)
        print(f'Wrote {path}')


if __name__ == '__main__':
    main()
