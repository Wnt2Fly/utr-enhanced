/* RAM-only HTTPS sessions. Gateway is single-process, serial request handling.
   auth-token is a salted SHA-256 of the login bearer. Legacy reversible tokens are
   rewritten on the next successful read. Presenting the stored line still matches. */
extern int unlink(const char *);
extern int rename(const char *,const char *);
extern int chmod(const char *,unsigned int);
#define S90_COUNT 8
#define S90_TTL 28800UL
#define S90_TOKEN "/etc/persistent/utr-enhanced/v05/auth-token"
struct s90_slot { char id[65]; unsigned long until; };
static struct s90_slot s90_slots[S90_COUNT];
static char s90_credential[101];
static int s90_credential_len;
static unsigned int s90_failures;
static unsigned long s90_block_until;
static int s90_equal(const char *a,const char *b,unsigned int n){unsigned char d=0;for(unsigned int i=0;i<n;i++)d|=(unsigned char)a[i]^(unsigned char)b[i];return d==0;}
static void s90_clear(void){for(int i=0;i<S90_COUNT;i++){s90_slots[i].id[0]=0;s90_slots[i].until=0;}}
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
  w[i]=s1+w[i-7]+s0+w[i-16];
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
static int s90_hexval(char c){if(c>='0'&&c<='9')return c-'0';if(c>='a'&&c<='f')return c-'a'+10;return -1;}
static int s90_is_hash(const char *b,int n){if(n!=100||b[0]!='s'||b[1]!='1'||b[2]!='$'||b[35]!='$')return 0;for(int i=3;i<35;i++)if(s90_hexval(b[i])<0)return 0;for(int i=36;i<100;i++)if(s90_hexval(b[i])<0)return 0;return 1;}
static void s90_install(const char *b,int n){if(n!=s90_credential_len||!s90_equal(b,s90_credential,(unsigned)n)){s90_clear();for(int i=0;i<n;i++)s90_credential[i]=b[i];s90_credential[n]=0;s90_credential_len=n;}}
static int s90_store(const char *text,int n){
 char tmp[160]; const char *base=S90_TOKEN; int i=0;
 while(base[i]&&i<150){tmp[i]=base[i];i++;}
 if(base[i]||i+4>=(int)sizeof tmp)return 0;
 tmp[i]='.';tmp[i+1]='n';tmp[i+2]='e';tmp[i+3]='w';tmp[i+4]=0;
 int f=open(tmp,577,384); if(f<0)return 0;
 int off=0; while(off<n){int w=write(f,text+off,(unsigned)(n-off)); if(w<=0){close(f);unlink(tmp);return 0;} off+=w;}
 if(close(f)||chmod(tmp,384)||rename(tmp,base)){unlink(tmp);return 0;}
 return 1;
}
static int s90_mint(const char *token,int n,char line[100]){
 unsigned char salt[16],dig[32],msg[128]; char hex[]="0123456789abcdef";
 if(n<1||n>100)return 0; int f=open("/dev/urandom",0); if(f<0)return 0;
 int got=0; while(got<16){int r=read(f,salt+got,16-got); if(r<=0){close(f);return 0;} got+=r;} close(f);
 for(int i=0;i<16;i++)msg[i]=salt[i];
 for(int i=0;i<n;i++)msg[16+i]=(unsigned char)token[i];
 s90_sha256(msg,16+(unsigned)n,dig);
 line[0]='s';line[1]='1';line[2]='$';
 for(int i=0;i<16;i++){line[3+2*i]=hex[salt[i]>>4];line[4+2*i]=hex[salt[i]&15];}
 line[35]='$';
 for(int i=0;i<32;i++){line[36+2*i]=hex[dig[i]>>4];line[37+2*i]=hex[dig[i]&15];}
 return s90_store(line,100);
}
static unsigned long s90_now(void){char b[64];int n=s90_read("/proc/uptime",b,sizeof b);unsigned long x=0;if(n<1)return 0;int i=0;for(;i<n&&b[i]>='0'&&b[i]<='9';i++)x=x*10+(unsigned int)(b[i]-'0');return i&&i<n&&b[i]=='.'?x+1:0;}
static int s90_sync(void){
 char b[102],line[100]; int n=s90_read(S90_TOKEN,b,sizeof b);
 if(n>=3&&b[0]=='s'&&b[1]=='1'&&b[2]=='$'){if(!s90_is_hash(b,n)){s90_clear();s90_credential_len=0;return 0;}s90_install(b,n);return 1;}
 if(n<40||n>100){s90_clear();s90_credential_len=0;return 0;}
 if(s90_mint(b,n,line)){s90_install(line,100);return 1;}
 s90_install(b,n); return 1;
}
/* Return exact, unique header value. Reject duplicates. Never inspect body. */
static const char *s90_header(const char *r,const char *name,int *len){const char *p=strstr(r,"\r\n"),*found=0;unsigned int k=strlen(name);*len=0;if(!p)return 0;p+=2;while(*p&&*p!='\r'){const char *e=strstr(p,"\r\n");if(!e)return 0;if((unsigned int)(e-p)>k&&p[k]==':'){unsigned int i=0;for(;i<k;i++){char c=p[i];if(c>='A'&&c<='Z')c+=32;if(c!=name[i])break;}if(i==k){if(found)return 0;const char *v=p+k+1;while(v<e&&(*v==' '||*v=='\t'))v++;const char *z=e;while(z>v&&(z[-1]==' '||z[-1]=='\t'))z--;found=v;*len=z-v;}}p=e+2;}return found;}
static int s90_flag(const char *r,const char *name){int n;const char *v=s90_header(r,name,&n);return v&&n==1&&*v=='1';}
static int s90_presented_ok(const char *v,int n){
 if(n==s90_credential_len&&n>0&&s90_equal(v,s90_credential,(unsigned)n))return 1;
 if(!s90_is_hash(s90_credential,s90_credential_len)||n<1||n>100)return 0;
 unsigned char salt[16],msg[128],dig[32]; char hex[65],hd[]="0123456789abcdef";
 for(int i=0;i<16;i++){int hi=s90_hexval(s90_credential[3+2*i]),lo=s90_hexval(s90_credential[4+2*i]); if(hi<0||lo<0)return 0; salt[i]=(unsigned char)((hi<<4)|lo); msg[i]=salt[i];}
 for(int i=0;i<n;i++)msg[16+i]=(unsigned char)v[i];
 s90_sha256(msg,16+(unsigned)n,dig);
 for(int i=0;i<32;i++){hex[2*i]=hd[dig[i]>>4];hex[2*i+1]=hd[dig[i]&15];}
 return s90_equal(hex,s90_credential+36,64);
}
static int s90_basic(const char *r,unsigned long now){int n;const char *v=s90_header(r,"authorization",&n);if(!s90_flag(r,"x-utr-api"))return 0;if(!now)return 0;if(now<s90_block_until)return -2;if(!(v&&n>=6&&!strncmp(v,"Basic ",6)&&s90_presented_ok(v+6,n-6))){if(++s90_failures>=5){s90_failures=0;s90_block_until=now+30;}return 0;}s90_failures=0;s90_block_until=0;return 1;}
static int s90_lookup(const char *r,unsigned long now){int n;const char *v=s90_header(r,"cookie",&n);const char *id=0;if(!v||!now)return -1;const char *e=v+n;while(v<e){while(v<e&&(*v==' '||*v==';'||*v=='\t'))v++;const char *z=v;while(z<e&&*z!=';')z++;if(z-v==77&&!strncmp(v,"__Host-utr90=",13)){if(id)return -1;id=v+13;}v=z;}if(!id)return -1;for(int i=0;i<S90_COUNT;i++)if(s90_slots[i].id[0]&&s90_slots[i].until>now&&s90_equal(id,s90_slots[i].id,64))return i;return -1;}
static int s90_new(unsigned long now){unsigned char b[32];char hex[]="0123456789abcdef";int f=open("/dev/urandom",0);if(f<0)return -1;int n=0;while(n<32){int r=read(f,b+n,32-n);if(r<=0){close(f);return -1;}n+=r;}close(f);int j=-1;for(int i=0;i<S90_COUNT;i++)if(!s90_slots[i].id[0]||s90_slots[i].until<=now){j=i;break;}if(j<0){j=0;for(int i=1;i<S90_COUNT;i++)if(s90_slots[i].until<s90_slots[j].until)j=i;}for(int i=0;i<32;i++){s90_slots[j].id[2*i]=hex[b[i]>>4];s90_slots[j].id[2*i+1]=hex[b[i]&15];}s90_slots[j].id[64]=0;s90_slots[j].until=now+S90_TTL;return j;}
static int s90_login(const char *r,unsigned long now){int n;const char *v=s90_header(r,"x-utr-login",&n);if(!now||!s90_flag(r,"x-utr-action"))return -1;if(now<s90_block_until)return -2;if(!v||!s90_presented_ok(v,n)){if(++s90_failures>=5){s90_failures=0;s90_block_until=now+30;}return -1;}s90_failures=0;s90_block_until=0;return s90_new(now);}
static void s90_append(char **p,const char *s){while(*s)*(*p)++=*s++;**p=0;}
static const char *s90_cookie_reply(int slot){static char out[512];char *p=out;s90_append(&p,"HTTP/1.1 204 No Content\r\nCache-Control: no-store\r\nSet-Cookie: __Host-utr90=");if(slot>=0)s90_append(&p,s90_slots[slot].id);s90_append(&p,slot>=0?"; Max-Age=28800":"; Max-Age=0");s90_append(&p,"; Path=/; Secure; HttpOnly; SameSite=Strict\r\nConnection: close\r\n\r\n");return out;}
