#!/usr/bin/env python3
"""Capture the sources the current host build compiles.

The generator is the compile section of web/utr-v90-install.sh.
web/build-host.sh compiles src/shipped with that section's compiler tail.
Nothing here rewrites the installer, talks to a router, or changes compiler flags.
"""
import os
import shutil
import subprocess
import sys
import tempfile
from pathlib import Path

ROOT = Path(__file__).resolve().parents[1]
WEB = ROOT / 'web'
INSTALLER = WEB / 'utr-v90-install.sh'
SHIPPED = ROOT / 'src' / 'shipped'
RUNTIME = ROOT / 'src' / 'runtime'

START = 'cp "$ROOT/gateway.c" "$ROOT/gateway-stub.c" .\n'
END = "cat > display30.sh <<'DISPLAY'\n"
CC_ASSIGN = 'CC=arm-linux-gnueabihf-gcc\n'
NEEDLES = (
    'CC=arm-linux-gnueabihf-gcc\n',
    '-o utr-web backend.c\n',
    '-o utr-gateway-lan gateway.c gateway-stub.so\n',
    'python3 "$ROOT/patch-gateway90.py" gateway.c\n',
)

# Files the compiler reads. loop90.h stays at web/loop90.h and is copied
# beside backend.c by the generator. session90.h and login90.html are
# inserted into gateway.c by patch-gateway90.py.
COMPILE_INPUTS = (
    'gateway.c',
    'gateway-stub.c',
    'backend.c',
    'page.h',
    'font40.h',
    'renderer40.h',
    'index.html',
)

# Shell the host replay writes. The default settings file is stored under
# another name because the repository gitignore ignores every file named
# settings.
RUNTIME_FILES = {
    'status.sh': 'status.sh',
    'action.sh': 'action.sh',
    'health09.sh': 'health09.sh',
    'service.sh': 'service.sh',
    'apply.sh': 'apply.sh',
    'connect20.sh': 'connect20.sh',
    'scan20.sh': 'scan20.sh',
    'scan11.sh': 'scan11.sh',
    'recovery11.sh': 'recovery11.sh',
    'display30.sh': 'display30.sh',
    'tools30.sh': 'tools30.sh',
    'settings': 'settings.expected',
}

BINARIES = ('utr-web', 'utr-web.gz', 'utr-gateway-lan', 'gateway-stub.so')


def extract_compile_body(src):
    start = src.find(START)
    end = src.find(END)
    if start < 0 or end < 0 or end <= start:
        raise SystemExit('utr-v90-install.sh compile section not found')
    body = src[start:end]
    if 'ssh ' in body or 'scp ' in body or '../original' in body or 'utr:' in body:
        raise SystemExit('refusing compile section that reaches the router')
    for needle in NEEDLES:
        if needle not in body:
            raise SystemExit('compile section is missing expected step: ' + needle.strip())
    if CC_ASSIGN not in body or '\n$CC ' not in body:
        raise SystemExit('compile section has no compiler invocation')
    return body


def load_compile_body():
    return extract_compile_body(INSTALLER.read_text())


def source_script(body):
    """Generator text that writes sources and stops before the first $CC."""
    invoke = body.find('\n$CC ')
    if invoke < 0:
        raise SystemExit('compile section has no compiler invocation')
    script = body[:invoke + 1]
    if '$CC ' in script:
        raise SystemExit('source capture still contains a compiler invocation')
    return script


def compile_tail(body):
    """Installer text from the compiler assignment through the link lines."""
    assign = body.find(CC_ASSIGN)
    if assign < 0:
        raise SystemExit('compile section lost the compiler assignment')
    tail = body[assign:]
    if not tail.startswith(CC_ASSIGN):
        raise SystemExit('compiler assignment is not the tail start')
    return tail


def run_bash(script, cwd):
    cwd.mkdir(parents=True, exist_ok=True)
    fd, name = tempfile.mkstemp(prefix='utr-compile-', suffix='.sh')
    os.close(fd)
    path = Path(name)
    try:
        path.write_text(script)
        env = os.environ.copy()
        env['ROOT'] = str(WEB)
        # The installer assigns CC itself. Do not let a host override change it.
        env.pop('CC', None)
        proc = subprocess.run(
            ['bash', '-euo', 'pipefail', str(path)],
            cwd=cwd,
            env=env,
            text=True,
            capture_output=True,
        )
    finally:
        path.unlink(missing_ok=True)
    if proc.returncode != 0:
        sys.stderr.write(proc.stdout)
        sys.stderr.write(proc.stderr)
        raise SystemExit('compile section failed')
    return proc


def emit_sources(dest):
    """Run the generator up to, but not including, the compiler."""
    if dest.exists():
        shutil.rmtree(dest)
    dest.mkdir(parents=True)
    run_bash(source_script(load_compile_body()), dest)


def compile_generated(dest):
    """Run the full generator, including the compiler lines."""
    if dest.exists():
        shutil.rmtree(dest)
    dest.mkdir(parents=True)
    run_bash(load_compile_body(), dest)


def compile_canonical(dest, shipped=SHIPPED):
    """Compile the captured sources with the installer's compiler tail."""
    if dest.exists():
        shutil.rmtree(dest)
    dest.mkdir(parents=True)
    for name in COMPILE_INPUTS:
        shutil.copyfile(shipped / name, dest / name)
    run_bash(compile_tail(load_compile_body()), dest)


def replay_runtime(dest):
    if dest.exists():
        shutil.rmtree(dest)
    dest.mkdir(parents=True)
    proc = subprocess.run(
        [sys.executable, str(WEB / 'replay-runtime.py'), str(dest)],
        text=True,
        capture_output=True,
    )
    if proc.returncode != 0:
        sys.stderr.write(proc.stdout)
        sys.stderr.write(proc.stderr)
        raise SystemExit('runtime replay failed')
    return proc


def mismatched(expected_dir, actual_dir, names):
    bad = []
    for name in names:
        expected = expected_dir / name
        actual = actual_dir / name
        if not expected.is_file() or not actual.is_file():
            bad.append(name)
            continue
        if expected.read_bytes() != actual.read_bytes():
            bad.append(name)
    return bad


def capture(shipped=SHIPPED, runtime=RUNTIME):
    with tempfile.TemporaryDirectory(prefix='utr-capture-') as tmp:
        tmp = Path(tmp)
        emitted = tmp / 'sources'
        emit_sources(emitted)
        replay = tmp / 'runtime'
        replay_runtime(replay)
        shipped.mkdir(parents=True, exist_ok=True)
        for name in COMPILE_INPUTS:
            target = shipped / name
            target.write_bytes((emitted / name).read_bytes())
        runtime.mkdir(parents=True, exist_ok=True)
        for generated, tracked in RUNTIME_FILES.items():
            (runtime / tracked).write_bytes((replay / generated).read_bytes())
        loop = (emitted / 'loop90.h').read_bytes()
        tracked_loop = (WEB / 'loop90.h').read_bytes()
        if loop != tracked_loop:
            raise SystemExit('generator loop90.h is not web/loop90.h')
    print(f'Captured compile inputs in {shipped}')
    print(f'Captured runtime scripts in {runtime}')


if __name__ == '__main__':
    if sys.argv[1:] != ['--capture']:
        raise SystemExit('usage: shipped_sources.py --capture')
    capture()
