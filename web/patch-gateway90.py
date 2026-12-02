#!/usr/bin/env python3
"""Patch exact legacy gateway dispatch; fail closed if source layout is unexpected."""
from pathlib import Path
import re,json,sys
p=Path(sys.argv[1]); root=Path(__file__).resolve().parent
s=p.read_text(); anchor='                } else if(strncmp(req,"GET / HTTP/",11)==0)'
a=s.index(anchor)
# Identify the original auth rejection branch, bounded by the existing root dispatch.
# Legacy code may call authorized(), auth_ok(), etc.; verify the response before replacing.
pat=r'if\s*\(\s*(?:!\s*\w+\s*\(\s*req\s*\)|\w+\s*\(\s*req\s*\)\s*==\s*0)\s*\)\s*\{'
matches=list(re.finditer(pat,s[:a])); assert matches, 'Cannot identify legacy authentication guard; no router changes made'
m=matches[-1]; old=s[m.end():a]
assert '401 Unauthorized' in old and 'WWW-Authenticate' in old and len(old)<1800, 'Unexpected legacy auth rejection block'
assert old.count('{')==old.count('}'), 'Unexpected nested authentication dispatch'
html=(root/'login90.html').read_text(); length=len(html.encode())
headers='Content-Type: text/html; charset=utf-8\r\nCache-Control: no-store\r\nX-Frame-Options: DENY\r\nX-Content-Type-Options: nosniff\r\nReferrer-Policy: no-referrer\r\nContent-Security-Policy: default-src \'none\'; style-src \'unsafe-inline\'; script-src \'unsafe-inline\'; connect-src \'self\'; base-uri \'none\'; form-action \'none\'; frame-ancestors \'none\'\r\nConnection: close\r\nContent-Length: '+str(length)+'\r\n\r\n'
def c(x):return json.dumps(x,ensure_ascii=False).replace('?',r'\?')
head=(root/'session90.h').read_text()+'\nstatic unsigned long now90; static int credential90, slot90, basic90;\nstatic const char s90_page[]='+c('HTTP/1.1 200 OK\r\n'+headers+html)+';\n'
# Use one page string at runtime? Both compress poorly in uncompressed gateway; keep single page and 401 root using same header body via reply.
# The page is served only at /login or unauthenticated root. API requests remain 401.
branch='''if((now90=s90_now(),credential90=s90_sync(),slot90=credential90?s90_lookup(req,now90):-1,!strncmp(req,"GET /login HTTP/",16))) {
                    reply(ssl,s90_page);
                } else if(!strncmp(req,"POST /login HTTP/",17)) {
                    int i=credential90?s90_login(req,now90):-1;
                    if(i>=0)reply(ssl,s90_cookie_reply(i));
                    else if(i==-2)reply(ssl,"HTTP/1.1 429 Too Many Requests\\r\\nRetry-After: 30\\r\\nCache-Control: no-store\\r\\nContent-Length: 0\\r\\nConnection: close\\r\\n\\r\\n");
                    else reply(ssl,"HTTP/1.1 401 Unauthorized\\r\\nCache-Control: no-store\\r\\nContent-Length: 0\\r\\nConnection: close\\r\\n\\r\\n");
                } else if(!strncmp(req,"POST /logout HTTP/",18)&&s90_flag(req,"x-utr-action")) {
                    if(slot90>=0)s90_slots[slot90].id[0]=0;
                    reply(ssl,s90_cookie_reply(-1));
                } else if(!credential90||(slot90<0&&(basic90=s90_basic(req,now90))<=0)) {
                    if(credential90&&basic90==-2)reply(ssl,"HTTP/1.1 429 Too Many Requests\\r\\nRetry-After: 30\\r\\nCache-Control: no-store\\r\\nContent-Length: 0\\r\\nConnection: close\\r\\n\\r\\n");
                    else if(!strncmp(req,"GET / HTTP/",11))reply(ssl,"HTTP/1.1 303 See Other\\r\\nLocation: /login\\r\\nCache-Control: no-store\\r\\nContent-Length: 0\\r\\nConnection: close\\r\\n\\r\\n");
                    else reply(ssl,"HTTP/1.1 401 Unauthorized\\r\\nCache-Control: no-store\\r\\nContent-Length: 0\\r\\nConnection: close\\r\\n\\r\\n");
'''
s=s[:m.start()]+branch+s[a:]
insert=s.index('static void dashboard(void *ssl,const char *path,int post)')
s=s[:insert]+head+s[insert:]
needle='dashboard(ssl,paths[i],1);payload=0;payload_len=0;matched=1;break;'
assert s.count(needle)==1
s=s.replace(needle,'dashboard(ssl,paths[i],1);if(payload_len>=9&&!strncmp(payload,"password\\n",9)&&!strncmp(paths[i],"/action/device30",16)){s90_clear();s90_sync();}payload=0;payload_len=0;matched=1;break;')
assert 'WWW-Authenticate' not in s, 'Unexpected second authentication challenge'
p.write_text(s)
