#!/usr/bin/env python3
"""Repeated watchdog starts must leave one exact UTR_V05 jump."""
import json
import os
import subprocess
import tempfile
from pathlib import Path

ROOT = Path(__file__).resolve().parents[1]
PATCH = ROOT / 'web' / 'patch-v05-firewall.py'
WD = ROOT / 'web' / 'watchdog90.sh'
V05 = '-p tcp -m tcp --dport 8443 -j UTR_V05'
RC3 = '-j UTR_RC3'
NATIVE = ['-i eth0 -j ACCEPT', '-p tcp -m tcp --dport 8443 -j ACCEPT']
RC3_CHAIN = [
    '-i lo -j RETURN',
    '-i br-lan -j RETURN',
    '-p tcp -m tcp --dport 22 -j DROP',
    '-p tcp -m tcp --dport 8080 -j DROP',
    '-p tcp -m tcp --dport 8443 -j DROP',
]
SERVICE = '''#!/bin/sh
while true; do
 if (iptables -N UTR_V05 2>/dev/null || iptables -L UTR_V05 -n >/dev/null) &&
    (iptables -C UTR_V05 -i br-lan -s 192.168.29.0/24 -j ACCEPT 2>/dev/null || iptables -I UTR_V05 1 -i br-lan -s 192.168.29.0/24 -j ACCEPT) &&
    (iptables -C UTR_V05 -j DROP 2>/dev/null || iptables -A UTR_V05 -j DROP) &&
    (iptables -C INPUT -p tcp --dport 8443 -j UTR_V05 2>/dev/null || iptables -I INPUT 1 -p tcp --dport 8443 -j UTR_V05); then
  :
 fi
 sleep 5
done
'''
MOCK = r'''#!/usr/bin/env python3
import json, os, sys
from pathlib import Path
root = Path(os.environ['MOCKDIR'])
state_path = root / 'state.json'
log_path = root / 'log'
fail_path = root / 'fail'
state = json.loads(state_path.read_text())
args = sys.argv[1:]
with log_path.open('a') as log:
    log.write(' '.join(args) + '\n')
if fail_path.exists():
    n = int(fail_path.read_text() or '0')
    if n > 0:
        fail_path.write_text(str(n - 1))
        sys.stderr.write('Another app is currently holding the xtables lock. Stop it and retry.\n')
        sys.exit(4)
op = args[0]
if op == '-S':
    chain = args[1]
    if chain not in state:
        sys.exit(1)
    print('-P INPUT ACCEPT' if chain == 'INPUT' else '-N ' + chain)
    for rule in state[chain]:
        print('-A ' + chain + ' ' + rule)
    sys.exit(0)
if op == '-D':
    chain, rule = args[1], ' '.join(args[2:])
    try:
        state[chain].remove(rule)
    except ValueError:
        sys.exit(1)
    state_path.write_text(json.dumps(state))
    sys.exit(0)
if op == '-I':
    chain, pos, rule = args[1], int(args[2]), ' '.join(args[3:])
    idx = pos - 1
    if idx < 0 or idx > len(state[chain]):
        sys.exit(1)
    state[chain].insert(idx, rule)
    state_path.write_text(json.dumps(state))
    sys.exit(0)
if op == '-C':
    chain, rule = args[1], ' '.join(args[2:])
    sys.exit(0 if rule in state[chain] else 1)
sys.exit(2)
'''


def desired(rules):
    kept = [rule for rule in rules if rule != V05]
    if RC3 in kept:
        at = kept.index(RC3) + 1
        return kept[:at] + [V05] + kept[at:]
    return [V05] + kept


def write_state(path, rules):
    path.write_text(json.dumps({'INPUT': rules, 'UTR_RC3': list(RC3_CHAIN)}))


def load_state(path):
    return json.loads(path.read_text())


def patch_service(directory):
    service = directory / 'service.sh'
    service.write_text(SERVICE)
    subprocess.run(['python3', str(PATCH), str(service)], check=True)
    subprocess.run(['python3', str(PATCH), str(service)], check=True)
    text = service.read_text()
    subprocess.run(['sh', '-n', str(service)], check=True)
    assert 'iptables -I INPUT 1 -p tcp --dport 8443 -j UTR_V05' not in text
    assert 'iptables -N UTR_V05' not in text
    assert 'iptables -I UTR_V05' not in text
    assert 'iptables -A UTR_V05' not in text
    assert 'v05_chain &&' in text
    assert 'v05_input_jump; then' in text
    begin = text.index('# UTR_V05_JUMP_BEGIN\n')
    end = text.index('# UTR_V05_JUMP_END\n') + len('# UTR_V05_JUMP_END\n')
    jump = directory / 'jump.sh'
    jump.write_text(text[begin:end])
    return jump


def prepare(root, rules, fails=0):
    mockdir = root / 'bin'
    mockdir.mkdir()
    mock = mockdir / 'iptables'
    mock.write_text(MOCK)
    mock.chmod(0o755)
    write_state(mockdir / 'state.json', rules)
    (mockdir / 'log').write_text('')
    if fails:
        (mockdir / 'fail').write_text(str(fails))
    return mockdir


def run_jump(root, jump, mockdir):
    env = os.environ.copy()
    env['PATH'] = str(mockdir) + ':' + env['PATH']
    env['MOCKDIR'] = str(mockdir)
    result = subprocess.run(['sh', '-c', '. "$1" && v05_input_jump', 'sh', str(jump)], env=env, capture_output=True, text=True)
    assert result.returncode == 0, (result.returncode, result.stdout, result.stderr)
    state = load_state(mockdir / 'state.json')
    assert state['UTR_RC3'] == RC3_CHAIN
    assert state['INPUT'] == desired(state['INPUT'])
    return state, (mockdir / 'log').read_text().splitlines()


def test_check_misses_saved_form():
    with tempfile.TemporaryDirectory() as d:
        root = Path(d)
        mockdir = prepare(root, [RC3, V05])
        env = os.environ.copy()
        env['PATH'] = str(mockdir) + ':' + env['PATH']
        env['MOCKDIR'] = str(mockdir)
        missed = subprocess.run(
            ['iptables', '-C', 'INPUT', '-p', 'tcp', '--dport', '8443', '-j', 'UTR_V05'],
            env=env,
        )
        assert missed.returncode != 0
        print('PASS a check without -m tcp does not see the saved jump')


def test_eleven_duplicates_then_repeat():
    with tempfile.TemporaryDirectory() as d:
        root = Path(d)
        jump = patch_service(root)
        rules = [RC3] + [V05] * 11 + NATIVE
        mockdir = prepare(root, rules)
        state, log = run_jump(root, jump, mockdir)
        assert state['INPUT'] == [RC3, V05] + NATIVE
        assert log.count('-D INPUT ' + V05) == 11
        assert log.count('-I INPUT 2 ' + V05) == 1
        assert not any(line.startswith('-D INPUT -j UTR_RC3') for line in log)
        assert not any('eth0' in line and line.startswith('-D') for line in log)
        again, log2 = run_jump(root, jump, mockdir)
        assert again['INPUT'] == [RC3, V05] + NATIVE
        assert not any(line.startswith('-D ') or line.startswith('-I ') for line in log2[len(log):])
        print('PASS eleven duplicate jumps collapse to one and a repeat does not insert')


def test_position_and_absent_guard():
    with tempfile.TemporaryDirectory() as d:
        root = Path(d)
        jump = patch_service(root)
        buried = ['-i eth0 -j ACCEPT', V05, RC3, V05, '-p udp -j ACCEPT']
        mockdir = prepare(root, buried)
        state, _ = run_jump(root, jump, mockdir)
        assert state['INPUT'] == ['-i eth0 -j ACCEPT', RC3, V05, '-p udp -j ACCEPT']
        no_guard = ['-i eth0 -j ACCEPT', V05, V05]
        write_state(mockdir / 'state.json', no_guard)
        (mockdir / 'log').write_text('')
        state, _ = run_jump(root, jump, mockdir)
        assert state['INPUT'] == [V05, '-i eth0 -j ACCEPT']
        print('PASS the single jump follows UTR_RC3, or leads INPUT when that jump is absent')


def test_xtables_lock_does_not_add_another():
    with tempfile.TemporaryDirectory() as d:
        root = Path(d)
        jump = patch_service(root)
        mockdir = prepare(root, [RC3] + [V05] * 11 + NATIVE, fails=1)
        state, log = run_jump(root, jump, mockdir)
        assert state['INPUT'] == [RC3, V05] + NATIVE
        assert log.count('-I INPUT 2 ' + V05) == 1
        print('PASS an xtables lock retries the same reconciliation')


def test_watchdog_restarts():
    with tempfile.TemporaryDirectory() as d:
        root = Path(d)
        jump = patch_service(root)
        mockdir = prepare(root, [RC3] + [V05] * 11 + NATIVE)
        proc = root / 'proc'
        pidfile = root / 'watch.pid'
        (root / 'kill').write_text(
            '#!/bin/sh\nif [ "$1" = -TERM ]; then rm -rf "$WD_PROC/$2"; fi\n'
        )
        (root / 'sleep').write_text('#!/bin/sh\nexit 0\n')
        (root / 'killall').write_text('#!/bin/sh\nexit 0\n')
        for name in ('kill', 'sleep', 'killall'):
            (root / name).chmod(0o755)
        start = (
            '. "$JUMP" && v05_input_jump && mkdir -p "$WD_PROC/77" && '
            'python3 -c \'import pathlib,sys; pathlib.Path(sys.argv[1]).write_bytes('
            'b"/bin/sh\\0/etc/persistent/utr-enhanced/service.sh\\0")\' "$WD_PROC/77/cmdline"'
        )
        env = os.environ.copy()
        env.update({
            'PATH': str(mockdir) + ':' + env['PATH'],
            'MOCKDIR': str(mockdir),
            'JUMP': str(jump),
            'WD_PROC': str(proc),
            'WD_PID': str(pidfile),
            'WD_TIMEOUT': '3',
            'WD_KILL': str(root / 'kill'),
            'WD_SLEEP': str(root / 'sleep'),
            'WD_KILLALL': str(root / 'killall'),
            'WD_START': start,
        })
        for n in range(3):
            result = subprocess.run(['sh', str(WD), 'restart'], env=env, capture_output=True, text=True)
            assert result.returncode == 0, (n, result.returncode, result.stdout, result.stderr)
            state = load_state(mockdir / 'state.json')
            assert state['INPUT'] == [RC3, V05] + NATIVE
            assert state['UTR_RC3'] == RC3_CHAIN
        log = (mockdir / 'log').read_text().splitlines()
        assert log.count('-I INPUT 2 ' + V05) == 1
        assert log.count('-D INPUT ' + V05) == 11
        print('PASS three watchdog restarts leave one UTR_V05 jump and the UTR_RC3 chain')


def test_replay_install_path():
    with tempfile.TemporaryDirectory() as d:
        out = Path(d) / 'out'
        subprocess.run(['python3', str(ROOT / 'web' / 'replay-runtime.py'), str(out)], check=True)
        text = (out / 'service.sh').read_text()
        assert 'v05_input_jump; then' in text
        assert 'v05_chain &&' in text
        assert 'iptables -I INPUT 1 -p tcp --dport 8443 -j UTR_V05' not in text
        assert 'iptables -N UTR_V05' not in text
        assert 'iptables -I UTR_V05' not in text
        assert 'iptables -A UTR_V05' not in text
        assert text.count('# UTR_V05_JUMP_BEGIN') == 1
        subprocess.run(['sh', '-n', str(out / 'service.sh')], check=True)
        print('PASS the v9.0 replay patches the legacy jump')


ACCEPT = '-i br-lan -s 192.168.29.0/24 -j ACCEPT'
DROP = '-j DROP'
CHAIN_MOCK = r'''#!/usr/bin/env python3
import json, os, sys
from pathlib import Path
root = Path(os.environ['MOCKDIR'])
state_path = root / 'state.json'
log_path = root / 'log'
fail_path = root / 'fail'
state = json.loads(state_path.read_text())
args = sys.argv[1:]
with log_path.open('a') as log:
    log.write(' '.join(args) + '\n')
if fail_path.exists():
    n = int(fail_path.read_text() or '0')
    if n > 0:
        fail_path.write_text(str(n - 1))
        sys.stderr.write('Another app is currently holding the xtables lock. Stop it and retry.\n')
        sys.exit(4)
op = args[0]
chain = args[1]
if op == '-N':
    if chain in state:
        sys.stderr.write('iptables: Chain already exists.\n')
        sys.exit(1)
    state[chain] = []
elif op == '-L':
    if chain not in state:
        sys.exit(1)
    print('Chain ' + chain)
    for rule in state[chain]:
        print(rule)
    sys.exit(0)
elif op == '-C':
    rule = ' '.join(args[2:])
    sys.exit(0 if chain in state and rule in state[chain] else 1)
elif op == '-I':
    pos, rule = int(args[2]), ' '.join(args[3:])
    state[chain].insert(pos - 1, rule)
elif op == '-A':
    state[chain].append(' '.join(args[2:]))
else:
    sys.exit(2)
state_path.write_text(json.dumps(state))
'''


def run_chain(root, jump, state, fails=0):
    mockdir = root / 'bin'
    mockdir.mkdir(exist_ok=True)
    mock = mockdir / 'iptables'
    mock.write_text(CHAIN_MOCK)
    mock.chmod(0o755)
    sleep = mockdir / 'sleep'
    sleep.write_text('#!/bin/sh\nexit 0\n')
    sleep.chmod(0o755)
    (mockdir / 'state.json').write_text(json.dumps(state))
    (mockdir / 'log').write_text('')
    fail_path = mockdir / 'fail'
    if fails:
        fail_path.write_text(str(fails))
    elif fail_path.exists():
        fail_path.unlink()
    env = os.environ.copy()
    env['PATH'] = str(mockdir) + ':' + env['PATH']
    env['MOCKDIR'] = str(mockdir)
    result = subprocess.run(
        ['sh', '-c', '. "$1" && v05_chain', 'sh', str(jump)],
        env=env, capture_output=True, text=True,
    )
    saved = json.loads((mockdir / 'state.json').read_text())
    log = (mockdir / 'log').read_text().splitlines()
    return result, saved, log


def test_chain_rules_and_xtables_lock():
    with tempfile.TemporaryDirectory() as d:
        root = Path(d)
        jump = patch_service(root)
        native = {'INPUT': ['-i eth0 -j ACCEPT']}
        result, state, log = run_chain(root, jump, dict(native))
        assert result.returncode == 0, (result.returncode, result.stdout, result.stderr)
        assert result.stderr == ''
        assert result.stdout == ''
        assert state['INPUT'] == native['INPUT']
        assert state['UTR_V05'] == [ACCEPT, DROP]
        assert log.count('-I UTR_V05 1 ' + ACCEPT) == 1
        assert log.count('-A UTR_V05 ' + DROP) == 1
        print('PASS UTR_V05 chain setup adds the LAN accept and the drop')

        seeded = {
            'INPUT': ['-i eth0 -j ACCEPT'],
            'UTR_V05': ['-p udp -j ACCEPT'],
        }
        result, state, log = run_chain(root, jump, seeded)
        assert result.returncode == 0, (result.returncode, result.stdout, result.stderr)
        assert state['INPUT'] == seeded['INPUT']
        assert state['UTR_V05'] == [ACCEPT, '-p udp -j ACCEPT', DROP]
        assert log.count('-I UTR_V05 1 ' + ACCEPT) == 1
        assert log.count('-A UTR_V05 ' + DROP) == 1
        print('PASS an existing UTR_V05 rule stays between the accept and the drop')

        done = {
            'INPUT': ['-i eth0 -j ACCEPT'],
            'UTR_V05': [ACCEPT, '-p udp -j ACCEPT', DROP],
        }
        result, state, log = run_chain(root, jump, dict(done), fails=1)
        assert result.returncode == 0, (result.returncode, result.stdout, result.stderr)
        assert 'xtables lock' not in result.stderr
        assert result.stdout == ''
        assert state == done
        assert not any(line.startswith('-I ') or line.startswith('-A ') for line in log)
        print('PASS a busy xtables lock does not print or insert another UTR_V05 rule')

        result, state, log = run_chain(root, jump, dict(native), fails=5)
        assert result.returncode != 0, (result.returncode, result.stdout, result.stderr)
        assert 'xtables lock' not in result.stderr
        assert state == native
        assert log and all(line == '-N UTR_V05' for line in log)
        print('PASS xtables lock exhaustion leaves UTR_V05 uncreated')


if __name__ == '__main__':
    test_check_misses_saved_form()
    test_eleven_duplicates_then_repeat()
    test_position_and_absent_guard()
    test_xtables_lock_does_not_add_another()
    test_watchdog_restarts()
    test_replay_install_path()
    test_chain_rules_and_xtables_lock()
