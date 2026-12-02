extern void *dlopen(const char *, int);
extern void *dlsym(void *, const char *);
extern char *dlerror(void);
extern int puts(const char *);
extern void exit(int);

typedef const char *(*version_fn)(int);
typedef const void *(*method_fn)(void);
typedef void *(*ctx_new_fn)(const void *);
typedef void (*ctx_free_fn)(void *);

void _start(void) {
    void *ssl = dlopen("/usr/lib/libssl.so.1.1", 2);

    if (!ssl) {
        puts("Unable to load SSL library");
        puts(dlerror());
        exit(1);
    }

    version_fn version =
        (version_fn)dlsym(ssl, "OpenSSL_version");
    method_fn method =
        (method_fn)dlsym(ssl, "TLS_server_method");
    ctx_new_fn ctx_new =
        (ctx_new_fn)dlsym(ssl, "SSL_CTX_new");
    ctx_free_fn ctx_free =
        (ctx_free_fn)dlsym(ssl, "SSL_CTX_free");

    if (!version || !method || !ctx_new || !ctx_free) {
        puts("Symbol resolution failed");
        exit(1);
    }

    puts(version(0));

    void *ctx = ctx_new(method());

    if (!ctx) {
        puts("TLS initialization FAILED");
        exit(1);
    }

    puts("TLS initialization SUCCESS");
    ctx_free(ctx);
    exit(0);
}
