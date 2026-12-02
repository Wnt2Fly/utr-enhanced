#!/usr/bin/env python3
"""Opt-in active LCD gallery and crash recovery test; stock required."""
import base64, json, subprocess, sys, ssl, urllib.request, urllib.error, struct, zlib, time, os, re
from pathlib import Path
os.umask(0o077)
OUT=Path(sys.argv[1]); OUT.mkdir(parents=True,exist_ok=True)
URL='https://192.168.29.1:8443'; B='/etc/persistent/utr-enhanced/v05'
def ssh(s,data=None):return subprocess.check_output(['ssh','-o','BatchMode=yes','-T','utr',s],input=data,timeout=25)
cert=ssh(f'cat {B}/utr.crt'); token=ssh(f'cat {B}/auth-token').strip().decode('ascii'); ctx=ssl.create_default_context(cadata=cert.decode())
def login_bearer(stored):
    if re.fullmatch(r'[A-Za-z0-9+/]{40,100}={0,2}', stored): return stored
    if re.fullmatch(r'(?:s1|p2)\$[0-9a-f]{32}\$[0-9a-f]{64}', stored):
        pw=os.environ.get('UTR_ADMIN_PASSWORD','')
        if not pw: raise SystemExit('stored verifier is not a login credential; set UTR_ADMIN_PASSWORD')
        return base64.b64encode(b'admin:'+pw.encode()).decode()
    raise SystemExit('invalid auth token')
bearer=login_bearer(token)
if bearer!=token:
    try:
        urllib.request.urlopen(urllib.request.Request(URL+'/',headers={'Authorization':'Basic '+token,'X-UTR-API':'1'}),context=ctx,timeout=20)
        raise SystemExit('stored verifier authenticated')
    except urllib.error.HTTPError as exc:
        if exc.code!=401: raise
def request(path,data=None):
    headers={'Authorization':'Basic '+bearer,'X-UTR-API':'1'}
    if data is not None: headers['X-UTR-Action']='1'
    with urllib.request.urlopen(urllib.request.Request(URL+path,headers=headers,data=data),context=ctx,timeout=20) as r:return r.read(),r.headers.get('X-UTR-Display','')
def wait(mode):
    for _ in range(20):
        raw,m=request('/screen40')
        if m==mode:return raw
        time.sleep(1)
    raise RuntimeError('Display mode did not become '+mode)
def chunk(t,d):return struct.pack('>I',len(d))+t+d+struct.pack('>I',zlib.crc32(t+d)&0xffffffff)
def save(name,raw):
    assert len(raw)==64800
    rows=[]
    for y in range(240):
        row=bytearray([0])
        for (v,) in struct.iter_unpack('<H',raw[y*270:(y+1)*270]):row.extend(((v>>11)*255//31,((v>>5)&63)*255//63,(v&31)*255//31))
        rows.append(row)
    (OUT/(name+'.png')).write_bytes(b'\x89PNG\r\n\x1a\n'+chunk(b'IHDR',struct.pack('>IIBBBBB',135,240,8,2,0,0,0))+chunk(b'IDAT',zlib.compress(b''.join(rows)))+chunk(b'IEND',b''))
assert request('/screen40')[1]=='stock','Restore stock mode first'
old=ssh(f'if test -f {B}/playlist79; then printf 1; cat {B}/playlist79; else printf 0; fi')
def stop():request('/action/screen40-stock',b''); wait('stock')
try:
    for i,name in enumerate(['network','traffic','system','vpn','clock','branding','route','memory'],1):
        request('/action/playlist40',f'B:000000\n{i}:10\n'.encode()); wait('custom'); time.sleep(2)
        save('lcd-'+name,wait('custom')); stop(); print('PASS capture '+name,flush=True)
    if '--crash' in sys.argv:
        request('/action/playlist40',b'A\nB:000000\n1:5\n'); wait('custom'); time.sleep(2)
        ssh('set -e; p=$(pidof utr40-render); set -- $p; [ "$#" = 1 ]; [ "$(cat /proc/$1/comm)" = utr40-render ]; kill -KILL "$1"')
        wait('stock'); ssh('set -e; for n in lcm-display ulcmd; do p=$(pidof "$n"); [ -n "$p" ]; for i in $p; do grep -Eq "^State:[[:space:]]+[RSDI]" /proc/$i/status; done; done')
        print('PASS renderer crash recovery',flush=True)
finally:
    try:stop()
    finally:
        if old[:1]==b'1':ssh(f'umask 077; t=$(mktemp {B}/.gallery.XXXXXX); cat > "$t" && mv "$t" {B}/playlist79',old[1:])
        else:ssh(f'rm -f {B}/playlist79')
