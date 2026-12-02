#include <stdio.h>
#include <stdlib.h>
#include <string.h>
#include <unistd.h>
#include <signal.h>
#include <sys/socket.h>
#include <netinet/in.h>
#include <arpa/inet.h>
#include <sys/time.h>

static void output(int fd, const char *s) {
    size_t n = strlen(s);
    while (n) {
        ssize_t r = send(fd, s, n, MSG_NOSIGNAL);
        if (r <= 0) return;
        s += r;
        n -= r;
    }
}

static void command(int fd, const char *cmd) {
    char buf[512];
    FILE *fp = popen(cmd, "r");
    if (!fp) return;

    while (fgets(buf, sizeof(buf), fp)) {
        for (char *p = buf; *p; p++) {
            if (*p == '<') output(fd, "&lt;");
            else if (*p == '>') output(fd, "&gt;");
            else if (*p == '&') output(fd, "&amp;");
            else {
                char c[2] = {*p, 0};
                output(fd, c);
            }
        }
    }
    pclose(fp);
}

static void card(int fd, const char *title, const char *cmd) {
    output(fd, "<section><h2>");
    output(fd, title);
    output(fd, "</h2><pre>");
    command(fd, cmd);
    output(fd, "</pre></section>");
}

static void dashboard(int fd) {
    output(fd,
        "HTTP/1.1 200 OK\r\n"
        "Content-Type: text/html; charset=utf-8\r\n"
        "Cache-Control: no-store\r\n"
        "X-Content-Type-Options: nosniff\r\n"
        "X-Frame-Options: DENY\r\n"
        "Connection: close\r\n\r\n"
        "<!DOCTYPE html><html><head>"
        "<meta name='viewport' content='width=device-width,initial-scale=1'>"
        "<meta http-equiv='refresh' content='15'>"
        "<title>UTR Enhanced</title>"
        "<style>"
        "*{box-sizing:border-box}"
        "body{background:#10141b;color:#e5e7eb;"
        "font-family:system-ui,Arial;margin:0;padding:28px}"
        "header{border-bottom:1px solid #303744;padding-bottom:18px;"
        "margin-bottom:24px}"
        "h1{font-size:28px;margin:0;color:#fff}"
        "p{color:#94a3b8}"
        "main{display:grid;grid-template-columns:"
        "repeat(auto-fit,minmax(290px,1fr));gap:16px}"
        "section{background:#1b222d;border:1px solid #303744;"
        "border-radius:12px;padding:20px}"
        "h2{color:#7db4ff;font-size:15px;margin:0 0 16px}"
        "pre{white-space:pre-wrap;overflow-wrap:anywhere;"
        "font-size:13px;line-height:1.6;margin:0}"
        "footer{color:#64748b;margin-top:24px;font-size:12px}"
        "</style></head><body>"
        "<header><h1>UTR Enhanced</h1>"
        "<p>Local Router Administration | v0.3 Prototype</p>"
        "</header><main>");

    card(fd, "SYSTEM",
        "cat /etc/version; uptime; uname -m");

    card(fd, "MEMORY",
        "grep -E '^(MemTotal|MemFree|MemAvailable):' /proc/meminfo");

    card(fd, "WIRELESS PRIVACY",
        "iwpriv ath0 get_hide_ssid; iwpriv ath1 get_hide_ssid");

    card(fd, "ETHERNET PERFORMANCE",
        "echo WAN; ethtool -k eth0 | grep generic-receive-offload;"
        "echo LAN; ethtool -k eth1 | grep generic-receive-offload");

    card(fd, "TELEPORT VPN",
        "teleport-client-cli status");

    card(fd, "ENHANCEMENT SERVICE",
        "if kill -0 $(cat /var/run/utr-enhanced.pid) 2>/dev/null;"
        "then echo 'Watchdog running'; else echo 'Watchdog stopped'; fi;"
        "echo; grep '^cron.1.job.1.schedule=' /tmp/system.cfg");

    card(fd, "NETWORK INTERFACES",
        "ip -4 addr show");

    card(fd, "CPU LOAD",
        "cat /proc/loadavg;"
        "cat /sys/devices/system/cpu/cpu0/cpufreq/scaling_cur_freq");

    output(fd,
        "</main><footer>UTR Enhanced | Read-only prototype | "
        "Automatically refreshes every 15 seconds"
        "</footer></body></html>");
}

int main(void) {
    signal(SIGPIPE, SIG_IGN);

    int server = socket(AF_INET, SOCK_STREAM, 0);
    if (server < 0) return 1;

    int opt = 1;
    setsockopt(server, SOL_SOCKET, SO_REUSEADDR, &opt, sizeof(opt));

    struct sockaddr_in addr = {0};
    addr.sin_family = AF_INET;
    addr.sin_port = htons(8080);
    addr.sin_addr.s_addr = inet_addr("127.0.0.1");

    if (bind(server, (struct sockaddr *)&addr, sizeof(addr)) < 0) {
        perror("bind");
        return 1;
    }

    if (listen(server, 8) < 0) return 1;

    printf("UTR Enhanced listening on 127.0.0.1:8080\n");
    fflush(stdout);

    while (1) {
        int client = accept(server, NULL, NULL);
        if (client < 0) continue;

        struct timeval tv = {3, 0};
        setsockopt(client, SOL_SOCKET, SO_RCVTIMEO, &tv, sizeof(tv));
        setsockopt(client, SOL_SOCKET, SO_SNDTIMEO, &tv, sizeof(tv));

        char request[4096] = {0};
        int n = recv(client, request, sizeof(request)-1, 0);

        if (n > 0 && strncmp(request, "GET / HTTP/", 11) == 0)
            dashboard(client);
        else
            output(client,
                "HTTP/1.1 404 Not Found\r\n"
                "Content-Length: 0\r\nConnection: close\r\n\r\n");

        close(client);
    }
}
