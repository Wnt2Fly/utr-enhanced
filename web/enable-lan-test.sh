#!/bin/bash
set -euo pipefail

cd ~/utr-enhanced/web

echo "=== BUILD LAN HTTPS GATEWAY ==="

sed \
    -e 's/a.port=htons(8444)/a.port=htons(8443)/' \
    -e 's/a.ip=inet_addr("127.0.0.1")/a.ip=inet_addr("192.168.29.1")/2' \
    gateway.c > gateway-lan.c

# Replace only the HTTPS listener address.
python3 - <<'PY'
from pathlib import Path

p = Path("gateway.c").read_text()

old = '''a.port=htons(8444);
    a.ip=inet_addr("127.0.0.1");'''

new = '''a.port=htons(8443);
    a.ip=inet_addr("192.168.29.1");'''

assert old in p
Path("gateway-lan.c").write_text(p.replace(old, new))
PY

arm-linux-gnueabihf-gcc \
    -Os -s -mcpu=cortex-a7 \
    -mfloat-abi=softfp \
    -fno-stack-protector -fno-builtin \
    -fno-pie -no-pie -nostdlib \
    -Wl,-e,_start \
    -Wl,--dynamic-linker=/lib/ld-musl-arm.so.1 \
    -o utr-gateway-lan gateway-lan.c gateway-stub.so

echo "=== UPLOAD ==="
scp -O utr-gateway-lan utr:/tmp/utr-gateway-lan

echo "=== INSTALL TEMPORARY FIREWALL ==="

ssh utr '
set -e

iptables -N UTR_WEB 2>/dev/null || true

iptables -C UTR_WEB -i br-lan \
    -s 192.168.29.0/24 -j ACCEPT 2>/dev/null ||
iptables -I UTR_WEB 1 -i br-lan \
    -s 192.168.29.0/24 -j ACCEPT

iptables -C UTR_WEB -j DROP 2>/dev/null ||
iptables -A UTR_WEB -j DROP

iptables -C INPUT -p tcp --dport 8443 \
    -j UTR_WEB 2>/dev/null ||
iptables -I INPUT 1 -p tcp --dport 8443 -j UTR_WEB

echo "=== VERIFY FIREWALL ==="
iptables -L INPUT -n --line-numbers
iptables -L UTR_WEB -n -v

echo "=== START LAN GATEWAY ==="
killall https-test 2>/dev/null || true
killall utr-gateway-lan 2>/dev/null || true

chmod 700 /tmp/utr-gateway-lan
nohup /tmp/utr-gateway-lan \
    >/tmp/utr-gateway-lan.log 2>&1 </dev/null &
'

sleep 2

echo "=== VERIFY LISTENER ==="
ssh utr 'netstat -lnt | grep "192.168.29.1:8443"'

echo "=== VERIFY DIRECT HTTPS ==="

STATUS=$(curl --silent --show-error \
    --max-time 15 \
    --cacert certs/utr.crt \
    -o /dev/null -w '%{http_code}' \
    https://192.168.29.1:8443/)

echo "Unauthenticated access: HTTP $STATUS"
test "$STATUS" = 401

STATUS=$(curl --silent --show-error \
    --max-time 25 \
    --cacert certs/utr.crt \
    -u "admin:$(cat certs/admin-password)" \
    -o /dev/null -w '%{http_code}' \
    https://192.168.29.1:8443/)

echo "Authenticated access: HTTP $STATUS"
test "$STATUS" = 200

echo "=== LOGIN DETAILS ==="
echo "URL: https://192.168.29.1:8443"
echo "Username: admin"
echo "Password:"
cat certs/admin-password

echo "=== COMPLETE ==="
