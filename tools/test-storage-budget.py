#!/usr/bin/env python3
"""Shared storage budget, staged compressed projection, and slot geometry."""
import gzip
import io
import os
import subprocess
import tarfile
import tempfile
from pathlib import Path

ROOT = Path(__file__).resolve().parents[1]
BUDGET_SH = ROOT / 'tools' / 'storage-budget.sh'
PROJECT_SH = ROOT / 'tools' / 'project-storage.sh'


def assignments():
    budget = reserve = None
    for line in BUDGET_SH.read_text().splitlines():
        if line.startswith('UTR_STORAGE_BUDGET='):
            budget = int(line.split('=', 1)[1].strip())
        elif line.startswith('UTR_STORAGE_RESERVE='):
            reserve = int(line.split('=', 1)[1].strip())
    assert budget == 400000 and reserve == 20000
    # Payload ceiling stays under one erase-aligned slot after a full erase
    # block of slack: 1048576/2 - 65536 = 458752.
    assert budget - reserve <= (1048576 // 2) - 65536
    return budget, reserve


def code_lines(path):
    return '\n'.join(
        line for line in path.read_text().splitlines()
        if not line.strip().startswith('#')
    )


def test_callers_share_the_constants():
    budget, reserve = assignments()
    install = (ROOT / 'web/utr-v90-install.sh').read_text()
    stock = (ROOT / 'tools/stock90.sh').read_text()
    release = (ROOT / 'tools/release90.sh').read_text()
    save = (ROOT / 'web/save90.py').read_text()
    assert '. "$ROOT/../tools/storage-budget.sh"' in install
    assert '. "$ROOT/tools/storage-budget.sh"' in stock
    assert 'project-storage.sh' in install
    assert 'apply.sh connect20.sh service.sh lcd-recover40.sh' in install
    assert 'CUR+NEW-OLD' not in install
    assert 'Conservative storage precheck failed' not in install
    assert '350000' not in code_lines(ROOT / 'web/utr-v90-install.sh')
    assert 'BUDGET=$UTR_STORAGE_BUDGET; RESERVE=$UTR_STORAGE_RESERVE;' in install
    assert '[ $((n+c+RESERVE)) -le "$BUDGET" ]' in install
    measure = install.index('could not measure the staged configuration')
    assert measure < install.index('trap rollback ERR')
    assert 'PRE-DEPLOYMENT ABORT: flash write was not started' in install
    assert "storage_fits \"$n\" 'before flash was written'" in stock
    assert 'Missing lcd-recover40.sh' in stock
    assert 'v05/lcd-recover40.sh' in stock
    assert 'LCD recovery helper is not on the router' in release
    assert 'then scp -q -O "utr:$B/v05/lcd-recover40.sh"' not in release
    assert 'tools/storage-budget.sh' in save
    for path in (
        ROOT / 'web/utr-v90-install.sh',
        ROOT / 'tools/stock90.sh',
        ROOT / 'tools/release90.sh',
        ROOT / 'tools/project-storage.sh',
        ROOT / 'web/save90.py',
        BUDGET_SH,
    ):
        assert 'cfgmtd -n' not in code_lines(path), path
    # Historical upgrade scripts keep the limits they shipped with.
    assert '350000' in (ROOT / 'web/utr-v80-install.sh').read_text()
    assert '300000' in (ROOT / 'web/utr-v30-install.sh').read_text()
    assert budget == 400000 and reserve == 20000


def test_storage_fits_boundaries():
    script = r'''
set -euo pipefail
. "$1"
out=$(storage_fits 324014)
printf '%s\n' "$out"
storage_fits 380000 >/dev/null
if storage_fits 380001 >/dev/null; then exit 1; fi
'''
    good = subprocess.run(
        ['bash', '-c', script, 'bash', str(BUDGET_SH)],
        capture_output=True, text=True,
    )
    assert good.returncode == 0, (good.returncode, good.stdout, good.stderr)
    assert good.stdout.strip() == 'Storage projection: 324014 bytes; with reserve: 344014 / 400000 bytes'
    assert 'PRE-DEPLOYMENT ABORT: storage precheck failed before application files were replaced and before flash was written.' in good.stderr
    bad = subprocess.run(
        ['bash', '-c', '. "$1"; storage_fits no', 'bash', str(BUDGET_SH)],
        capture_output=True, text=True,
    )
    assert bad.returncode != 0
    assert 'storage measurement was not a byte count' in bad.stderr


def gz_tar(members):
    raw = io.BytesIO()
    with tarfile.open(fileobj=raw, mode='w') as tar:
        for name, data in members:
            info = tarfile.TarInfo(name)
            info.size = len(data)
            info.mtime = 0
            tar.addfile(info, io.BytesIO(data))
    return len(gzip.compress(raw.getvalue(), mtime=0))


def test_duplicate_service_compresses():
    body = b'echo persistent watchdog line\n' * 2000
    one = gz_tar([('persistent/utr-enhanced/service.sh', body)])
    two = gz_tar([
        ('persistent/utr-enhanced/service.sh', body),
        ('persistent/utr-enhanced/v05/service.sh', body),
    ])
    assert two > one
    assert two - one < len(body) // 2, (two - one, len(body))


OVERLAY_NAMES = (
    'utr-web.gz', 'utr-gateway-lan', 'status.sh', 'action.sh', 'health09.sh',
    'display30.sh', 'tools30.sh', 'apply.sh', 'connect20.sh', 'lcd-recover40.sh',
    'service.sh',
)


def run_project(src, cfg, overlay, dump, keep='1'):
    env = os.environ.copy()
    env.update({
        'UTR_PERSISTENT_SRC': str(src),
        'UTR_CFG_FILE': str(cfg),
        'UTR_OVERLAY': str(overlay),
        'UTR_PROJECT_DUMP': str(dump),
        'UTR_PROJECT_KEEP': keep,
    })
    return subprocess.run(
        ['sh', str(PROJECT_SH)], capture_output=True, text=True, env=env,
    )


def test_project_storage_stages_both_copies():
    with tempfile.TemporaryDirectory() as td:
        tmp = Path(td)
        src = tmp / 'src' / 'persistent'
        v05 = src / 'utr-enhanced' / 'v05'
        v05.mkdir(parents=True)
        (src / 'utr-enhanced' / 'service.sh').write_bytes(b'old service\n' * 50)
        (v05 / 'service.sh').write_bytes(b'old v05\n')
        (v05 / 'auth-token').write_bytes(b'legacy-token')
        (v05 / 'settings').write_bytes(b'hide24=0\n')
        (v05 / 'keep-me').write_bytes(b'native-ish')
        cfg = tmp / 'system.cfg'
        cfg.write_bytes(b'k=v\n' * 20)
        overlay = tmp / 'overlay'
        overlay.mkdir()
        service = b'# service\n' + b'echo persistent watchdog\n' * 400
        (overlay / 'service.sh').write_bytes(service)
        for name in OVERLAY_NAMES:
            if name != 'service.sh':
                (overlay / name).write_bytes(name.encode() + b'\n')
        dump = tmp / 'dump'
        result = run_project(src, cfg, overlay, dump)
        assert result.returncode == 0, (result.returncode, result.stdout, result.stderr)
        measured = int(result.stdout.strip())
        staged = dump / 'persistent' / 'utr-enhanced'
        assert (staged / 'service.sh').read_bytes() == service
        assert (staged / 'v05' / 'service.sh').read_bytes() == service
        assert (staged / 'v05' / 'settings').read_bytes() == b'hide24=0\n'
        assert (staged / 'v05' / 'keep-me').read_bytes() == b'native-ish'
        assert (staged / 'v05' / 'lcd-recover40.sh').read_bytes() == b'lcd-recover40.sh\n'
        assert len((staged / 'v05' / 'auth-token').read_bytes()) == 100
        assert len((staged / 'v05' / 'auth-secret').read_bytes()) == 64
        assert measured > cfg.stat().st_size
        raw = sum(path.stat().st_size for path in staged.rglob('*') if path.is_file())
        assert measured < raw + cfg.stat().st_size

        token = 'p2$' + ('ab' * 16) + '$' + ('cd' * 32)
        (v05 / 'auth-token').write_bytes(token.encode())
        (v05 / 'auth-secret').write_bytes(b's' * 32)
        dump2 = tmp / 'dump-kept'
        kept = run_project(src, cfg, overlay, dump2)
        assert kept.returncode == 0, (kept.returncode, kept.stdout, kept.stderr)
        staged = dump2 / 'persistent' / 'utr-enhanced'
        assert (staged / 'v05' / 'auth-token').read_bytes() == token.encode()
        assert (staged / 'v05' / 'auth-secret').read_bytes() == b's' * 32

        missing = overlay / 'lcd-recover40.sh'
        missing.unlink()
        failed = run_project(src, cfg, overlay, tmp / 'dump-missing')
        assert failed.returncode != 0


def test_shell_syntax():
    for path in (
        BUDGET_SH, PROJECT_SH,
        ROOT / 'web/utr-v90-install.sh',
        ROOT / 'tools/stock90.sh',
        ROOT / 'tools/release90.sh',
    ):
        program = 'bash' if path.suffix == '.sh' and path.name != 'project-storage.sh' else 'sh'
        if path.name == 'storage-budget.sh':
            program = 'bash'
        result = subprocess.run([program, '-n', str(path)], capture_output=True, text=True)
        assert result.returncode == 0, (path, result.stderr)


if __name__ == '__main__':
    test_callers_share_the_constants()
    test_storage_fits_boundaries()
    test_duplicate_service_compresses()
    test_project_storage_stages_both_copies()
    test_shell_syntax()
    print('PASS storage budget, staged projection, and slot geometry')
