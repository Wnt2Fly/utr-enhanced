#!/usr/bin/env python3
from pathlib import Path
import subprocess,tempfile,unittest
ROOT=Path(__file__).resolve().parents[1]
class Tests(unittest.TestCase):
 def test_session_logic(self):
  with tempfile.TemporaryDirectory() as d:
   d=Path(d); c=d/'test.c'; h=(ROOT/'web/session90.h').read_text()
   self.assertIn('#define S90_ROUNDS 100000',h)
   self.assertNotIn('Presenting the stored line still matches',h)
   h=h.replace('#define S90_ROUNDS 100000','#define S90_ROUNDS 1000')
   h=h.replace('/etc/persistent/utr-enhanced/v05/auth-token',str(d/'token'))
   h=h.replace('/etc/persistent/utr-enhanced/v05/auth-secret',str(d/'secret'))
   c.write_text('''#include <unistd.h>\n#include <fcntl.h>\n#include <string.h>\n#include <stdio.h>\n#include <assert.h>\n#include <sys/stat.h>\n'''+h+r'''
int main(void){
 const char *k="abcdefghijklmnopqrstuvwxyzABCDEFGHIJKLMNOPQRSTUVWXYZ";
 const char *hd="0123456789abcdef";
 FILE*f=fopen(S90_TOKEN,"w");fputs(k,f);fclose(f);
 assert(s90_sync());unsigned long now=s90_now();assert(now);
 unsigned char dig[32]; char hex[65];
 s90_sha256((const unsigned char *)"abc",3,dig);
 for(int i=0;i<32;i++){hex[2*i]=hd[dig[i]>>4];hex[2*i+1]=hd[dig[i]&15];} hex[64]=0;
 assert(!strcmp(hex,"ba7816bf8f01cfea414140de5dae2223b00361a396177a9cb410ff61f20015ad"));
 s90_sha256((const unsigned char *)"",0,dig);
 for(int i=0;i<32;i++){hex[2*i]=hd[dig[i]>>4];hex[2*i+1]=hd[dig[i]&15];} hex[64]=0;
 assert(!strcmp(hex,"e3b0c44298fc1c149afbf4c8996fb92427ae41e4649b934ca495991b7852b855"));
 unsigned char dk[32];
 s90_pbkdf2((const unsigned char *)"password",8,(const unsigned char *)"salt",4,1,dk);
 for(int i=0;i<32;i++){hex[2*i]=hd[dk[i]>>4];hex[2*i+1]=hd[dk[i]&15];} hex[64]=0;
 assert(!strcmp(hex,"120fb6cffcf8b32c43e7225256c4f837a86548c92ccc35480805987cb70be17b"));
 s90_pbkdf2((const unsigned char *)"password",8,(const unsigned char *)"salt",4,4096,dk);
 for(int i=0;i<32;i++){hex[2*i]=hd[dk[i]>>4];hex[2*i+1]=hd[dk[i]&15];} hex[64]=0;
 assert(!strcmp(hex,"c5e478d59288c841aa530db6845c4c8d962893a001ce4e11a4963873aa98134a"));
 char req[640];snprintf(req,sizeof req,"GET / HTTP/1.1\r\nAuthorization: Basic %s\r\nX-UTR-API: 1\r\n\r\n",k);assert(s90_basic(req,now)==1);
 snprintf(req,sizeof req,"GET / HTTP/1.1\r\nAuthorization: Basic %s\r\n\r\n",k);assert(!s90_basic(req,now));
 f=fopen(S90_TOKEN,"r");assert(f);char stored[128];assert(fgets(stored,sizeof stored,f));fclose(f);assert(!strncmp(stored,"p2$",3));assert(strlen(stored)==100);
 struct stat st; assert(!stat(S90_TOKEN,&st)); assert((st.st_mode&0777)==0600);
 assert(!stat(S90_SECRET,&st)); assert((st.st_mode&0777)==0600); assert(st.st_size==64);
 assert(s90_credential_len==64); assert(strncmp(s90_credential,stored,3));
 snprintf(req,sizeof req,"GET / HTTP/1.1\r\nAuthorization: Basic %s\r\nX-UTR-API: 1\r\n\r\n",stored);assert(!s90_basic(req,now));
 assert(s90_root_redirect("GET / HTTP/1.1\r\n\r\n"));
 assert(s90_root_redirect("GET / HTTP/1.1\r\nAuthorization: Basic wrong\r\n\r\n"));
 assert(!s90_root_redirect(req));
 assert(!s90_root_redirect("GET /status HTTP/1.1\r\nAuthorization: Basic bad\r\nX-UTR-API: 1\r\n\r\n"));
 snprintf(req,sizeof req,"POST /login HTTP/1.1\r\nX-UTR-Action: 1\r\nX-UTR-Login: %s\r\n\r\n",stored);assert(s90_login(req,now)==-1);
 char secret[80]; f=fopen(S90_SECRET,"r");assert(f);assert(fgets(secret,sizeof secret,f));fclose(f);assert(strlen(secret)==64);
 snprintf(req,sizeof req,"GET / HTTP/1.1\r\nAuthorization: Basic %s\r\nX-UTR-API: 1\r\n\r\n",secret);assert(!s90_basic(req,now));
 snprintf(req,sizeof req,"POST /login HTTP/1.1\r\nX-UTR-Action: 1\r\nX-UTR-Login: %s\r\n\r\n",secret);assert(s90_login(req,now)==-1);
 snprintf(req,sizeof req,"GET / HTTP/1.1\r\nAuthorization: Basic %s\r\nX-UTR-API: 1\r\n\r\n",k);assert(s90_basic(req,now)==1);
 assert(!s90_basic("GET / HTTP/1.1\r\nAuthorization: Basic not-the-password-token-xxxxxxxxxxxx\r\nX-UTR-API: 1\r\n\r\n",now));
 snprintf(req,sizeof req,"POST /login HTTP/1.1\r\nX-UTR-Action: 1\r\nX-UTR-Login: %s\r\n\r\n",k);
 int slot=s90_login(req,now);assert(slot>=0);assert(strlen(s90_slots[slot].id)==64);assert(strstr(s90_cookie_reply(slot),"Secure; HttpOnly; SameSite=Strict"));
 snprintf(req,sizeof req,"GET / HTTP/1.1\r\nCookie: other=abc; __Host-utr90=%s\r\n\r\n",s90_slots[slot].id);
 assert(s90_lookup(req,now)==slot);assert(s90_lookup(req,now+S90_TTL)==-1);
 f=fopen(S90_TOKEN,"w");fputs("ZZabcdefghijklmnopqrstuvwxyzABCDEFGHIJKLMNOPQRSTUVWXYZ",f);fclose(f);assert(s90_sync());assert(s90_lookup(req,now)==-1);
 snprintf(req,sizeof req,"POST /login HTTP/1.1\r\nX-UTR-Action: 1\r\nX-UTR-Login: %s\r\n\r\n",k);assert(s90_login(req,now)==-1);
 snprintf(req,sizeof req,"GET / HTTP/1.1\r\nAuthorization: Basic %s\r\nX-UTR-API: 1\r\n\r\n",k);assert(s90_basic(req,now)==0);assert(!s90_root_redirect(req));
 snprintf(req,sizeof req,"POST /login HTTP/1.1\r\nX-UTR-Action: 1\r\nX-UTR-Login: %s\r\n\r\n","ZZabcdefghijklmnopqrstuvwxyzABCDEFGHIJKLMNOPQRSTUVWXYZ");assert(s90_login(req,now)>=0);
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
 unsigned long after=later+60;
 unsigned char salt[16],msg[80]; char s1[101];
 for(int i=0;i<16;i++)salt[i]=(unsigned char)i;
 for(int i=0;i<16;i++)msg[i]=salt[i];
 for(int i=0;i<52;i++)msg[16+i]=(unsigned char)k[i];
 s90_sha256(msg,68,dig);
 s1[0]='s';s1[1]='1';s1[2]='$';
 for(int i=0;i<16;i++){s1[3+2*i]=hd[salt[i]>>4];s1[4+2*i]=hd[salt[i]&15];}
 s1[35]='$';
 for(int i=0;i<32;i++){s1[36+2*i]=hd[dig[i]>>4];s1[37+2*i]=hd[dig[i]&15];}
 s1[100]=0;
 f=fopen(S90_TOKEN,"w");fputs(s1,f);fclose(f);assert(s90_sync());
 snprintf(req,sizeof req,"GET / HTTP/1.1\r\nAuthorization: Basic %s\r\nX-UTR-API: 1\r\n\r\n",s1);assert(!s90_basic(req,after));
 snprintf(req,sizeof req,"GET / HTTP/1.1\r\nAuthorization: Basic %s\r\nX-UTR-API: 1\r\n\r\n",k);assert(s90_basic(req,after)==1);
 f=fopen(S90_TOKEN,"r");assert(f);assert(fgets(stored,sizeof stored,f));fclose(f);assert(!strncmp(stored,"p2$",3));
 snprintf(req,sizeof req,"GET / HTTP/1.1\r\nAuthorization: Basic %s\r\nX-UTR-API: 1\r\n\r\n",s1);assert(!s90_basic(req,after));
 f=fopen(S90_TOKEN,"w");fputs("s1$not-a-valid-hash-line-but-long-enough-to-pass-length",f);fclose(f);
 assert(!s90_sync());assert(s90_credential_len==0);
 f=fopen(S90_TOKEN,"w");fputs("p2$not-a-valid-hash-line-but-long-enough-to-pass-length",f);fclose(f);
 assert(!s90_sync());assert(s90_credential_len==0);assert(s90_verifier_len==0);
 return 0;
}
''')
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
   s=p.read_text();self.assertIn('s90_login(req,now90)',s);self.assertIn('s90_root_redirect(req)',s);self.assertNotIn('else if(!strncmp(req,"GET / HTTP/",11))reply',s);self.assertNotIn('WWW-Authenticate',s)
   subprocess.run(['cc','-std=gnu11','-fsyntax-only',str(p)],check=True)
if __name__=='__main__':unittest.main(verbosity=2)
