/* Loopback callers must present the auth-secret file. A fixed header is not a credential. */
#include <fcntl.h>
#define LOOP90_TOKEN "/etc/persistent/utr-enhanced/v05/auth-secret"
static int loop90_eq(const char *a,const char *b,int n){unsigned char d=0;for(int i=0;i<n;i++)d|=(unsigned char)a[i]^(unsigned char)b[i];return d==0;}
static int loop90_ok(const char *req){
 char tok[128]; int f=open(LOOP90_TOKEN,0); if(f<0)return 0; int n=read(f,tok,sizeof tok); close(f);
 if(n<40||n>100)return 0;
 for(int i=0;i<n;i++)if(tok[i]<' '||tok[i]==127)return 0;
 const char *p=strstr(req,"\r\n"); if(!p)return 0; p+=2; const char *found=0; int flen=0;
 while(*p&&*p!='\r'){
  const char *e=strstr(p,"\r\n"); if(!e)return 0; unsigned k=10;
  if((unsigned)(e-p)>k&&p[k]==':'){unsigned i=0;for(;i<k;i++){char c=p[i];if(c>='A'&&c<='Z')c+=32;if(c!="x-utr-auth"[i])break;}
   if(i==k){if(found)return 0; const char *v=p+k+1; while(v<e&&(*v==' '||*v=='\t'))v++; const char *z=e; while(z>v&&(z[-1]==' '||z[-1]=='\t'))z--; found=v; flen=(int)(z-v);}}
  p=e+2;
 }
 return found&&flen==n&&loop90_eq(found,tok,n);
}
