#!/usr/bin/env python3
"""Host evidence for the accept-loop beat and the stall backstop.

Source-level reads of the gateway, the installer, and the runtime service.
Simulated: the beat function compiled on this host, a plain TCP accept with
SO_RCVTIMEO, and the service-loop beat block with stand-in pidof and kill.
Not physical hardware. Not OpenSSL. Not a BZ.6.6.118 result.

tools/test-avail90.py still covers the plain-TCP read alarm, the zero read
timeout, and the pidof rule by itself. This file does not edit session90.h,
SSH keys, or compiler flags. The 25-second request alarm stays 25 seconds.
"""
import errno
import os
import socket
import stat
import subprocess
import tempfile
import time
import unittest
from pathlib import Path

ROOT = Path(__file__).resolve().parents[1]
GATEWAY = ROOT / 'web' / 'gateway.c'
SHIPPED = ROOT / 'src' / 'shipped' / 'gateway.c'
RUNTIME = ROOT / 'src' / 'runtime' / 'service.sh'
INSTALL = ROOT / 'web' / 'utr-v90-install.sh'
PATCH = ROOT / 'web' / 'patch-avail-beat.py'

ACCEPT_C = r'''
#define _GNU_SOURCE
#include <errno.h>
#include <netinet/in.h>
#include <stdio.h>
#include <stdlib.h>
#include <string.h>
#include <sys/socket.h>
#include <time.h>
#include <unistd.h>

static double mono(void) {
    struct timespec ts;
    clock_gettime(CLOCK_MONOTONIC, &ts);
    return (double)ts.tv_sec + (double)ts.tv_nsec / 1000000000.0;
}

int main(int argc, char **argv) {
    if (argc != 3) return 9;
    int timeout = atoi(argv[1]);
    int naccept = atoi(argv[2]);
    int srv = socket(AF_INET, SOCK_STREAM, 0);
    if (srv < 0) return 4;
    int yes = 1;
    setsockopt(srv, SOL_SOCKET, SO_REUSEADDR, &yes, sizeof yes);
    struct sockaddr_in addr;
    memset(&addr, 0, sizeof addr);
    addr.sin_family = AF_INET;
    addr.sin_addr.s_addr = htonl(INADDR_LOOPBACK);
    addr.sin_port = 0;
    if (bind(srv, (void *)&addr, sizeof addr) != 0) return 5;
    if (listen(srv, 8) != 0) return 6;
    struct timeval tv;
    tv.tv_sec = timeout;
    tv.tv_usec = 0;
    if (setsockopt(srv, SOL_SOCKET, SO_RCVTIMEO, &tv, sizeof tv) != 0) return 3;
    socklen_t len = sizeof addr;
    if (getsockname(srv, (void *)&addr, &len) != 0) return 7;
    printf("ready %u %d\n", (unsigned)ntohs(addr.sin_port), (int)getpid());
    fflush(stdout);
    for (int i = 0; i < naccept; i++) {
        double t0 = mono();
        errno = 0;
        int fd = accept(srv, 0, 0);
        int err = errno;
        double dt = mono() - t0;
        printf("accept pid=%d fd=%d errno=%d dt=%.3f\n", (int)getpid(), fd, fd < 0 ? err : 0, dt);
        fflush(stdout);
        if (fd >= 0) {
            char buf[8];
            ssize_t n = read(fd, buf, sizeof buf);
            if (n < 0) return 8;
            ssize_t w = write(fd, "OK\n", 3);
            if (w != 3) return 8;
            close(fd);
        }
    }
    return 0;
}
'''

FLAGS_C = r'''
#define _GNU_SOURCE
#include <fcntl.h>
int main(void) {
    int flags = O_WRONLY | O_CREAT | O_EXCL | O_NOFOLLOW | O_NONBLOCK;
    if (flags != 133313) return 2;
    if (0600 != 384) return 3;
    return 0;
}
'''


def between(text, start, end):
    i = text.index(start)
    j = text.index(end, i + len(start))
    return text[i + len(start):j]


def compile_c(directory, name, source):
    path = directory / (name + '.c')
    binary = directory / name
    path.write_text(source)
    subprocess.run(
        ['cc', '-Wall', '-Wextra', '-Werror', '-O2', str(path), '-o', str(binary)],
        check=True,
    )
    return binary


class Tests(unittest.TestCase):
    def test_source_keeps_one_accept_and_the_25s_alarm(self):
        gateway = GATEWAY.read_text()
        shipped = SHIPPED.read_text()
        install = INSTALL.read_text()
        runtime = RUNTIME.read_text()
        patch = PATCH.read_text()
        fn = between(gateway, '/* UTR_BEAT_FN_BEGIN */\n', '/* UTR_BEAT_FN_END */\n')
        self.assertEqual(fn, between(shipped, '/* UTR_BEAT_FN_BEGIN */\n', '/* UTR_BEAT_FN_END */\n'))
        self.assertNotIn('s90_', fn)
        self.assertNotIn('auth-token', fn)
        self.assertNotIn('auth-secret', fn)
        self.assertIn('133313', fn)
        self.assertIn('"/tmp/utr-gateway-lan.beat"', fn)
        self.assertIn('"/proc/uptime"', fn)
        for text in (gateway, shipped):
            self.assertIn('struct timeout tv={5,0};', text)
            self.assertNotIn('{0,0}', text)
            self.assertNotIn('pthread', text)
            self.assertIn('if(listen(server,8)<0) exit(9);', text)
            self.assertIn('timeouts(server);', text)
            self.assertEqual(text.count('accept(server,0,0)'), 1)
            self.assertEqual(text.count('static void on_alarm(int n){(void)n;}'), 1)
            self.assertLess(text.index('beat();'), text.index('accept(server,0,0)'))
        self.assertNotIn('alarm(25)', gateway)
        self.assertEqual(shipped.count('alarm(25);'), 1)
        self.assertEqual(shipped.count('alarm(0);'), 1)
        self.assertLess(shipped.index('accept(server,0,0)'), shipped.index('alarm(25);'))
        self.assertLess(shipped.index('alarm(25);'), shipped.index('alarm(0);'))
        self.assertIn(
            "p=p.replace('        timeouts(fd);\\n        void *ssl','        alarm(25);\\n        timeouts(fd);\\n        void *ssl')",
            install,
        )
        self.assertIn(
            '-Werror=trigraphs -Os -s -mcpu=cortex-a7 -mfloat-abi=softfp -fno-stack-protector '
            '-fno-builtin -fno-pie -no-pie -nostdlib -Wl,-e,_start '
            '-Wl,--dynamic-linker=/lib/ld-musl-arm.so.1 -o utr-gateway-lan gateway.c gateway-stub.so',
            install,
        )
        self.assertEqual(install.count('python3 "$ROOT/patch-avail-beat.py" service.sh'), 1)
        self.assertIn('_gw_beat_at + 90', patch)
        self.assertIn('_gw_beat_at + 90', runtime)
        self.assertNotIn('alarm(24)', runtime)
        self.assertEqual(runtime.count('# UTR_BEAT_BEGIN'), 1)
        self.assertEqual(runtime.count('# UTR_BEAT_END'), 1)
        tail = runtime[runtime.index('# UTR_BEAT_END'):]
        self.assertIn(
            'if ! pidof utr-gateway-lan >/dev/null; then "$B/utr-gateway-lan"',
            tail,
        )
        self.assertIn('else killall utr-gateway-lan 2>/dev/null; fi', tail)
        self.assertLess(runtime.index('v05_input_jump'), runtime.index('# UTR_BEAT_BEGIN'))
        subprocess.run(['sh', '-n', str(RUNTIME)], check=True)
        with tempfile.TemporaryDirectory() as directory:
            binary = compile_c(Path(directory), 'flags', FLAGS_C)
            subprocess.run([str(binary)], check=True)

    def test_beat_write_is_the_uptime_integer_and_fails_closed(self):
        gateway = GATEWAY.read_text()
        fn = between(gateway, '/* UTR_BEAT_FN_BEGIN */\n', '/* UTR_BEAT_FN_END */\n')
        with tempfile.TemporaryDirectory() as directory:
            directory = Path(directory)
            uptime = directory / 'uptime'
            beat = directory / 'beat'
            body = fn.replace('"/proc/uptime"', '"' + str(uptime) + '"')
            body = body.replace('"/tmp/utr-gateway-lan.beat"', '"' + str(beat) + '"')
            self.assertNotIn('/tmp/utr-gateway-lan.beat', body)
            self.assertNotIn('/proc/uptime', body)
            binary = compile_c(
                directory,
                'beatbin',
                '#include <fcntl.h>\n#include <unistd.h>\n' + body + '\nint main(void){beat();return 0;}\n',
            )
            nested = directory / 'locked'
            nested.mkdir()
            locked_beat = nested / 'beat'
            binary_ro = compile_c(
                directory,
                'beat-ro',
                '#include <fcntl.h>\n#include <unistd.h>\n'
                + fn.replace('"/proc/uptime"', '"' + str(uptime) + '"').replace(
                    '"/tmp/utr-gateway-lan.beat"', '"' + str(locked_beat) + '"'
                )
                + '\nint main(void){beat();return 0;}\n',
            )
            old = os.umask(0o077)
            try:
                uptime.write_text('100.50 1.0\n')
                subprocess.run([str(binary)], check=True)
                self.assertEqual(beat.read_text(), '100\n')
                self.assertEqual(stat.S_IMODE(beat.stat().st_mode), 0o600)

                uptime.write_text('105.1 2\n')
                subprocess.run([str(binary)], check=True)
                self.assertEqual(beat.read_text(), '105\n')

                sentinel = directory / 'sentinel'
                sentinel.write_text('KEEP')
                beat.unlink()
                beat.symlink_to(sentinel)
                uptime.write_text('110.0 1\n')
                subprocess.run([str(binary)], check=True)
                self.assertEqual(sentinel.read_text(), 'KEEP')
                self.assertTrue(beat.is_file())
                self.assertFalse(beat.is_symlink())
                self.assertEqual(beat.read_text(), '110\n')

                beat.unlink()
                beat.mkdir()
                (beat / 'child').write_text('stay')
                uptime.write_text('120.0 1\n')
                subprocess.run([str(binary)], check=True)
                self.assertTrue(beat.is_dir())
                self.assertEqual((beat / 'child').read_text(), 'stay')
                (beat / 'child').unlink()
                beat.rmdir()

                uptime.write_text('nope\n')
                beat.write_text('50\n')
                subprocess.run([str(binary)], check=True)
                self.assertFalse(beat.exists())

                uptime.write_text('130.0 1\n')
                nested.chmod(0o500)
                subprocess.run([str(binary_ro)], check=True)
                self.assertFalse(locked_beat.exists())
            finally:
                if nested.exists():
                    nested.chmod(0o700)
                os.umask(old)

    def test_accept_timeout_serves_the_next_client_and_zero_does_not(self):
        with tempfile.TemporaryDirectory() as directory:
            binary = compile_c(Path(directory), 'accept', ACCEPT_C)
            timed_out, served = self.accept_pair(binary, '1', '2')
            self.assertEqual(timed_out['pid'], served['pid'])
            self.assertEqual(int(timed_out['fd']), -1)
            self.assertEqual(int(timed_out['errno']), errno.EAGAIN)
            self.assertGreaterEqual(float(timed_out['dt']), 0.8)
            self.assertLess(float(timed_out['dt']), 2.5)
            self.assertGreaterEqual(int(served['fd']), 0)
            self.assertEqual(int(served['errno']), 0)
            self.assertLess(float(served['dt']), 0.5)

            quick = self.accept_now(binary)
            self.assertGreaterEqual(int(quick['fd']), 0)
            self.assertLess(float(quick['dt']), 0.5)
            self.assertEqual(quick['payload'], b'OK\n')

            self.assertTrue(self.zero_timeout_stays_blocked(binary))

    def accept_pair(self, binary, timeout, count):
        process = subprocess.Popen(
            [str(binary), timeout, count],
            stdout=subprocess.PIPE,
            stderr=subprocess.PIPE,
            text=True,
        )
        try:
            ready = process.stdout.readline().strip().split()
            self.assertEqual(ready[0], 'ready')
            port = int(ready[1])
            first = self.parse_accept(process.stdout.readline())
            client = socket.create_connection(('127.0.0.1', port))
            client.sendall(b'hi')
            payload = client.recv(8)
            second = self.parse_accept(process.stdout.readline())
            client.close()
            code = process.wait(timeout=5)
            err = process.stderr.read()
            self.assertEqual(code, 0, err)
            self.assertEqual(payload, b'OK\n')
            return first, second
        finally:
            if process.poll() is None:
                process.kill()
                process.wait(timeout=3)
            process.stdout.close()
            process.stderr.close()

    def accept_now(self, binary):
        process = subprocess.Popen(
            [str(binary), '1', '1'],
            stdout=subprocess.PIPE,
            stderr=subprocess.PIPE,
            text=True,
        )
        try:
            ready = process.stdout.readline().strip().split()
            port = int(ready[1])
            client = socket.create_connection(('127.0.0.1', port))
            client.sendall(b'hi')
            row = self.parse_accept(process.stdout.readline())
            row['payload'] = client.recv(8)
            client.close()
            self.assertEqual(process.wait(timeout=5), 0)
            return row
        finally:
            if process.poll() is None:
                process.kill()
                process.wait(timeout=3)
            process.stdout.close()
            process.stderr.close()

    def zero_timeout_stays_blocked(self, binary):
        process = subprocess.Popen(
            [str(binary), '0', '1'],
            stdout=subprocess.PIPE,
            stderr=subprocess.PIPE,
            text=True,
        )
        ready = process.stdout.readline().strip().split()
        self.assertEqual(ready[0], 'ready')
        time.sleep(1.2)
        still = process.poll() is None
        if process.poll() is None:
            process.kill()
        process.wait(timeout=3)
        err = process.stderr.read()
        rest = process.stdout.read()
        process.stdout.close()
        process.stderr.close()
        self.assertTrue(still, err + rest)
        self.assertNotIn('accept pid=', rest)
        return True

    def parse_accept(self, line):
        fields = {}
        for part in line.split():
            if '=' not in part:
                continue
            key, value = part.split('=', 1)
            fields[key] = value
        self.assertIn('pid', fields, line)
        return fields

    def test_stall_backstop_kills_only_an_armed_frozen_pid(self):
        with tempfile.TemporaryDirectory() as directory:
            directory = Path(directory)
            kept = [
                {'uptime': '1000', 'beat': '1000', 'pid': '42'},
                {'uptime': '1080', 'beat': '1080', 'pid': '42'},
                {'uptime': '1160', 'beat': '1160', 'pid': '42'},
            ]
            self.assertNotIn('command kill', self.run_beat(directory, kept)[1])

            frozen = [
                {'uptime': '100', 'beat': '50', 'pid': '42'},
                {'uptime': '400', 'beat': '50', 'pid': '42'},
            ]
            self.assertNotIn('command kill', self.run_beat(directory, frozen)[1])

            missing = [
                {'uptime': '1000', 'beat': None, 'pid': '42'},
                {'uptime': '2000', 'beat': None, 'pid': '42'},
            ]
            self.assertNotIn('command kill', self.run_beat(directory, missing)[1])

            target = directory / 'target'
            target.write_text('same\n')
            linked = [
                {'uptime': '1000', 'beat': '1000', 'pid': '42'},
                {'uptime': '1010', 'beat': '1010', 'pid': '42'},
                {'uptime': '1200', 'symlink': str(target), 'pid': '42'},
            ]
            self.assertNotIn('command kill', self.run_beat(directory, linked)[1])
            self.assertEqual(target.read_text(), 'same\n')

            other = [
                {'uptime': '1000', 'beat': '1000', 'pid': '42'},
                {'uptime': '1010', 'beat': '1010', 'pid': '42'},
                {'uptime': '1200', 'beat': '1010', 'pid': '42', 'comm': 'utr-web'},
            ]
            self.assertNotIn('command kill', self.run_beat(directory, other)[1])

            two = [
                {'uptime': '1000', 'beat': '1000', 'pid': '42'},
                {'uptime': '1010', 'beat': '1010', 'pid': '7 8'},
                {'uptime': '1200', 'beat': '1010', 'pid': '7 8'},
            ]
            self.assertNotIn('command kill', self.run_beat(directory, two)[1])

            early = [
                {'uptime': '1000', 'beat': '1000', 'pid': '42'},
                {'uptime': '1005', 'beat': '1005', 'pid': '42'},
                {'uptime': '1094', 'beat': '1005', 'pid': '42'},
            ]
            self.assertNotIn('command kill', self.run_beat(directory, early)[1])

            stalled = [
                {'uptime': '1000', 'beat': '1000', 'pid': '42'},
                {'uptime': '1010', 'beat': '1010', 'pid': '42'},
                {'uptime': '1100', 'beat': '1010', 'pid': '42'},
                {'uptime': '1101', 'beat': '2000', 'pid': '99'},
                {'uptime': '2000', 'beat': '2000', 'pid': '99'},
            ]
            log, err = self.run_beat(directory, stalled)
            self.assertEqual(err.count('+ command kill 42'), 1)
            self.assertNotIn('command kill 99', err)
            self.assertIn('obs 2 armed=0 val=', log)
            self.assertIn('obs 3 armed=0', log)
            self.assertIn('obs 4 armed=0', log)

    def run_beat(self, directory, observations):
        runtime = RUNTIME.read_text()
        start = runtime.index('   # UTR_BEAT_BEGIN\n')
        end = runtime.index('   # UTR_BEAT_END\n', start)
        block = runtime[start:end + len('   # UTR_BEAT_END\n')]
        beat = directory / 'beat'
        uptime = directory / 'uptime'
        proc = directory / 'proc'
        proc.mkdir(exist_ok=True)
        pidfile = directory / 'pid'
        pidof = directory / 'pidof'
        pidof.write_text('#!/bin/sh\nif [ ! -s "$PIDFILE" ]; then exit 1; fi\ncat "$PIDFILE"\n')
        pidof.chmod(0o755)
        block = block.replace('/tmp/utr-gateway-lan.beat', str(beat))
        block = block.replace('/proc/uptime', str(uptime))
        block = block.replace('/proc/', str(proc) + '/')
        parts = ['#!/bin/sh\nset -x\n']
        for index, obs in enumerate(observations):
            parts.append('printf "%s\\n" "' + obs['uptime'] + '" > "' + str(uptime) + '"\n')
            if obs.get('symlink'):
                parts.append('rm -f "' + str(beat) + '"\n')
                parts.append('ln -s "' + obs['symlink'] + '" "' + str(beat) + '"\n')
            elif obs.get('beat') is None:
                parts.append('rm -f "' + str(beat) + '"\n')
            else:
                parts.append('rm -f "' + str(beat) + '"\n')
                parts.append('printf "%s\\n" "' + obs['beat'] + '" > "' + str(beat) + '"\n')
            pid = obs.get('pid', '')
            parts.append('printf "%s\\n" "' + pid + '" > "' + str(pidfile) + '"\n')
            if pid.isdigit():
                slot = proc / pid
                parts.append('mkdir -p "' + str(slot) + '"\n')
                parts.append(
                    'printf "%s\\n" "' + obs.get('comm', 'utr-gateway-lan') + '" > "'
                    + str(slot / 'comm') + '"\n'
                )
            parts.append(block)
            parts.append(
                'echo "obs ' + str(index) + ' armed=${_gw_beat_armed:-} val=${_gw_beat_val:-}"\n'
            )
        script = directory / 'run.sh'
        script.write_text(''.join(parts))
        env = os.environ.copy()
        env['PATH'] = str(directory) + os.pathsep + env.get('PATH', '')
        env['PIDFILE'] = str(pidfile)
        result = subprocess.run(['sh', str(script)], env=env, capture_output=True, text=True)
        self.assertEqual(result.returncode, 0, result.stderr + result.stdout)
        return result.stdout, result.stderr

    def test_patch_rejects_a_service_without_the_single_anchor(self):
        with tempfile.TemporaryDirectory() as directory:
            directory = Path(directory)
            missing = directory / 'missing.sh'
            missing.write_text('#!/bin/sh\necho ok\n')
            refused = subprocess.run(
                ['python3', str(PATCH), str(missing)],
                capture_output=True, text=True,
            )
            self.assertNotEqual(refused.returncode, 0)
            self.assertIn('no single gateway pidof', refused.stderr)
            self.assertEqual(missing.read_text(), '#!/bin/sh\necho ok\n')

            doubled = directory / 'double.sh'
            line = '   if ! pidof utr-gateway-lan >/dev/null; then "$B/utr-gateway-lan" >/tmp/utr-gateway-lan.log 2>&1 </dev/null & fi\n'
            doubled.write_text('#!/bin/sh\n' + line + line)
            again = subprocess.run(
                ['python3', str(PATCH), str(doubled)],
                capture_output=True, text=True,
            )
            self.assertNotEqual(again.returncode, 0)
            self.assertEqual(doubled.read_text(), '#!/bin/sh\n' + line + line)

            current = directory / 'service.sh'
            current.write_text(RUNTIME.read_text())
            before = current.read_text()
            subprocess.run(['python3', str(PATCH), str(current)], check=True)
            self.assertEqual(current.read_text(), before)


if __name__ == '__main__':
    unittest.main(verbosity=2)
