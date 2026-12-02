void *dlopen(const char *p,int f){return 0;}
void *dlsym(void *h,const char *n){return 0;}
int puts(const char *s){return 0;}
void exit(int n){for(;;){}}
int close(int f){return 0;}
int socket(int a,int b,int c){return 0;}
int bind(int f,const void *a,unsigned int l){return 0;}
int listen(int f,int n){return 0;}
int accept(int f,void *a,void *l){return 0;}
unsigned short htons(unsigned short n){return n;}
unsigned int inet_addr(const char *s){return 0;}
int setsockopt(int f,int l,int n,const void *v,unsigned int s){return 0;}
void *memcpy(void *d,const void *s,unsigned int n){return d;}
void *memset(void *d,int c,unsigned int n){return d;}
