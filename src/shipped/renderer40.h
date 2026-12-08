#include <stdint.h>
#include <fcntl.h>
#include <sys/file.h>
#include <sys/stat.h>
#include <poll.h>
#include <time.h>
#include <dirent.h>
#include <errno.h>
#include <stdlib.h>
#include <sys/prctl.h>
#include "font40.h"
#define FB40 "/dev/fb0"
#define LOCK40 "/tmp/utr40-display.lock"
#define STOP40 "/tmp/utr40-display.stop"
#define N40 64800
static uint16_t pixels40[135*240];
static uint16_t rgb40(unsigned r,unsigned g,unsigned b){return ((r>>3)<<11)|((g>>2)<<5)|(b>>3);}
static void rect40(int x,int y,int w,int h,uint16_t c){for(int j=y;j<y+h&&j<240;j++)for(int i=x;i<x+w&&i<135;i++)if(i>=0&&j>=0)pixels40[j*135+i]=c;}
static void blend40(int x,int y,uint16_t c,unsigned a){if(x<0||x>=135||y<0||y>=240||!a)return;uint16_t *p=&pixels40[y*135+x],v=*p;if(a==3){*p=c;return;}unsigned r=(((c>>11)*a+(v>>11)*(3-a)+1)/3),g=((((c>>5)&63)*a+((v>>5)&63)*(3-a)+1)/3),b=(((c&31)*a+(v&31)*(3-a)+1)/3);*p=(r<<11)|(g<<5)|b;}
static unsigned glyphidx40(unsigned ch){return ch>=32&&ch<=126?ch-32:'?'-32;}
static int fontidx40(int scale){return scale<=1?0:scale==2?1:2;}
static int width40(const char*s,int fi){int n=0;for(;*s;s++)n+=glyph40[fi][glyphidx40((unsigned char)*s)].advance;return n;}
static void text40(int x,int y,const char*s,int scale,uint16_t c){int fi=fontidx40(scale),base=y+(fi==0?10:fi==1?16:24);for(;*s&&x<135;s++){const struct glyph40*g=&glyph40[fi][glyphidx40((unsigned char)*s)];for(int j=0;j<g->h;j++)for(int i=0;i<g->w;i++){unsigned n=j*g->w+i,a=(atlas40[g->off+n/4]>>(2*(n%4)))&3;blend40(x+g->left+i,base+g->top+j,c,a);}x+=g->advance;}}
static void center40(int y,const char*s,int scale,uint16_t c){while(scale>1&&width40(s,fontidx40(scale))>129)scale--;int x=(135-width40(s,fontidx40(scale)))/2;text40(x<3?3:x,y,s,scale,c);}
static int frame40(int fd,void*p,int wr){if(lseek(fd,0,SEEK_SET)<0)return -1;size_t n=0;while(n<N40){ssize_t r=wr?write(fd,(char*)p+n,N40-n):read(fd,(char*)p+n,N40-n);if(r<0&&errno==EINTR)continue;if(r<=0)return -1;n+=(size_t)r;}return 0;}
static int geometry40(void){char b[64];FILE*f=fopen("/sys/class/graphics/fb0/virtual_size","r");if(!f)return 0;int ok=fgets(b,sizeof b,f)&&!strncmp(b,"135,240",7);fclose(f);f=fopen("/sys/class/graphics/fb0/bits_per_pixel","r");if(!f)return 0;ok=ok&&fgets(b,sizeof b,f)&&atoi(b)==16;fclose(f);f=fopen("/sys/class/graphics/fb0/stride","r");if(!f)return 0;ok=ok&&fgets(b,sizeof b,f)&&atoi(b)==270;fclose(f);return ok;}
struct proc40{pid_t pid;unsigned long long start;};
static unsigned long long identity40(pid_t pid,const char*name){char p[64],b[1024],comm[64];snprintf(p,sizeof p,"/proc/%d/stat",pid);FILE*f=fopen(p,"r");if(!f)return 0;int ok=fgets(b,sizeof b,f)!=NULL;fclose(f);if(!ok)return 0;char *a=strchr(b,'('),*z=strrchr(b,')');if(!a||!z||z<=a||z-a>63)return 0;memcpy(comm,a+1,z-a-1);comm[z-a-1]=0;if(strcmp(comm,name))return 0;char *save=NULL,*t=strtok_r(z+2," ",&save);for(int i=3;i<22&&t;i++)t=strtok_r(NULL," ",&save);return t?strtoull(t,NULL,10):0;}
static struct proc40 find40(const char*name){struct proc40 p={0,0};DIR*d=opendir("/proc");if(!d)return p;struct dirent*e;while((e=readdir(d))){char *end;long v=strtol(e->d_name,&end,10);if(*end||v<2)continue;unsigned long long s=identity40(v,name);if(s){if(p.pid){p.pid=0;p.start=0;break;}p.pid=v;p.start=s;}}closedir(d);return p;}
static int same40(struct proc40 p,const char*n){return p.pid>1&&p.start&&identity40(p.pid,n)==p.start;}
static int sig40(struct proc40 p,const char*n,int sig){return same40(p,n)?kill(p.pid,sig):-1;}static int own40(struct proc40 p,struct proc40 q){char tmp[]="/tmp/utr40-owned.XXXXXX";int f=mkstemp(tmp);if(f<0)return -1;char b[96];int n=snprintf(b,sizeof b,"lcm-display %d %llu\nulcmd %d %llu\n",(int)p.pid,p.start,(int)q.pid,q.start);if(n<0||n>=(int)sizeof b||write(f,b,(size_t)n)!=n){close(f);unlink(tmp);return -1;}if(close(f)||rename(tmp,"/tmp/utr40-owned")){unlink(tmp);return -1;}return 0;}
static void wan40(char *dev){strcpy(dev,"unknown");FILE*f=fopen("/proc/net/route","r");if(!f)return;char b[256],i[16];unsigned dest,flags;while(fgets(b,sizeof b,f)){unsigned gateway;if(sscanf(b,"%15s %x %x %x",i,&dest,&gateway,&flags)==4&&dest==0&&(flags&1)){snprintf(dev,16,"%s",i);break;}}fclose(f);}
static unsigned long long counter40(const char*dev,const char*which){char p[128];unsigned long long n=0;snprintf(p,sizeof p,"/sys/class/net/%s/statistics/%s_bytes",dev,which);FILE*f=fopen(p,"r");if(f){if(fscanf(f,"%llu",&n)!=1)n=0;fclose(f);}return n;}
static int mem40(void){FILE*f=fopen("/proc/meminfo","r");if(!f)return -1;char b[128];long total=0,avail=-1;while(fgets(b,sizeof b,f)){long n;if(sscanf(b,"MemTotal: %ld",&n)==1)total=n;if(sscanf(b,"MemAvailable: %ld",&n)==1)avail=n;}fclose(f);return total>0&&avail>=0&&avail<=total?(int)(100*(total-avail)/total):-1;}
static void icon40(int id,uint16_t c){if(id<1||id>8)return;unsigned off=ICON_OFFSET40+(id-1)*1024;for(int y=0;y<64;y++)for(int x=0;x<64;x++){unsigned n=y*64+x;blend40(35+x,32+y,c,(atlas40[off+n/4]>>(2*(n%4)))&3);}}
static int cfg60(const char *key,char *out,size_t cap){FILE*f=fopen("/tmp/system.cfg","r");if(!f)return 0;char line[512];size_t k=strlen(key);int ok=0;while(fgets(line,sizeof line,f)){if(!strncmp(line,key,k)&&line[k]=='='){size_t j=0;for(char *v=line+k+1;*v&&*v!='\n'&&*v!='\r'&&j+1<cap;v++){unsigned char c=*v;out[j++]=c>=32&&c<=126?c:'?';}out[j]=0;ok=j>0;break;} }fclose(f);return ok;}
static void draw40(int mode,int tick,const char*dev,double rx,double tx,int gradient,uint16_t bg,int continuous){uint16_t blue=rgb40(56,189,248),green=rgb40(74,222,128),purple=rgb40(177,154,255),white=rgb40(239,246,255),muted=rgb40(151,172,194),amber=rgb40(250,190,80);char b[64];if(gradient){for(int y=0;y<240;y++)rect40(0,y,135,1,rgb40(8+(240-y)/24,17+(240-y)/14,31+(240-y)/9));}else{rect40(0,0,135,240,bg); /* Preserve readable text on light solid colors with dark backing panels. */ if(((bg>>11)*299+((bg>>5)&63)*293+(bg&31)*114)>14000){rect40(4,8,127,224,rgb40(8,17,31));}}rect40(0,0,135,3,blue);center40(14,"UTR ENHANCED",1,blue);rect40(10,31,115,1,muted);if(mode==9)mode=1+(tick/6)%3;
icon40(mode,mode==4?purple:mode==3||mode==8?green:blue);
if(mode==1||mode==7){center40(97,mode==1?"NETWORK":"ROUTE STATUS",1,blue);const char *label=!strcmp(dev,"ath5")?"5 GHz Wi-Fi":!strcmp(dev,"ath4")?"2.4 GHz Wi-Fi":!strcmp(dev,"eth0")?"Ethernet":!strcmp(dev,"usb0")?"USB uplink":dev;center40(112,label,2,white);center40(144,"Default route",1,muted);center40(160,strcmp(dev,"unknown")?"Available":"Unknown",2,strcmp(dev,"unknown")?green:amber);}
else if(mode==2){center40(94,"DOWNLOAD Mbps",1,muted);snprintf(b,sizeof b,"%.1f",rx);center40(108,b,3,blue);center40(144,"UPLOAD Mbps",1,muted);snprintf(b,sizeof b,"%.1f",tx);center40(158,b,3,purple);}
else if(mode==4){center40(97,"TELEPORT",1,purple);static time_t sampled=0;static int state=0;time_t now=time(NULL);if(!sampled||now<sampled||now-sampled>=4){sampled=now;state=0;FILE *q=popen("timeout 2 /usr/bin/teleport-client-cli status 2>/dev/null | jq -r 'if .success != true then 0 elif .connected == true then 1 elif .connecting == true then 2 else 3 end' 2>/dev/null","r");if(q){int n=0;if(fscanf(q,"%d",&n)==1&&n>=0&&n<=3)state=n;pclose(q);}}center40(118,state==1?"Connected":state==2?"Connecting":state==3?"Disconnected":"Unavailable",2,state==1?green:amber);char st[32],name[80];if(cfg60("teleport.status",st,sizeof st)&&!strcmp(st,"enabled")&&cfg60("teleport.site",name,sizeof name))center40(151,name,2,white);else center40(151,"Not configured",1,muted);center40(181,"Native status",1,muted);}
else if(mode==5){time_t now=time(NULL);struct tm *tm=localtime(&now);if(tm){strftime(b,sizeof b,"%H:%M",tm);center40(110,b,3,white);strftime(b,sizeof b,"%Y-%m-%d",tm);center40(153,b,1,muted);}center40(180,"Router local time",1,muted);}
else if(mode==6){center40(102,"UTR",4,blue);center40(145,"ENHANCED",2,white);center40(180,"DISPLAY STUDIO",1,purple);}
else{int m=mem40();center40(94,"MEMORY USED",1,muted);if(m<0)strcpy(b,"N/A");else snprintf(b,sizeof b,"%d%%",m);center40(109,b,3,white);rect40(12,139,111,7,muted);if(m>=0)rect40(12,139,111*m/100,7,green);double up=0;FILE*f=fopen("/proc/uptime","r");if(f){if(fscanf(f,"%lf",&up)!=1)up=0;fclose(f);}center40(159,"UPTIME",1,muted);snprintf(b,sizeof b,"%luh %02lum",(unsigned long)up/3600,((unsigned long)up/60)%60);center40(177,b,2,white);}
rect40(10,209,115,1,muted);if(continuous)snprintf(b,sizeof b,"UTR Enhanced");else snprintf(b,sizeof b,"Preview %ds",120-tick);center40(220,b,1,continuous?muted:amber);}
struct playlist40 {int count; int id[8]; int seconds[8]; int gradient; uint16_t bg;};
static int parse40(const char *body,size_t len,struct playlist40 *p){
 memset(p,0,sizeof *p); unsigned used=0; size_t i=0;
 if(len>=2&&body[0]=='B'&&body[1]==':'){if(len>=4&&body[2]=='G'&&body[3]=='\n'){p->gradient=1;i=4;}else{if(len<9||body[8]!='\n')return 0;unsigned color=0;for(i=2;i<8;i++){unsigned char c=body[i];int v=c>='0'&&c<='9'?c-'0':c>='a'&&c<='f'?c-'a'+10:c>='A'&&c<='F'?c-'A'+10:-1;if(v<0)return 0;color=(color<<4)|v;}p->bg=rgb40(color>>16,(color>>8)&255,color&255);i=9;}}
 while(i<len){if(p->count==8||body[i]<'1'||body[i]>'8')return 0;int id=body[i++]-'0';if(i>=len||body[i++]!=':')return 0;int sec=0,digits=0;while(i<len&&body[i]>='0'&&body[i]<='9'){if(++digits>2)return 0;sec=sec*10+body[i++]-'0';}if(sec<3||sec>60||i>=len||body[i++]!='\n'||(used&(1u<<id)))return 0;used|=1u<<id;p->id[p->count]=id;p->seconds[p->count++]=sec;}return p->count>0;
}
static int selected40(const struct playlist40 *p,int t){int total=0;for(int i=0;i<p->count;i++)total+=p->seconds[i];t%=total;for(int i=0;i<p->count;i++){if(t<p->seconds[i])return p->id[i];t-=p->seconds[i];}return p->id[0];}
static int launch40(int mode,const struct playlist40 *playlist){int continuous=mode==10;if(continuous)mode=9;if(mode==0){int fd=open(STOP40,O_WRONLY|O_CREAT|O_NOFOLLOW,0600);if(fd<0)return 0;close(fd);return 1;}if(!geometry40())return 0;int lock=open(LOCK40,O_RDWR|O_CREAT|O_NOFOLLOW,0600);if(lock<0)return 0;if(flock(lock,LOCK_EX|LOCK_NB)){close(lock);return 0;}int fb=open(FB40,O_RDWR);static uint16_t original[135*240];struct proc40 p=find40("lcm-display"),q=find40("ulcmd");if(fb<0||!p.pid||!q.pid||frame40(fb,original,0)){if(fb>=0)close(fb);close(lock);return 0;}unlink(STOP40);pid_t child=fork();if(child<0){close(fb);close(lock);return 0;}if(child){close(fb);close(lock);return 1;}setsid();prctl(PR_SET_NAME,"utr40-render",0,0,0);for(int i=0;i<1024;i++)if(i!=fb&&i!=lock)close(i);int pipes[2];if(pipe(pipes))_exit(1);pid_t worker=getpid();pid_t guard=fork();if(guard<0)_exit(1);if(!guard){prctl(PR_SET_NAME,"utr40-guard",0,0,0);close(pipes[1]);struct pollfd pf={.fd=pipes[0],.events=POLLIN|POLLHUP};int rc;char beat;for(;;){do{rc=poll(&pf,1,10000);}while(rc<0&&errno==EINTR);if(rc<=0){kill(worker,SIGKILL);usleep(100000);break;}if(read(pipes[0],&beat,1)!=1)break;}if(same40(p,"lcm-display")&&same40(q,"ulcmd"))frame40(fb,original,1);sig40(q,"ulcmd",SIGCONT);sig40(p,"lcm-display",SIGCONT);unlink("/tmp/utr40-owned");if(!access(STOP40,F_OK))unlink("/tmp/utr94-continuous");unlink(STOP40);close(fb);close(lock);_exit(0);}close(pipes[0]);if(continuous){int m=open("/tmp/utr94-continuous",O_WRONLY|O_CREAT|O_NOFOLLOW,0600);if(m>=0)close(m);}fcntl(fb,F_SETFD,FD_CLOEXEC);fcntl(lock,F_SETFD,FD_CLOEXEC);fcntl(pipes[1],F_SETFD,FD_CLOEXEC);if(own40(p,q)||sig40(p,"lcm-display",SIGSTOP)||sig40(q,"ulcmd",SIGSTOP))_exit(1);char dev[16],prev[16]="";unsigned long long rx0=0,tx0=0;struct timespec old={0},now;for(int t=0;continuous||t<120;t=(t+1)%86400){if(access(STOP40,F_OK)==0||!same40(p,"lcm-display")||!same40(q,"ulcmd"))break;wan40(dev);unsigned long long rx=counter40(dev,"rx"),tx=counter40(dev,"tx");clock_gettime(CLOCK_MONOTONIC,&now);double dt=(now.tv_sec-old.tv_sec)+(now.tv_nsec-old.tv_nsec)/1e9;int valid=t&&dt>0&&!strcmp(dev,prev)&&rx>=rx0&&tx>=tx0;draw40(playlist?selected40(playlist,t):mode,t,dev,valid?(rx-rx0)*8.0/dt/1e6:0,valid?(tx-tx0)*8.0/dt/1e6:0,playlist?playlist->gradient:0,playlist?playlist->bg:0,continuous);if(frame40(fb,pixels40,1))break;if(write(pipes[1],"x",1)!=1)break;rx0=rx;tx0=tx;old=now;strcpy(prev,dev);sleep(1);}close(pipes[1]);waitpid(guard,NULL,0);unlink("/tmp/utr40-owned");sig40(q,"ulcmd",SIGCONT);sig40(p,"lcm-display",SIGCONT); _exit(0);}
static int active40(void){int f=open(LOCK40,O_RDWR|O_CREAT|O_NOFOLLOW,0600);if(f<0)return 0;int active=flock(f,LOCK_EX|LOCK_NB)!=0;close(f);return active;}
static void boot94(int server){
 const char *base="/etc/persistent/utr-enhanced/v05/lcdboot94";
 if(access(base,F_OK))return;
 int once=open("/tmp/utr94-boot-once",O_WRONLY|O_CREAT|O_EXCL|O_NOFOLLOW,0600);
 if(once<0)return;
 close(once);
 pid_t child=fork();if(child!=0)return;
 close(server);prctl(PR_SET_NAME,"utr94-boot",0,0,0);
 for(int i=0;i<20;i++)sleep(1);
 for(int i=0;i<45;i++){
  if(access(base,F_OK)||!access(STOP40,F_OK)||active40())_exit(0);
  struct proc40 p=find40("lcm-display"),q=find40("ulcmd");
  if(p.pid&&q.pid&&geometry40()){
   char data[128];int fd=open("/etc/persistent/utr-enhanced/v05/playlist79",O_RDONLY|O_NOFOLLOW);
   if(fd<0)_exit(0);
   ssize_t n=read(fd,data,sizeof data);close(fd);
   struct playlist40 pl;if(n>0&&n<(ssize_t)sizeof data&&parse40(data,(size_t)n,&pl))launch40(10,&pl);
   _exit(0);
  }
  sleep(2);
 }
 _exit(0);
}

