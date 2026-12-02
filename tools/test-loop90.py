#!/usr/bin/env python3
"""Loopback requests need the auth-secret file. A fixed header is not enough."""
from pathlib import Path
import subprocess, tempfile, unittest
ROOT = Path(__file__).resolve().parents[1]

class Tests(unittest.TestCase):
    def test_loopback_secret(self):
        with tempfile.TemporaryDirectory() as d:
            d = Path(d)
            token = 'A' * 48
            (d / 'token').write_text(token)
            src = (ROOT / 'web/loop90.h').read_text().replace(
                '/etc/persistent/utr-enhanced/v05/auth-secret', str(d / 'token'))
            c = d / 'test.c'
            c.write_text(r'''#include <unistd.h>
#include <stdio.h>
#include <string.h>
#include <assert.h>
''' + src + r'''
int main(void){
 const char *tok="''' + token + r'''";
 char req[512];
 snprintf(req,sizeof req,"GET / HTTP/1.1\r\nHost: localhost\r\n\r\n");
 assert(!loop90_ok(req));
 snprintf(req,sizeof req,"GET / HTTP/1.1\r\nX-UTR-Action: 1\r\n\r\n");
 assert(!loop90_ok(req));
 snprintf(req,sizeof req,"GET /status HTTP/1.1\r\nX-UTR-Auth: %s\r\n\r\n","nope");
 assert(!loop90_ok(req));
 snprintf(req,sizeof req,"GET / HTTP/1.1\r\nX-UTR-Auth: %s\r\n\r\n",tok);
 assert(loop90_ok(req));
 snprintf(req,sizeof req,"POST /action/reboot20 HTTP/1.1\r\nx-utr-auth: %s\r\nX-UTR-Action: 1\r\n\r\n",tok);
 assert(loop90_ok(req));
 snprintf(req,sizeof req,"GET / HTTP/1.1\r\nX-UTR-Auth: %s\r\nX-UTR-Auth: %s\r\n\r\n",tok,tok);
 assert(!loop90_ok(req));
 FILE *f=fopen("''' + str(d / 'token') + r'''","w"); fputs("short\n",f); fclose(f);
 assert(!loop90_ok(req));
 return 0;
}
''')
            subprocess.run(['cc', '-Wall', '-Wextra', '-O2', str(c), '-o', str(d / 'test')], check=True)
            subprocess.run([str(d / 'test')], check=True)

if __name__ == '__main__':
    unittest.main()
