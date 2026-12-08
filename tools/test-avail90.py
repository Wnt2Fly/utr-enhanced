#!/usr/bin/env python3
"""Host evidence for management-interface availability.

Source-level reads of the tracked gateway, session, installer, and watchdog.
Simulated: the session functions compiled on this host, and a plain TCP read
loop that uses the same empty SIGALRM handler and socket-timeout pattern.
Not physical hardware. Not OpenSSL. Not a BZ.6.6.118 result.

This file does not edit web/session90.h or the gateway. The per-source table
below is an unshipped model of a change this tree does not enable.
"""
import hashlib
import os
import socket
import subprocess
import tempfile
import threading
import time
import unittest
from pathlib import Path

ROOT = Path(__file__).resolve().parents[1]
SESSION = ROOT / 'web' / 'session90.h'
GATEWAY = ROOT / 'web' / 'gateway.c'
INSTALL = ROOT / 'web' / 'utr-v90-install.sh'
SERVICE = ROOT / 'web' / 'utr-v05-install.sh'
WATCHDOG = ROOT / 'web' / 'watchdog90.sh'
PATCH = ROOT / 'web' / 'patch-gateway90.py'
LOGIN = ROOT / 'web' / 'login90.html'
DESIGN = ROOT / 'docs' / 'AUTH-AVAILABILITY.md'
PASSWORD = 'abcdefghijklmnopqrstuvwxyzABCDEFGHIJKLMNOPQRSTUVWXYZ'

SERVER_C = r'''
#define _GNU_SOURCE
#include <netinet/in.h>
#include <signal.h>
#include <stdio.h>
#include <stdlib.h>
#include <string.h>
#include <sys/socket.h>
#include <time.h>
#include <unistd.h>

static volatile sig_atomic_t alarmed;

static void on_alarm(int n) {
    (void)n;
    alarmed = 1;
}

static double mono(void) {
    struct timespec ts;
    clock_gettime(CLOCK_MONOTONIC, &ts);
    return (double)ts.tv_sec + (double)ts.tv_nsec / 1000000000.0;
}

static int serve_one(int srv, int alarm_s, int rcv_s) {
    struct sockaddr_in peer;
    socklen_t len = sizeof peer;
    int fd = accept(srv, (void *)&peer, &len);
    if (fd < 0) return 1;
    struct timeval tv;
    tv.tv_sec = rcv_s;
    tv.tv_usec = 0;
    if (setsockopt(fd, SOL_SOCKET, SO_RCVTIMEO, &tv, sizeof tv) != 0) return 2;
    alarmed = 0;
    if (signal(SIGALRM, on_alarm) == SIG_ERR) return 3;
    alarm((unsigned)alarm_s);
    char req[8192];
    memset(req, 0, sizeof req);
    int total = 0;
    double t0 = mono();
    while (total < (int)sizeof req - 1) {
        int n = (int)read(fd, req + total, sizeof req - 1 - (size_t)total);
        if (n <= 0) break;
        total += n;
        req[total] = 0;
        if (strstr(req, "\r\n\r\n") != 0) break;
    }
    alarm(0);
    double dt = mono() - t0;
    char msg[96];
    int m = snprintf(msg, sizeof msg, "OK alarmed=%d bytes=%d\n", (int)alarmed, total);
    if (m > 0) {
        ssize_t w = write(fd, msg, (size_t)m);
        (void)w;
    }
    fprintf(stderr, "pid=%d alarmed=%d bytes=%d dt=%.3f\n", (int)getpid(), (int)alarmed, total, dt);
    fflush(stderr);
    close(fd);
    return 0;
}

int main(int argc, char **argv) {
    if (argc != 4) return 9;
    int alarm_s = atoi(argv[1]);
    int rcv_s = atoi(argv[2]);
    int nreq = atoi(argv[3]);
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
    socklen_t len = sizeof addr;
    if (getsockname(srv, (void *)&addr, &len) != 0) return 7;
    printf("ready %d %u\n", (int)getpid(), (unsigned)ntohs(addr.sin_port));
    fflush(stdout);
    for (int i = 0; i < nreq; i++) {
        if (serve_one(srv, alarm_s, rcv_s) != 0) return 8;
    }
    return 0;
}
'''


def digest(path):
    return hashlib.sha256(path.read_bytes()).hexdigest()


def quoted_define(header, name):
    key = '#define ' + name + ' "'
    start = header.index(key) + len(key)
    return header[start:header.index('"', start)]


def compile_session(directory):
    header = SESSION.read_text()
    if header.count('#define S90_ROUNDS 100000') != 1:
        raise AssertionError('session rounds constant changed')
    # Retarget the header's own token and secret paths. The Basic lines below
    # send the password fixture, not the stored verifier.
    copy = header.replace('#define S90_ROUNDS 100000', '#define S90_ROUNDS 1000', 1)
    copy = copy.replace(quoted_define(header, 'S90_TOKEN'), str(directory / 'token'), 1)
    copy = copy.replace(quoted_define(header, 'S90_SECRET'), str(directory / 'secret'), 1)
    source = directory / 'lockout.c'
    source.write_text(
        '#include <unistd.h>\n#include <fcntl.h>\n#include <string.h>\n'
        '#include <stdio.h>\n#include <assert.h>\n#include <sys/stat.h>\n'
        + copy
        + r'''
int main(void) {
 const char *k="''' + PASSWORD + r'''";
 FILE *f=fopen(S90_TOKEN,"w"); assert(f); fputs(k,f); fclose(f);
 assert(s90_sync());
 unsigned long now=s90_now(); assert(now>0);
 char good[640], bad[256], basic[640], cookie[320];
 snprintf(good,sizeof good,"POST /login HTTP/1.1\r\nX-UTR-Action: 1\r\nX-UTR-Login: %s\r\n\r\n",k);
 snprintf(bad,sizeof bad,"POST /login HTTP/1.1\r\nX-UTR-Action: 1\r\nX-UTR-Login: bad\r\n\r\n");
 snprintf(basic,sizeof basic,"GET / HTTP/1.1\r\nAuthorization: Basic %s\r\nX-UTR-API: 1\r\n\r\n",k);
 for (int i=0;i<4;i++) assert(s90_login(bad,now)==-1);
 int slot=s90_login(good,now); assert(slot>=0);
 for (int i=0;i<4;i++) assert(s90_login(bad,now)==-1);
 assert(s90_login(good,now)>=0);
 slot=s90_login(good,now); assert(slot>=0);
 assert(s90_root_redirect("GET / HTTP/1.1\r\n\r\n"));
 assert(strstr(s90_cookie_reply(slot),"Secure; HttpOnly; SameSite=Strict"));
 snprintf(cookie,sizeof cookie,"GET / HTTP/1.1\r\nCookie: __Host-utr90=%s\r\n\r\n",s90_slots[slot].id);
 assert(s90_lookup(cookie,now)==slot);
 for (int i=0;i<5;i++) assert(s90_login(bad,now)==-1);
 assert(s90_login(bad,now)==-2);
 assert(s90_login(good,now)==-2);
 assert(s90_basic(basic,now)==-2);
 assert(s90_lookup(cookie,now)==slot);
 assert(s90_login(good,now+29)==-2);
 assert(s90_basic(basic,now+29)==-2);
 assert(s90_lookup(cookie,now+29)==slot);
 for (int i=0;i<5;i++) assert(s90_login(bad,now+30)==-1);
 assert(s90_login(good,now+30)==-2);
 assert(s90_basic(basic,now+30)==-2);
 assert(s90_login(good,now+60)>=0);
 for (int i=0;i<3;i++) assert(s90_login(bad,now+60)==-1);
 for (int i=0;i<2;i++) assert(s90_basic("GET / HTTP/1.1\r\nAuthorization: Basic bad\r\nX-UTR-API: 1\r\n\r\n",now+60)==0);
 assert(s90_basic(basic,now+60)==-2);
 assert(s90_login(good,now+60)==-2);
 assert(s90_basic(basic,now+90)==1);
 return 0;
}
'''
    )
    binary = directory / 'lockout'
    subprocess.run(['cc', '-Wall', '-Wextra', '-O2', str(source), '-o', str(binary)], check=True)
    subprocess.run([str(binary)], check=True)


class UnshippedSourceTable:
    """Fixed 8-slot model. Not included by the gateway or by session90.h."""

    def __init__(self):
        self.slots = {}
        self.global_fails = 0
        self.global_block = 0
        self.evals = 0

    def attempt(self, addr, good, now, enforce_global):
        if enforce_global and now < self.global_block:
            return -2
        if addr in self.slots and now < self.slots[addr][1]:
            return -2
        if addr not in self.slots:
            if len(self.slots) >= 8:
                return -2
            self.slots[addr] = [0, 0]
        self.evals += 1
        if good:
            self.slots[addr] = [0, 0]
            if enforce_global:
                self.global_fails = 0
                self.global_block = 0
            return 1
        fails, _block = self.slots[addr]
        fails += 1
        block = 0
        if fails >= 5:
            fails = 0
            block = now + 30
        self.slots[addr] = [fails, block]
        if enforce_global:
            self.global_fails += 1
            if self.global_fails >= 5:
                self.global_fails = 0
                self.global_block = now + 30
        return 0


def parse_serves(text):
    rows = []
    for line in text.splitlines():
        if not line.startswith('pid='):
            continue
        fields = {}
        for part in line.split():
            key, value = part.split('=', 1)
            fields[key] = value
        rows.append(fields)
    return rows


class Tests(unittest.TestCase):
    def test_source_bounds_are_unchanged(self):
        gateway = GATEWAY.read_text()
        install = INSTALL.read_text()
        session = SESSION.read_text()
        service = SERVICE.read_text()
        watchdog = WATCHDOG.read_text()
        patch = PATCH.read_text()
        login = LOGIN.read_text()
        self.assertIn('static void on_alarm(int n){(void)n;}', gateway)
        self.assertIn('signal(14,(void *)on_alarm);', gateway)
        self.assertIn('struct timeout tv={5,0};', gateway)
        self.assertIn('setsockopt(fd,1,20,&tv,sizeof(tv));', gateway)
        self.assertIn('setsockopt(fd,1,21,&tv,sizeof(tv));', gateway)
        self.assertIn('if(listen(server,8)<0) exit(9);', gateway)
        self.assertIn('while(1) {', gateway)
        self.assertEqual(gateway.count('accept(server,0,0)'), 1)
        self.assertIn("alarm(25);", install)
        self.assertIn('alarm(0);', install)
        self.assertIn('struct timeval t={5,0};', install)
        self.assertIn('while(1){while(waitpid(-1,NULL,WNOHANG)>0){} int f=accept(s,0,0);', install)
        self.assertIn('static unsigned int s90_failures;', session)
        self.assertIn('static unsigned long s90_block_until;', session)
        self.assertIn('static int s90_login(const char *r,unsigned long now)', session)
        self.assertIn('static int s90_basic(const char *r,unsigned long now)', session)
        self.assertNotIn('s90_addr', session)
        login_fn = session[session.index('static int s90_login'):session.index('static void s90_append')]
        self.assertLess(login_fn.index('s90_block_until'), login_fn.index('s90_presented_ok'))
        basic_fn = session[session.index('static int s90_basic'):session.index('static int s90_lookup')]
        self.assertLess(basic_fn.index('s90_block_until'), basic_fn.index('s90_presented_ok'))
        lookup_fn = session[session.index('static int s90_lookup'):session.index('static int s90_new')]
        self.assertNotIn('s90_block_until', lookup_fn)
        self.assertNotIn('s90_failures', lookup_fn)
        self.assertIn('s90_load_idle()', lookup_fn)
        self.assertIn('#define S90_TTL 28800UL', session)
        self.assertIn('#define S90_COUNT 8', session)
        self.assertIn('for(unsigned int c=1;c<rounds;c++)', session)
        self.assertNotIn('alarm', session[session.index('static void s90_pbkdf2'):session.index('static int s90_hexval')])
        self.assertIn('slot90=credential90?s90_lookup(req,now90):-1', patch)
        self.assertIn('slot90<0&&(basic90=s90_basic(req,now90))<=0', patch)
        self.assertIn('Too many attempts. Wait 30 seconds and try again.', login)
        start = '   if ! pidof utr-gateway-lan >/dev/null; then "$B/utr-gateway-lan" >/tmp/utr-gateway-lan.log 2>&1 </dev/null & fi'
        self.assertIn(start, service)
        self.assertIn("if [ -f \"$P\" ] && kill -0 \"$(cat \"$P\")\" 2>/dev/null; then exit 0; fi", service)
        self.assertIn('else killall utr-gateway-lan 2>/dev/null; fi', service)
        self.assertIn('killall utr-web utr-gateway-lan 2>/dev/null || true', service)
        self.assertNotIn('watchdog90', service)
        self.assertIn('wd_killall utr-web utr-gateway-lan 2>/dev/null || true', watchdog)
        self.assertIn('restart) wd_restart;;', watchdog)
        self.assertIn('sleep 5', service)
        shipped = (ROOT / 'src/shipped/gateway.c').read_text()
        runtime = (ROOT / 'src/runtime/service.sh').read_text()
        self.assertIn('static void on_alarm(int n){(void)n;}', shipped)
        self.assertIn('alarm(25);', shipped)
        self.assertIn('alarm(0);', shipped)
        self.assertIn('struct timeout tv={5,0};', shipped)
        self.assertIn('if(listen(server,8)<0) exit(9);', shipped)
        self.assertIn('if ! pidof utr-gateway-lan >/dev/null; then "$B/utr-gateway-lan"', runtime)
        self.assertIn('else killall utr-gateway-lan 2>/dev/null; fi', runtime)

    def test_global_lockout_blocks_a_new_login(self):
        before = digest(SESSION)
        with tempfile.TemporaryDirectory() as directory:
            compile_session(Path(directory))
        self.assertEqual(digest(SESSION), before)
        self.assertIn('#define S90_ROUNDS 100000', SESSION.read_text())

    def test_plain_read_alarm_ends_the_request(self):
        with tempfile.TemporaryDirectory() as directory:
            directory = Path(directory)
            source = directory / 'serve.c'
            binary = directory / 'serve'
            source.write_text(SERVER_C)
            subprocess.run(
                ['cc', '-Wall', '-Wextra', '-Werror', '-O2', str(source), '-o', str(binary)],
                check=True,
            )
            alarm_row, next_row, waited = self.serve_pair(binary, '2', '5')
            self.assertEqual(alarm_row['pid'], next_row['pid'])
            self.assertEqual(alarm_row['alarmed'], '1')
            self.assertEqual(alarm_row['bytes'], '0')
            self.assertGreaterEqual(float(alarm_row['dt']), 1.4)
            self.assertLess(float(alarm_row['dt']), 3.5)
            self.assertLess(float(next_row['dt']), 0.5)
            self.assertGreaterEqual(waited, 1.0)

            timeout_row, timeout_next, timeout_waited = self.serve_pair(binary, '4', '2')
            self.assertEqual(timeout_row['alarmed'], '0')
            self.assertEqual(timeout_row['bytes'], '0')
            self.assertGreaterEqual(float(timeout_row['dt']), 1.4)
            self.assertLess(float(timeout_row['dt']), 3.5)
            self.assertEqual(timeout_row['pid'], timeout_next['pid'])
            self.assertGreaterEqual(timeout_waited, 1.0)

            dribbled = self.serve_dribble(binary)
            self.assertEqual(dribbled['alarmed'], '1')
            self.assertGreater(int(dribbled['bytes']), 0)
            self.assertLess(int(dribbled['bytes']), 64)
            self.assertGreaterEqual(float(dribbled['dt']), 1.4)
            self.assertLess(float(dribbled['dt']), 3.5)

            self.assertTrue(self.untimed_read_stays_blocked(binary))

    def serve_pair(self, binary, alarm_s, rcv_s):
        process = subprocess.Popen(
            [str(binary), alarm_s, rcv_s, '2'],
            stdout=subprocess.PIPE,
            stderr=subprocess.PIPE,
            text=True,
        )
        ready = process.stdout.readline().strip().split()
        self.assertEqual(ready[0], 'ready')
        port = int(ready[2])
        held = {}

        def hold():
            client = socket.create_connection(('127.0.0.1', port))
            time.sleep(8)
            try:
                client.recv(80)
            except OSError:
                pass
            client.close()

        def admin():
            time.sleep(0.15)
            started = time.monotonic()
            client = socket.create_connection(('127.0.0.1', port))
            client.sendall(b'GET / HTTP/1.1\r\nHost: x\r\n\r\n')
            data = client.recv(80)
            held['elapsed'] = time.monotonic() - started
            held['data'] = data
            client.close()

        threads = [threading.Thread(target=hold), threading.Thread(target=admin)]
        for thread in threads:
            thread.start()
        for thread in threads:
            thread.join(12)
        self.assertFalse(any(thread.is_alive() for thread in threads))
        code = process.wait(timeout=5)
        err = process.stderr.read()
        self.assertEqual(code, 0, err)
        rows = parse_serves(err)
        self.assertEqual(len(rows), 2, err)
        self.assertIn(b'OK alarmed=', held['data'])
        process.stdout.close()
        process.stderr.close()
        return rows[0], rows[1], held['elapsed']

    def serve_dribble(self, binary):
        process = subprocess.Popen(
            [str(binary), '2', '2', '1'],
            stdout=subprocess.PIPE,
            stderr=subprocess.PIPE,
            text=True,
        )
        ready = process.stdout.readline().strip().split()
        port = int(ready[2])
        client = socket.create_connection(('127.0.0.1', port))
        started = time.monotonic()
        try:
            for _ in range(10):
                client.sendall(b'A')
                time.sleep(0.3)
        except OSError:
            pass
        client.close()
        code = process.wait(timeout=8)
        self.assertEqual(code, 0)
        self.assertLess(time.monotonic() - started, 5.0)
        err = process.stderr.read()
        process.stdout.close()
        process.stderr.close()
        return parse_serves(err)[0]

    def untimed_read_stays_blocked(self, binary):
        process = subprocess.Popen(
            [str(binary), '1', '0', '1'],
            stdout=subprocess.PIPE,
            stderr=subprocess.PIPE,
            text=True,
            start_new_session=True,
        )
        ready = process.stdout.readline().strip().split()
        port = int(ready[2])
        client = socket.create_connection(('127.0.0.1', port))
        time.sleep(2.5)
        still = process.poll() is None
        if still:
            os.killpg(process.pid, 9)
        process.wait(timeout=3)
        err = process.stderr.read()
        process.stdout.close()
        process.stderr.close()
        client.close()
        self.assertTrue(still, err)
        self.assertNotIn('pid=', err)
        return True

    def test_watchdog_restarts_a_dead_gateway_only(self):
        service = SERVICE.read_text()
        line = 'if ! pidof utr-gateway-lan >/dev/null; then "$B/utr-gateway-lan"'
        self.assertIn(line, service)
        with tempfile.TemporaryDirectory() as directory:
            directory = Path(directory)
            pidof = directory / 'pidof'
            pidof.write_text('#!/bin/sh\n[ "$ALIVE" = 1 ]\n')
            pidof.chmod(0o755)
            kill = directory / 'kill'
            kill.write_text('#!/bin/sh\necho "$*" >> "$KILLED"\n')
            kill.chmod(0o755)
            gateway = directory / 'utr-gateway-lan'
            gateway.write_text('#!/bin/sh\necho start >> "$STARTED"\n')
            gateway.chmod(0o755)
            script = directory / 'check.sh'
            script.write_text(
                '#!/bin/sh\n'
                'if ! pidof utr-gateway-lan >/dev/null; then "$B/utr-gateway-lan"; else echo keep >> "$STARTED"; fi\n'
            )
            script.chmod(0o755)
            env = os.environ.copy()
            env['PATH'] = str(directory) + os.pathsep + env.get('PATH', '')
            env['B'] = str(directory)
            env['KILLED'] = str(directory / 'killed')

            def run(alive):
                env['ALIVE'] = '1' if alive else '0'
                env['STARTED'] = str(directory / 'started')
                (directory / 'started').write_text('')
                subprocess.run(['sh', str(script)], env=env, check=True)
                return (directory / 'started').read_text()

            self.assertEqual(run(False).strip(), 'start')
            self.assertEqual(run(True).strip(), 'keep')
            self.assertFalse((directory / 'killed').exists())

    def test_unshipped_source_table_keeps_or_drops_the_global_cap(self):
        session = SESSION.read_text()
        gateway = GATEWAY.read_text()
        self.assertNotIn('UnshippedSourceTable', session)
        self.assertNotIn('UnshippedSourceTable', gateway)
        capped = UnshippedSourceTable()
        now = 1000
        for _ in range(5):
            self.assertEqual(capped.attempt('attacker', False, now, True), 0)
        self.assertEqual(capped.evals, 5)
        self.assertEqual(capped.attempt('attacker', False, now, True), -2)
        self.assertEqual(capped.attempt('admin', True, now, True), -2)
        self.assertEqual(capped.evals, 5)
        self.assertEqual(capped.attempt('admin', True, now + 30, True), 1)
        open_table = UnshippedSourceTable()
        for _ in range(5):
            self.assertEqual(open_table.attempt('attacker', False, now, False), 0)
        self.assertEqual(open_table.attempt('attacker', False, now, False), -2)
        self.assertEqual(open_table.attempt('admin', True, now, False), 1)
        spread = UnshippedSourceTable()
        for index in range(8):
            for _ in range(5):
                self.assertEqual(spread.attempt(index, False, now, False), 0)
                self.assertLessEqual(len(spread.slots), 8)
        self.assertEqual(spread.evals, 40)
        self.assertEqual(spread.attempt(8, False, now, False), -2)
        self.assertEqual(spread.evals, 40)
        self.assertEqual(len(spread.slots), 8)

    def test_lookup_idle_does_not_use_the_lockout(self):
        session = SESSION.read_text()
        lookup = session[session.index('static int s90_lookup'):session.index('static int s90_new')]
        self.assertIn('#define S90_TTL 28800UL', session)
        self.assertIn('s90_load_idle()', lookup)
        self.assertNotIn('s90_block_until', lookup)
        self.assertNotIn('s90_failures', lookup)
        design = DESIGN.read_text()
        self.assertIn('Idle session timeout is not part of this change.', design)
        self.assertIn('BZ.6.6.118', design)
        self.assertIn('not run', design.lower())


if __name__ == '__main__':
    unittest.main(verbosity=2)
