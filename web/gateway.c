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
extern int open(const char *,int,...);
extern int unlink(const char *);
extern unsigned int strlen(const char *);
extern int strncmp(const char *,const char *,unsigned int);
extern char *strstr(const char *,const char *);
extern char *strchr(const char *,int);
extern void *signal(int,void *);

#include "auth.h"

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

    const char expected[]="Authorization: Basic " ADMIN_AUTH;

    while(*p && *p!='\r') {
        char *end=strstr(p,"\r\n");
        if(!end) return 0;

        if((unsigned int)(end-p)==sizeof(expected)-1) {
            unsigned int diff=0;
            for(unsigned int i=0;i<sizeof(expected)-1;i++)
                diff|=(unsigned char)p[i]^
                      (unsigned char)expected[i];
            if(diff==0) return 1;
        }

        p=end+2;
    }
    return 0;
}

static void dashboard(void *ssl) {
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

    const char req[]=
        "GET / HTTP/1.1\r\n"
        "Host: localhost\r\n"
        "Connection: close\r\n\r\n";

    unsigned int sent=0;
    while(sent<sizeof(req)-1) {
        int w=write(fd,req+sent,sizeof(req)-1-sent);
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

/* UTR_BEAT_FN_BEGIN */
/* Record that the accept loop is running. The service loop kills a live
   gateway only after this value has changed and then stayed still. A missing
   file is not a stall. 133313 is O_WRONLY|O_CREAT|O_EXCL|O_NOFOLLOW|O_NONBLOCK
   and 384 is mode 0600. A symlink or fifo is not followed and does not block. */
static void beat(void) {
    char raw[32];
    int n=-1;
    int f=open("/proc/uptime",0);
    if(f>=0){n=read(f,raw,sizeof raw);close(f);}
    int k=0;
    if(n>0){while(k<n && raw[k]>='0' && raw[k]<='9')k++;}
    if(k<1 || k>=(int)sizeof raw){unlink("/tmp/utr-gateway-lan.beat");return;}
    raw[k++]='\n';
    unlink("/tmp/utr-gateway-lan.beat");
    int w=open("/tmp/utr-gateway-lan.beat",133313,384);
    if(w<0){unlink("/tmp/utr-gateway-lan.beat");return;}
    int off=0,ok=1;
    while(off<k){int m=write(w,raw+off,(unsigned)(k-off));if(m<=0){ok=0;break;}off+=m;}
    if(close(w)!=0)ok=0;
    if(!ok)unlink("/tmp/utr-gateway-lan.beat");
}
/* UTR_BEAT_FN_END */

void _start(void) {
    signal(13,(void *)1);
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
        ctx,"/tmp/utr.crt",1)!=1) exit(4);

    if(SSL_CTX_use_PrivateKey_file(
        ctx,"/tmp/utr.key",1)!=1) exit(5);

    if(SSL_CTX_check_private_key(ctx)!=1) exit(6);

    int server=socket(2,1,0);
    if(server<0) exit(7);

    int yes=1;
    setsockopt(server,1,2,&yes,sizeof(yes));

    struct address a={0};
    a.family=2;
    a.port=htons(8444);
    a.ip=inet_addr("127.0.0.1");

    if(bind(server,&a,sizeof(a))<0) exit(8);
    if(listen(server,8)<0) exit(9);
    /* The 25s request alarm is unchanged. This is the same 5s receive timeout
       on the listening socket, so a quiet accept returns and beat() can run. */
    timeouts(server);

    puts("UTR Enhanced authenticated HTTPS gateway ready");

    while(1) {
        signal(14,(void *)on_alarm);
        beat();
        int fd=accept(server,0,0);
        if(fd<0) continue;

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
                } else if(!authenticated(req)) {
                    reply(ssl,"HTTP/1.1 401 Unauthorized\r\n"
                          "WWW-Authenticate: Basic realm=\"UTR Enhanced\"\r\n"
                          "Cache-Control: no-store\r\n"
                          "Content-Length: 0\r\n"
                          "Connection: close\r\n\r\n");
                } else if(strncmp(req,"GET / HTTP/",11)==0) {
                    dashboard(ssl);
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
    }
}
