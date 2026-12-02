#include <stdio.h>
#include <sys/utsname.h>
#include <unistd.h>

int main(void) {
    struct utsname u;
    if (uname(&u) != 0)
        return 1;

    printf("UTR Enhanced Native Runtime Test\n");
    printf("Architecture: %s\n", u.machine);
    printf("Kernel: %s\n", u.release);
    printf("Hostname: %s\n", u.nodename);
    printf("UID: %d\n", (int)getuid());
    printf("Native execution successful!\n");
    return 0;
}
