extern void *dlopen(const char *, int);
extern void *dlsym(void *, const char *);
extern int puts(const char *);
extern void exit(int);
extern int close(int);
extern int socket(int,int,int);
extern int bind(int,const void *,unsigned int);
extern int connect(int,const void *,unsigned int);
extern int listen(int,int);
extern int accept(int,void *,void *);
extern unsigned short htons(unsigned short);
extern unsigned int inet_addr(const char *);
extern int setsockopt(int,int,int,const void *,unsigned int);
extern int read(int,void *,unsigned int);
extern int write(int,const void *,unsigned int);
extern unsigned int strlen(const char *);
extern int strncmp(const char *,const char *,unsigned int);
extern char *strstr(const char *,const char *);
extern char *strchr(const char *,int);
extern void *signal(int,void *);

extern int open(const char *,int,...);
extern unsigned int alarm(unsigned int);
static char expected[256];

struct address {
    unsigned short family,port;
    unsigned int ip;
    char zero[8];
};

struct timeout {
    long seconds,microseconds;
};

static void *lib;
static int (*SSL_write)(void *,const void *,int);
static int (*SSL_read)(void *,void *,int);

#define LOAD(x) if (!(x=dlsym(lib,#x))) exit(10)

static void timeouts(int fd) {
    struct timeout tv={5,0};
    setsockopt(fd,1,20,&tv,sizeof(tv));
    setsockopt(fd,1,21,&tv,sizeof(tv));
}

static int sendall(void *ssl,const char *s,int n) {
    while(n>0) {
        int r=SSL_write(ssl,s,n);
        if(r<=0) return 0;
        s+=r;
        n-=r;
    }
    return 1;
}

static void reply(void *ssl,const char *s) {
    sendall(ssl,s,strlen(s));
}

static int authenticated(char *request) {
    char *p=strstr(request,"\r\n");
    if(!p) return 0;
    p+=2;

    const char prefix[]="Authorization: Basic "; unsigned int plen=strlen(prefix); for(unsigned int i=0;i<plen;i++)expected[i]=prefix[i]; int af=open("/etc/persistent/utr-enhanced/v05/auth-token",0); if(af<0)return 0; int nr=read(af,expected+plen,sizeof(expected)-plen-1);close(af);if(nr<40||nr>100)return 0;expected[plen+nr]=0;unsigned int expected_len=strlen(expected);

    while(*p && *p!='\r') {
        char *end=strstr(p,"\r\n");
        if(!end) return 0;

        if((unsigned int)(end-p)==expected_len) {
            unsigned int diff=0;
            for(unsigned int i=0;i<expected_len;i++)
                {unsigned char c=p[i],e=expected[i];if(i<13&&c>='A'&&c<='Z')c+=32;if(i<13&&e>='A'&&e<='Z')e+=32;diff|=c^e;}
            if(diff==0) return 1;
        }

        p=end+2;
    }
    return 0;
}

static int action_header(char *req) {
    char *p=strstr(req,"\r\n"); if(!p)return 0; p+=2;
    const char *target="x-utr-action: 1";
    while(*p && *p!='\r') {char *end=strstr(p,"\r\n");if(!end)return 0;
        if(end-p==15){int same=1;for(int i=0;i<15;i++){unsigned char c=p[i];if(c>='A'&&c<='Z')c+=32;if(c!=target[i])same=0;}if(same)return 1;}p=end+2;}
    return 0;
}
static const char *payload; static unsigned int payload_len;
static int length20(char *req){char *p=strstr(req,"\r\n");int len=-1;if(!p)return -1;p+=2;while(*p&&*p!='\r'){char *e=strstr(p,"\r\n");if(!e)return -1;const char *name="content-length:";int match=1;for(int i=0;i<15;i++){if(p+i>=e){match=0;break;}unsigned char c=p[i];if(c>='A'&&c<='Z')c+=32;if(c!=name[i])match=0;}if(match){if(len>=0)return -1;char *q=p+15;while(q<e&&*q==' ')q++;if(q==e)return -1;len=0;for(;q<e;q++){if(*q<'0'||*q>'9')return -1;len=len*10+*q-'0';if(len>256)return -1;}}p=e+2;}return len;}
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

static unsigned long now90; static int credential90, slot90, basic90;
static const char s90_page[]="HTTP/1.1 200 OK\r\nContent-Type: text/html; charset=utf-8\r\nCache-Control: no-store\r\nX-Frame-Options: DENY\r\nX-Content-Type-Options: nosniff\r\nReferrer-Policy: no-referrer\r\nContent-Security-Policy: default-src 'none'; style-src 'unsafe-inline'; script-src 'unsafe-inline'; connect-src 'self'; base-uri 'none'; form-action 'none'; frame-ancestors 'none'\r\nConnection: close\r\nContent-Length: 3042\r\n\r\n<!doctype html><html lang=\"en\"><head><meta charset=\"utf-8\"><meta name=\"viewport\" content=\"width=device-width,initial-scale=1\"><title>Sign in · UTR Enhanced</title><style>html{color-scheme:dark}*{box-sizing:border-box}body{background:radial-gradient(ellipse at top,#172e48,#0c1320 65%);color:#eef4fc;min-height:100vh;margin:0;display:grid;place-items:center;font:15px system-ui,sans-serif}main{width:min(420px,92vw);padding:30px;border:1px solid #2b3b50;border-radius:16px;background:#152132;box-shadow:0 16px 60px #0005}h1{margin:12px 0 4px;font-size:28px}h2{font-size:20px;margin:28px 0 12px}p,small{color:#a4b4c8}label{display:block;margin:16px 0 6px}input:not([type=checkbox]),button{width:100%;font:inherit;padding:12px;border-radius:8px;border:1px solid #3b5069;background:#0c1320;color:#eef4fc}button{background:#2563eb;border:0;margin-top:20px;font-weight:650;cursor:pointer}button:disabled{opacity:.6}#error{min-height:24px;color:#ff9ba5;margin:12px 0}footer{border-top:1px solid #2b3b50;padding-top:16px;font-size:12px}svg{color:#84bfff}footer a{color:#84bfff}</style></head><body><main><svg width=\"42\" height=\"42\" viewBox=\"0 0 24 24\" fill=\"none\" stroke=\"currentColor\" stroke-width=\"1.6\"><rect x=\"2\" y=\"10\" width=\"20\" height=\"10\" rx=\"3\"/><path d=\"M6 10V4m12 6V4M6 15h2m3 0h2m3 0h2\"/></svg><h1>UTR Enhanced</h1><small>Travel Router · Local Administration</small><h2>Sign in</h2><form id=\"login90\" autocomplete=\"on\"><label for=\"user90\">Username</label><input id=\"user90\" name=\"username\" autocomplete=\"username\" value=\"admin\" required maxlength=\"32\"><label for=\"password90\">Password</label><input id=\"password90\" name=\"password\" type=\"password\" autocomplete=\"current-password\" required maxlength=\"64\"><label><input type=\"checkbox\" id=\"show90\"> Show password</label><button id=\"submit90\" type=\"submit\">Sign in</button><p id=\"error\" role=\"alert\" aria-live=\"polite\"></p></form><footer>Local HTTPS connection · Independent of Ubiquiti<br>UTR Enhanced 0.9 Beta 3 · <a href=\"https://github.com/Wnt2Fly/utr-enhanced\" target=\"_blank\" rel=\"noopener noreferrer\">GitHub</a> · <a href=\"https://github.com/Wnt2Fly/utr-enhanced/blob/main/LICENSE\" target=\"_blank\" rel=\"noopener noreferrer\">MIT</a></footer></main><script>const f=document.getElementById('login90'),p=document.getElementById('password90'),u=document.getElementById('user90'),b=document.getElementById('submit90'),e=document.getElementById('error');document.getElementById('show90').onchange=x=>p.type=x.target.checked\?'text':'password';f.onsubmit=async x=>{x.preventDefault();b.disabled=true;e.textContent='Signing in…';try{const token=btoa(u.value+':'+p.value);const r=await fetch('/login',{method:'POST',headers:{'X-UTR-Action':'1','X-UTR-Login':token},cache:'no-store'});if(r.status===204){p.value='';location.replace('/');return}e.textContent=r.status===429\?'Too many attempts. Wait 30 seconds and try again.':'Incorrect username or password.'}catch{e.textContent='Unable to sign in. Check the router connection.'}finally{b.disabled=false;p.focus()}};</script></body></html>\n";
static void dashboard(void *ssl,const char *path,int post) {
    int fd=socket(2,1,0);
    if(fd<0) return;
    timeouts(fd);

    struct address a={0};
    a.family=2;
    a.port=htons(8080);
    a.ip=inet_addr("127.0.0.1");

    if(connect(fd,&a,sizeof(a))<0) {
        close(fd);
        reply(ssl,"HTTP/1.1 503 Service Unavailable\r\n"
              "Content-Length: 0\r\nConnection: close\r\n\r\n");
        return;
    }

    char req[1024]; unsigned int pos=0; char length[4]={0}; unsigned int z=payload_len; int k=0; if(z>=100)length[k++]='0'+z/100; if(z>=10)length[k++]='0'+(z/10)%10; length[k++]='0'+z%10;
    const char *pieces[]={post?"POST ":"GET ",path," HTTP/1.1\r\nHost: localhost\r\nConnection: close\r\n","X-UTR-Auth: ",s90_credential,"\r\n",post?"X-UTR-Action: 1\r\nContent-Length: ":"",post?length:"",post?"\r\n":"","\r\n",0};
    for(int i=0;pieces[i];i++)for(const char *q=pieces[i];*q;q++)req[pos++]=*q;
    if(payload_len){for(unsigned int i=0;i<payload_len;i++)req[pos++]=payload[i];}req[pos]=0;
    unsigned int sent=0;
    while(sent<pos) {
        int w=write(fd,req+sent,pos-sent);
        if(w<=0) {close(fd);return;}
        sent+=w;
    }

    char buf[4096];
    int n;
    while((n=read(fd,buf,sizeof(buf)))>0)
        if(!sendall(ssl,buf,n)) break;

    close(fd);
}

/* SIGALRM must not terminate the process. alarm() is only a per-request deadline. */
static void on_alarm(int n){(void)n;}

void _start(void) {
    signal(13,(void *)1);
    const char prefix[]="Authorization: Basic ";
    unsigned int plen=strlen(prefix);
    for(unsigned int i=0;i<plen;i++)expected[i]=prefix[i];
    int af=open("/etc/persistent/utr-enhanced/v05/auth-token",0);
    if(af<0)exit(20);
    int nr=read(af,expected+plen,sizeof(expected)-plen-1);close(af);
    if(nr<40||nr>100)exit(21);
    expected[plen+nr]=0;

    signal(14,(void *)on_alarm);

    lib=dlopen("/usr/lib/libssl.so.1.1",2);
    if(!lib) exit(1);

    const void *(*TLS_server_method)(void);
    void *(*SSL_CTX_new)(const void *);
    long (*SSL_CTX_ctrl)(void *,int,long,void *);
    int (*SSL_CTX_use_certificate_file)(void *,const char *,int);
    int (*SSL_CTX_use_PrivateKey_file)(void *,const char *,int);
    int (*SSL_CTX_check_private_key)(void *);
    void *(*SSL_new)(void *);
    int (*SSL_set_fd)(void *,int);
    int (*SSL_accept)(void *);
    int (*SSL_shutdown)(void *);
    void (*SSL_free)(void *);

    LOAD(TLS_server_method);
    LOAD(SSL_CTX_new);
    LOAD(SSL_CTX_ctrl);
    LOAD(SSL_CTX_use_certificate_file);
    LOAD(SSL_CTX_use_PrivateKey_file);
    LOAD(SSL_CTX_check_private_key);
    LOAD(SSL_new);
    LOAD(SSL_set_fd);
    LOAD(SSL_accept);
    LOAD(SSL_read);
    LOAD(SSL_write);
    LOAD(SSL_shutdown);
    LOAD(SSL_free);

    void *ctx=SSL_CTX_new(TLS_server_method());
    if(!ctx) exit(2);

    /* Minimum protocol: TLS 1.2 */
    if(SSL_CTX_ctrl(ctx,123,0x0303,0)!=1) exit(3);

    if(SSL_CTX_use_certificate_file(
        ctx,"/etc/persistent/utr-enhanced/v05/utr.crt",1)!=1) exit(4);

    if(SSL_CTX_use_PrivateKey_file(
        ctx,"/etc/persistent/utr-enhanced/v05/utr.key",1)!=1) exit(5);

    if(SSL_CTX_check_private_key(ctx)!=1) exit(6);

    int server=socket(2,1,0);
    if(server<0) exit(7);

    int yes=1;
    setsockopt(server,1,2,&yes,sizeof(yes));

    struct address a={0};
    a.family=2;
    a.port=htons(8443);
    a.ip=inet_addr("192.168.29.1");
    if(setsockopt(server,1,25,"br-lan",7)<0)exit(22);

    if(bind(server,&a,sizeof(a))<0) exit(8);
    if(listen(server,8)<0) exit(9);

    puts("UTR Enhanced authenticated HTTPS gateway ready");

    while(1) {
        signal(14,(void *)on_alarm);
        int fd=accept(server,0,0);
        if(fd<0) continue;

        alarm(25);
        timeouts(fd);
        void *ssl=SSL_new(ctx);

        if(ssl) {
            SSL_set_fd(ssl,fd);

            if(SSL_accept(ssl)==1) {
                char req[8192]={0};
                int total=0;

                while(total<(int)sizeof(req)-1) {
                    int n=SSL_read(ssl,req+total,
                              sizeof(req)-1-total);
                    if(n<=0) break;
                    total+=n;
                    req[total]=0;
                    if(strstr(req,"\r\n\r\n")) break;
                }

                if(!strstr(req,"\r\n\r\n")) {
                    reply(ssl,"HTTP/1.1 400 Bad Request\r\n"
                          "Content-Length: 0\r\n"
                          "Connection: close\r\n\r\n");
                } else if((now90=s90_now(),credential90=s90_sync(),slot90=credential90?s90_lookup(req,now90):-1,!strncmp(req,"GET /login HTTP/",16))) {
                    reply(ssl,s90_page);
                } else if(!strncmp(req,"POST /login HTTP/",17)) {
                    int i=credential90?s90_login(req,now90):-1;
                    if(i>=0)reply(ssl,s90_cookie_reply(i));
                    else if(i==-2)reply(ssl,"HTTP/1.1 429 Too Many Requests\r\nRetry-After: 30\r\nCache-Control: no-store\r\nContent-Length: 0\r\nConnection: close\r\n\r\n");
                    else reply(ssl,"HTTP/1.1 401 Unauthorized\r\nCache-Control: no-store\r\nContent-Length: 0\r\nConnection: close\r\n\r\n");
                } else if(!strncmp(req,"POST /logout HTTP/",18)&&s90_flag(req,"x-utr-action")) {
                    if(slot90>=0)s90_slots[slot90].id[0]=0;
                    reply(ssl,s90_cookie_reply(-1));
                } else if(!credential90||(slot90<0&&(basic90=s90_basic(req,now90))<=0)) {
                    if(credential90&&basic90==-2)reply(ssl,"HTTP/1.1 429 Too Many Requests\r\nRetry-After: 30\r\nCache-Control: no-store\r\nContent-Length: 0\r\nConnection: close\r\n\r\n");
                    else if(s90_root_redirect(req))reply(ssl,"HTTP/1.1 303 See Other\r\nLocation: /login\r\nCache-Control: no-store\r\nContent-Length: 0\r\nConnection: close\r\n\r\n");
                    else reply(ssl,"HTTP/1.1 401 Unauthorized\r\nCache-Control: no-store\r\nContent-Length: 0\r\nConnection: close\r\n\r\n");
                } else if(strncmp(req,"GET / HTTP/",11)==0) {
                    dashboard(ssl,"/",0);
                } else if(strncmp(req,"GET /status HTTP/",17)==0) {
                    dashboard(ssl,"/status",0);
                } else if(strncmp(req,"GET /screen40 HTTP/",19)==0) {
                    dashboard(ssl,"/screen40",0);
                } else if(strncmp(req,"GET /lcm40 HTTP/",16)==0) {
                    dashboard(ssl,"/lcm40",0);
                } else if(strncmp(req,"POST /action/",13)==0 && action_header(req)) {
                    const char *paths[]={"/action/hide24-0","/action/hide24-1","/action/hide5-0","/action/hide5-1","/action/gro0-0","/action/gro0-1","/action/gro1-0","/action/gro1-1","/action/vpn-retry","/action/vpn-disconnect","/action/save","/action/scan-cache","/action/vpn-kill-on","/action/vpn-kill-off","/action/recovery-on","/action/recovery-off","/action/reconnect20","/action/active-scan20","/action/portal-on20","/action/portal-off20","/action/reboot20","/action/connect20","/action/display30","/action/profile30","/action/bench30","/action/device30","/action/power30-disabled","/action/power30-auto","/action/power30-forced","/action/queue30-1000","/action/queue30-2048","/action/queue30-4096","/action/screen40-status","/action/screen40-traffic","/action/screen40-system","/action/screen40-cycle","/action/screen40-stock","/action/playlist40",0};
                    int matched=0;
                    for(int i=0;paths[i];i++){
                        unsigned int len=strlen(paths[i]);
                        if(!strncmp(req+5,paths[i],len)&&!strncmp(req+5+len," HTTP/",6)){payload=0;payload_len=0;if(!strncmp(paths[i],"/action/connect20",17)||!strncmp(paths[i],"/action/display30",17)||!strncmp(paths[i],"/action/profile30",17)||!strncmp(paths[i],"/action/bench30",15)||!strncmp(paths[i],"/action/device30",16)||!strncmp(paths[i],"/action/playlist40",18)){int len=length20(req);char *body=strstr(req,"\r\n\r\n")+4;int off=body-req;if(len<2||len>256||off+len>=(int)sizeof(req)){reply(ssl,"HTTP/1.1 400 Bad Request\r\nContent-Length: 0\r\nConnection: close\r\n\r\n");matched=1;break;}while(total-off<len){int got=SSL_read(ssl,req+total,len-(total-off));if(got<=0)break;total+=got;}if(total-off!=len){reply(ssl,"HTTP/1.1 400 Bad Request\r\nContent-Length: 0\r\nConnection: close\r\n\r\n");matched=1;break;}payload=body;payload_len=len;}dashboard(ssl,paths[i],1);if(payload_len>=9&&!strncmp(payload,"password\n",9)&&!strncmp(paths[i],"/action/device30",16)){s90_clear();s90_sync();}payload=0;payload_len=0;matched=1;break;}
                    }
                    if(!matched)reply(ssl,"HTTP/1.1 400 Bad Request\r\nContent-Length: 0\r\nConnection: close\r\n\r\n");
                } else {
                    reply(ssl,"HTTP/1.1 404 Not Found\r\n"
                          "Content-Length: 0\r\n"
                          "Connection: close\r\n\r\n");
                }
                SSL_shutdown(ssl);
            }
            SSL_free(ssl);
        }
        close(fd);
        alarm(0);
    }
}
