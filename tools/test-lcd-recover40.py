#!/usr/bin/env python3
"""Host regressions for independent LCD recovery.

Covers a renderer-only crash while the guard still holds the lock, a
simultaneous renderer and guard crash, stale ownership, pid reuse, and an
active renderer. Also checks stock restoration and continuous playlist restart.
"""
import os
import subprocess
import tempfile
from pathlib import Path

ROOT = Path(__file__).resolve().parents[1]
SCRIPT = ROOT / 'web' / 'lcd-recover40.sh'
PATCH = ROOT / 'web' / 'patch-lcd40.py'
V90 = ROOT / 'web' / 'utr-v90-install.sh'


def stat_line(pid, comm, state, start):
    tail = [state, '1', '1', '1', '0', '-1'] + ['0'] * 13 + [str(start)]
    assert len(tail) == 20
    return f'{pid} ({comm}) ' + ' '.join(tail) + '\n'


def add_proc(proc, pid, comm, state, start):
    directory = proc / str(pid)
    directory.mkdir(parents=True)
    (directory / 'stat').write_text(stat_line(pid, comm, state, start))


def own(path, rows):
    path.write_text(''.join(f'{name} {pid} {start}\n' for name, pid, start in rows))


def run(root, proc, **extra):
    env = os.environ.copy()
    env.update({
        'LCD_PROC': str(proc),
        'LCD_LOCK': str(root / 'display.lock'),
        'LCD_OWN': str(root / 'owned'),
        'LCD_CONT': str(root / 'continuous'),
        'LCD_STOP': str(root / 'stop'),
        'LCD_PLAY': str(root / 'playlist79'),
        'LCD_WEB': str(root / 'missing-web'),
        'LCD_KILL': str(root / 'kill'),
        'LCD_RELAUNCH': f'printf relaunch\\n >> "{root / "relaunch"}"',
    })
    env.update(extra)
    return subprocess.run(['sh', str(SCRIPT)], env=env, capture_output=True, text=True, timeout=5)


def kills(root):
    path = root / 'kills'
    return path.read_text() if path.exists() else ''


def relaunch_count(root):
    path = root / 'relaunch'
    return path.read_text().count('relaunch') if path.exists() else 0


def prepare(tmp):
    root = Path(tmp)
    proc = root / 'proc'
    proc.mkdir()
    (root / 'kill').write_text(
        '#!/bin/sh\n'
        'printf "%s\\n" "$*" >> "$LCD_LOG"\n'
        'pid=$2\n'
        'stat="$LCD_PROC/$pid/stat"\n'
        '[ -f "$stat" ] || exit 0\n'
        "python3 - \"$stat\" <<'PY'\n"
        'import pathlib, sys\n'
        'p = pathlib.Path(sys.argv[1])\n'
        'p.write_text(p.read_text().replace(") T ", ") R ", 1))\n'
        'PY\n'
    )
    (root / 'kill').chmod(0o755)
    return root, proc


def invoke(root, proc):
    env_log = str(root / 'kills')
    result = run(root, proc, LCD_LOG=env_log)
    assert result.returncode == 0, (result.returncode, result.stdout, result.stderr)
    return result


def test_renderer_only_guard_holds_lock():
    import tempfile
    with tempfile.TemporaryDirectory() as tmp:
        root, proc = prepare(tmp)
        add_proc(proc, 42, 'lcm-display', 'T', 1000)
        add_proc(proc, 43, 'ulcmd', 'T', 1001)
        add_proc(proc, 7, 'utr40-guard', 'S', 50)
        own(root / 'owned', [('lcm-display', 42, 1000), ('ulcmd', 43, 1001)])
        (root / 'continuous').write_text('1\n')
        (root / 'playlist79').write_text('B:000000\n1:5\n')
        holder = subprocess.Popen(
            ['flock', '-x', str(root / 'display.lock'), 'sleep', '30'])
        try:
            invoke(root, proc)
        finally:
            holder.kill()
            holder.wait(timeout=5)
        assert kills(root) == ''
        assert relaunch_count(root) == 0
        assert (root / 'owned').is_file()
        assert (root / 'continuous').is_file()
        assert 'T' in (proc / '42' / 'stat').read_text()
        print('PASS single-process crash leaves recovery to the live guard')


def test_simultaneous_crash_restarts_playlist():
    import tempfile
    with tempfile.TemporaryDirectory() as tmp:
        root, proc = prepare(tmp)
        add_proc(proc, 42, 'lcm-display', 'T', 1000)
        add_proc(proc, 43, 'ulcmd', 'T', 1001)
        add_proc(proc, 99, 'other', 'T', 1002)
        own(root / 'owned', [('lcm-display', 42, 1000), ('ulcmd', 43, 1001)])
        (root / 'continuous').write_text('1\n')
        (root / 'playlist79').write_text('B:000000\n1:5\n')
        invoke(root, proc)
        logged = kills(root)
        assert '-CONT 42' in logged and '-CONT 43' in logged
        assert '-CONT 99' not in logged
        assert relaunch_count(root) == 1
        assert not (root / 'owned').exists()
        assert (root / 'continuous').is_file()
        assert ') R ' in (proc / '42' / 'stat').read_text()
        assert ') R ' in (proc / '43' / 'stat').read_text()
        assert ') T ' in (proc / '99' / 'stat').read_text()
        print('PASS simultaneous crash resumes owned processes and restarts the playlist')


def test_stale_ownership_and_markers():
    import tempfile
    with tempfile.TemporaryDirectory() as tmp:
        root, proc = prepare(tmp)
        own(root / 'owned', [('lcm-display', 42, 1000), ('ulcmd', 43, 1001)])
        (root / 'continuous').write_text('1\n')
        invoke(root, proc)
        assert kills(root) == ''
        assert relaunch_count(root) == 0
        assert not (root / 'owned').exists()
        assert not (root / 'continuous').exists()
        print('PASS stale ownership and a playlist marker are cleared without signals')


def test_pid_reuse():
    import tempfile
    with tempfile.TemporaryDirectory() as tmp:
        root, proc = prepare(tmp)
        add_proc(proc, 42, 'lcm-display', 'T', 9000)
        add_proc(proc, 43, 'ulcmd', 'R', 1001)
        own(root / 'owned', [('lcm-display', 42, 1000), ('ulcmd', 43, 1001)])
        (root / 'continuous').write_text('1\n')
        (root / 'playlist79').write_text('B:000000\n1:5\n')
        invoke(root, proc)
        assert '-CONT' not in kills(root)
        assert not (root / 'owned').exists()
        assert ') T ' in (proc / '42' / 'stat').read_text()
        # The reused pid is stopped, so a new playlist must not steal it.
        assert relaunch_count(root) == 0
        assert (root / 'continuous').is_file()
        print('PASS pid reuse does not resume or steal the new process')


def test_active_renderer_flock():
    import tempfile
    with tempfile.TemporaryDirectory() as tmp:
        root, proc = prepare(tmp)
        add_proc(proc, 42, 'lcm-display', 'T', 1000)
        add_proc(proc, 43, 'ulcmd', 'T', 1001)
        add_proc(proc, 8, 'utr40-render', 'R', 70)
        own(root / 'owned', [('lcm-display', 42, 1000), ('ulcmd', 43, 1001)])
        (root / 'continuous').write_text('1\n')
        (root / 'stop').write_text('1\n')
        (root / 'playlist79').write_text('B:000000\n1:5\n')
        holder = subprocess.Popen(
            ['flock', '-x', str(root / 'display.lock'), 'sleep', '30'])
        try:
            invoke(root, proc)
        finally:
            holder.kill()
            holder.wait(timeout=5)
        assert kills(root) == ''
        assert relaunch_count(root) == 0
        assert (root / 'owned').read_text().startswith('lcm-display 42')
        assert (root / 'continuous').is_file() and (root / 'stop').is_file()
        print('PASS an active renderer lock blocks recovery')


def test_stock_restore_and_guard_resume():
    import tempfile
    with tempfile.TemporaryDirectory() as tmp:
        root, proc = prepare(tmp)
        add_proc(proc, 42, 'lcm-display', 'T', 1000)
        add_proc(proc, 43, 'ulcmd', 'T', 1001)
        own(root / 'owned', [('ulcmd', 43, 1001), ('lcm-display', 42, 1000)])
        (root / 'continuous').write_text('1\n')
        (root / 'stop').write_text('1\n')
        (root / 'playlist79').write_text('B:000000\n1:5\n')
        invoke(root, proc)
        assert '-CONT 42' in kills(root) and '-CONT 43' in kills(root)
        assert relaunch_count(root) == 0
        assert not (root / 'owned').exists()
        assert not (root / 'continuous').exists()
        assert not (root / 'stop').exists()
        print('PASS stock restoration resumes natives and does not restart the playlist')

    with tempfile.TemporaryDirectory() as tmp:
        root, proc = prepare(tmp)
        add_proc(proc, 42, 'lcm-display', 'R', 1000)
        add_proc(proc, 43, 'ulcmd', 'S', 1001)
        own(root / 'owned', [('lcm-display', 42, 1000), ('ulcmd', 43, 1001)])
        (root / 'continuous').write_text('1\n')
        (root / 'playlist79').write_text('B:000000\n1:5\n')
        invoke(root, proc)
        assert kills(root) == ''
        assert relaunch_count(root) == 1
        assert not (root / 'owned').exists()
        assert (root / 'continuous').is_file()
        print('PASS a guard that already resumed natives still restarts the playlist')


def test_sources_and_budget():
    text = V90.read_text()
    assert 'static int own40(' in text
    assert 'own40(p,q)||sig40(p,"lcm-display",SIGSTOP)' in text
    assert 'unlink("/tmp/utr40-owned");if(!access(STOP40,F_OK))unlink("/tmp/utr94-continuous")' in text
    assert 'int main(int argc,char**argv)' in text
    assert '--lcd-continue' in text
    assert 'python3 "$ROOT/patch-lcd40.py" service.sh' in text
    assert 'lcd-recover40.sh' in text
    assert 'apply.sh connect20.sh service.sh lcd-recover40.sh' in text
    # The unconditional marker delete is gone; stock restore still removes it.
    assert text.count('unlink("/tmp/utr94-continuous")') == 1
    subprocess.run(['sh', '-n', str(SCRIPT)], check=True)
    subprocess.run(['bash', '-n', str(V90)], check=True)
    with tempfile.TemporaryDirectory() as tmp:
        service = Path(tmp) / 'service.sh'
        service.write_text(
            '#!/bin/sh\nB=/etc/persistent/utr-enhanced/v05\n'
            'while true; do\n echo ok\n sleep 5\ndone\n'
        )
        subprocess.run(['python3', str(PATCH), str(service)], check=True)
        patched = service.read_text()
        subprocess.run(['python3', str(PATCH), str(service)], check=True)
        assert service.read_text() == patched
        assert patched.count('# UTR_LCD40_BEGIN') == 1
        assert '[ -x "$B/lcd-recover40.sh" ] && "$B/lcd-recover40.sh"' in patched
        subprocess.run(['sh', '-n', str(service)], check=True)
        delta = len(patched) - len(
            '#!/bin/sh\nB=/etc/persistent/utr-enhanced/v05\n'
            'while true; do\n echo ok\n sleep 5\ndone\n'
        )
    script_bytes = SCRIPT.stat().st_size
    # service.sh is stored twice. Ownership and playlist markers stay in /tmp.
    added = script_bytes + delta * 2
    assert added < 4000, added
    print(f'PASS recovery wiring stays within the storage reserve ({added} persistent bytes before compression)')


if __name__ == '__main__':
    test_renderer_only_guard_holds_lock()
    test_simultaneous_crash_restarts_playlist()
    test_stale_ownership_and_markers()
    test_pid_reuse()
    test_active_renderer_flock()
    test_stock_restore_and_guard_resume()
    test_sources_and_budget()
