#!/usr/bin/env python3
"""Host checks for the PR 23 workstation script. No router and no real ssh."""
import hashlib
import os
import shutil
import subprocess
import tempfile
from pathlib import Path

ROOT = Path(__file__).resolve().parents[1]
SCRIPT = ROOT / 'tools' / 'pr23-lan-auth.sh'
PASSWORD = 'CANARYPASSWORDVALUE'
TOKEN_MARK = 'CANARYTOKEN'
PLAIN = 'ZZabcdefghijklmnopqrstuvwxyzABCDEFGHIJKLMNOPQRSTUVWXYZ'
COMMIT = '0123456789abcdef0123456789abcdef01234567'
V05_NAMES = (
    'utr-web.gz', 'utr-gateway-lan', 'status.sh', 'action.sh', 'apply.sh',
    'health09.sh', 'scan11.sh', 'recovery11.sh', 'connect20.sh', 'scan20.sh',
    'display30.sh', 'tools30.sh', 'lcd-recover40.sh',
)


def require(cond, message):
    if not cond:
        raise SystemExit(message)


def sha(data):
    return hashlib.sha256(data).hexdigest()


def write_exe(path, text):
    path.write_text(text)
    path.chmod(0o755)


def script_text():
    return SCRIPT.read_text()


def remote_body():
    text = script_text()
    start = "<<'REMOTE'\n"
    begin = text.find(start)
    require(begin >= 0, 'remote script missing')
    begin += len(start)
    end = text.find('\nREMOTE\n', begin)
    require(end >= 0, 'remote script unterminated')
    return text[begin:end] + '\n'


def run(home, args, env_extra, bin_dir):
    env = os.environ.copy()
    env['HOME'] = str(home)
    env['PATH'] = str(bin_dir) + os.pathsep + env.get('PATH', '')
    for key in list(env):
        if key.startswith('UTR_PR23_'):
            env.pop(key)
    env.update(env_extra)
    return subprocess.run(
        ['bash', str(SCRIPT), *args],
        capture_output=True,
        text=True,
        env=env,
        check=False,
    )


def assert_secret_free(proc, label):
    blob = proc.stdout + proc.stderr
    require(PASSWORD not in blob, label + ' printed the password')
    require(TOKEN_MARK not in blob, label + ' printed the verifier')
    require(PLAIN not in blob, label + ' printed the migration token')


def build_fakes(bin_dir, state):
    write_exe(bin_dir / 'ssh', f'''#!/usr/bin/env python3
import pathlib, sys
log = pathlib.Path({str(state / "ssh.log")!r})
stdin = sys.stdin.read()
with log.open("a") as fh:
    fh.write("ARGV " + " ".join(sys.argv[1:]) + "\\n")
    fh.write(stdin)
    fh.write("\\nEND\\n")
if "curl" in stdin or {PASSWORD!r} in stdin or {TOKEN_MARK!r} in stdin:
    sys.exit(4)
cmd = " ".join(sys.argv)
if "tr -d" in cmd and "auth-token" in cmd:
    sys.stdout.write(pathlib.Path({str(state / "token")!r}).read_text())
    sys.exit(0)
op = sys.argv[-1]
replies = {{
    "baseline": "baseline_ok\\n",
    "snapshot": "snapshots_ok\\n",
    "swap": "gateway_swapped\\n",
    "migrate": "plaintext bytes=54 prefix=ZZa\\n",
    "migrated": "migrated mode=-rw------- bytes=100 prefix=p2$ same_as_backup=no\\n",
    "restoretok": "token_restored bytes=100 prefix=p2$\\n",
    "malform": "malformed prefix=p2$\\n",
    "malform2": "token_unchanged:yes\\ntoken_restored bytes=100 prefix=p2$\\n",
    "restore": "gateway_pid:4242\\ngateway_restored\\nkeys_unchanged:yes\\nsettings_unchanged:yes\\nv4-guard-present\\nv6-guard-present\\n",
}}
if op not in replies:
    sys.stderr.write("unexpected ssh\\n")
    sys.exit(9)
sys.stdout.write(replies[op])
''')
    write_exe(bin_dir / 'scp', f'''#!/usr/bin/env python3
import pathlib, sys
pathlib.Path({str(state / "scp.log")!r}).write_text(" ".join(sys.argv[1:]) + "\\n")
sys.exit(0)
''')
    write_exe(bin_dir / 'curl', f'''#!/usr/bin/env python3
import pathlib, sys
args = sys.argv[1:]
log = pathlib.Path({str(state / "curl.log")!r})
codes = pathlib.Path({str(state / "codes")!r})

def flag(name):
    return args[args.index(name) + 1]

url = args[-1]
if "127.0.0.1" in url or not url.startswith("https://192.168.29.1:8443"):
    sys.exit(28)
if flag("--connect-timeout") != "5" or flag("--max-time") != "25":
    sys.exit(28)
cfg = pathlib.Path(flag("--config")).read_text()
with log.open("a") as fh:
    fh.write(url + "\\n" + cfg + "\\n---\\n")
pending = codes.read_text().split()
if not pending:
    sys.exit(28)
codes.write_text("\\n".join(pending[1:]) + ("\\n" if pending[1:] else ""))
sys.stdout.write(pending[0])
''')
    write_exe(bin_dir / 'gh', '''#!/usr/bin/env python3
import sys
args = sys.argv[1:]
if args[:2] == ["attestation", "verify"] and "--repo" in args and "Wnt2Fly/utr-enhanced" in args:
    sys.exit(0)
sys.exit(1)
''')
    write_exe(bin_dir / 'sleep', f'''#!/usr/bin/env python3
import pathlib, sys
with pathlib.Path({str(state / "sleep.log")!r}).open("a") as fh:
    fh.write((sys.argv[1] if len(sys.argv) > 1 else "") + "\\n")
''')


def token_bytes():
    body = ('p2$' + TOKEN_MARK).encode()
    require(len(body) < 100, 'canary token too long')
    return body + b'a' * (100 - len(body))


def build_tree(home):
    blobs = {
        'main': b'main-gateway',
        'pr23': b'pr23-gateway',
        'service': b'service-script',
        'apply': b'apply-script',
        'web': b'web-gzip',
        'orig_gw': b'orig-gateway',
        'orig_web': b'orig-web',
    }
    digests = {name: sha(data) for name, data in blobs.items()}
    pr23 = home / 'utr-hw' / 'pr23'
    runtime = pr23 / 'utr-enhanced-candidate' / 'runtime'
    runtime.mkdir(parents=True)
    files = {'service.sh': blobs['service']}
    files['v05/utr-gateway-lan'] = blobs['pr23']
    files['v05/utr-web.gz'] = blobs['web']
    files['v05/apply.sh'] = blobs['apply']
    for name in V05_NAMES:
        files.setdefault('v05/' + name, b'file-' + name.encode())
    lines = []
    for rel, data in files.items():
        path = runtime / rel
        path.parent.mkdir(parents=True, exist_ok=True)
        path.write_bytes(data)
        lines.append(f'{sha(data)}  {rel}')
    require(len(lines) == 14, 'fixture manifest count')
    (runtime / 'SHA256SUMS').write_text('\n'.join(lines) + '\n')
    commit = f'commit: {COMMIT}\nCandidate build record\n'
    (pr23 / 'utr-enhanced-candidate' / 'CANDIDATE.txt').write_text(commit)
    tar = pr23 / 'utr-enhanced-candidate.tar.gz'
    subprocess.run(
        ['tar', '-czf', str(tar), '-C', str(pr23), 'utr-enhanced-candidate'],
        check=True,
    )
    tar_hash = sha(tar.read_bytes())
    (pr23 / 'SHA256SUMS').write_text(f'{tar_hash}  utr-enhanced-candidate.tar.gz\n')
    main_gw = home / 'utr-hw' / 'main' / 'utr-enhanced-candidate' / 'runtime' / 'v05'
    main_gw.mkdir(parents=True)
    (main_gw / 'utr-gateway-lan').write_bytes(blobs['main'])
    backup = home / 'utr-hw' / 'existing'
    backup.mkdir()
    secret = backup / 'admin-password'
    secret.write_text(PASSWORD)
    secret.chmod(0o600)
    (backup / 'utr.crt').write_text('fixture-certificate\n')
    state = home / 'state'
    state.mkdir()
    (state / 'token').write_text(token_bytes().decode())
    (state / 'codes').write_text('')
    (state / 'ssh.log').write_text('')
    (state / 'curl.log').write_text('')
    (state / 'sleep.log').write_text('')
    (state / 'scp.log').write_text('')
    env = {
        'UTR_PR23_HOST_TEST': '1',
        'UTR_PR23_MAIN_HASH': digests['main'],
        'UTR_PR23_PR23_HASH': digests['pr23'],
        'UTR_PR23_SERVICE_HASH': digests['service'],
        'UTR_PR23_APPLY_HASH': digests['apply'],
        'UTR_PR23_WEB_HASH': digests['web'],
        'UTR_PR23_ORIG_GW_HASH': digests['orig_gw'],
        'UTR_PR23_ORIG_WEB_HASH': digests['orig_web'],
        'UTR_PR23_TAR_HASH': tar_hash,
        'UTR_PR23_COMMIT': COMMIT,
    }
    return env, state, blobs


def fresh():
    home = Path(tempfile.mkdtemp(prefix='pr23-lan-auth.'))
    bin_dir = home / 'bin'
    bin_dir.mkdir()
    env, state, blobs = build_tree(home)
    build_fakes(bin_dir, state)
    return home, bin_dir, env, state, blobs


def test_static():
    text = script_text()
    code = '\n'.join(line for line in text.splitlines() if not line.lstrip().startswith('#'))
    body = [line for line in text.splitlines()[1:] if line.strip() and not line.lstrip().startswith('#')]
    require(body and body[0] == 'set +x', 'trace is not disabled first')
    require('set -x' not in code, 'script enables trace')
    for name, digest in {
        'MAIN': '551682b6412854482f50fae5c162ece73a701fa5eb0860bbd98fcb4d190b2c60',
        'PR23': 'f2c8b3756d347754efc53c7cf3086d577fae0eaafa36721ec9563090db607d26',
        'SERVICE': '1be2827595c85996d412e8fffee522d953acdd86352d1c296c4f4266630f969a',
        'APPLY': 'b75a222fcd95227e1e6583ce0cb235382c3f30a2a8c5e2a11af70f4657210603',
        'WEB': 'a30ac551409e8c3a20066eaa2c53e5aef164acbc5858813dae3924ac8aa7fd57',
        'ORIG_GW': '30ade31e56c932e3b017366e824947707837a97bddbb45fe5066d564f6b4f235',
        'ORIG_WEB': 'bd41bb3e57c9c8f08489f4c97a4ea1dba4b2a0e65f9b9bb804c8e673f406803a',
        'TAR_HASH': '631fd8190a659a3f0f938e84b6cc63dbb121fcc6d9f813e4e336b325c21afddc',
    }.items():
        require(f'{name}={digest}' in text, 'missing ' + name)
    require('COMMIT=20cca615b980296e1fcdae9a10288608d25335ff' in text, 'missing commit')
    require('CONNECT_TIMEOUT=5\n' in text and 'MAX_TIME=25\n' in text, 'timeouts changed')
    require('--connect-timeout "$CONNECT_TIMEOUT"' in text, 'connect timeout not wired')
    require('--max-time "$MAX_TIME"' in text, 'max time not wired')
    require('--connect-timeout 1' not in text and '--max-time 1' not in text, 'numeric timeout override')
    require(text.count('sleep 31') == 1, 'lockout wait changed')
    require('https://127.0.0.1' not in code, 'curl targets loopback')
    require('cfgmtd' not in code and 'sysupgrade' not in code, 'flash tool present')
    require('reboot' not in code and 'install.sh' not in code, 'reboot or installer present')
    for line in code.splitlines():
        if 'iptables' in line or 'ip6tables' in line:
            require('-L UTR_RC3 -n >/dev/null' in line, 'firewall line is not a read: ' + line)
    for label in (
        'basic_token', 'login_token', 'migrate', 'migrated_shape', 'migrated_basic',
        'basic_after_migrate', 'malformed_basic', 'malformed_unchanged', 'basic_final',
    ):
        require(label in text, 'missing required test ' + label)
    syntax = subprocess.run(['bash', '-n', str(SCRIPT)], capture_output=True, text=True, check=False)
    require(syntax.returncode == 0, syntax.stderr)
    remote = subprocess.run(['sh', '-n'], input=remote_body(), text=True, capture_output=True, check=False)
    require(remote.returncode == 0, remote.stderr)
    print('static ok')


def test_refuses_without_a_mode():
    home, bin_dir, env, state, _blobs = fresh()
    try:
        proc = run(home, [], {}, bin_dir)
        require(proc.returncode == 2, proc.stderr)
        require('usage:' in proc.stderr, proc.stderr)
        require(state.joinpath('ssh.log').read_text() == '', 'bare run called ssh')
        proc = run(home, ['--run', '--preflight'], env, bin_dir)
        require(proc.returncode == 2, proc.stderr)
        require(state.joinpath('ssh.log').read_text() == '', 'extra args called ssh')
    finally:
        shutil.rmtree(home)


def test_host_test_cannot_target_a_normal_home():
    home = Path(tempfile.mkdtemp(prefix='pr23-outside.', dir='/var/tmp'))
    try:
        (home / 'utr-hw').mkdir()
        bin_dir = home / 'bin'
        bin_dir.mkdir()
        proc = run(home, ['--preflight'], {'UTR_PR23_HOST_TEST': '1'}, bin_dir)
        require(proc.returncode == 1, proc.stdout + proc.stderr)
        require('FAIL: host test path' in proc.stderr, proc.stderr)
    finally:
        shutil.rmtree(home)
    print('host-test path guard ok')


def test_wrong_archive_does_not_call_ssh():
    home, bin_dir, _env, state, _blobs = fresh()
    try:
        proc = run(home, ['--preflight'], {}, bin_dir)
        require(proc.returncode == 1, proc.stdout + proc.stderr)
        require('FAIL: checksum list' in proc.stderr, proc.stderr)
        require('PASS preflight' not in proc.stdout, proc.stdout)
        require(state.joinpath('ssh.log').read_text() == '', 'bad archive called ssh')
        assert_secret_free(proc, 'bad archive')
    finally:
        shutil.rmtree(home)
    print('wrong archive ok')


def test_preflight_and_run():
    home, bin_dir, env, state, _blobs = fresh()
    try:
        proc = run(home, ['--preflight'], env, bin_dir)
        assert_secret_free(proc, 'preflight')
        require(proc.returncode == 0, proc.stdout + proc.stderr)
        for line in ('PASS provenance', 'PASS baseline', 'PASS preflight'):
            require(line in proc.stdout.splitlines(), proc.stdout)
        require('PASS pr23_lan_auth' not in proc.stdout, proc.stdout)
        require('utr:/tmp/utr-gw-pr23' not in state.joinpath('scp.log').read_text(), 'preflight copied a gateway')
        require(state.joinpath('curl.log').read_text() == '', 'preflight called curl')
        require('baseline' in state.joinpath('ssh.log').read_text(), 'preflight skipped baseline')

        (state / 'codes').write_text('401\n401\n204\n401\n200\n401\n200\n')
        (state / 'ssh.log').write_text('')
        proc = run(home, ['--run'], env, bin_dir)
        assert_secret_free(proc, 'run')
        require(proc.returncode == 0, proc.stdout + proc.stderr)
        for line in (
            'PASS provenance', 'PASS baseline', 'PASS snapshots', 'PASS gateway_swapped',
            'basic_token code=401', 'PASS basic_token',
            'login_token code=401', 'PASS login_token',
            'migrate code=204', 'PASS migrate', 'PASS migrated_shape',
            'migrated_basic code=401', 'PASS migrated_basic',
            'basic_after_migrate code=200', 'PASS basic_after_migrate',
            'malformed_basic code=401', 'PASS malformed_basic',
            'PASS malformed_unchanged', 'basic_final code=200', 'PASS basic_final',
            'PASS restore', 'PASS pr23_lan_auth',
        ):
            require(line in proc.stdout.splitlines(), 'missing ' + line + '\n' + proc.stdout)
        require('FAIL:' not in proc.stderr, proc.stderr)
        require(state.joinpath('codes').read_text() == '', 'a curl result was left unused')
        require(state.joinpath('sleep.log').read_text().split() == ['31'], state.joinpath('sleep.log').read_text())
        scp = state.joinpath('scp.log').read_text().split()
        require(scp[0] == '-O' and scp[-1] == 'utr:/tmp/utr-gw-pr23', scp)
        require(scp[-2].endswith('/utr-gateway-lan'), scp)
        curl_log = state.joinpath('curl.log').read_text()
        require(curl_log.count('https://192.168.29.1:8443') == 7, curl_log)
        require(PASSWORD in curl_log, 'password never reached curl')
        argv = [line[5:] for line in state.joinpath('ssh.log').read_text().splitlines() if line.startswith('ARGV ')]
        require(argv[-1].endswith(' - restore'), argv[-1])
        require(env['UTR_PR23_MAIN_HASH'] in argv[-1].split(), argv[-1])
        require('BatchMode=yes' in argv[-1], argv[-1])
    finally:
        shutil.rmtree(home)
    print('preflight and run ok')


def test_failed_check_restores_and_skips():
    home, bin_dir, env, state, _blobs = fresh()
    try:
        (state / 'codes').write_text('500\n')
        proc = run(home, ['--run'], env, bin_dir)
        assert_secret_free(proc, 'failed run')
        require(proc.returncode == 1, proc.stdout + proc.stderr)
        blob = proc.stdout + proc.stderr
        require('FAIL: basic_token' in blob, blob)
        for label in (
            'basic_token', 'login_token', 'migrate', 'migrated_shape', 'migrated_basic',
            'basic_after_migrate', 'malformed_basic', 'malformed_unchanged', 'basic_final',
        ):
            require(f'FAIL: skipped {label}' in proc.stderr, proc.stderr)
        require('FAIL: pr23 lan auth' in proc.stderr, proc.stderr)
        require('PASS pr23_lan_auth' not in proc.stdout, proc.stdout)
        argv = [line[5:] for line in state.joinpath('ssh.log').read_text().splitlines() if line.startswith('ARGV ')]
        require(argv[-1].endswith(' - restore'), 'failed run did not restore\n' + argv[-1])
        require('PASS restore' in proc.stdout, proc.stdout)
    finally:
        shutil.rmtree(home)
    print('failed check ok')


def router_fakes(bin_dir):
    write_exe(bin_dir / 'netstat', '''#!/bin/sh
echo 'tcp 0 0 192.168.29.1:8443 0.0.0.0:* LISTEN'
echo 'tcp 0 0 127.0.0.1:8080 0.0.0.0:* LISTEN'
''')
    write_exe(bin_dir / 'pidof', '''#!/bin/sh
echo 4242
''')
    write_exe(bin_dir / 'killall', '''#!/bin/sh
exit 0
''')
    write_exe(bin_dir / 'iptables', '''#!/bin/sh
[ "$1" = -L ] && [ "$2" = UTR_RC3 ] && [ "$3" = -n ] || exit 3
exit 0
''')
    write_exe(bin_dir / 'ip6tables', '''#!/bin/sh
[ "$1" = -L ] && [ "$2" = UTR_RC3 ] && [ "$3" = -n ] || exit 3
exit 0
''')
    write_exe(bin_dir / 'sleep', '''#!/bin/sh
exit 0
''')


def put(path, data, mode=0o644):
    path.parent.mkdir(parents=True, exist_ok=True)
    path.write_bytes(data)
    path.chmod(mode)


def run_remote(root, op, blobs, bin_dir):
    args = [
        sha(blobs['main']), sha(blobs['pr23']), sha(blobs['service']), sha(blobs['apply']),
        sha(blobs['web']), sha(blobs['orig_gw']), sha(blobs['orig_web']), str(root), op,
    ]
    env = os.environ.copy()
    env['PATH'] = str(bin_dir) + os.pathsep + env.get('PATH', '')
    return subprocess.run(
        ['sh', '-s', '--', *args],
        input=remote_body(),
        text=True,
        capture_output=True,
        env=env,
        check=False,
    )


def make_router(root, blobs, token):
    base = root / 'etc' / 'persistent' / 'utr-enhanced'
    put(base / 'v05' / 'utr-gateway-lan', blobs['main'], 0o700)
    put(base / 'v05' / 'utr-web.gz', blobs['web'])
    put(base / 'v05' / 'service.sh', blobs['service'], 0o755)
    put(base / 'v05' / 'apply.sh', blobs['apply'], 0o755)
    put(base / 'v05' / 'settings', b'settings-v1')
    put(base / 'v05' / 'auth-token', token, 0o600)
    put(base / 'service.sh', blobs['service'], 0o755)
    put(root / 'etc' / 'version', b'BZ.6.6.118\n')
    put(root / 'etc' / 'dropbear' / 'authorized_keys', b'ssh-ed25519 AAAA fixture\n', 0o600)
    put(root / 'etc' / 'persistent' / '.ssh' / 'authorized_keys', b'ssh-ed25519 AAAA fixture\n', 0o600)
    put(root / 'tmp' / 'utr-gw-main', blobs['main'], 0o700)
    put(root / 'tmp' / 'utr-hw-orig-gateway', blobs['orig_gw'], 0o700)
    put(root / 'tmp' / 'utr-hw-orig-web.gz', blobs['orig_web'])
    put(root / 'tmp' / 'utr-gw-pr23', blobs['pr23'], 0o700)


def test_remote_router_scripts():
    home = Path(tempfile.mkdtemp(prefix='pr23-remote.'))
    try:
        bin_dir = home / 'bin'
        bin_dir.mkdir()
        router_fakes(bin_dir)
        blobs = {
            'main': b'main-gateway',
            'pr23': b'pr23-gateway',
            'service': b'service-script',
            'apply': b'apply-script',
            'web': b'web-gzip',
            'orig_gw': b'orig-gateway',
            'orig_web': b'orig-web',
        }
        root = home / 'router'
        original = token_bytes()
        make_router(root, blobs, original)
        gateway = root / 'etc' / 'persistent' / 'utr-enhanced' / 'v05' / 'utr-gateway-lan'
        token = root / 'etc' / 'persistent' / 'utr-enhanced' / 'v05' / 'auth-token'

        token.write_bytes(b'short')
        bad = run_remote(root, 'baseline', blobs, bin_dir)
        require(bad.returncode != 0, 'short token was accepted')
        token.write_bytes(original)
        token.chmod(0o600)
        ok = run_remote(root, 'baseline', blobs, bin_dir)
        require(ok.returncode == 0 and ok.stdout.splitlines() == ['baseline_ok'], ok.stdout + ok.stderr)

        snap = run_remote(root, 'snapshot', blobs, bin_dir)
        require(snap.returncode == 0 and 'snapshots_ok' in snap.stdout, snap.stderr)

        rejected = blobs['pr23']
        put(root / 'tmp' / 'utr-gw-pr23', b'not-the-pr23-binary', 0o700)
        bad = run_remote(root, 'swap', blobs, bin_dir)
        require(bad.returncode != 0, 'bad stage was installed')
        require('stage-rejected' in bad.stdout, bad.stdout)
        require(gateway.read_bytes() == blobs['main'], 'live gateway changed on a rejected stage')
        require(list(gateway.parent.glob('utr-gateway-lan.stage.*')) == [], 'stage file left behind')
        put(root / 'tmp' / 'utr-gw-pr23', rejected, 0o700)
        swapped = run_remote(root, 'swap', blobs, bin_dir)
        require(swapped.returncode == 0 and swapped.stdout.splitlines() == ['gateway_swapped'], swapped.stdout + swapped.stderr)
        require(gateway.read_bytes() == blobs['pr23'], 'swap did not install the candidate')

        migrated = run_remote(root, 'migrate', blobs, bin_dir)
        require(migrated.returncode == 0, migrated.stderr)
        require(migrated.stdout.strip() == 'plaintext bytes=54 prefix=ZZa', migrated.stdout)
        require(token.read_bytes() == PLAIN.encode(), 'plaintext token was not staged')
        require((root / 'tmp' / 'utr-hw-token-backup').read_bytes() == original, 'backup is not the original token')
        replacement = b'p2$' + b'b' * 97
        token.write_bytes(replacement)
        token.chmod(0o600)
        checked = run_remote(root, 'migrated', blobs, bin_dir)
        require(checked.returncode == 0, checked.stderr)
        require('same_as_backup=no' in checked.stdout, checked.stdout)
        restored = run_remote(root, 'restoretok', blobs, bin_dir)
        require(restored.returncode == 0, restored.stderr)
        require(token.read_bytes() == original, 'original token was not restored')
        require(not (root / 'tmp' / 'utr-hw-token-backup').exists(), 'token backup left behind')

        formed = run_remote(root, 'malform', blobs, bin_dir)
        require(formed.returncode == 0 and 'malformed prefix=p2$' in formed.stdout, formed.stdout + formed.stderr)
        malformed = token.read_bytes()
        token.write_bytes(malformed + b'x')
        changed = run_remote(root, 'malform2', blobs, bin_dir)
        require(changed.returncode != 0, 'a changed malformed token was accepted')
        token.write_bytes(malformed)
        token.chmod(0o600)
        same = run_remote(root, 'malform2', blobs, bin_dir)
        require(same.returncode == 0, same.stdout + same.stderr)
        require('token_unchanged:yes' in same.stdout, same.stdout)
        require(token.read_bytes() == original, 'malformed token was not replaced')

        put(root / 'tmp' / 'utr-gw-main', b'wrong-main', 0o700)
        refused = run_remote(root, 'restore', blobs, bin_dir)
        require(refused.returncode != 0, 'wrong main gateway was installed')
        require(gateway.read_bytes() == blobs['pr23'], 'restore changed the gateway before the hash matched')
        put(root / 'tmp' / 'utr-gw-main', blobs['main'], 0o700)
        back = run_remote(root, 'restore', blobs, bin_dir)
        require(back.returncode == 0, back.stdout + back.stderr)
        for line in (
            'gateway_restored', 'keys_unchanged:yes', 'settings_unchanged:yes',
            'v4-guard-present', 'v6-guard-present',
        ):
            require(line in back.stdout.splitlines(), back.stdout)
        require(gateway.read_bytes() == blobs['main'], 'restore did not return the main gateway')
    finally:
        shutil.rmtree(home)
    print('remote scripts ok')


def main():
    require(len(PLAIN) == 54, 'migration token length')
    test_static()
    test_refuses_without_a_mode()
    test_host_test_cannot_target_a_normal_home()
    test_wrong_archive_does_not_call_ssh()
    test_preflight_and_run()
    test_failed_check_restores_and_skips()
    test_remote_router_scripts()
    print('pr23 lan auth host checks passed')


if __name__ == '__main__':
    main()
