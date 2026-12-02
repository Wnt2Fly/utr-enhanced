extern void *dlopen(const char *, int);
extern void *dlsym(void *, const char *);
extern int puts(const char *);
extern void exit(int);
extern int close(int);
extern int socket(int, int, int);
extern int bind(int, const void *, unsigned int);
extern int listen(int, int);
extern int accept(int, void *, void *);
extern unsigned short htons(unsigned short);
extern unsigned int inet_addr(const char *);
extern int setsockopt(int, int, int, const void *, unsigned int);

struct sockaddr_in {
    unsigned short family;
    unsigned short port;
    unsigned int addr;
    char zero[8];
};

#define LOAD(name) \
    if (!(name = dlsym(lib, #name))) { \
        puts("Missing symbol: " #name); exit(1); \
    }

void _start(void) {
    void *lib = dlopen("/usr/lib/libssl.so.1.1", 2);
    if (!lib) exit(1);

    const void *(*TLS_server_method)(void);
    void *(*SSL_CTX_new)(const void *);
    int (*SSL_CTX_use_certificate_file)(void *, const char *, int);
    int (*SSL_CTX_use_PrivateKey_file)(void *, const char *, int);
    int (*SSL_CTX_check_private_key)(void *);
    void *(*SSL_new)(void *);
    int (*SSL_set_fd)(void *, int);
    int (*SSL_accept)(void *);
    int (*SSL_read)(void *, void *, int);
    int (*SSL_write)(void *, const void *, int);
    int (*SSL_shutdown)(void *);
    void (*SSL_free)(void *);

    LOAD(TLS_server_method);
    LOAD(SSL_CTX_new);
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

    void *ctx = SSL_CTX_new(TLS_server_method());
    if (!ctx) exit(2);

    if (SSL_CTX_use_certificate_file(
        ctx, "/tmp/utr.crt", 1) != 1) exit(3);

    if (SSL_CTX_use_PrivateKey_file(
        ctx, "/tmp/utr.key", 1) != 1) exit(4);

    if (SSL_CTX_check_private_key(ctx) != 1) exit(5);

    int server = socket(2, 1, 0);
    if (server < 0) exit(6);

    int yes = 1;
    setsockopt(server, 1, 2, &yes, sizeof(yes));

    struct sockaddr_in addr = {0};
    addr.family = 2;
    addr.port = htons(8443);
    addr.addr = inet_addr("127.0.0.1");

    if (bind(server, &addr, sizeof(addr)) < 0) exit(7);
    if (listen(server, 4) < 0) exit(8);

    puts("HTTPS server ready");

    const char response[] =
        "HTTP/1.1 200 OK\r\n"
        "Content-Type: text/html\r\n"
        "Connection: close\r\n\r\n"
        "<html><body style='background:#10141b;"
        "color:white;font-family:Arial;padding:40px'>"
        "<h1>UTR Enhanced</h1>"
        "<h2 style='color:#60a5fa'>HTTPS Successful</h2>"
        "<p>Native ARM encrypted web server.</p>"
        "</body></html>";

    while (1) {
        int client = accept(server, 0, 0);
        if (client < 0) continue;

        void *ssl = SSL_new(ctx);
        if (ssl) {
            SSL_set_fd(ssl, client);
            if (SSL_accept(ssl) == 1) {
                char buf[4096];
                if (SSL_read(ssl, buf, sizeof(buf)) > 0)
                    SSL_write(ssl, response, sizeof(response)-1);
                SSL_shutdown(ssl);
            }
            SSL_free(ssl);
        }
        close(client);
    }
}
