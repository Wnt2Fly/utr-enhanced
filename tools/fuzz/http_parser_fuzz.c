/* Host-only HTTP parser fuzz target.
   Covers the checked-in header parsers and the installer's length20 splice.
   Does not link the TLS gateway, the generated backend, or device libraries. */
#include <stdint.h>
#include <stddef.h>
#include <stdlib.h>
#include <string.h>
#include <unistd.h>
#include <fcntl.h>

#include "session90.h"
#include "loop90.h"
#include "length20.inc"

enum { FUZZ_CAP = 8192 };

int LLVMFuzzerInitialize(int *argc, char ***argv) {
    (void)argc;
    (void)argv;
    int fd = open(LOOP90_TOKEN, O_WRONLY | O_CREAT | O_TRUNC, 0600);
    if (fd < 0) return 1;
    const char secret[] =
        "0123456789abcdef0123456789abcdef0123456789abcdef0123456789abcdef";
    size_t n = sizeof secret - 1;
    const char *p = secret;
    while (n) {
        ssize_t w = write(fd, p, n);
        if (w <= 0) {
            close(fd);
            return 1;
        }
        p += w;
        n -= (size_t)w;
    }
    if (close(fd) != 0) return 1;
    return 0;
}

int LLVMFuzzerTestOneInput(const uint8_t *data, size_t size) {
    if (size > FUZZ_CAP) size = FUZZ_CAP;
    char *req = malloc(size + 1);
    if (!req) return 0;
    if (size) memcpy(req, data, size);
    req[size] = 0;

    int n = 0;
    (void)s90_header(req, "authorization", &n);
    (void)s90_header(req, "cookie", &n);
    (void)s90_header(req, "x-utr-login", &n);
    (void)s90_header(req, "x-utr-api", &n);
    (void)s90_header(req, "x-utr-action", &n);
    (void)s90_header(req, "content-length", &n);
    (void)s90_flag(req, "x-utr-api");
    (void)s90_flag(req, "x-utr-action");
    (void)s90_root_redirect(req);
    (void)s90_lookup(req, 1000);
    (void)s90_basic(req, 1000);
    (void)s90_login(req, 1000);
    (void)loop90_ok(req);
    (void)length20(req);

    free(req);
    return 0;
}
