#!/usr/bin/env python3
from pathlib import Path
import hashlib,hmac,subprocess,tempfile,unittest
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
   h=h.replace('/etc/persistent/utr-enhanced/v05/session-idle',str(d/'idle'))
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
 def _run_session(self, body, fast_rounds=False):
  with tempfile.TemporaryDirectory() as d:
   d=Path(d)
   h=(ROOT/'web/session90.h').read_text()
   self.assertIn('#define S90_ROUNDS 100000', h)
   self.assertEqual(h.count('#define S90_ROUNDS 100000'), 1)
   if fast_rounds:
    h=h.replace('#define S90_ROUNDS 100000','#define S90_ROUNDS 1000')
   token='/etc/persistent/utr-enhanced/v05/auth-token'
   secret='/etc/persistent/utr-enhanced/v05/auth-secret'
   idle='/etc/persistent/utr-enhanced/v05/session-idle'
   self.assertEqual(h.count(token), 1)
   self.assertEqual(h.count(secret), 1)
   self.assertEqual(h.count(idle), 1)
   h=h.replace(token, str(d/'token')).replace(secret, str(d/'secret')).replace(idle, str(d/'idle'))
   c=d/'test.c'
   c.write_text('#include <unistd.h>\n#include <fcntl.h>\n#include <string.h>\n#include <stdio.h>\n#include <assert.h>\n#include <sys/stat.h>\n'+h+'\n'+body)
   subprocess.run(['cc','-Wall','-Wextra','-O2',str(c),'-o',str(d/'test')],check=True)
   subprocess.run([str(d/'test')],check=True)
 def test_pbkdf2_production_rounds(self):
  # Direct call at the production count. The login tests above still compile with 1000 rounds.
  digest='0394a2ede332c9a13eb82e9b24631604c31df978b4e2f0fbd2c549944f9d79a5'
  self.assertEqual(hashlib.pbkdf2_hmac('sha256', b'password', b'salt', 100000, 32).hex(), digest)
  self._run_session(r'''
static void expect_hex(const unsigned char *d,const char *hex){
 char got[65]; const char *hd="0123456789abcdef";
 for(int i=0;i<32;i++){got[2*i]=hd[d[i]>>4];got[2*i+1]=hd[d[i]&15];}
 got[64]=0; if(strcmp(got,hex)){fprintf(stderr,"got %s\nwant %s\n",got,hex); assert(0);} }
int main(void){
 assert(S90_ROUNDS==100000);
 unsigned char dk[32];
 s90_pbkdf2((const unsigned char *)"password",8,(const unsigned char *)"salt",4,100000,dk);
 expect_hex(dk,"'''+digest+r'''");
 return 0;}
''')
 def test_hmac_pbkdf2_boundaries(self):
  # Largest message the HMAC buffer can hold is 96 bytes. Largest salt the PBKDF2 buffer can hold is 76.
  hmac_cases=[
   (b'', b'abc', 'fd7adb152c05ef80dccf50a1fa4c05d5a3ec6da95575fc312ae7c5d091836351'),
   (b'K'*63, b'msg', '9df25c23341a6d143f8bc506e91c228f3ab2a376271e5b0f523a2e952f6d033d'),
   (b'K'*64, b'msg', '2b8a95286e6947c38c167443fc55c4f4f9462f59bf5aca159bc6d7ba69f2150f'),
   (b'K'*65, b'msg', '1c45c2e7accd193636c385b7cae549fe351aa313a52c88bdb05a5bf0cd5e9213'),
   (b'K'*1000, b'msg', '52e1a41b47c03cddf8efce49e5185cf2d15205b1273480d111c3c60922a5719a'),
   (b'\xaa'*131, b'Test Using Larger Than Block-Size Key - Hash Key First', '60e431591ee0b67f0d8a26aacbf5b77f8e0bc6213728c5140546040f0ee37f54'),
   (b'key', b'', '5d5d139563c95b5967b9bd9a8c9b233a9dedb45072794cd232dc1b74832607d0'),
   (b'key', b'M', 'e714934c552a0d5a8f28ce12965a1532cd735ded8afa278a5ca0c1e74e26be0a'),
   (b'key', b'M'*96, 'bf2d1062928138b95b7718e5f2cba1092fad6ac9e1d8f1da3ffc2bf392cd31eb'),
   (b'K'*65, b'M'*96, 'b56b02af676f63a42861ec7568e5a7df4988c523c322c4d059c804f7c798b78a'),
  ]
  pbk_cases=[
   (b'', b'salt', 1, 'f135c27993baf98773c5cdb40a5706ce6a345cde61b000a67858650cd6a324d7'),
   (b'x', b'salt', 1, '99fd8dc22ee5365d3018093c77032d5c909b05f3a89ad3e2609e70e97713daeb'),
   (b'P'*63, b'salt', 1, 'e67937f8fa8da954219263bc4b6caa74f58f9916d57db49ddc486ff1f3e22490'),
   (b'P'*64, b'salt', 1, '0b7cab170881b90dd8caf0d640b47e90452a0b054e1144c10763b0bca2c18656'),
   (b'P'*65, b'salt', 1, 'db18c3a220ab2709bda817f51d0f0f281004747b396dee234eabec4c9b14c80e'),
   (b'P'*100, b'salt', 1, '4f08f721e7d01bceefe0e41d268c825113eda813bf6ed35b864aa5ccce99c5a4'),
   (b'P'*200, b'salt', 1, '85bac80bb6f963a6065daf4ac0486fc6d791260d2b332195f43ce259caecd254'),
   (b'P'*1000, b'salt', 2, 'e5c707004848a9b3ed5b47babeecd89d5ad8cf8620d02160ac501b8aca1f9e00'),
   (b'pass\0word', b'sa\0lt', 4096, '89b69d0516f829893c696226650a86878c029ac13ee276509d5ae58b6466a724'),
   (b'password', b'', 1, 'c1232f10f62715fda06ae7c0a2037ca19b33cf103b727ba56d870c11f290a2ab'),
   (b'password', b's'*16, 1, 'ce9300c04f85852f38595a5180607c8835c07dbd01e63b73bae1c041d88645ef'),
   (b'password', b'S'*75, 1, '781d4e7b0ce0f5c99b4f01c91d2e4b9e7ef1f83c496bda0c03347279548bd119'),
   (b'password', b'S'*76, 1, 'c7a1cf0826aeeffc4cd3d9c2e7d55bdd21e18c18b7377dc775c0bb4dcb47481b'),
  ]
  def emit(var, blob):
   if not blob:
    return 'const unsigned char *%s=(const unsigned char *)""; unsigned int %sn=0;'%(var,var)
   if blob==bytes([blob[0]])*len(blob):
    return 'unsigned char %s[%d]; unsigned int %sn=%d; memset(%s,%d,%d);'%(var,len(blob),var,len(blob),var,blob[0],len(blob))
   vals=','.join(str(b) for b in blob)
   return 'unsigned char %s[]={%s}; unsigned int %sn=sizeof %s;'%(var,vals,var,var)
  parts=['''static void expect_hex(const unsigned char *d,const char *hex){
 char got[65]; const char *hd="0123456789abcdef";
 for(int i=0;i<32;i++){got[2*i]=hd[d[i]>>4];got[2*i+1]=hd[d[i]&15];}
 got[64]=0; if(strcmp(got,hex)){fprintf(stderr,"got %s\\nwant %s\\n",got,hex); assert(0);} }
int main(void){
 assert(S90_ROUNDS==100000);
 unsigned char out[32];''']
  for key,msg,digest in hmac_cases:
   self.assertLessEqual(len(msg), 96)
   self.assertEqual(hmac.new(key, msg, hashlib.sha256).hexdigest(), digest)
   parts.append('{%s %s s90_hmac(key,keyn,msg,msgn,out); expect_hex(out,"%s");}'%(emit('key',key), emit('msg',msg), digest))
  for pw,salt,rounds,digest in pbk_cases:
   self.assertLessEqual(len(salt), 76)
   self.assertNotEqual(rounds, 100000)
   self.assertEqual(hashlib.pbkdf2_hmac('sha256', pw, salt, rounds, 32).hex(), digest)
   parts.append('{%s %s s90_pbkdf2(pw,pwn,salt,saltn,%d,out); expect_hex(out,"%s");}'%(emit('pw',pw), emit('salt',salt), rounds, digest))
  parts.append('return 0;}')
  self._run_session('\n'.join(parts))
 def test_malformed_verifier_inputs(self):
  self._run_session(r'''
static void write_exact(const char *path,const void *b,int n){
 FILE *f=fopen(path,"wb"); assert(f);
 if(n) assert(fwrite(b,1,(size_t)n,f)==(size_t)n);
 assert(fclose(f)==0);}
static int read_all(const char *path,char *b,int max){
 FILE *f=fopen(path,"rb"); if(!f) return -1;
 int n=(int)fread(b,1,(size_t)max,f); fclose(f); return n;}
static void same(const char *path,const void *b,int n){
 char got[256]; assert(n>=0 && n<(int)sizeof got);
 int m=read_all(path,got,sizeof got); assert(m==n);
 if(n) assert(memcmp(got,b,(size_t)n)==0);}
static void reject(const void *b,int n){
 write_exact(S90_TOKEN,b,n);
 assert(s90_sync()==0);
 assert(s90_verifier_len==0);
 assert(s90_credential_len==0);
 same(S90_TOKEN,b,n);}
static int basic_of(const char *cred,int n,unsigned long now){
 char req[640];
 int wr=snprintf(req,sizeof req,"GET / HTTP/1.1\r\nAuthorization: Basic %.*s\r\nX-UTR-API: 1\r\n\r\n",n,cred);
 assert(wr>0 && wr<(int)sizeof req);
 return s90_basic(req,now);}
int main(void){
 assert(S90_ROUNDS==1000);
 assert(s90_sync()==0);
 assert(s90_verifier_len==0 && s90_credential_len==0);
 reject("",0);
 char s24[24]; memset(s24,'c',24); reject(s24,24);
 char s39[39]; memset(s39,'x',39); reject(s39,39);
 char s101[101]; memset(s101,'d',101); reject(s101,101);
 char s200[200]; memset(s200,'e',200); reject(s200,200);
 char pref[40]; memset(pref,'a',40); pref[0]='p'; pref[1]='2'; pref[2]='$'; reject(pref,40);
 char s1p[40]; memset(s1p,'b',40); s1p[0]='s'; s1p[1]='1'; s1p[2]='$'; reject(s1p,40);
 char s99[99]; memset(s99,'f',99); s99[0]='p'; s99[1]='2'; s99[2]='$'; reject(s99,99);
 char bad[100]; memset(bad,'a',100); bad[0]='p'; bad[1]='2'; bad[2]='$'; bad[35]='$'; bad[10]='A'; reject(bad,100);
 bad[10]='a'; bad[36]='g'; reject(bad,100);
 char nodollar[100]; memset(nodollar,'a',100); nodollar[0]='p'; nodollar[1]='2'; nodollar[2]='$'; reject(nodollar,100);
 char nl[101]; memset(nl,'a',100); nl[0]='p'; nl[1]='2'; nl[2]='$'; nl[35]='$'; nl[100]='\n'; reject(nl,101);
 char line[101]; memset(line,'a',100); line[0]='p'; line[1]='2'; line[2]='$'; line[35]='$'; line[100]=0;
 write_exact(S90_TOKEN,line,100);
 assert(s90_sync()==1);
 same(S90_TOKEN,line,100);
 assert(s90_verifier_len==100);
 unsigned long now=s90_now(); assert(now);
 assert(basic_of(line,100,now)==0);
 assert(basic_of("password",8,now)==0);
 const char *good="abcdefghijklmnopqrstuvwxyzABCDEFGHIJKLMNOPQRSTUVWXYZ";
 int gn=(int)strlen(good); assert(gn==52);
 write_exact(S90_TOKEN,good,gn);
 assert(s90_sync()==1);
 char secret[80]; int sn=read_all(S90_SECRET,secret,sizeof secret); assert(sn==64);
 write_exact(S90_TOKEN,s39,39);
 assert(s90_sync()==0);
 assert(s90_verifier_len==0 && s90_credential_len==0);
 same(S90_TOKEN,s39,39);
 char secret2[80]; int sn2=read_all(S90_SECRET,secret2,sizeof secret2);
 assert(sn2==64 && memcmp(secret,secret2,64)==0);
 assert(basic_of(good,gn,now)==0);
 assert(basic_of(secret,sn,now)==0);
 return 0;}
''', fast_rounds=True)
 def test_credential_migration(self):
  tokens={
   't48':'ab'*24,
   't40':'a'*40,
   't64':'k'*64,
   't65':'k'*65,
   't100':'P'*100,
   't72':'A'*69+'+/=',
   'tpx':'pp'+'X'+'q'*37,
  }
  self.assertEqual({k:len(v) for k,v in tokens.items()}, {'t48':48,'t40':40,'t64':64,'t65':65,'t100':100,'t72':72,'tpx':40})
  self.assertNotEqual(tokens['tpx'][2], '$')
  body=r'''
static void write_exact(const char *path,const void *b,int n){
 FILE *f=fopen(path,"wb"); assert(f);
 if(n) assert(fwrite(b,1,(size_t)n,f)==(size_t)n);
 assert(fclose(f)==0);}
static int read_all(const char *path,char *b,int max){
 FILE *f=fopen(path,"rb"); if(!f) return -1;
 int n=(int)fread(b,1,(size_t)max,f); fclose(f); return n;}
static int basic_of(const void *cred,int n,unsigned long now){
 char req[640];
 int wr=snprintf(req,sizeof req,"GET / HTTP/1.1\r\nAuthorization: Basic %.*s\r\nX-UTR-API: 1\r\n\r\n",n,(const char *)cred);
 assert(wr>0 && wr<(int)sizeof req);
 return s90_basic(req,now);}
static int login_of(const void *cred,int n,unsigned long now){
 char req[640];
 int wr=snprintf(req,sizeof req,"POST /login HTTP/1.1\r\nX-UTR-Action: 1\r\nX-UTR-Login: %.*s\r\n\r\n",n,(const char *)cred);
 assert(wr>0 && wr<(int)sizeof req);
 return s90_login(req,now);}
static void migrate(const char *token,int n,unsigned long now){
 write_exact(S90_TOKEN,token,n);
 assert(s90_sync()==1);
 char stored[128]; int m=read_all(S90_TOKEN,stored,sizeof stored);
 assert(m==100);
 assert(stored[0]=='p' && stored[1]=='2' && stored[2]=='$');
 assert(memcmp(stored,token,(size_t)(n<100?n:100))!=0);
 struct stat st; assert(!stat(S90_TOKEN,&st)); assert((st.st_mode&0777)==0600);
 assert(!stat(S90_SECRET,&st)); assert((st.st_mode&0777)==0600); assert(st.st_size==64);
 char secret[80]; int sn=read_all(S90_SECRET,secret,sizeof secret); assert(sn==64);
 assert(basic_of(token,n,now)==1);
 assert(basic_of(stored,100,now)==0);
 assert(login_of(stored,100,now)==-1);
 assert(login_of(secret,64,now)==-1);
 char big[102]; memset(big,'Z',101);
 assert(login_of(big,101,now)==-1);
 assert(basic_of(token,n,now)==1);
 char again[128];
 assert(s90_sync()==1);
 int m2=read_all(S90_TOKEN,again,sizeof again);
 assert(m2==100 && memcmp(again,stored,100)==0);
 int slot=login_of(token,n,now); assert(slot>=0); assert(strlen(s90_slots[slot].id)==64);
 char id[65]; memcpy(id,s90_slots[slot].id,64); id[64]=0;
 assert(s90_sync()==1);
 m2=read_all(S90_TOKEN,again,sizeof again);
 assert(m2==100 && memcmp(again,stored,100)==0);
 char req[256];
 int wr=snprintf(req,sizeof req,"GET / HTTP/1.1\r\nCookie: __Host-utr90=%s\r\n\r\n",id);
 assert(wr>0 && wr<(int)sizeof req);
 assert(s90_lookup(req,now)==slot);}
int main(void){
 assert(S90_ROUNDS==1000);
 unsigned long now=s90_now(); assert(now);
'''
  for name in ('t48','t40','t64','t65','t100','t72','tpx'):
   body+=' migrate("%s",%d,now);\n'%(tokens[name], len(tokens[name]))
  body+=r'''
 char raw[50]; memset(raw,'a',50); raw[10]=0;
 write_exact(S90_TOKEN,raw,50);
 assert(s90_sync()==1);
 char stored[128]; int m=read_all(S90_TOKEN,stored,sizeof stored);
 assert(m==100 && stored[0]=='p' && stored[1]=='2' && stored[2]=='$');
 assert(memcmp(stored,raw,50)!=0);
 assert(basic_of(stored,100,now)==0);
 const char *pw="0123456789abcdef0123456789abcdef01234567";
 int pn=(int)strlen(pw); assert(pn==40);
 unsigned char salt[16],dig[32],msg[80];
 for(int i=0;i<16;i++) salt[i]=(unsigned char)i;
 for(int i=0;i<16;i++) msg[i]=salt[i];
 for(int i=0;i<pn;i++) msg[16+i]=(unsigned char)pw[i];
 s90_sha256(msg,16+(unsigned)pn,dig);
 char s1[101], hex[]="0123456789abcdef";
 s1[0]='s'; s1[1]='1'; s1[2]='$';
 for(int i=0;i<16;i++){s1[3+2*i]=hex[salt[i]>>4]; s1[4+2*i]=hex[salt[i]&15];}
 s1[35]='$';
 for(int i=0;i<32;i++){s1[36+2*i]=hex[dig[i]>>4]; s1[37+2*i]=hex[dig[i]&15];}
 s1[100]=0;
 write_exact(S90_TOKEN,s1,100);
 assert(s90_sync()==1);
 char kept[128]; int km=read_all(S90_TOKEN,kept,sizeof kept);
 assert(km==100 && memcmp(kept,s1,100)==0);
 assert(basic_of(s1,100,now)==0);
 assert(basic_of(pw,pn,now)==1);
 m=read_all(S90_TOKEN,stored,sizeof stored);
 assert(m==100 && stored[0]=='p' && stored[1]=='2' && stored[2]=='$');
 assert(memcmp(stored,s1,100)!=0);
 assert(basic_of(s1,100,now)==0);
 assert(basic_of(stored,100,now)==0);
 assert(login_of(s1,100,now)==-1);
 assert(login_of(stored,100,now)==-1);
 assert(basic_of(pw,pn,now)==1);
 assert(login_of(pw,pn,now)>=0);
 struct stat st; assert(!stat(S90_TOKEN,&st)); assert((st.st_mode&0777)==0600);
 return 0;}
'''
  self._run_session(body, fast_rounds=True)
 def test_idle_expiration(self):
  # Disk source stays at the production round count. The compiled body below uses 1000.
  h=(ROOT/'web/session90.h').read_text()
  self.assertEqual(h.count('#define S90_ROUNDS 100000'), 1)
  self.assertIn('#define S90_TTL 28800UL', h)
  self.assertEqual(h.count('/etc/persistent/utr-enhanced/v05/auth-secret'), 1)
  basic=h[h.index('static int s90_basic'):h.index('\n', h.index('static int s90_basic'))]
  self.assertNotIn('s90_idle', basic)
  self.assertNotIn('s90_load_idle', basic)
  cookie=h[h.index('static const char *s90_cookie_reply'):h.index('\n', h.index('static const char *s90_cookie_reply'))]
  self.assertIn('Set-Cookie: __Host-utr90=', cookie)
  self.assertIn('"; Max-Age=28800"', cookie)
  self.assertIn('; Path=/; Secure; HttpOnly; SameSite=Strict', cookie)
  self.assertNotIn('s90_idle', cookie)
  login=h[h.index('static int s90_login'):h.index('\n', h.index('static int s90_login'))]
  self.assertLess(login.index('s90_load_idle'), login.index('s90_block_until'))
  self.assertLess(login.index('s90_block_until'), login.index('s90_presented_ok'))
  self._run_session(r'''
static void write_exact(const char *path,const void *b,int n){
 FILE *f=fopen(path,"wb"); assert(f);
 if(n) assert(fwrite(b,1,(size_t)n,f)==(size_t)n);
 assert(fclose(f)==0);}
static void write_idle(const char *s){
 unlink(S90_IDLE);
 int f=open(S90_IDLE,577,384); assert(f>=0);
 int n=(int)strlen(s);
 if(n) assert(write(f,s,(unsigned)n)==n);
 assert(close(f)==0);}
static int login_of(const char *cred,unsigned long now){
 char req[640];
 int wr=snprintf(req,sizeof req,"POST /login HTTP/1.1\r\nX-UTR-Action: 1\r\nX-UTR-Login: %s\r\n\r\n",cred);
 assert(wr>0 && wr<(int)sizeof req);
 return s90_login(req,now);}
static int lookup_of(const char *id,unsigned long now){
 char req[256];
 int wr=snprintf(req,sizeof req,"GET / HTTP/1.1\r\nCookie: __Host-utr90=%s\r\n\r\n",id);
 assert(wr>0 && wr<(int)sizeof req);
 return s90_lookup(req,now);}
static int basic_of(const char *cred,unsigned long now){
 char req[640];
 int wr=snprintf(req,sizeof req,"GET / HTTP/1.1\r\nAuthorization: Basic %s\r\nX-UTR-API: 1\r\n\r\n",cred);
 assert(wr>0 && wr<(int)sizeof req);
 return s90_basic(req,now);}
static void copy_id(int slot,char id[65]){memcpy(id,s90_slots[slot].id,64); id[64]=0;}
int main(void){
 const char *k="abcdefghijklmnopqrstuvwxyzABCDEFGHIJKLMNOPQRSTUVWXYZ";
 const unsigned long T=100000;
 char id[65]; struct stat st; int slot;
 assert(geteuid()!=0);
 unlink(S90_IDLE);
 write_exact(S90_TOKEN,k,(int)strlen(k));
 assert(s90_sync()==1);
 assert(stat(S90_SECRET,&st)==0 && (st.st_mode&0777)==0600);
 char secret[80]; int sn;
 { FILE *f=fopen(S90_SECRET,"rb"); assert(f); sn=(int)fread(secret,1,sizeof secret,f); fclose(f); }
 assert(sn==64);
 assert(stat(S90_IDLE,&st)!=0);
 assert(s90_load_idle()==1);
 assert(s90_idle_sec==0 && s90_idle_bad==0);
 slot=login_of(k,T); assert(slot>=0);
 copy_id(slot,id);
 assert(s90_slots[slot].seen==T);
 assert(s90_slots[slot].until==T+S90_TTL);
 assert(strstr(s90_cookie_reply(slot),"Set-Cookie: __Host-utr90="));
 assert(strstr(s90_cookie_reply(slot),"; Max-Age=28800; Path=/; Secure; HttpOnly; SameSite=Strict"));
 assert(lookup_of(id,T)==slot);
 assert(lookup_of(id,T+1000)==slot);
 assert(lookup_of(id,T+S90_TTL-1)==slot);
 assert(lookup_of(id,T+S90_TTL)==-1);
 assert(s90_slots[slot].id[0]!=0);
 assert(lookup_of(id,0)==-1);
 assert(login_of(k,0)==-1);
 write_idle("0\n");
 assert(s90_load_idle()==1 && s90_idle_sec==0 && s90_idle_bad==0);
 slot=login_of(k,T); assert(slot>=0); copy_id(slot,id);
 assert(lookup_of(id,T+5000)==slot);
 assert(s90_slots[slot].until==T+S90_TTL);
 write_idle("30\n");
 slot=login_of(k,T); assert(slot>=0); copy_id(slot,id);
 assert(s90_idle_sec==30);
 assert(s90_slots[slot].until==T+S90_TTL);
 assert(lookup_of(id,T+29)==slot);
 assert(s90_slots[slot].seen==T+29);
 assert(s90_slots[slot].until==T+S90_TTL);
 assert(lookup_of(id,T+29+29)==slot);
 assert(s90_slots[slot].seen==T+58);
 assert(lookup_of(id,T+S90_TTL)==-1);
 slot=login_of(k,T); assert(slot>=0); copy_id(slot,id);
 assert(lookup_of(id,T+30)==-1);
 assert(s90_slots[slot].id[0]==0);
 assert(lookup_of(id,T+1)==-1);
 slot=login_of(k,T); assert(slot>=0); copy_id(slot,id);
 assert(lookup_of("0123456789abcdef0123456789abcdef0123456789abcdef0123456789abcdef",T)==-1);
 { char req[320];
  int wr=snprintf(req,sizeof req,"GET / HTTP/1.1\r\nCookie: __Host-utr90=%s; __Host-utr90=%s\r\n\r\n",id,id);
  assert(wr>0 && wr<(int)sizeof req);
  assert(s90_lookup(req,T+1)==-1);
  assert(s90_slots[slot].seen==T);
 }
 assert(lookup_of(id,T+29)==slot);
 assert(login_of(secret,T)==-1);
 assert(basic_of(k,T)==1);
 s90_failures=0; s90_block_until=0;
 write_idle("");
 assert(s90_load_idle()==0 && s90_idle_bad==1 && s90_idle_sec==0);
 assert(login_of(k,T)==-1);
 assert(s90_failures==0 && s90_block_until==0);
 assert(lookup_of(id,T)==-1);
 assert(s90_slots[slot].id[0]!=0);
 const char *bad[]={"28801\n","60x","00\n","060","30\n\n"," 30\n","1234567","+30\n","\n",0};
 for(int i=0;bad[i];i++){
  write_idle(bad[i]);
  assert(s90_load_idle()==0 && s90_idle_bad==1);
  assert(login_of(k,T)==-1);
  assert(s90_failures==0 && s90_block_until==0);
 }
 write_idle("28800\n");
 assert(s90_load_idle()==1 && s90_idle_sec==28800 && s90_idle_bad==0);
 write_idle("30");
 assert(chmod(S90_IDLE,0)==0);
 assert(s90_load_idle()==0 && s90_idle_bad==1);
 assert(login_of(k,T)==-1);
 assert(s90_failures==0 && s90_block_until==0);
 assert(chmod(S90_IDLE,384)==0);
 unlink(S90_IDLE);
 assert(mkdir(S90_IDLE,0700)==0);
 assert(s90_load_idle()==0 && s90_idle_bad==1);
 assert(login_of(k,T)==-1);
 assert(basic_of(k,T)==1);
 assert(rmdir(S90_IDLE)==0);
 char secret2[80];
 { FILE *f=fopen(S90_SECRET,"rb"); assert(f); int n=(int)fread(secret2,1,sizeof secret2,f); fclose(f); assert(n==64); }
 assert(memcmp(secret,secret2,64)==0);
 assert(stat(S90_TOKEN,&st)==0 && (st.st_mode&0777)==0600);
 write_idle("0\n");
 slot=login_of(k,T); assert(slot>=0); copy_id(slot,id);
 assert(lookup_of(id,T+5000)==slot);
 write_idle("30\n");
 assert(lookup_of(id,T+5000+30)==-1);
 write_idle("0\n");
 slot=login_of(k,T); assert(slot>=0); copy_id(slot,id);
 write_idle("30\n");
 s90_slots[slot].seen=T+50;
 assert(lookup_of(id,T+10)==-1);
 assert(s90_slots[slot].id[0]==0);
 write_idle("0\n");
 slot=login_of(k,T); assert(slot>=0);
 s90_slots[slot].seen=T+10;
 s90_clear();
 assert(s90_slots[slot].id[0]==0 && s90_slots[slot].seen==0);
 assert(lookup_of(id,T)==-1);
 write_idle("nope");
 for(int i=0;i<6;i++) assert(login_of("not-the-password",T)==-1);
 assert(s90_failures==0 && s90_block_until==0);
 write_idle("0\n");
 for(int i=0;i<5;i++) assert(login_of("not-the-password",T)==-1);
 assert(login_of("not-the-password",T)==-2);
 assert(login_of(k,T)==-2);
 assert(login_of(k,T+30)>=0);
 return 0;}
''', fast_rounds=True)
if __name__=='__main__':unittest.main(verbosity=2)
