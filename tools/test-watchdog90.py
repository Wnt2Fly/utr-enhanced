#!/usr/bin/env python3
"""Host regressions for watchdog stop, start, and the service.sh flock."""
import os
import subprocess
import tempfile
from pathlib import Path

ROOT = Path(__file__).resolve().parents[1]
WD = ROOT / 'web' / 'watchdog90.sh'
PATCH = ROOT / 'web' / 'patch-watchdog90.py'
V90 = ROOT / 'web' / 'utr-v90-install.sh'
TOP = '/etc/persistent/utr-enhanced/service.sh'
V05 = '/etc/persistent/utr-enhanced/v05/service.sh'


def cmdline(directory, argv):
    directory.mkdir(parents=True)
    (directory / 'cmdline').write_bytes(b'\0'.join(part.encode() for part in argv) + b'\0')


def run_wd(proc, pidfile, args, extra):
    extra = dict(extra)
    env = os.environ.copy()
    env.update({
        'WD_PROC': str(proc),
        'WD_PID': str(pidfile),
        'WD_TIMEOUT': extra.pop('timeout', '20'),
        'WD_KILL': extra.pop('kill'),
        'WD_SLEEP': extra.pop('sleep'),
        'WD_KILLALL': extra.pop('killall'),
    })
    if 'start' in extra:
        env['WD_START'] = extra.pop('start')
    env.update(extra)
    return subprocess.run(['sh', str(WD), *args], env=env, capture_output=True, text=True)


def test_duplicate_and_identity():
    with tempfile.TemporaryDirectory() as d:
        root = Path(d)
        proc = root / 'proc'
        pidfile = root / 'watch.pid'
        pidfile.write_text('12\n')
        cmdline(proc / '10', ['/bin/sh', TOP])
        cmdline(proc / '11', ['/bin/sh', V05])
        cmdline(proc / '12', ['/bin/sleep', '100'])
        cmdline(proc / '13', ['/bin/sh', '-n', '/tmp/service.sh'])
        long_cmd = 'sh -c ' + ('echo ' * 40) + TOP
        cmdline(proc / '14', [long_cmd])
        kills = root / 'kills'
        starts = root / 'starts'
        killall = root / 'killall'
        (root / 'kill').write_text(
            '#!/bin/sh\nprintf "%s\\n" "$*" >> "$WD_LOG"\n'
            'if [ "$1" = -TERM ]; then rm -rf "$WD_PROC/$2"; fi\n'
        )
        (root / 'sleep').write_text('#!/bin/sh\nexit 0\n')
        (root / 'killall').write_text('#!/bin/sh\nprintf "%s\\n" "$*" >> "$WD_ALL"\n')
        (root / 'start').write_text(
            '#!/bin/sh\necho started >> "$WD_STARTED"\n'
            'mkdir -p "$WD_PROC/77"\n'
            'python3 -c \'import pathlib,sys; pathlib.Path(sys.argv[1]).write_bytes(b"/bin/sh\\0/etc/persistent/utr-enhanced/service.sh\\0")\' "$WD_PROC/77/cmdline"\n'
        )
        for name in ('kill', 'sleep', 'killall', 'start'):
            (root / name).chmod(0o755)
        result = run_wd(proc, pidfile, ['restart'], {
            'kill': str(root / 'kill'),
            'sleep': str(root / 'sleep'),
            'killall': str(root / 'killall'),
            'start': str(root / 'start'),
            'WD_LOG': str(kills),
            'WD_ALL': str(killall),
            'WD_STARTED': str(starts),
        })
        assert result.returncode == 0, (result.returncode, result.stdout, result.stderr)
        logged = kills.read_text()
        assert '-TERM 10' in logged and '-TERM 11' in logged
        assert '-TERM 12' not in logged and '-TERM 13' not in logged and '-TERM 14' not in logged
        assert starts.read_text().strip().count('started') == 1
        assert (proc / '12').is_dir() and (proc / '13').is_dir() and (proc / '14').is_dir()
        assert (proc / '77').is_dir() and not (proc / '10').exists() and not (proc / '11').exists()
        assert not pidfile.exists()
        again = run_wd(proc, pidfile, ['start'], {
            'kill': str(root / 'kill'),
            'sleep': str(root / 'sleep'),
            'killall': str(root / 'killall'),
            'start': str(root / 'start'),
            'WD_LOG': str(kills),
            'WD_ALL': str(killall),
            'WD_STARTED': str(starts),
        })
        assert again.returncode == 1, again.stderr
        assert 'Refusing to start a second watchdog' in again.stderr
        assert starts.read_text().strip().count('started') == 1
        print('PASS duplicate watchdogs are stopped and exactly one is started')


def test_delayed_termination():
    with tempfile.TemporaryDirectory() as d:
        root = Path(d)
        proc = root / 'proc'
        pidfile = root / 'watch.pid'
        pidfile.write_text('999\n')
        cmdline(proc / '50', ['/bin/sh', TOP])
        count = root / 'sleeps'
        count.write_text('0')
        (root / 'kill').write_text('#!/bin/sh\nprintf "%s\\n" "$*" >> "$WD_LOG"\n')
        (root / 'sleep').write_text(
            '#!/bin/sh\nn=$(cat "$WD_N"); n=$((n+1)); echo "$n" > "$WD_N"\n'
            'if [ "$n" -eq 15 ]; then rm -rf "$WD_PROC/50"; fi\n'
        )
        (root / 'killall').write_text('#!/bin/sh\nexit 0\n')
        for name in ('kill', 'sleep', 'killall'):
            (root / name).chmod(0o755)
        log = root / 'kills'
        result = run_wd(proc, pidfile, ['stop'], {
            'kill': str(root / 'kill'),
            'sleep': str(root / 'sleep'),
            'killall': str(root / 'killall'),
            'WD_LOG': str(log),
            'WD_N': str(count),
        })
        assert result.returncode == 0, (result.returncode, result.stderr)
        assert count.read_text().strip() == '15'
        assert log.read_text().count('-TERM 50') == 15
        assert '-TERM 999' not in log.read_text()
        assert not pidfile.exists()
        print('PASS delayed termination waits and stays inside 20 seconds')

        proc2 = root / 'stuck'
        pid2 = root / 'stuck.pid'
        pid2.write_text('50\n')
        cmdline(proc2 / '50', ['/bin/sh', TOP])
        count.write_text('0')
        (root / 'nosleep').write_text('#!/bin/sh\nn=$(cat "$WD_N"); echo $((n+1)) > "$WD_N"\n')
        (root / 'nosleep').chmod(0o755)
        stuck = run_wd(proc2, pid2, ['stop'], {
            'timeout': '3',
            'kill': str(root / 'kill'),
            'sleep': str(root / 'nosleep'),
            'killall': str(root / 'killall'),
            'WD_LOG': str(log),
            'WD_N': str(count),
        })
        assert stuck.returncode == 1
        assert 'Watchdog did not stop' in stuck.stderr
        assert count.read_text().strip() == '3'
        assert pid2.read_text().strip() == '50'
        assert (proc2 / '50').is_dir()
        print('PASS a watchdog that does not exit is not replaced')


def test_stale_pid():
    with tempfile.TemporaryDirectory() as d:
        root = Path(d)
        proc = root / 'proc'
        pidfile = root / 'watch.pid'
        pidfile.write_text('999\n')
        cmdline(proc / '999', ['/bin/sleep', '100'])
        cmdline(proc / '50', ['/bin/sh', TOP])
        log = root / 'kills'
        starts = root / 'starts'
        (root / 'kill').write_text(
            '#!/bin/sh\nprintf "%s\\n" "$*" >> "$WD_LOG"\n'
            'if [ "$1" = -TERM ]; then rm -rf "$WD_PROC/$2"; fi\n'
        )
        (root / 'sleep').write_text('#!/bin/sh\nexit 0\n')
        (root / 'killall').write_text('#!/bin/sh\nexit 0\n')
        (root / 'start').write_text(
            '#!/bin/sh\necho started >> "$WD_STARTED"\n'
            'mkdir -p "$WD_PROC/77"\n'
            'python3 -c \'import pathlib,sys; pathlib.Path(sys.argv[1]).write_bytes(b"/bin/sh\\0/etc/persistent/utr-enhanced/service.sh\\0")\' "$WD_PROC/77/cmdline"\n'
        )
        for name in ('kill', 'sleep', 'killall', 'start'):
            (root / name).chmod(0o755)
        common = {
            'kill': str(root / 'kill'),
            'sleep': str(root / 'sleep'),
            'killall': str(root / 'killall'),
            'start': str(root / 'start'),
            'WD_LOG': str(log),
            'WD_STARTED': str(starts),
        }
        blocked = run_wd(proc, pidfile, ['start'], common)
        assert blocked.returncode == 1
        assert not starts.exists()
        assert (proc / '999').is_dir() and (proc / '50').is_dir()
        stopped = run_wd(proc, pidfile, ['stop'], common)
        assert stopped.returncode == 0, stopped.stderr
        assert log.read_text().strip() == '-TERM 50'
        assert (proc / '999').is_dir() and not (proc / '50').exists()
        started = run_wd(proc, pidfile, ['start'], common)
        assert started.returncode == 0, started.stderr
        assert starts.read_text().strip() == 'started'
        assert (proc / '77').is_dir() and (proc / '999').is_dir()
        print('PASS a stale pid file is not signaled and cannot create a second watchdog')


def test_flock_and_sources():
    with tempfile.TemporaryDirectory() as d:
        root = Path(d)
        service = root / 'service.sh'
        out = root / 'ran'
        pidfile = root / 'pid'
        lock = root / 'lock'
        service.write_text(
            '#!/bin/sh\n'
            'P=%s\n'
            'if [ -f "$P" ] && kill -0 "$(cat "$P")" 2>/dev/null; then exit 0; fi\n'
            'echo $$ > "$P"\n'
            "trap 'rm -f \"$P\"; exit 0' TERM INT\n"
            'echo RAN >> %s\n'
            'while true; do sleep 0.2; done\n' % (pidfile, out)
        )
        subprocess.run(['python3', str(PATCH), str(service)], check=True)
        patched = service.read_text()
        subprocess.run(['python3', str(PATCH), str(service)], check=True)
        assert service.read_text() == patched
        assert 'exec 8>>/var/run/utr-enhanced.lock' in patched
        assert 'flock -n 8' in patched
        assert "tr '\\0' ' '" in patched
        service.write_text(patched.replace('/var/run/utr-enhanced.lock', str(lock)))
        subprocess.run(['sh', '-n', str(service)], check=True)
        unrelated = subprocess.Popen(['sleep', '60'])
        first = None
        try:
            pidfile.write_text(str(unrelated.pid))
            first = subprocess.Popen(['sh', str(service)])
            for _ in range(50):
                if out.exists() and 'RAN' in out.read_text():
                    break
                subprocess.run(['sleep', '0.1'], check=True)
            assert out.read_text().strip() == 'RAN'
            assert unrelated.poll() is None
            second = subprocess.Popen(['sh', str(service)])
            assert second.wait(timeout=5) == 0
            assert out.read_text().strip() == 'RAN'
            assert unrelated.poll() is None
        finally:
            if first is not None and first.poll() is None:
                first.terminate()
                try:
                    first.wait(timeout=3)
                except subprocess.TimeoutExpired:
                    first.kill()
                    first.wait(timeout=3)
            if unrelated.poll() is None:
                unrelated.kill()
                unrelated.wait(timeout=5)
        missing = root / 'missing.sh'
        missing.write_text('#!/bin/sh\necho hi\n')
        bad = subprocess.run(['python3', str(PATCH), str(missing)], capture_output=True, text=True)
        assert bad.returncode != 0
        print('PASS lifetime flock ignores a stale pid and a second start')

    text = WD.read_text()
    v90 = V90.read_text()
    assert 'WD_TIMEOUT=${WD_TIMEOUT:-20}' in text
    assert v90.count('sh /tmp/utr-watchdog90.sh restart') == 3
    assert '--guard-remove' not in v90
    assert 'kill -0 "$old"' not in v90
    assert 's "$ROOT/watchdog90.sh" utr:/tmp/utr-watchdog90.sh' in v90
    subprocess.run(['sh', '-n', str(WD)], check=True)
    subprocess.run(['bash', '-n', str(V90)], check=True)
    subprocess.run(['bash', '-n', str(ROOT / 'web' / 'guard93.sh')], check=True)
    print('PASS installer restarts through the watchdog helper and keeps the firewall')


if __name__ == '__main__':
    test_duplicate_and_identity()
    test_delayed_termination()
    test_stale_pid()
    test_flock_and_sources()
