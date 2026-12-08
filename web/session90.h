/* RAM-only HTTPS sessions. Gateway is single-process, serial request handling.
   auth-token is a password verifier. auth-secret is the loopback credential.
   The stored verifier is never accepted as a login credential. Legacy reversible
   tokens are rewritten on the next read. A failed rewrite keeps the previous token. */
extern int unlink(const char *);
extern int rename(const char *,const char *);
extern int chmod(const char *,unsigned int);
#define S90_COUNT 8
#define S90_TTL 28800UL
#define S90_TOKEN "/etc/persistent/utr-enhanced/v05/auth-token"
#define S90_SECRET "/etc/persistent/utr-enhanced/v05/auth-secret"
/* 100000 stays inside the 25s request alarm on this CPU class. OWASP's 600000
   is not used because one login would risk that deadline. The count is fixed
   so the on-disk verifier stays 100 characters. */
#define S90_ROUNDS 100000
struct s90_slot { char id[65]; unsigned long until; unsigned long seen; };
static struct s90_slot s90_slots[S90_COUNT];
static char s90_credential[101];
static int s90_credential_len;
static char s90_verifier[101];
static int s90_verifier_len;
static unsigned int s90_failures;
static unsigned long s90_block_until;
static int s90_equal(const char *a,const char *b,unsigned int n){unsigned char d=0;for(unsigned int i=0;i<n;i++)d|=(unsigned char)a[i]^(unsigned char)b[i];return d==0;}
static void s90_clear(void){for(int i=0;i<S90_COUNT;i++){s90_slots[i].id[0]=0;s90_slots[i].until=0;s90_slots[i].seen=0;}}
static int s90_read(const char *path,char *buf,int max){int f=open(path,0);if(f<0)return -1;int n=read(f,buf,max);close(f);return n;}
static unsigned int s90_rotr(unsigned int x,unsigned int n){return (x>>n)|(x<<(32-n));}
static void s90_block(unsigned int h[8],const unsigned char blk[64]){
 static const unsigned int k[64]={
  0x428a2f98,0x71374491,0xb5c0fbcf,0xe9b5dba5,0x3956c25b,0x59f111f1,0x923f82a4,0xab1c5ed5,
  0xd807aa98,0x12835b01,0x243185be,0x550c7dc3,0x72be5d74,0x80deb1fe,0x9bdc06a7,0xc19bf174,
  0xe49b69c1,0xefbe4786,0x0fc19dc6,0x240ca1cc,0x2de92c6f,0x4a7484aa,0x5cb0a9dc,0x76f988da,
  0x983e5152,0xa831c66d,0xb00327c8,0xbf597fc7,0xc6e00bf3,0xd5a79147,0x06ca6351,0x14292967,
  0x27b70a85,0x2e1b2138,0x4d2c6dfc,0x53380d13,0x650a7354,0x766a0abb,0x81c2c92e,0x92722c85,
  0xa2bfe8a1,0xa81a664b,0xc24b8b70,0xc76c51a3,0xd192e819,0xd6990624,0xf40e3585,0x106aa070,
  0x19a4c116,0x1e376c08,0x2748774c,0x34b0bcb5,0x391c0cb3,0x4ed8aa4a,0x5b9cca4f,0x682e6ff3,
  0x748f82ee,0x78a5636f,0x84c87814,0x8cc70208,0x90befffa,0xa4506ceb,0xbef9a3f7,0xc67178f2};
 unsigned int w[64],a,b,c,d,e,f,g,hh;
 for(int i=0;i<16;i++)w[i]=((unsigned int)blk[i*4]<<24)|((unsigned int)blk[i*4+1]<<16)|((unsigned int)blk[i*4+2]<<8)|blk[i*4+3];
 for(int i=16;i<64;i++){
  unsigned int s1=s90_rotr(w[i-2],17)^s90_rotr(w[i-2],19)^(w[i-2]>>10);
  unsigned int s0=s90_rotr(w[i-15],7)^s90_rotr(w[i-15],18)^(w[i-15]>>3);
  w[i]=(s1+w[i-7])+(s0+w[i-16]);
 }
 a=h[0];b=h[1];c=h[2];d=h[3];e=h[4];f=h[5];g=h[6];hh=h[7];
 for(int i=0;i<64;i++){
  unsigned int t1=hh+(s90_rotr(e,6)^s90_rotr(e,11)^s90_rotr(e,25))+((e&f)^(~e&g))+k[i]+w[i];
  unsigned int t2=(s90_rotr(a,2)^s90_rotr(a,13)^s90_rotr(a,22))+((a&b)^(a&c)^(b&c));
  hh=g;g=f;f=e;e=d+t1;d=c;c=b;b=a;a=t1+t2;
 }
 h[0]+=a;h[1]+=b;h[2]+=c;h[3]+=d;h[4]+=e;h[5]+=f;h[6]+=g;h[7]+=hh;
}
static void s90_sha256(const unsigned char *msg,unsigned int len,unsigned char out[32]){
 unsigned int h[8]={0x6a09e667,0xbb67ae85,0x3c6ef372,0xa54ff53a,0x510e527f,0x9b05688c,0x1f83d9ab,0x5be0cd19};
 unsigned char blk[64]; unsigned int off=0;
 while(off+64<=len){s90_block(h,msg+off);off+=64;}
 unsigned int rem=len-off; for(unsigned int i=0;i<rem;i++)blk[i]=msg[off+i]; blk[rem++]=0x80;
 if(rem>56){while(rem<64)blk[rem++]=0;s90_block(h,blk);rem=0;}
 while(rem<56)blk[rem++]=0;
 {unsigned long long bits=(unsigned long long)len*8ull; for(int i=7;i>=0;i--)blk[rem++]=(unsigned char)(bits>>(i*8));}
 s90_block(h,blk);
 for(int i=0;i<8;i++){out[i*4]=(unsigned char)(h[i]>>24);out[i*4+1]=(unsigned char)(h[i]>>16);out[i*4+2]=(unsigned char)(h[i]>>8);out[i*4+3]=(unsigned char)h[i];}
}
static void s90_hmac(const unsigned char *key,unsigned int klen,const unsigned char *msg,unsigned int mlen,unsigned char out[32]){
 unsigned char k[64],buf[160],inner[32];
 if(klen>64){s90_sha256(key,klen,k);klen=32;}
 else {for(unsigned int i=0;i<klen;i++)k[i]=key[i];}
 for(unsigned int i=klen;i<64;i++)k[i]=0;
 for(unsigned int i=0;i<64;i++)buf[i]=k[i]^0x36;
 for(unsigned int i=0;i<mlen;i++)buf[64+i]=msg[i];
 s90_sha256(buf,64+mlen,inner);
 for(unsigned int i=0;i<64;i++)buf[i]=k[i]^0x5c;
 for(unsigned int i=0;i<32;i++)buf[64+i]=inner[i];
 s90_sha256(buf,96,out);
}
static void s90_pbkdf2(const unsigned char *pw,unsigned int plen,const unsigned char *salt,unsigned int slen,unsigned int rounds,unsigned char out[32]){
 unsigned char msg[80],u[32],t[32];
 for(unsigned int i=0;i<slen;i++)msg[i]=salt[i];
 msg[slen]=0;msg[slen+1]=0;msg[slen+2]=0;msg[slen+3]=1;
 s90_hmac(pw,plen,msg,slen+4,u);
 for(int i=0;i<32;i++)t[i]=u[i];
 for(unsigned int c=1;c<rounds;c++){s90_hmac(pw,plen,u,32,u);for(int i=0;i<32;i++)t[i]^=u[i];}
 for(int i=0;i<32;i++)out[i]=t[i];
}
static int s90_hexval(char c){if(c>='0'&&c<='9')return c-'0';if(c>='a'&&c<='f')return c-'a'+10;return -1;}
static int s90_is_tagged(const char *b,int n,char a,char d){if(n!=100||b[0]!=a||b[1]!=d||b[2]!='$'||b[35]!='$')return 0;for(int i=3;i<35;i++)if(s90_hexval(b[i])<0)return 0;for(int i=36;i<100;i++)if(s90_hexval(b[i])<0)return 0;return 1;}
static int s90_is_s1(const char *b,int n){return s90_is_tagged(b,n,'s','1');}
static int s90_is_p2(const char *b,int n){return s90_is_tagged(b,n,'p','2');}
static void s90_set_verifier(const char *b,int n){if(n!=s90_verifier_len||!s90_equal(b,s90_verifier,(unsigned)n)){s90_clear();for(int i=0;i<n;i++)s90_verifier[i]=b[i];s90_verifier[n]=0;s90_verifier_len=n;}}
static int s90_store_at(const char *base,const char *text,int n){
 char tmp[160]; int i=0;
 while(base[i]&&i<150){tmp[i]=base[i];i++;}
 if(base[i]||i+4>=(int)sizeof tmp)return 0;
 tmp[i]='.';tmp[i+1]='n';tmp[i+2]='e';tmp[i+3]='w';tmp[i+4]=0;
 int f=open(tmp,577,384); if(f<0)return 0;
 int off=0; while(off<n){int w=write(f,text+off,(unsigned)(n-off)); if(w<=0){close(f);unlink(tmp);return 0;} off+=w;}
 if(close(f)||chmod(tmp,384)||rename(tmp,base)){unlink(tmp);return 0;}
 return 1;
}
static int s90_store(const char *text,int n){return s90_store_at(S90_TOKEN,text,n);}
static int s90_mint_p2(const char *token,int n,char line[100]){
 unsigned char salt[16],dig[32]; char hex[]="0123456789abcdef";
 if(n<1||n>100)return 0; int f=open("/dev/urandom",0); if(f<0)return 0;
 int got=0; while(got<16){int r=read(f,salt+got,16-got); if(r<=0){close(f);return 0;} got+=r;} close(f);
 s90_pbkdf2((const unsigned char *)token,(unsigned)n,salt,16,S90_ROUNDS,dig);
 line[0]='p';line[1]='2';line[2]='$';
 for(int i=0;i<16;i++){line[3+2*i]=hex[salt[i]>>4];line[4+2*i]=hex[salt[i]&15];}
 line[35]='$';
 for(int i=0;i<32;i++){line[36+2*i]=hex[dig[i]>>4];line[37+2*i]=hex[dig[i]&15];}
 return s90_store(line,100);
}
static int s90_hex64(const char *b,int n){if(n!=64)return 0;for(int i=0;i<n;i++)if(s90_hexval(b[i])<0)return 0;return 1;}
static int s90_load_secret(void){
 char b[80]; int n=s90_read(S90_SECRET,b,sizeof b);
 if(s90_hex64(b,n)){for(int i=0;i<n;i++)s90_credential[i]=b[i];s90_credential[n]=0;s90_credential_len=n;return 1;}
 unsigned char raw[32]; char line[64],hex[]="0123456789abcdef";
 int f=open("/dev/urandom",0); if(f<0){s90_credential_len=0;return 0;}
 int got=0; while(got<32){int r=read(f,raw+got,32-got); if(r<=0){close(f);s90_credential_len=0;return 0;} got+=r;} close(f);
 for(int i=0;i<32;i++){line[2*i]=hex[raw[i]>>4];line[2*i+1]=hex[raw[i]&15];}
 if(!s90_store_at(S90_SECRET,line,64)){s90_credential_len=0;return 0;}
 for(int i=0;i<64;i++)s90_credential[i]=line[i];
 s90_credential[64]=0;s90_credential_len=64;return 1;
}
static void s90_fail_closed(void){s90_clear();s90_verifier_len=0;s90_credential_len=0;}
static unsigned long s90_now(void){char b[64];int n=s90_read("/proc/uptime",b,sizeof b);unsigned long x=0;if(n<1)return 0;int i=0;for(;i<n&&b[i]>='0'&&b[i]<='9';i++)x=x*10+(unsigned int)(b[i]-'0');return i&&i<n&&b[i]=='.'?x+1:0;}
static int s90_sync(void){
 char b[128],line[100]; int n=s90_read(S90_TOKEN,b,sizeof b);
 if(n>100){s90_fail_closed();return 0;}
 if(n>=3&&b[2]=='$'&&((b[0]=='s'&&b[1]=='1')||(b[0]=='p'&&b[1]=='2'))){
  if(!(b[0]=='p'?s90_is_p2(b,n):s90_is_s1(b,n))){s90_fail_closed();return 0;}
  s90_set_verifier(b,n);
 } else if(n<40||n>100){s90_fail_closed();return 0;}
 else if(s90_mint_p2(b,n,line))s90_set_verifier(line,100);
 else s90_set_verifier(b,n);
 if(!s90_load_secret()){s90_credential_len=0;return 0;}
 return 1;
}
/* Return exact, unique header value. Reject duplicates. Never inspect body. */
static const char *s90_header(const char *r,const char *name,int *len){const char *p=strstr(r,"\r\n"),*found=0;unsigned int k=strlen(name);*len=0;if(!p)return 0;p+=2;while(*p&&*p!='\r'){const char *e=strstr(p,"\r\n");if(!e)return 0;if((unsigned int)(e-p)>k&&p[k]==':'){unsigned int i=0;for(;i<k;i++){char c=p[i];if(c>='A'&&c<='Z')c+=32;if(c!=name[i])break;}if(i==k){if(found)return 0;const char *v=p+k+1;while(v<e&&(*v==' '||*v=='\t'))v++;const char *z=e;while(z>v&&(z[-1]==' '||z[-1]=='\t'))z--;found=v;*len=z-v;}}p=e+2;}return found;}
static int s90_flag(const char *r,const char *name){int n;const char *v=s90_header(r,name,&n);return v&&n==1&&*v=='1';}
/* A browser opening / is sent to the login page. An API request is rejected instead. */
static int s90_root_redirect(const char *req){return req&&!strncmp(req,"GET / HTTP/",11)&&!s90_flag(req,"x-utr-api");}
static int s90_digest_ok(const char *v,int n,const unsigned char dig[32]){
 unsigned char expect[32]; unsigned char diff=0;
 for(int i=0;i<32;i++){int hi=s90_hexval(s90_verifier[36+2*i]),lo=s90_hexval(s90_verifier[37+2*i]);if(hi<0||lo<0)return 0;expect[i]=(unsigned char)((hi<<4)|lo);diff|=dig[i]^expect[i];}
 if(diff)return 0;
 if(s90_is_s1(s90_verifier,s90_verifier_len)){char line[100];if(s90_mint_p2(v,n,line))s90_set_verifier(line,100);}
 return 1;
}
static int s90_presented_ok(const char *v,int n){
 if(n<1||n>100||s90_verifier_len<1)return 0;
 if(s90_credential_len>0&&n==s90_credential_len&&s90_equal(v,s90_credential,(unsigned)n))return 0;
 if(s90_is_p2(s90_verifier,s90_verifier_len)||s90_is_s1(s90_verifier,s90_verifier_len)){
  if(n==s90_verifier_len&&s90_equal(v,s90_verifier,(unsigned)n))return 0;
  unsigned char salt[16],dig[32];
  for(int i=0;i<16;i++){int hi=s90_hexval(s90_verifier[3+2*i]),lo=s90_hexval(s90_verifier[4+2*i]);if(hi<0||lo<0)return 0;salt[i]=(unsigned char)((hi<<4)|lo);}
  if(s90_is_p2(s90_verifier,s90_verifier_len))s90_pbkdf2((const unsigned char *)v,(unsigned)n,salt,16,S90_ROUNDS,dig);
  else {unsigned char msg[128];for(int i=0;i<16;i++)msg[i]=salt[i];for(int i=0;i<n;i++)msg[16+i]=(unsigned char)v[i];s90_sha256(msg,16+(unsigned)n,dig);}
  return s90_digest_ok(v,n,dig);
 }
 return n==s90_verifier_len&&s90_equal(v,s90_verifier,(unsigned)n);
}
/* Idle limit for browser sessions. 0 keeps today's absolute S90_TTL life.
   A missing session-idle file is that default. Linux ENOENT is 2 on glibc and musl.
   The gateway already resolves open/read through libc.so; __errno_location is the same split. */
#define S90_IDLE "/etc/persistent/utr-enhanced/v05/session-idle"
static unsigned long s90_idle_sec;
static int s90_idle_bad;
extern int *__errno_location(void);
static int s90_parse_idle(const char *b,int n,unsigned long *out){
 if(n>0&&b[n-1]=='\n')n--;
 if(n<1||n>5)return 0;
 if(b[0]=='0'&&n!=1)return 0;
 unsigned long x=0;
 for(int i=0;i<n;i++){
  if(b[i]<'0'||b[i]>'9')return 0;
  x=x*10u+(unsigned)(b[i]-'0');
 }
 if(x>S90_TTL)return 0;
 *out=x;
 return 1;
}
static int s90_idle_reject(void){s90_idle_sec=0;s90_idle_bad=1;return 0;}
static int s90_load_idle(void){
 char b[8]; int n=0; int f=open(S90_IDLE,0);
 if(f<0){
  if(*__errno_location()==2){s90_idle_sec=0;s90_idle_bad=0;return 1;}
  return s90_idle_reject();
 }
 while(n<7){
  int r=read(f,b+n,7-n);
  if(r<0){close(f);return s90_idle_reject();}
  if(r==0)break;
  n+=r;
 }
 if(n>=7){close(f);return s90_idle_reject();}
 close(f);
 unsigned long x=0;
 if(n<1||!s90_parse_idle(b,n,&x))return s90_idle_reject();
 s90_idle_sec=x; s90_idle_bad=0; return 1;
}
static void s90_drop(int i){s90_slots[i].id[0]=0;s90_slots[i].until=0;s90_slots[i].seen=0;}
static int s90_basic(const char *r,unsigned long now){int n;const char *v=s90_header(r,"authorization",&n);if(!s90_flag(r,"x-utr-api"))return 0;if(!now)return 0;if(now<s90_block_until)return -2;if(!(v&&n>=6&&!strncmp(v,"Basic ",6)&&s90_presented_ok(v+6,n-6))){if(++s90_failures>=5){s90_failures=0;s90_block_until=now+30;}return 0;}s90_failures=0;s90_block_until=0;return 1;}
static int s90_lookup(const char *r,unsigned long now){
 int n; const char *v=s90_header(r,"cookie",&n); const char *id=0;
 if(!v||!now)return -1;
 if(!s90_load_idle())return -1;
 const char *e=v+n;
 while(v<e){
  while(v<e&&(*v==' '||*v==';'||*v=='\t'))v++;
  const char *z=v; while(z<e&&*z!=';')z++;
  if(z-v==77&&!strncmp(v,"__Host-utr90=",13)){if(id)return -1;id=v+13;}
  v=z;
 }
 if(!id||s90_idle_bad)return -1;
 for(int i=0;i<S90_COUNT;i++){
  if(!s90_slots[i].id[0]||!s90_equal(id,s90_slots[i].id,64))continue;
  if(s90_slots[i].until<=now)return -1;
  if(s90_idle_sec){
   if(!s90_slots[i].seen||now<s90_slots[i].seen||now-s90_slots[i].seen>=s90_idle_sec){s90_drop(i);return -1;}
  }
  s90_slots[i].seen=now;
  return i;
 }
 return -1;
}
static int s90_new(unsigned long now){if(!now||s90_idle_bad)return -1;unsigned char b[32];char hex[]="0123456789abcdef";int f=open("/dev/urandom",0);if(f<0)return -1;int n=0;while(n<32){int r=read(f,b+n,32-n);if(r<=0){close(f);return -1;}n+=r;}close(f);int j=-1;for(int i=0;i<S90_COUNT;i++)if(!s90_slots[i].id[0]||s90_slots[i].until<=now){j=i;break;}if(j<0){j=0;for(int i=1;i<S90_COUNT;i++)if(s90_slots[i].until<s90_slots[j].until)j=i;}for(int i=0;i<32;i++){s90_slots[j].id[2*i]=hex[b[i]>>4];s90_slots[j].id[2*i+1]=hex[b[i]&15];}s90_slots[j].id[64]=0;s90_slots[j].until=now+S90_TTL;s90_slots[j].seen=now;return j;}
static int s90_login(const char *r,unsigned long now){if(!s90_load_idle())return -1;int n;const char *v=s90_header(r,"x-utr-login",&n);if(!now||!s90_flag(r,"x-utr-action"))return -1;if(now<s90_block_until)return -2;if(!v||!s90_presented_ok(v,n)){if(++s90_failures>=5){s90_failures=0;s90_block_until=now+30;}return -1;}s90_failures=0;s90_block_until=0;return s90_new(now);}
static void s90_append(char **p,const char *s){while(*s)*(*p)++=*s++;**p=0;}
static const char *s90_cookie_reply(int slot){static char out[512];char *p=out;s90_append(&p,"HTTP/1.1 204 No Content\r\nCache-Control: no-store\r\nSet-Cookie: __Host-utr90=");if(slot>=0)s90_append(&p,s90_slots[slot].id);s90_append(&p,slot>=0?"; Max-Age=28800":"; Max-Age=0");s90_append(&p,"; Path=/; Secure; HttpOnly; SameSite=Strict\r\nConnection: close\r\n\r\n");return out;}
