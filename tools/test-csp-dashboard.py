#!/usr/bin/env python3
"""Dashboard Content-Security-Policy allows the shipped inline UI and nothing else.

Source checks always run. When google-chrome is on PATH, the same policy is
applied in that browser. This is a host check. It does not talk to a router
and it does not close REG-WAN-SSH-BOOT.
"""
import base64
import hashlib
import json
import os
import shutil
import socket
import struct
import subprocess
import tempfile
import threading
import time
import unittest
import urllib.request
from html.parser import HTMLParser
from http.server import BaseHTTPRequestHandler, ThreadingHTTPServer
from pathlib import Path

ROOT = Path(__file__).resolve().parents[1]
INSTALLER = ROOT / 'web' / 'utr-v90-install.sh'
SHIPPED = ROOT / 'src' / 'shipped'
CHROME = (
    shutil.which('google-chrome')
    or shutil.which('google-chrome-stable')
    or shutil.which('chromium')
    or shutil.which('chromium-browser')
)
STATUS = (
    '@@ system\nfirmware\nline2\narch\n'
    '@@ memory\nMemTotal: 100\nMemAvailable: 50\n'
)


def heredoc(name, marker):
    text = INSTALLER.read_text()
    opener = f"cat > {name} <<'{marker}'\n"
    start = text.find(opener)
    if start < 0:
        raise AssertionError('missing ' + name)
    start += len(opener)
    end = text.find(f'\n{marker}\n', start)
    if end < 0:
        raise AssertionError('unterminated ' + name)
    # Bash keeps the newline that terminates the last line of the body.
    return text[start:end + 1]


def decode_c_string(literal):
    out = []
    i = 0
    while i < len(literal):
        if literal[i] != '\\':
            out.append(literal[i])
            i += 1
            continue
        nxt = literal[i + 1]
        out.append({'n': '\n', 'r': '\r', 't': '\t', '\\': '\\', '"': '"', "'": "'"}[nxt])
        i += 2
    return ''.join(out)


def c_literal(source, name):
    needle = f'static const char {name}[]="'
    start = source.find(needle)
    if start < 0:
        raise AssertionError(name + ' missing')
    start += len(needle)
    chars = []
    i = start
    while i < len(source):
        if source[i] == '\\':
            chars.append(source[i:i + 2])
            i += 2
            continue
        if source[i] == '"':
            break
        chars.append(source[i])
        i += 1
    else:
        raise AssertionError(name + ' unterminated')
    return decode_c_string(''.join(chars))


def sha256_b64(text):
    digest = hashlib.sha256(text.encode('utf-8')).digest()
    return 'sha256-' + base64.b64encode(digest).decode('ascii')


class _Parts(HTMLParser):
    def __init__(self):
        super().__init__(convert_charrefs=True)
        self.styles = []
        self.scripts = []
        self.attrs = []
        self._tag = None
        self._buf = []

    def handle_starttag(self, tag, attrs):
        if tag in ('style', 'script'):
            self._tag = tag
            self._buf = []
        for key, value in attrs:
            if key == 'style' and value not in self.attrs:
                self.attrs.append(value)
            if key.startswith('on'):
                raise AssertionError('inline event handler ' + key)

    def handle_endtag(self, tag):
        if self._tag == tag:
            text = ''.join(self._buf)
            (self.styles if tag == 'style' else self.scripts).append(text)
            self._tag = None
            self._buf = []

    def handle_data(self, data):
        if self._tag:
            self._buf.append(data)


def parts(html):
    parser = _Parts()
    parser.feed(html)
    parser.close()
    if len(parser.styles) != 1 or len(parser.scripts) != 1:
        raise AssertionError('expected one style and one script')
    return parser.styles[0], parser.scripts[0], parser.attrs


def policy_for(html):
    style, script, attrs = parts(html)
    style_src = ' '.join(
        ["'" + sha256_b64(style) + "'", "'unsafe-hashes'"]
        + ["'" + sha256_b64(item) + "'" for item in attrs]
    )
    return (
        "default-src 'none'; "
        "script-src '" + sha256_b64(script) + "'; "
        'style-src ' + style_src + '; '
        "connect-src 'self'; base-uri 'none'; form-action 'none'; frame-ancestors 'none'"
    )


def embedded_page(html):
    return (
        'static const char page[] =\n'
        + '\n'.join(
            json.dumps(line, ensure_ascii=True).replace('?', r'\?')
            for line in html.splitlines(keepends=True)
        )
        + ';\n'
    )


def header_policy(header):
    prefix = 'Content-Security-Policy: '
    start = header.find(prefix)
    if start < 0:
        raise AssertionError('document header has no policy')
    start += len(prefix)
    end = header.find('\r\n', start)
    return header[start:end]


class DashboardCspSource(unittest.TestCase):
    @classmethod
    def setUpClass(cls):
        cls.html = (SHIPPED / 'index.html').read_text(encoding='utf-8')
        cls.backend = (SHIPPED / 'backend.c').read_text(encoding='utf-8')
        cls.installer_backend = heredoc('backend.c', 'C')
        cls.header = c_literal(cls.backend, 'doc90')
        cls.policy = header_policy(cls.header)
        cls.style, cls.script, cls.attrs = parts(cls.html)

    def test_shipped_page_matches_the_installer_and_the_c_string(self):
        self.assertEqual(heredoc('index.html', 'HTML'), self.html)
        self.assertEqual(self.installer_backend, self.backend)
        self.assertEqual((SHIPPED / 'page.h').read_text(encoding='utf-8'), embedded_page(self.html))

    def test_policy_allows_the_shipped_script_and_style(self):
        self.assertNotIn("'unsafe-inline'", self.policy)
        self.assertNotIn('unsafe-eval', self.policy)
        self.assertEqual(self.policy, policy_for(self.html))
        self.assertIn("'unsafe-hashes'", self.policy)
        self.assertEqual(len(self.attrs), 4)
        self.assertIn('function refresh()', self.script)
        self.assertIn('setInterval(refresh,5000)', self.script)
        self.assertIn('.onclick=', self.script)
        self.assertIn("$('nav').append(b)", self.script)
        self.assertIn(":root{color-scheme:dark", self.style)
        self.assertIn(':root[data-theme=light]', self.style)
        self.assertIn('button{', self.style)
        for item in self.attrs:
            self.assertIn("'" + sha256_b64(item) + "'", self.policy)

    def test_changed_inline_content_is_rejected(self):
        self.assertNotIn("'" + sha256_b64(self.script + ' ') + "'", self.policy)
        self.assertNotIn("'" + sha256_b64(self.style + ' ') + "'", self.policy)
        self.assertNotIn("'" + sha256_b64('color:red') + "'", self.policy)
        self.assertEqual(self.backend.count('Content-Security-Policy'), 1)
        self.assertNotIn('unsafe-inline', self.backend)

    def test_short_header_buffer_would_fail_closed(self):
        raw = self.header.encode('ascii')
        self.assertGreater(len(raw), 512)
        self.assertTrue(self.header.endswith('\r\n\r\n'))
        self.assertNotIn(b'\r\n\r\n', raw[:511])
        self.assertIn('char b[512]', self.backend)
        self.assertIn('txt(fd,doc90);txt(fd,page);return;', self.backend)
        self.assertNotIn('header(fd,1,"text/html; charset=utf-8")', self.backend)
        self.assertNotIn('snprintf', self.backend.split('static const char doc90[]', 1)[1].split(';', 1)[0])


def _free_port():
    sock = socket.socket()
    sock.bind(('127.0.0.1', 0))
    port = sock.getsockname()[1]
    sock.close()
    return port


class _Socket:
    def __init__(self, url):
        host_port, _, path = url.split('://', 1)[1].partition('/')
        host, port = host_port.rsplit(':', 1)
        self.sock = socket.create_connection((host, int(port)), timeout=10)
        key = base64.b64encode(os.urandom(16)).decode()
        req = (
            f'GET /{path} HTTP/1.1\r\nHost: {host_port}\r\n'
            'Upgrade: websocket\r\nConnection: Upgrade\r\n'
            f'Sec-WebSocket-Key: {key}\r\nSec-WebSocket-Version: 13\r\n\r\n'
        )
        self.sock.sendall(req.encode())
        data = b''
        while b'\r\n\r\n' not in data:
            data += self.sock.recv(4096)
        if b' 101 ' not in data.split(b'\r\n', 1)[0]:
            raise RuntimeError(data.split(b'\r\n', 1)[0].decode())
        self.buf = data.split(b'\r\n\r\n', 1)[1]

    def send(self, text):
        payload = text.encode()
        mask = os.urandom(4)
        header = bytearray([0x81])
        length = len(payload)
        if length < 126:
            header.append(0x80 | length)
        elif length < 65536:
            header.append(0x80 | 126)
            header += struct.pack('!H', length)
        else:
            header.append(0x80 | 127)
            header += struct.pack('!Q', length)
        header += mask
        masked = bytes(byte ^ mask[i % 4] for i, byte in enumerate(payload))
        self.sock.sendall(bytes(header) + masked)

    def recv(self):
        while True:
            frame, self.buf = self._take(self.buf)
            if frame is None:
                chunk = self.sock.recv(65536)
                if not chunk:
                    raise RuntimeError('websocket closed')
                self.buf += chunk
                continue
            opcode, payload = frame
            if opcode == 0x1:
                return payload.decode()
            if opcode == 0x8:
                raise RuntimeError('websocket closed')

    def _take(self, buf):
        if len(buf) < 2:
            return None, buf
        opcode = buf[0] & 0x0F
        length = buf[1] & 0x7F
        index = 2
        if length == 126:
            if len(buf) < 4:
                return None, buf
            length = struct.unpack('!H', buf[2:4])[0]
            index = 4
        elif length == 127:
            if len(buf) < 10:
                return None, buf
            length = struct.unpack('!Q', buf[2:10])[0]
            index = 10
        if len(buf) < index + length:
            return None, buf
        return (opcode, buf[index:index + length]), buf[index + length:]


class _Browser:
    def __init__(self):
        self.seq = 0
        self.tmpdir = tempfile.mkdtemp(prefix='utr-csp-')
        self.err_path = self.tmpdir + '-chrome-err'
        self.err = open(self.err_path, 'w', encoding='utf-8')
        self.port = _free_port()
        # The runner image has a Chrome binary. It can take longer than a
        # laptop to open the debugging port, and recent Chrome rejects the
        # HTTP discovery endpoint unless an origin is allowed. The parent
        # process may exit after writing DevToolsActivePort.
        self.proc = subprocess.Popen(
            [
                CHROME,
                '--headless=new',
                '--disable-gpu',
                '--no-sandbox',
                '--disable-dev-shm-usage',
                '--no-first-run',
                '--no-default-browser-check',
                '--disable-extensions',
                '--remote-allow-origins=*',
                f'--remote-debugging-port={self.port}',
                f'--user-data-dir={self.tmpdir}',
                'about:blank',
            ],
            stdout=subprocess.DEVNULL,
            stderr=self.err,
        )
        version = None
        deadline = time.time() + 20
        while time.time() < deadline:
            for port in self._ports():
                try:
                    with urllib.request.urlopen(
                        f'http://127.0.0.1:{port}/json/version', timeout=0.5
                    ) as response:
                        version = json.load(response)
                        break
                except OSError:
                    pass
            if version:
                break
            time.sleep(0.2)
        if not version:
            detail = self._err_tail()
            self.close()
            message = 'chrome debug port did not open'
            if detail:
                message += ': ' + detail
            raise RuntimeError(message)
        self.ws = _Socket(version['webSocketDebuggerUrl'])

    def _ports(self):
        path = Path(self.tmpdir) / 'DevToolsActivePort'
        try:
            line = path.read_text(encoding='utf-8', errors='replace').splitlines()[0].strip()
        except (OSError, IndexError):
            line = ''
        if line.isdigit():
            return (int(line),)
        if self.proc.poll() is None:
            return (self.port,)
        return ()

    def _err_tail(self):
        try:
            self.err.flush()
            text = Path(self.err_path).read_text(encoding='utf-8', errors='replace')
        except OSError:
            return ''
        line = ' '.join(text.split())
        return line[-240:]

    def call(self, method, params=None, session=None):
        self.seq += 1
        ident = self.seq
        message = {'id': ident, 'method': method, 'params': params or {}}
        if session:
            message['sessionId'] = session
        self.ws.send(json.dumps(message))
        deadline = time.time() + 15
        while time.time() < deadline:
            self.ws.sock.settimeout(max(0.2, deadline - time.time()))
            data = json.loads(self.ws.recv())
            if data.get('id') == ident:
                if 'error' in data:
                    raise RuntimeError(str(data['error']))
                return data
        raise TimeoutError(method)

    def open(self, url):
        target = self.call('Target.createTarget', {'url': 'about:blank'})['result']['targetId']
        attached = self.call('Target.attachToTarget', {'targetId': target, 'flatten': True})
        session = attached['result']['sessionId']
        self.call('Page.enable', session=session)
        self.call('Runtime.enable', session=session)
        self.call(
            'Page.addScriptToEvaluateOnNewDocument',
            {
                'source': (
                    'window.__v=[];'
                    'try{localStorage.clear()}catch(e){}'
                    "addEventListener('securitypolicyviolation',function(e){"
                    'window.__v.push(e.violatedDirective);});'
                )
            },
            session=session,
        )
        self.call('Page.navigate', {'url': url}, session=session)
        return target, session

    def evaluate(self, session, expression):
        result = self.call(
            'Runtime.evaluate',
            {'expression': expression, 'returnByValue': True},
            session=session,
        )['result']
        if result.get('exceptionDetails'):
            raise RuntimeError(str(result['exceptionDetails'])[:500])
        return json.loads(result['result']['value'])

    def close_target(self, target):
        self.call('Target.closeTarget', {'targetId': target})

    def close(self):
        if self.proc.poll() is None:
            self.proc.kill()
            self.proc.wait(timeout=5)
        try:
            self.err.close()
        except OSError:
            pass
        Path(self.err_path).unlink(missing_ok=True)
        shutil.rmtree(self.tmpdir, ignore_errors=True)


SNAPSHOT = r'''JSON.stringify({
  nav: document.querySelectorAll('#nav button').length,
  svg: document.querySelectorAll('#nav svg').length,
  bg: getComputedStyle(document.body).backgroundColor,
  radius: getComputedStyle(document.getElementById('travelnotes')).borderRadius,
  notes: getComputedStyle(document.getElementById('travelnotes')).backgroundColor,
  colorH: getComputedStyle(document.getElementById('bgColor60')).height,
  gap: getComputedStyle(document.querySelector('label[style]')).gap,
  preview: getComputedStyle(document.getElementById('lcdPreview')).display,
  health: document.getElementById('health').textContent,
  pwned: window.__pwned === true,
  evil: document.getElementById('xstyle') ? getComputedStyle(document.getElementById('xstyle')).color : '',
  href: location.href,
  v: window.__v
})'''

BEHAVIOR = r'''(() => {
  const before = getComputedStyle(document.body).backgroundColor;
  document.getElementById('theme').click();
  const after = getComputedStyle(document.body).backgroundColor;
  const travel = [...document.querySelectorAll('#nav button')].find(b => b.textContent.trim()==='Travel');
  travel.click();
  document.getElementById('pw79').value = 'short';
  document.getElementById('pwAgain79').value = 'short';
  document.getElementById('password79').requestSubmit();
  return JSON.stringify({
    before, after,
    theme: document.documentElement.dataset.theme,
    heading: document.getElementById('heading').textContent,
    shown: document.querySelector('[data-page="Travel"]').hidden === false,
    notice: document.getElementById('notice').textContent,
    href: location.href,
    v: window.__v
  });
})()'''


@unittest.skipUnless(CHROME, 'google-chrome is not installed; source checks still run')
class DashboardCspBrowser(unittest.TestCase):
    @classmethod
    def setUpClass(cls):
        backend = (SHIPPED / 'backend.c').read_text(encoding='utf-8')
        cls.header = c_literal(backend, 'doc90')
        cls.policy = header_policy(cls.header)
        html = (SHIPPED / 'index.html').read_bytes()
        title = html.index(b'</title>') + len(b'</title>')
        cls.pages = {
            '/': (cls.policy, html),
            '/bad': (cls.policy.replace(sha256_b64(parts((SHIPPED / 'index.html').read_text(encoding='utf-8'))[1]), 'sha256-' + ('A' * 43) + '='), html),
            '/injected': (
                cls.policy,
                html.replace(
                    b'</html>',
                    b'<script>window.__pwned=1</script><b id="xstyle" style="color:red">x</b></html>',
                ),
            ),
            '/based': (
                cls.policy,
                html[:title] + b'<base href="https://evil.example/dash/">' + html[title:],
            ),
        }
        cls.httpd = ThreadingHTTPServer(('127.0.0.1', 0), _Handler)
        cls.httpd.pages = cls.pages
        cls.thread = threading.Thread(target=cls.httpd.serve_forever, daemon=True)
        cls.thread.start()
        cls.origin = f'http://127.0.0.1:{cls.httpd.server_address[1]}'
        try:
            cls.browser = _Browser()
        except RuntimeError as exc:
            cls.httpd.shutdown()
            raise unittest.SkipTest(
                'chrome debugging port did not open; source checks still run (' + str(exc) + ')'
            )

    @classmethod
    def tearDownClass(cls):
        browser = getattr(cls, 'browser', None)
        if browser is not None:
            browser.close()
        httpd = getattr(cls, 'httpd', None)
        if httpd is not None:
            httpd.shutdown()

    def load(self, path, ready):
        target, session = self.browser.open(self.origin + path)
        self.addCleanup(lambda: self.browser.close_target(target))
        deadline = time.time() + 5
        last = None
        while time.time() < deadline:
            last = self.browser.evaluate(session, SNAPSHOT)
            if ready(last):
                return session, last
            time.sleep(0.1)
        return session, last

    def test_shipped_policy_keeps_script_and_style(self):
        session, page = self.load('/', lambda item: item['nav'] == 12 and item['health'].startswith('Updated'))
        self.assertEqual(page['nav'], 12)
        self.assertEqual(page['svg'], 12)
        self.assertEqual(page['bg'], 'rgb(12, 19, 32)')
        self.assertEqual(page['radius'], '7px')
        self.assertEqual(page['notes'], 'rgb(12, 19, 32)')
        self.assertEqual(page['colorH'], '36px')
        self.assertEqual(page['gap'], '8px')
        self.assertEqual(page['preview'], 'none')
        self.assertEqual(page['v'], [])
        behavior = self.browser.evaluate(session, BEHAVIOR)
        self.assertEqual(behavior['before'], 'rgb(12, 19, 32)')
        self.assertEqual(behavior['after'], 'rgb(237, 242, 247)')
        self.assertEqual(behavior['theme'], 'light')
        self.assertTrue(behavior['shown'])
        self.assertIn('Passwords must match', behavior['notice'])
        self.assertTrue(behavior['href'].startswith(self.origin + '/'))
        self.assertEqual(behavior['v'], [])

    def test_wrong_script_hash_does_not_run(self):
        _session, page = self.load('/bad', lambda item: 'script-src-elem' in item['v'])
        self.assertEqual(page['nav'], 0)
        self.assertEqual(page['svg'], 0)
        self.assertEqual(page['health'], 'Connecting…')
        self.assertEqual(page['bg'], 'rgb(12, 19, 32)')
        self.assertIn('script-src-elem', page['v'])

    def test_injected_script_and_style_are_blocked(self):
        _session, page = self.load('/injected', lambda item: item['nav'] == 12 and 'script-src-elem' in item['v'])
        self.assertEqual(page['nav'], 12)
        self.assertFalse(page['pwned'])
        self.assertNotEqual(page['evil'], 'rgb(255, 0, 0)')
        self.assertIn('script-src-elem', page['v'])
        self.assertIn('style-src-attr', page['v'])

    def test_injected_base_does_not_move_the_document(self):
        _session, page = self.load(
            '/based',
            lambda item: item['nav'] == 12 and 'base-uri' in item['v'] and item['health'].startswith('Updated'),
        )
        self.assertEqual(page['nav'], 12)
        self.assertTrue(page['health'].startswith('Updated'))
        self.assertTrue(page['href'].startswith(self.origin + '/based'))
        self.assertNotIn('evil.example', page['href'])
        self.assertIn('base-uri', page['v'])


class _Handler(BaseHTTPRequestHandler):
    def log_message(self, fmt, *args):
        return

    def do_GET(self):
        path = self.path.split('?', 1)[0]
        if path == '/status':
            body = STATUS.encode()
            self.send_response(200)
            self.send_header('Content-Type', 'text/plain; charset=utf-8')
            self.send_header('Cache-Control', 'no-store')
            self.send_header('Content-Length', str(len(body)))
            self.end_headers()
            self.wfile.write(body)
            return
        page = self.server.pages.get(path)
        if page is None:
            self.send_response(404)
            self.send_header('Content-Length', '0')
            self.end_headers()
            return
        policy, body = page
        self.send_response(200)
        self.send_header('Content-Type', 'text/html; charset=utf-8')
        self.send_header('Cache-Control', 'no-store')
        self.send_header('X-Content-Type-Options', 'nosniff')
        self.send_header('X-Frame-Options', 'DENY')
        self.send_header('Content-Security-Policy', policy)
        self.send_header('Content-Length', str(len(body)))
        self.end_headers()
        self.wfile.write(body)


if __name__ == '__main__':
    unittest.main()
