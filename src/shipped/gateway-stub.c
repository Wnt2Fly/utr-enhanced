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
int unlink(const char *p){return -1;}
int rename(const char *a,const char *b){return -1;}
int chmod(const char *p,unsigned int m){return -1;}
static int stub_errno;
int *__errno_location(void){return &stub_errno;}
int open(const char *p,int f,...){return -1;}
unsigned int alarm(unsigned int n){return 0;}
