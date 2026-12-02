/* RAM-only HTTPS sessions. Gateway is single-process, serial request handling. */
#define S90_COUNT 8
#define S90_TTL 28800UL
struct s90_slot { char id[65]; unsigned long until; };
static struct s90_slot s90_slots[S90_COUNT];
static char s90_credential[101];
static int s90_credential_len;
static unsigned int s90_failures;
static unsigned long s90_block_until;
static int s90_equal(const char *a,const char *b,unsigned int n){unsigned char d=0;for(unsigned int i=0;i<n;i++)d|=(unsigned char)a[i]^(unsigned char)b[i];return d==0;}
static void s90_clear(void){for(int i=0;i<S90_COUNT;i++){s90_slots[i].id[0]=0;s90_slots[i].until=0;}}
static int s90_read(const char *path,char *buf,int max){int f=open(path,0);if(f<0)return -1;int n=read(f,buf,max);close(f);return n;}
static unsigned long s90_now(void){char b[64];int n=s90_read("/proc/uptime",b,sizeof b);unsigned long x=0;if(n<1)return 0;int i=0;for(;i<n&&b[i]>='0'&&b[i]<='9';i++)x=x*10+(unsigned int)(b[i]-'0');return i&&i<n&&b[i]=='.'?x+1:0;}
static int s90_sync(void){char b[102];int n=s90_read("/etc/persistent/utr-enhanced/v05/auth-token",b,sizeof b);if(n<40||n>100){s90_clear();s90_credential_len=0;return 0;}if(n!=s90_credential_len||!s90_equal(b,s90_credential,n)){s90_clear();for(int i=0;i<n;i++)s90_credential[i]=b[i];s90_credential[n]=0;s90_credential_len=n;}return 1;}
/* Return exact, unique header value. Reject duplicates. Never inspect body. */
static const char *s90_header(const char *r,const char *name,int *len){const char *p=strstr(r,"\r\n"),*found=0;unsigned int k=strlen(name);*len=0;if(!p)return 0;p+=2;while(*p&&*p!='\r'){const char *e=strstr(p,"\r\n");if(!e)return 0;if((unsigned int)(e-p)>k&&p[k]==':'){unsigned int i=0;for(;i<k;i++){char c=p[i];if(c>='A'&&c<='Z')c+=32;if(c!=name[i])break;}if(i==k){if(found)return 0;const char *v=p+k+1;while(v<e&&(*v==' '||*v=='\t'))v++;const char *z=e;while(z>v&&(z[-1]==' '||z[-1]=='\t'))z--;found=v;*len=z-v;}}p=e+2;}return found;}
static int s90_flag(const char *r,const char *name){int n;const char *v=s90_header(r,name,&n);return v&&n==1&&*v=='1';}
static int s90_basic(const char *r){int n;const char *v=s90_header(r,"authorization",&n);return s90_flag(r,"x-utr-api")&&v&&s90_credential_len&&n==6+s90_credential_len&&!strncmp(v,"Basic ",6)&&s90_equal(v+6,s90_credential,s90_credential_len);}
static int s90_lookup(const char *r,unsigned long now){int n;const char *v=s90_header(r,"cookie",&n);const char *id=0;if(!v||!now)return -1;const char *e=v+n;while(v<e){while(v<e&&(*v==' '||*v==';'||*v=='\t'))v++;const char *z=v;while(z<e&&*z!=';')z++;if(z-v==77&&!strncmp(v,"__Host-utr90=",13)){if(id)return -1;id=v+13;}v=z;}if(!id)return -1;for(int i=0;i<S90_COUNT;i++)if(s90_slots[i].id[0]&&s90_slots[i].until>now&&s90_equal(id,s90_slots[i].id,64))return i;return -1;}
static int s90_new(unsigned long now){unsigned char b[32];char hex[]="0123456789abcdef";int f=open("/dev/urandom",0);if(f<0)return -1;int n=0;while(n<32){int r=read(f,b+n,32-n);if(r<=0){close(f);return -1;}n+=r;}close(f);int j=-1;for(int i=0;i<S90_COUNT;i++)if(!s90_slots[i].id[0]||s90_slots[i].until<=now){j=i;break;}if(j<0){j=0;for(int i=1;i<S90_COUNT;i++)if(s90_slots[i].until<s90_slots[j].until)j=i;}for(int i=0;i<32;i++){s90_slots[j].id[2*i]=hex[b[i]>>4];s90_slots[j].id[2*i+1]=hex[b[i]&15];}s90_slots[j].id[64]=0;s90_slots[j].until=now+S90_TTL;return j;}
static int s90_login(const char *r,unsigned long now){int n;const char *v=s90_header(r,"x-utr-login",&n);if(!now||!s90_flag(r,"x-utr-action"))return -1;if(now<s90_block_until)return -2;if(!v||!s90_credential_len||n!=s90_credential_len||!s90_equal(v,s90_credential,n)){if(++s90_failures>=5){s90_failures=0;s90_block_until=now+30;}return -1;}s90_failures=0;s90_block_until=0;return s90_new(now);}
static void s90_append(char **p,const char *s){while(*s)*(*p)++=*s++;**p=0;}
static const char *s90_cookie_reply(int slot){static char out[512];char *p=out;s90_append(&p,"HTTP/1.1 204 No Content\r\nCache-Control: no-store\r\nSet-Cookie: __Host-utr90=");if(slot>=0)s90_append(&p,s90_slots[slot].id);s90_append(&p,slot>=0?"; Max-Age=28800":"; Max-Age=0");s90_append(&p,"; Path=/; Secure; HttpOnly; SameSite=Strict\r\nConnection: close\r\n\r\n");return out;}
