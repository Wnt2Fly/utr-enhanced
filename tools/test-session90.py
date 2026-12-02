#!/usr/bin/env python3
from pathlib import Path
import subprocess,tempfile,unittest
ROOT=Path(__file__).resolve().parents[1]
class Tests(unittest.TestCase):
 def test_session_logic(self):
  with tempfile.TemporaryDirectory() as d:
   d=Path(d); c=d/'test.c'; h=(ROOT/'web/session90.h').read_text()
   h=h.replace('/etc/persistent/utr-enhanced/v05/auth-token',str(d/'token'))
   c.write_text('''#include <unistd.h>\n#include <fcntl.h>\n#include <string.h>\n#include <stdio.h>\n#include <assert.h>\n'''+h+r'''
int main(void){
 const char *k="abcdefghijklmnopqrstuvwxyzABCDEFGHIJKLMNOPQRSTUVWXYZ";
 FILE*f=fopen(TOKEN,"w");fputs(k,f);fclose(f);
 assert(s90_sync());unsigned long now=s90_now();assert(now);
 unsigned char dig[32]; char hex[65]; const char *hd="0123456789abcdef";
 s90_sha256((const unsigned char *)"abc",3,dig);
 for(int i=0;i<32;i++){hex[2*i]=hd[dig[i]>>4];hex[2*i+1]=hd[dig[i]&15];} hex[64]=0;
 assert(!strcmp(hex,"ba7816bf8f01cfea414140de5dae2223b00361a396177a9cb410ff61f20015ad"));
 s90_sha256((const unsigned char *)"",0,dig);
 for(int i=0;i<32;i++){hex[2*i]=hd[dig[i]>>4];hex[2*i+1]=hd[dig[i]&15];} hex[64]=0;
 assert(!strcmp(hex,"e3b0c44298fc1c149afbf4c8996fb92427ae41e4649b934ca495991b7852b855"));
 char req[512];snprintf(req,sizeof req,"GET / HTTP/1.1\r\nAuthorization: Basic %s\r\nX-UTR-API: 1\r\n\r\n",k);assert(s90_basic(req,now));
 snprintf(req,sizeof req,"GET / HTTP/1.1\r\nAuthorization: Basic %s\r\n\r\n",k);assert(!s90_basic(req,now));
 f=fopen(TOKEN,"r");assert(f);char stored[128];assert(fgets(stored,sizeof stored,f));fclose(f);assert(!strncmp(stored,"s1$",3));assert(strlen(stored)==100);
 snprintf(req,sizeof req,"GET / HTTP/1.1\r\nAuthorization: Basic %s\r\nX-UTR-API: 1\r\n\r\n",stored);assert(s90_basic(req,now));
 assert(!s90_basic("GET / HTTP/1.1\r\nAuthorization: Basic not-the-password-token-xxxxxxxxxxxx\r\nX-UTR-API: 1\r\n\r\n",now));
 snprintf(req,sizeof req,"POST /login HTTP/1.1\r\nX-UTR-Action: 1\r\nX-UTR-Login: %s\r\n\r\n",k);
 int slot=s90_login(req,now);assert(slot>=0);assert(strlen(s90_slots[slot].id)==64);assert(strstr(s90_cookie_reply(slot),"Secure; HttpOnly; SameSite=Strict"));
 snprintf(req,sizeof req,"GET / HTTP/1.1\r\nCookie: other=abc; __Host-utr90=%s\r\n\r\n",s90_slots[slot].id);
 assert(s90_lookup(req,now)==slot);assert(s90_lookup(req,now+S90_TTL)==-1);
 f=fopen(TOKEN,"w");fputs("ZZabcdefghijklmnopqrstuvwxyzABCDEFGHIJKLMNOPQRSTUVWXYZ",f);fclose(f);assert(s90_sync());assert(s90_lookup(req,now)==-1);
 for(int i=0;i<5;i++)assert(s90_login("POST /login HTTP/1.1\r\nX-UTR-Action: 1\r\nX-UTR-Login: bad\r\n\r\n",now)==-1);
 assert(s90_login("POST /login HTTP/1.1\r\nX-UTR-Action: 1\r\nX-UTR-Login: bad\r\n\r\n",now)==-2);
 unsigned long later=now+30;
 const char *k2="ZZabcdefghijklmnopqrstuvwxyzABCDEFGHIJKLMNOPQRSTUVWXYZ";
 snprintf(req,sizeof req,"GET / HTTP/1.1\r\nAuthorization: Basic %s\r\nX-UTR-API: 1\r\n\r\n",k2);
 for(int i=0;i<5;i++)assert(s90_basic("GET / HTTP/1.1\r\nAuthorization: Basic bad\r\nX-UTR-API: 1\r\n\r\n",later)==0);
 assert(s90_basic("GET / HTTP/1.1\r\nAuthorization: Basic bad\r\nX-UTR-API: 1\r\n\r\n",later)==-2);
 assert(s90_basic(req,later)==-2);
 assert(s90_basic(req,later+30)==1);
 for(int i=0;i<3;i++)assert(s90_login("POST /login HTTP/1.1\r\nX-UTR-Action: 1\r\nX-UTR-Login: bad\r\n\r\n",later+30)==-1);
 for(int i=0;i<2;i++)assert(s90_basic("GET / HTTP/1.1\r\nAuthorization: Basic bad\r\nX-UTR-API: 1\r\n\r\n",later+30)==0);
 assert(s90_basic(req,later+30)==-2);
 f=fopen(TOKEN,"w");fputs("s1$not-a-valid-hash-line-but-long-enough-to-pass-length",f);fclose(f);
 assert(!s90_sync());assert(s90_credential_len==0);
 return 0;
}
'''.replace('TOKEN','"'+str(d/'token')+'"'))
   subprocess.run(['cc','-Wall','-Wextra','-O2',str(c),'-o',str(d/'test')],check=True);subprocess.run([str(d/'test')],check=True)
 def test_gateway_patch(self):
  with tempfile.TemporaryDirectory() as d:
   p=Path(d)/'gateway.c';p.write_text('''#include <unistd.h>
#include <fcntl.h>
#include <string.h>
static void reply(void *ssl,const char *s){}
static int authorized(char *req){return 0;}
static const char *payload; static unsigned int payload_len;
static void dashboard(void *ssl,const char *path,int post){}
void test(void *ssl,char *req,int bad){
if(bad) {reply(ssl,"bad");} else if(!authorized(req)) {
 reply(ssl,"401 Unauthorized WWW-Authenticate");
                } else if(strncmp(req,"GET / HTTP/",11)==0) {
 dashboard(ssl,"/",0);
 } else {
 const char *paths[]={"/action/device30",0}; int matched=0;
 for(int i=0;paths[i];i++){
 dashboard(ssl,paths[i],1);payload=0;payload_len=0;matched=1;break;
 }
 }}''')
   subprocess.run(['python3',str(ROOT/'web/patch-gateway90.py'),str(p)],check=True)
   s=p.read_text();self.assertIn('s90_login(req,now90)',s);self.assertNotIn('WWW-Authenticate',s)
   subprocess.run(['cc','-std=gnu11','-fsyntax-only',str(p)],check=True)
if __name__=='__main__':unittest.main(verbosity=2)
