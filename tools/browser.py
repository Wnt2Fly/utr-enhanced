#!/usr/bin/env python3
"""Read-only real dashboard browser checks; all screenshots are private."""
import base64, json, subprocess, sys, hashlib, ssl, urllib.request, urllib.error, struct, zlib, time, os, re
from pathlib import Path
from playwright.sync_api import sync_playwright
os.umask(0o077)
OUT=Path(sys.argv[1]).resolve(); OUT.mkdir(parents=True,exist_ok=True)
URL='https://192.168.29.1:8443'; B='/etc/persistent/utr-enhanced/v05'
def ssh(s): return subprocess.check_output(['ssh','-o','BatchMode=yes','-T','utr',s],timeout=20)
cert=ssh(f'cat {B}/utr.crt'); token=ssh(f'cat {B}/auth-token').strip().decode('ascii')
ctx=ssl.create_default_context(cadata=cert.decode()); ctx.check_hostname=True
def login_bearer(stored):
    if re.fullmatch(r'[A-Za-z0-9+/]{40,100}={0,2}', stored):
        user,pw=base64.b64decode(stored,validate=True).decode().split(':',1)
        return stored,user,pw
    if re.fullmatch(r'(?:s1|p2)\$[0-9a-f]{32}\$[0-9a-f]{64}', stored):
        pw=os.environ.get('UTR_ADMIN_PASSWORD','')
        if not pw: raise SystemExit('stored verifier is not a login credential; set UTR_ADMIN_PASSWORD')
        raw=base64.b64encode(b'admin:'+pw.encode()).decode()
        return raw,'admin',pw
    raise SystemExit('invalid auth token')
bearer,user,pw=login_bearer(token)
if bearer!=token:
    try:
        urllib.request.urlopen(urllib.request.Request(URL+'/',headers={'Authorization':'Basic '+token,'X-UTR-API':'1'}),context=ctx,timeout=20)
        raise SystemExit('stored verifier authenticated')
    except urllib.error.HTTPError as exc:
        if exc.code!=401: raise
def get(path):
    with urllib.request.urlopen(urllib.request.Request(URL+path,headers={'Authorization':'Basic '+bearer,'X-UTR-API':'1'}),context=ctx,timeout=20) as r:return r.read(),dict(r.headers)
get('/') # authenticated TLS validation before browser access
pub=subprocess.check_output(['openssl','x509','-pubkey','-noout'],input=cert)
der=subprocess.check_output(['openssl','pkey','-pubin','-outform','DER'],input=pub)
pin=base64.b64encode(hashlib.sha256(der).digest()).decode()
SAVE="--confirm-save" in sys.argv[2:]
results=[]
def result(name,ok):
    results.append({'test':name,'pass':bool(ok)}); print(('PASS ' if ok else 'FAIL ')+name,flush=True)
PAGES=['Overall Status','Overview','Wireless','Internet','Teleport','Diagnostics','Performance','Travel','System','Administration','Display','Advanced']
with sync_playwright() as p:
    browser=p.chromium.launch(args=['--ignore-certificate-errors-spki-list='+pin])
    for label,w,h in [('desktop',1440,1000),('mobile',390,844)]:
        context=browser.new_context(viewport={'width':w,'height':h},device_scale_factor=1,accept_downloads=False)
        page=context.new_page(); errors=[]; failed=[]; blocked=[]
        def route(r):
            if r.request.url.startswith(URL+'/') and (r.request.method in ('GET','HEAD') or (r.request.method=='POST' and (r.request.url in (URL+'/login',URL+'/logout') or (SAVE and label=='desktop' and r.request.url==URL+'/action/save')))):r.continue_()
            else: blocked.append(1);r.abort()
        context.route('**/*',route)
        page.on('pageerror',lambda e:errors.append(1)); page.on('response',lambda r:failed.append(1) if r.status>=500 else None)
        page.goto(URL+'/',wait_until='domcontentloaded',timeout=30000)
        page.locator('#login90').wait_for(timeout=15000)
        result(label+' login form visible',page.locator('#login90').is_visible())
        result(label+' login GitHub link',page.locator('footer a[href="https://github.com/Wnt2Fly/utr-enhanced"]').count()==1)
        page.screenshot(path=str(OUT/f'{label}-login.png'),full_page=True)
        page.locator('#user90').fill(user); page.locator('#password90').fill(pw)
        page.locator('#submit90').click(); page.locator('#nav button').first.wait_for(timeout=30000)
        result(label+' session cookie',any(c['name']=='__Host-utr90' and c['httpOnly'] and c['secure'] and c['sameSite']=='Strict' for c in context.cookies()))
        try:
            page.wait_for_function("document.querySelector('#health')?.textContent.startsWith('Updated ')", timeout=60000)
            result(label+' initial telemetry ready',True)
        except Exception:
            result(label+' initial telemetry ready',False)
        if page.locator('#topVpn80').count():
            result(label+' Teleport state populated',page.locator('#topVpn80').inner_text() in ('Connected','Connecting','Disconnected','Unavailable'))
            result(label+' Teleport status consistent',page.locator('#topVpn80').inner_text()==page.locator('#stVPN').inner_text()==page.locator('#displayVpn80').text_content())
            if label=='mobile':
                page.locator('#mobileNav80').click(); result('mobile menu collapses',not page.locator('#nav').is_visible())
                page.locator('#mobileNav80').click(); result('mobile menu expands',page.locator('#nav').is_visible())
        for name in PAGES:
            slug=name.lower().replace(' ','-'); start=len(errors)
            try:
                page.locator('#nav button').filter(has_text=name).click(timeout=10000)
                section=page.locator('[data-page='+json.dumps(name)+']'); section.wait_for(state='visible',timeout=10000)
                page.wait_for_timeout(2800 if name=='Display' else 800)
                result(label+' '+name+' navigation',page.locator('#heading').inner_text()==name and page.locator('[data-page]:visible').count()==1)
                result(label+' '+name+' document width',page.evaluate('document.documentElement.scrollWidth <= innerWidth + 2'))
                result(label+' '+name+' no JS exception',len(errors)==start)
                if name=='Administration':
                    about=page.locator('#about91')
                    result(label+' About section',about.is_visible())
                    result(label+' About links',all(about.locator('a[href="https://github.com/Wnt2Fly/utr-enhanced'+suffix+'"]').count()==1 for suffix in ('','/issues','/releases','/blob/main/LICENSE','/blob/main/THIRD-PARTY-NOTICES.md','/security/policy')))
                    result(label+' management protection status', page.locator('#guard93').inner_text().count('Protected')==2)
                    if SAVE and label=='desktop':
                        print('FLASH: requesting save during telemetry refresh',flush=True)
                        page.evaluate('void refresh()')
                        page.once('dialog',lambda d:(print('FLASH: confirmation received',flush=True),d.accept() if d.message=='Save settings to flash?' else d.dismiss()))
                        with page.expect_response(lambda r:r.url==URL+'/action/save' and r.request.method=='POST',timeout=60000) as response:
                            section.locator('[data-action="save"]').click(timeout=20000)
                        r=response.value
                        print('FLASH: HTTP',r.status,flush=True)
                        result('browser flash write and readback',r.ok and 'Settings saved and verified.' in r.text())
                if name=='Wireless' and page.locator('#aliasForm80').count(): result(label+' client label form visible',page.locator('#aliasForm80').is_visible())
                if name=='Display': result(label+' experimental boot display control',page.locator('#lcdboot94').is_visible())
                if name=='Display' and page.locator('#displayVpn80').count(): result(label+' display Teleport state visible',page.locator('#displayVpn80').is_visible() and page.locator('#displayVpn80').inner_text() in ('Connected','Connecting','Disconnected','Unavailable'))
                page.screenshot(path=str(OUT/f'{label}-{slug}.png'),full_page=True,timeout=20000)
            except Exception as exc:
                print('ERROR:',type(exc).__name__,str(exc),flush=True)
                result(label+' '+name+' capture/navigation',False)
        result(label+' no server 5xx',not failed);result(label+' no page exceptions',not errors);result(label+' no blocked external/mutating requests',not blocked)
        page.locator('#logout90').click(); page.locator('#login90').wait_for(timeout=30000)
        result(label+' logout returns to login',page.locator('#login90').is_visible()); context.close()
    browser.close()
# Capture actual current LCD without changing display mode.
def png_chunk(t,d):return struct.pack('>I',len(d))+t+d+struct.pack('>I',zlib.crc32(t+d)&0xffffffff)
raw,_=get('/screen40'); result('LCD frame length',len(raw)==64800)
if len(raw)==64800:
    rows=[]
    for y in range(240):
        row=bytearray([0]);
        for (v,) in struct.iter_unpack('<H',raw[y*270:(y+1)*270]):row.extend(((v>>11)*255//31,((v>>5)&63)*255//63,(v&31)*255//31))
        rows.append(row)
    (OUT/'lcd-current.png').write_bytes(b'\x89PNG\r\n\x1a\n'+png_chunk(b'IHDR',struct.pack('>IIBBBBB',135,240,8,2,0,0,0))+png_chunk(b'IDAT',zlib.compress(b''.join(rows)))+png_chunk(b'IEND',b''))
(OUT/'browser-report.json').write_text(json.dumps(results,indent=2)+'\n')
print('SUMMARY PASS=%d FAIL=%d'%(sum(r['pass'] for r in results),sum(not r['pass'] for r in results)))
sys.exit(any(not r['pass'] for r in results))
