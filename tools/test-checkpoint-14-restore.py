#!/usr/bin/env python3
"""Host checks for the checkpoint 1.4 restore script. No router and no real ssh."""
import hashlib
import os
import shutil
import signal
import subprocess
import tempfile
import time
from pathlib import Path

ROOT = Path(__file__).resolve().parents[1]
SCRIPT = ROOT / 'tools' / 'checkpoint-14-restore.sh'


def require(cond, message):
    if not cond:
        raise SystemExit(message)


def sha(data):
    if isinstance(data, str):
        data = data.encode()
    return hashlib.sha256(data).hexdigest()


def write_exe(path, text):
    path.write_text(text)
    path.chmod(0o755)


def remote_body():
    text = SCRIPT.read_text()
    start = "<<'REMOTE'\n"
    begin = text.find(start)
    require(begin >= 0, 'remote script missing')
    begin += len(start)
    end = text.find('\nREMOTE\n', begin)
    require(end >= 0, 'remote script unterminated')
    return text[begin:end] + '\n'


def code_lines(text):
    return '\n'.join(
        line for line in text.splitlines()
        if line.strip() and not line.lstrip().startswith('#')
    )


def test_static():
    text = SCRIPT.read_text()
    lines = [line for line in text.splitlines()[1:] if line.strip() and not line.lstrip().startswith('#')]
    require(lines and lines[0] == 'set +x', 'trace is not disabled first')
    code = code_lines(text)
    require('set -x' not in code, 'enables trace')
    require('ORIG_GW=30ade31e56c932e3b017366e824947707837a97bddbb45fe5066d564f6b4f235' in text, 'original gateway')
    require('ORIG_WEB=bd41bb3e57c9c8f08489f4c97a4ea1dba4b2a0e65f9b9bb804c8e673f406803a' in text, 'original web')
    require('MAIN=551682b6412854482f50fae5c162ece73a701fa5eb0860bbd98fcb4d190b2c60' in text, 'main gateway')
    require('SERVICE=1be2827595c85996d412e8fffee522d953acdd86352d1c296c4f4266630f969a' in text, 'service')
    require('APPLY=b75a222fcd95227e1e6583ce0cb235382c3f30a2a8c5e2a11af70f4657210603' in text, 'apply')
    require("trap 'exit 130' INT" in text and "trap 'exit 143' TERM" in text, 'signals')
    require('trap on_exit EXIT\n' in text, 'exit handler')
    require('trap on_exit EXIT INT TERM' not in text, 'signals bypass the exit handler')
    require('curl -q ' in text, 'curl can read curlrc')
    body = remote_body()
    require("trap 'exit 130' INT" in body and "trap 'exit 143' TERM" in body, 'remote signals')
    require('cfgmtd' not in code and 'reboot' not in code and 'install.sh' not in code, 'flash or installer')
    require('--guard-check' in body, 'guard check')
    require('--guard-only' not in code and '--guard-remove' not in code, 'guard would change rules')
    require('auth-token' not in code, 'verifier')
    require('killall utr-gateway-lan' in body and 'killall utr-web' in body, 'restart names')
    checked = subprocess.run(['bash', '-n', str(SCRIPT)], check=False)
    require(checked.returncode == 0, 'bash -n failed')
    checked = subprocess.run(['sh', '-n'], input=body, text=True, check=False)
    require(checked.returncode == 0, 'remote sh -n failed')
    proc = subprocess.run(['bash', str(SCRIPT)], capture_output=True, text=True, check=False)
    require(proc.returncode == 2, proc.stderr)
    print('static ok')


def put(path, data, mode=0o644):
    path.parent.mkdir(parents=True, exist_ok=True)
    path.write_bytes(data if isinstance(data, bytes) else data.encode())
    path.chmod(mode)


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
    write_exe(bin_dir / 'sleep', '''#!/bin/sh
exit 0
''')


def run_remote(root, op, blobs, bin_dir):
    env = os.environ.copy()
    env['PATH'] = str(bin_dir) + os.pathsep + env.get('PATH', '')
    return subprocess.run(
        ['sh', '-s', '--',
         sha(blobs['orig_gw']), sha(blobs['orig_web']), sha(blobs['main']),
         sha(blobs['service']), sha(blobs['apply']), sha(blobs['web']),
         str(root), op],
        input=remote_body(),
        text=True,
        capture_output=True,
        env=env,
        check=False,
    )


def test_remote():
    home = Path(tempfile.mkdtemp(prefix='hw-14-remote.'))
    try:
        bin_dir = home / 'bin'
        bin_dir.mkdir()
        router_fakes(bin_dir)
        blobs = {
            'main': b'main-gateway',
            'web': b'main-web',
            'orig_gw': b'orig-gateway',
            'orig_web': b'orig-web',
            'service': b'service-script',
            'apply': b'apply-script',
        }
        root = home / 'router'
        base = root / 'etc' / 'persistent' / 'utr-enhanced'
        put(base / 'v05' / 'utr-gateway-lan', blobs['main'], 0o700)
        put(base / 'v05' / 'utr-web.gz', blobs['web'])
        put(base / 'v05' / 'service.sh', blobs['service'], 0o755)
        put(base / 'v05' / 'apply.sh', blobs['apply'], 0o755)
        put(base / 'v05' / 'settings', b'settings-v1')
        put(base / 'service.sh', blobs['service'], 0o755)
        put(base / 'v05' / 'health09.sh', b'''#!/bin/sh
if [ "$1" != "--guard-check" ]; then
  echo bad-guard >&2
  exit 2
fi
echo iptables=protected
echo ip6tables=protected
exit 0
''', 0o755)
        put(root / 'etc' / 'version', b'BZ.6.6.118\n')
        put(root / 'etc' / 'dropbear' / 'authorized_keys', b'ssh-ed25519 AAAA fixture\n', 0o600)
        put(root / 'etc' / 'persistent' / '.ssh' / 'authorized_keys', b'ssh-ed25519 AAAA fixture\n', 0o600)
        put(root / 'tmp' / 'utr-hw-orig-gateway', blobs['orig_gw'], 0o700)
        put(root / 'tmp' / 'utr-hw-orig-web.gz', blobs['orig_web'])
        gateway = base / 'v05' / 'utr-gateway-lan'
        web = base / 'v05' / 'utr-web.gz'

        ok = run_remote(root, 'preflight', blobs, bin_dir)
        require(ok.returncode == 0, ok.stdout + ok.stderr)
        require('preflight_ok' in ok.stdout.splitlines(), ok.stdout)
        require(gateway.read_bytes() == blobs['main'], 'preflight changed the gateway')

        put(root / 'tmp' / 'utr-hw-orig-gateway', b'not-the-original', 0o700)
        rejected = run_remote(root, 'restore', blobs, bin_dir)
        require(rejected.returncode != 0, 'a bad original was installed')
        require(gateway.read_bytes() == blobs['main'], 'rejected restore changed the gateway')
        require(web.read_bytes() == blobs['web'], 'rejected restore changed the web archive')
        put(root / 'tmp' / 'utr-hw-orig-gateway', blobs['orig_gw'], 0o700)

        put(base / 'service.sh', b'archive-service', 0o755)
        blocked = run_remote(root, 'restore', blobs, bin_dir)
        require(blocked.returncode != 0, 'restore ran while the reconciler script was installed')
        require(gateway.read_bytes() == blobs['main'], 'script mismatch changed the gateway')
        put(base / 'service.sh', blobs['service'], 0o755)

        restored = run_remote(root, 'restore', blobs, bin_dir)
        require(restored.returncode == 0, restored.stdout + restored.stderr)
        for line in (
            'originals_restored', 'keys_unchanged:yes', 'settings_unchanged:yes',
            'iptables=protected', 'ip6tables=protected',
        ):
            require(line in restored.stdout.splitlines(), restored.stdout)
        require(gateway.read_bytes() == blobs['orig_gw'], 'gateway was not restored')
        require(web.read_bytes() == blobs['orig_web'], 'web was not restored')
        require((root / 'tmp' / 'utr-hw-orig-gateway').read_bytes() == blobs['orig_gw'], 'saved gateway was removed')
        require((base / 'service.sh').read_bytes() == blobs['service'], 'service changed')
        require((base / 'v05' / 'apply.sh').read_bytes() == blobs['apply'], 'apply changed')
    finally:
        shutil.rmtree(home)
    print('remote ok')


def test_workstation():
    home = Path(tempfile.mkdtemp(prefix='hw-14.'))
    try:
        bin_dir = home / 'bin'
        bin_dir.mkdir()
        state = home / 'state'
        state.mkdir()
        (state / 'ssh.log').write_text('')
        (state / 'curl.log').write_text('')
        (state / 'code').write_text('303\n')
        write_exe(bin_dir / 'ssh', f'''#!/usr/bin/env python3
import pathlib, sys
log = pathlib.Path({str(state / "ssh.log")!r})
spec = sys.argv[-1]
with log.open("a") as fh:
    fh.write(spec + "\\n")
if spec == "preflight":
    sys.stdout.write("iptables=protected\\nip6tables=protected\\npreflight_ok\\n")
    sys.exit(0)
if spec == "restore":
    if pathlib.Path({str(state / "fail-restore")!r}).exists():
        sys.stderr.write("FAIL: hash\\n")
        sys.exit(1)
    sys.stdout.write("gateway_pid:7\\nweb_pid:8\\nkeys_unchanged:yes\\nsettings_unchanged:yes\\niptables=protected\\nip6tables=protected\\noriginals_restored\\n")
    sys.exit(0)
sys.exit(9)
''')
        write_exe(bin_dir / 'curl', f'''#!/usr/bin/env python3
import pathlib, sys, time
args = sys.argv[1:]
if not args or args[0] != "-q":
    sys.exit(28)
if args[-1] != "https://192.168.29.1:8443/":
    sys.exit(28)
if "--cacert" not in args:
    sys.exit(28)
pathlib.Path({str(state / "curl.log")!r}).write_text(" ".join(args) + "\\n")
if pathlib.Path({str(state / "hold")!r}).exists():
    pathlib.Path({str(state / "mark")!r}).write_text("held")
    time.sleep(30)
code = pathlib.Path({str(state / "code")!r}).read_text().strip()
sys.stdout.write(code)
''')
        backup = home / 'utr-hw' / 'existing'
        backup.mkdir(parents=True)
        (backup / 'utr.crt').write_text('fixture-certificate\n')
        blobs = {
            'orig_gw': b'o', 'orig_web': b'w', 'main': b'm',
            'service': b's', 'apply': b'a', 'web': b'g',
        }
        env = os.environ.copy()
        env['HOME'] = str(home)
        env['PATH'] = str(bin_dir) + os.pathsep + env.get('PATH', '')
        env['UTR_HW_HOST_TEST'] = '1'
        env['UTR_HW_ORIG_GW_HASH'] = sha(blobs['orig_gw'])
        env['UTR_HW_ORIG_WEB_HASH'] = sha(blobs['orig_web'])
        env['UTR_HW_MAIN_HASH'] = sha(blobs['main'])
        env['UTR_HW_SERVICE_HASH'] = sha(blobs['service'])
        env['UTR_HW_APPLY_HASH'] = sha(blobs['apply'])
        env['UTR_HW_WEB_HASH'] = sha(blobs['web'])

        def invoke(args):
            return subprocess.run(
                ['bash', str(SCRIPT), *args],
                capture_output=True, text=True, env=env, check=False,
            )

        proc = invoke(['--preflight'])
        require(proc.returncode == 0, proc.stdout + proc.stderr)
        require('PASS preflight' in proc.stdout.splitlines(), proc.stdout)
        require('PASS checkpoint_1_4' not in proc.stdout, proc.stdout)
        require((state / 'ssh.log').read_text().strip() == 'preflight', (state / 'ssh.log').read_text())

        (state / 'ssh.log').write_text('')
        proc = invoke(['--run'])
        require(proc.returncode == 0, proc.stdout + proc.stderr)
        for line in ('PASS preflight', 'PASS restore', 'unauth code=303', 'PASS unauth', 'PASS checkpoint_1_4'):
            require(line in proc.stdout.splitlines(), proc.stdout)
        require('restore' in (state / 'ssh.log').read_text(), (state / 'ssh.log').read_text())
        require('-q' in (state / 'curl.log').read_text(), (state / 'curl.log').read_text())

        (state / 'code').write_text('500\n')
        (state / 'ssh.log').write_text('')
        proc = invoke(['--run'])
        require(proc.returncode != 0, proc.stdout)
        require('PASS checkpoint_1_4' not in proc.stdout, proc.stdout)
        require('FAIL: unauth' in proc.stderr, proc.stderr)

        (state / 'code').write_text('303\n')
        (state / 'fail-restore').write_text('1')
        proc = invoke(['--run'])
        require(proc.returncode != 0, proc.stdout + proc.stderr)
        require('PASS checkpoint_1_4' not in proc.stdout, proc.stdout)
        (state / 'fail-restore').unlink()

        (state / 'hold').write_text('1')
        held = subprocess.Popen(
            ['bash', str(SCRIPT), '--run'],
            text=True, stdout=subprocess.PIPE, stderr=subprocess.PIPE,
            env=env, start_new_session=True,
        )
        deadline = time.time() + 10
        while time.time() < deadline:
            if (state / 'mark').exists():
                break
            if held.poll() is not None:
                break
            time.sleep(0.05)
        require((state / 'mark').exists(), 'curl did not start')
        os.killpg(held.pid, signal.SIGTERM)
        out, err = held.communicate(timeout=10)
        require(held.returncode != 0, out + err)
        require('PASS checkpoint_1_4' not in out, out)
    finally:
        proc = locals().get('held')
        if proc is not None and proc.poll() is None:
            os.killpg(proc.pid, signal.SIGTERM)
            proc.communicate(timeout=10)
        shutil.rmtree(home)
    print('workstation ok')


def main():
    test_static()
    test_remote()
    test_workstation()
    print('checkpoint 1.4 ok')


if __name__ == '__main__':
    main()
