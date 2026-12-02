#!/bin/bash
set -euo pipefail
cd ~/utr-enhanced/web
umask 077

echo "=== BACKUP WORKING VERSION ==="
mkdir -p releases/v03
cp utr-web utr-web.c utr-web.gz releases/v03/
cp https-test.c libc-stub.c releases/v03/

echo "=== GENERATE ADMINISTRATOR CREDENTIALS ==="

if [ ! -f certs/admin-password ]; then
    openssl rand -hex 16 > certs/admin-password
fi

PASSWORD=$(cat certs/admin-password)
AUTH=$(printf 'admin:%s' "$PASSWORD" | base64 -w0)

cat > auth.h <<EOF
#define ADMIN_AUTH "$AUTH"
EOF

echo "=== BUILD AUTHENTICATED HTTPS GATEWAY ==="

cat > gateway.c <<'EOF'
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

void _start(void) {
    signal(13,(void *)1);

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

    puts("UTR Enhanced authenticated HTTPS gateway ready");

    while(1) {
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
EOF

cat > gateway-stub.c <<'EOF'
void *dlopen(const char *p,int f){return 0;}
void *dlsym(void *h,const char *n){return 0;}
int puts(const char *s){return 0;}
void exit(int n){for(;;){}}
int close(int f){return 0;}
int socket(int a,int b,int c){return 0;}
int bind(int f,const void *a,unsigned int l){return 0;}
int connect(int f,const void *a,unsigned int l){return 0;}
int listen(int f,int n){return 0;}
int accept(int f,void *a,void *l){return 0;}
unsigned short htons(unsigned short n){return n;}
unsigned int inet_addr(const char *s){return 0;}
int setsockopt(int f,int l,int n,const void *v,unsigned int s){return 0;}
int read(int f,void *b,unsigned int n){return 0;}
int write(int f,const void *b,unsigned int n){return 0;}
unsigned int strlen(const char *s){return 0;}
int strncmp(const char *a,const char *b,unsigned int n){return 0;}
char *strstr(const char *a,const char *b){return 0;}
char *strchr(const char *a,int b){return 0;}
void *signal(int n,void *p){return 0;}
void *memcpy(void *d,const void *s,unsigned int n){return d;}
void *memset(void *d,int c,unsigned int n){return d;}
EOF

arm-linux-gnueabihf-gcc \
    -shared -nostdlib -fPIC -fno-builtin \
    -mcpu=cortex-a7 -mfloat-abi=softfp \
    -Wl,-soname,libc.so \
    -o gateway-stub.so gateway-stub.c

arm-linux-gnueabihf-gcc \
    -Os -s -mcpu=cortex-a7 \
    -mfloat-abi=softfp \
    -fno-stack-protector -fno-builtin \
    -fno-pie -no-pie -nostdlib \
    -Wl,-e,_start \
    -Wl,--dynamic-linker=/lib/ld-musl-arm.so.1 \
    -o utr-gateway gateway.c gateway-stub.so

echo "=== EXECUTABLE SIZE ==="
ls -lh utr-gateway

echo "=== DEPLOY ==="

scp -O utr-gateway utr:/tmp/utr-gateway.new

ssh utr '
killall utr-gateway 2>/dev/null || true
mv /tmp/utr-gateway.new /tmp/utr-gateway
chmod 700 /tmp/utr-gateway
nohup /tmp/utr-gateway >/tmp/utr-gateway.log 2>&1 </dev/null &
'

sleep 2

ssh utr 'netstat -lnt | grep "127.0.0.1:8444"'

echo "=== AUTOMATED SECURITY TESTS ==="

SOCK="$HOME/.ssh/utr-v04-test.sock"
ssh -M -S "$SOCK" -f -N \
    -o ExitOnForwardFailure=yes \
    -L 127.0.0.1:18444:127.0.0.1:8444 utr

trap 'ssh -S "$SOCK" -O exit utr >/dev/null 2>&1 || true' EXIT

CURL_ARGS=(
    --silent --show-error --max-time 25
    --cacert certs/utr.crt
    --connect-to 192.168.29.1:8444:127.0.0.1:18444
)

URL="https://192.168.29.1:8444/"

STATUS=$(curl "${CURL_ARGS[@]}" \
    -o /dev/null -w '%{http_code}' "$URL")
echo "No credentials: HTTP $STATUS"
test "$STATUS" = 401

STATUS=$(curl "${CURL_ARGS[@]}" \
    -u admin:incorrect \
    -o /dev/null -w '%{http_code}' "$URL")
echo "Wrong password: HTTP $STATUS"
test "$STATUS" = 401

STATUS=$(curl "${CURL_ARGS[@]}" \
    -u "admin:$PASSWORD" \
    -o dashboard-test.html -w '%{http_code}' "$URL")
echo "Correct password: HTTP $STATUS"
test "$STATUS" = 200
grep -q "UTR Enhanced" dashboard-test.html

echo "=== ALL SECURITY SMOKE TESTS PASSED ==="
echo "Administrator username: admin"
echo "Password saved locally in certs/admin-password"

ssh utr '
PID=$(pidof utr-gateway)
grep -E "^(Name|VmSize|VmRSS|Threads):" /proc/$PID/status
'
