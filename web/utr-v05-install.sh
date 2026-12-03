#!/usr/bin/env bash
set -Eeuo pipefail
umask 077
cd "$HOME/utr-enhanced/web"
command -v arm-linux-gnueabihf-gcc >/dev/null
for f in gateway.c gateway-stub.c certs/utr.crt certs/utr.key; do test -s "$f"; done
ssh -o BatchMode=yes utr 'test ! -d /etc/persistent/utr-enhanced/v05 && test "$(id -u)" = 0 && test "$(cat /etc/version)" = BZ.6.6.118'
REL="$PWD/releases/v05-$(date +%Y%m%d-%H%M%S)"
mkdir -p "$REL/original" "$REL/build"
scp -O -r utr:/etc/persistent/utr-enhanced "$REL/original/"
scp -O utr:/tmp/system.cfg "$REL/original/system.cfg"
scp -O utr:/etc/persistent/profile "$REL/original/profile"
cp gateway.c gateway-stub.c "$REL/build/"
cp certs/utr.crt certs/utr.key "$REL/build/"
cd "$REL/build"
openssl rand -hex 24 > admin-password
printf 'admin:%s' "$(cat admin-password)" | base64 -w0 > auth-token
# Auth token is reversible, not a password hash. Protect it like a password.
cat > index.html <<'HTML'
<!doctype html><html lang="en"><head><meta charset="utf-8"><meta name="viewport" content="width=device-width,initial-scale=1"><title>UTR Enhanced</title><style>
:root{color-scheme:dark;--bg:#10151d;--panel:#1a2330;--muted:#a6b6ca;--accent:#83b8ff}*{box-sizing:border-box}body{margin:0;background:var(--bg);color:#eef4fc;font:15px system-ui,sans-serif}header,main{max-width:1200px;margin:auto;padding:20px}header{display:flex;justify-content:space-between;align-items:center;gap:12px;border-bottom:1px solid #354152}h1{margin:0;font-size:26px}h2{font-size:16px;color:var(--accent);margin:0 0 14px}small,p{color:var(--muted)}main{display:grid;grid-template-columns:repeat(auto-fit,minmax(min(100%,320px),1fr));gap:15px}section{background:var(--panel);border:1px solid #354152;border-radius:12px;padding:18px;min-width:0}pre{white-space:pre-wrap;overflow-wrap:anywhere;font:12px/1.6 monospace;margin:0}button{font:inherit;background:#293d58;color:#fff;border:1px solid #557299;border-radius:7px;padding:9px 12px;margin:4px;cursor:pointer}button:disabled{opacity:.5}canvas{width:100%;height:100px;display:block;margin-top:12px}strong.metric{font-size:26px}label{display:flex;justify-content:space-between;align-items:center;margin:12px 0}input{width:22px;height:22px;accent-color:#75adff}.wide{grid-column:1/-1}#notice{white-space:pre-wrap}footer{max-width:1200px;margin:auto;padding:20px;color:var(--muted)}
</style></head><body><header><div><h1>UTR Enhanced</h1><small>Local management · v0.5</small></div><small id="health">Connecting…</small></header><main>
<section><h2>CPU utilization</h2><strong class="metric" id="cpuval">—</strong><canvas id="cpu" width="600" height="120"></canvas><pre id="system"></pre></section>
<section><h2>Memory utilization</h2><strong class="metric" id="memval">—</strong><canvas id="mem" width="600" height="120"></canvas><pre id="memory"></pre></section>
<section><h2>Uplink traffic</h2><strong class="metric" id="netval">—</strong><canvas id="net" width="600" height="120"></canvas><small>RX / TX on active wired or wireless uplink; not necessarily VPN throughput.</small></section>
<section><h2>Wireless visibility</h2><label>Hide 2.4 GHz SSID<input id="hide24" type="checkbox" data-setting="hide24"></label><label>Hide 5 GHz SSID<input id="hide5" type="checkbox" data-setting="hide5"></label><pre id="wireless"></pre></section>
<section><h2>Ethernet performance</h2><label>WAN GRO<input id="gro0" type="checkbox" data-setting="gro0"></label><label>LAN GRO<input id="gro1" type="checkbox" data-setting="gro1"></label><pre id="gro"></pre></section>
<section><h2>Teleport VPN</h2><pre id="vpn"></pre><button data-action="vpn-retry">Retry</button><button data-action="vpn-disconnect">Disconnect</button><small>Disconnect may send traffic outside the tunnel if killswitch is off.</small></section>
<section><h2>Internet / uplink</h2><pre id="uplink"></pre></section><section><h2>Connected wireless stations</h2><pre id="clients"></pre></section>
<section class="wide"><h2>Administration</h2><p>Settings apply immediately. Save writes them to flash. Unsaved changes may be lost on reboot or another configuration save.</p><button data-action="save">Save settings to flash</button><button id="refresh">Refresh now</button><pre id="notice" role="status"></pre></section></main><footer>Stock UniFi firmware · No external services · Graph history is local to this browser session.</footer>
<script>
'use strict';const $=id=>document.getElementById(id);let busy=false,last=null,hist={cpu:[],mem:[],net:[]};let settings=['hide24','hide5','gro0','gro1'];
function chart(id,values,max){let c=$(id),x=c.getContext('2d'),w=c.width,h=c.height;x.clearRect(0,0,w,h);x.strokeStyle='#354152';for(let i=1;i<4;i++){x.beginPath();x.moveTo(0,h*i/4);x.lineTo(w,h*i/4);x.stroke()}let lines=Array.isArray(values[0])?values[0].map((_,i)=>values.map(v=>v[i])):[values];lines.forEach((line,j)=>{x.strokeStyle=['#83b8ff','#65d6a6'][j];x.lineWidth=2;x.beginPath();line.forEach((v,i)=>{let a=i*w/59,b=h-Math.min(h,Math.max(0,v/max*h));i?x.lineTo(a,b):x.moveTo(a,b)});x.stroke()})}
function push(id,v,max){let a=hist[id];a.push(v);if(a.length>60)a.shift();chart(id,a,max||Math.max(1,...a.flat())*1.1)}
function blocks(t){let b={};for(let part of t.split(/^@@ /m).slice(1)){let n=part.indexOf('\n');b[part.slice(0,n)]=part.slice(n+1).trim()}return b}
async function refresh(){if(busy)return;busy=true;document.querySelectorAll('[data-setting],[data-action]').forEach(e=>e.disabled=true);try{let r=await fetch('/status',{cache:'no-store'});if(!r.ok)throw Error('HTTP '+r.status);let b=blocks(await r.text());for(let k of ['system','memory','wireless','gro','uplink','clients'])$(k).textContent=b[k]||'Unavailable';try{let v=JSON.parse(b.vpn);$('vpn').textContent=JSON.stringify({connected:v.connected,connecting:v.connecting,killswitch:v.killswitch_enabled,rx_bytes:v.stats?.rx_bytes,tx_bytes:v.stats?.tx_bytes,last_handshake:v.stats?.last_handshake},null,2)}catch{$('vpn').textContent='Unavailable'}
let cfg=Object.fromEntries((b.settings||'').split('\n').map(l=>l.split('=')));settings.forEach(k=>{$(k).checked=cfg[k]==='1';$(k).disabled=!(k in cfg)});let m=Object.fromEntries((b.memory||'').split('\n').map(l=>[l.split(':')[0],parseInt(l.split(':')[1])]));let pct=100*(1-m.MemAvailable/m.MemTotal);if(Number.isFinite(pct)){$('memval').textContent=pct.toFixed(1)+'%';push('mem',pct,100)}
let c=(b.cpu||'').split(/\s+/).slice(1,9).map(Number),n=(b.net||'').split(/\s+/),now=performance.now()/1000;let sum=c.reduce((a,v)=>a+v,0),idle=c[3]+c[4];if(last&&sum>last.sum){let u=100*(1-(idle-last.idle)/(sum-last.sum));$('cpuval').textContent=u.toFixed(1)+'%';push('cpu',u,100)}if(last&&n.length===3&&n[0]===last.iface&&+n[1]>=last.rx&&+n[2]>=last.tx){let rx=(+n[1]-last.rx)*8/(now-last.time)/1e6,tx=(+n[2]-last.tx)*8/(now-last.time)/1e6;$('netval').textContent=rx.toFixed(2)+' ↓ / '+tx.toFixed(2)+' ↑ Mbps';push('net',[rx,tx])}last={sum,idle,iface:n[0],rx:+n[1],tx:+n[2],time:now};$('health').textContent='Updated '+new Date().toLocaleTimeString()}catch(e){$('health').textContent='Unavailable: '+e.message}finally{busy=false;document.querySelectorAll('[data-action]').forEach(e=>e.disabled=false)}}
async function action(a){if(busy)return;if(a==='vpn-disconnect'&&!confirm('Disconnect Teleport? Traffic may leave the tunnel.'))return;if(a==='save'&&!confirm('Save current settings to flash?'))return;busy=true;document.querySelectorAll('button,input').forEach(e=>e.disabled=true);try{let r=await fetch('/action/'+a,{method:'POST',headers:{'X-UTR-Action':'1'}});$('notice').textContent=(r.ok?'Completed: ':'Failed: ')+a+'\n'+await r.text()}catch(e){$('notice').textContent=e.message}finally{busy=false;document.querySelectorAll('button,input').forEach(e=>e.disabled=false);refresh()}}
document.querySelectorAll('[data-setting]').forEach(e=>e.onchange=()=>action(e.dataset.setting+'-'+(e.checked?'1':'0')));document.querySelectorAll('[data-action]').forEach(e=>e.onclick=()=>action(e.dataset.action));$('refresh').onclick=refresh;refresh();setInterval(refresh,4000);
</script></body></html>
HTML
python3 - <<'PY'
from pathlib import Path
import json
Path('page.h').write_text('static const char page[] =\n'+'\n'.join(json.dumps(x) for x in Path('index.html').read_text().splitlines(keepends=True))+';\n')
PY
cat > backend.c <<'C'
#include <stdio.h>
#include <stdlib.h>
#include <string.h>
#include <unistd.h>
#include <signal.h>
#include <sys/socket.h>
#include <sys/time.h>
#include <sys/wait.h>
#include <netinet/in.h>
#include <arpa/inet.h>
#include "page.h"
static void out(int fd,const char *p,size_t n){while(n){ssize_t r=send(fd,p,n,MSG_NOSIGNAL);if(r<=0)return;p+=r;n-=r;}}
static void txt(int fd,const char*s){out(fd,s,strlen(s));}
static void header(int fd,int ok,const char*type){char b[512];snprintf(b,sizeof b,"HTTP/1.1 %s\r\nContent-Type: %s\r\nCache-Control: no-store\r\nX-Content-Type-Options: nosniff\r\nX-Frame-Options: DENY\r\nConnection: close\r\n\r\n",ok?"200 OK":"400 Bad Request",type);txt(fd,b);}
static int command(int fd,const char*cmd){FILE*f=popen(cmd,"r");if(!f)return 1;char b[1024];size_t n;while((n=fread(b,1,sizeof b,f)))out(fd,b,n);return pclose(f);}
static void serve(int fd){char req[4096]={0};int n=0;while(n<(int)sizeof(req)-1&&!strstr(req,"\r\n\r\n")){int r=recv(fd,req+n,sizeof(req)-1-n,0);if(r<=0)return;n+=r;req[n]=0;}if(!strstr(req,"\r\n\r\n"))return;
if(!strncmp(req,"GET / HTTP/",11)){header(fd,1,"text/html; charset=utf-8");txt(fd,page);return;}
if(!strncmp(req,"GET /status HTTP/",17)){header(fd,1,"text/plain; charset=utf-8");command(fd,"/etc/persistent/utr-enhanced/v05/status.sh");return;}
if(!strncmp(req,"POST /action/",13)&&strstr(req,"\r\nX-UTR-Action: 1\r\n")){const char *actions[]={"hide24-0","hide24-1","hide5-0","hide5-1","gro0-0","gro0-1","gro1-0","gro1-1","vpn-retry","vpn-disconnect","save",0};for(int i=0;actions[i];i++){size_t l=strlen(actions[i]);if(!strncmp(req+13,actions[i],l)&&!strncmp(req+13+l," HTTP/",6)){char cmd[256];snprintf(cmd,sizeof cmd,"/etc/persistent/utr-enhanced/v05/action.sh %s >/tmp/utr-action-result 2>&1",actions[i]);int rc=system(cmd);header(fd,rc==0,"text/plain; charset=utf-8");command(fd,"cat /tmp/utr-action-result");return;}}}header(fd,0,"text/plain");txt(fd,"Unsupported request\n");}
int main(void){signal(SIGPIPE,SIG_IGN);int s=socket(AF_INET,SOCK_STREAM,0),one=1;if(s<0)return 1;setsockopt(s,SOL_SOCKET,SO_REUSEADDR,&one,sizeof one);struct sockaddr_in a={.sin_family=AF_INET,.sin_port=htons(8080),.sin_addr.s_addr=htonl(INADDR_LOOPBACK)};if(bind(s,(void*)&a,sizeof a)||listen(s,8))return 2;while(1){int f=accept(s,0,0);if(f<0)continue;struct timeval t={5,0};setsockopt(f,SOL_SOCKET,SO_RCVTIMEO,&t,sizeof t);setsockopt(f,SOL_SOCKET,SO_SNDTIMEO,&t,sizeof t);serve(f);close(f);}}
C
# Reuse proven TLS gateway, adding a separate credential file, restricted routes,
# per-connection deadline, and device-bound listener. No user shell strings.
python3 - <<'PY'
from pathlib import Path
p=Path('gateway.c').read_text()
p=p.replace('#include "auth.h"','extern int open(const char *,int,...);\nextern unsigned int alarm(unsigned int);\nstatic char expected[256];')
p=p.replace('const char expected[]="Authorization: Basic " ADMIN_AUTH;','unsigned int expected_len=strlen(expected);')
p=p.replace('sizeof(expected)-1','expected_len')
p=p.replace('diff|=(unsigned char)p[i]^\n                      (unsigned char)expected[i];', '''{unsigned char c=p[i],e=expected[i];if(i<13&&c>='A'&&c<='Z')c+=32;if(i<13&&e>='A'&&e<='Z')e+=32;diff|=c^e;}''')
p=p.replace('static void dashboard(void *ssl)', 'static void dashboard(void *ssl,const char *path,int post)')
p=p.replace('static void dashboard(void *ssl,const char *path,int post)',r'''static int action_header(char *req) {
    char *p=strstr(req,"\r\n"); if(!p)return 0; p+=2;
    const char *target="x-utr-action: 1";
    while(*p && *p!='\r') {char *end=strstr(p,"\r\n");if(!end)return 0;
        if(end-p==15){int same=1;for(int i=0;i<15;i++){unsigned char c=p[i];if(c>='A'&&c<='Z')c+=32;if(c!=target[i])same=0;}if(same)return 1;}p=end+2;}
    return 0;
}
static void dashboard(void *ssl,const char *path,int post)''')
a=p.index('    const char req[]='); b=p.index('    unsigned int sent=0;',a)
p=p[:a]+'''    char req[256]; unsigned int pos=0;
    const char *pieces[]={post?"POST ":"GET ",path," HTTP/1.1\\r\\nHost: localhost\\r\\nConnection: close\\r\\n",post?"X-UTR-Action: 1\\r\\nContent-Length: 0\\r\\n":"","\\r\\n",0};
    for(int i=0;pieces[i];i++)for(const char *q=pieces[i];*q;q++)req[pos++]=*q;
    req[pos]=0;
'''+p[b:]
p=p.replace('sizeof(req)-1','pos',2) # only backend forwarding loop
p=p.replace('    signal(13,(void *)1);','''    signal(13,(void *)1);
    const char prefix[]="Authorization: Basic ";
    unsigned int plen=strlen(prefix);
    for(unsigned int i=0;i<plen;i++)expected[i]=prefix[i];
    int af=open("/etc/persistent/utr-enhanced/v05/auth-token",0);
    if(af<0)exit(20);
    int nr=read(af,expected+plen,sizeof(expected)-plen-1);close(af);
    if(nr<40||nr>100)exit(21);
    expected[plen+nr]=0;
''')
p=p.replace('/tmp/utr.crt','/etc/persistent/utr-enhanced/v05/utr.crt').replace('/tmp/utr.key','/etc/persistent/utr-enhanced/v05/utr.key')
p=p.replace('a.port=htons(8444);\n    a.ip=inet_addr("127.0.0.1");','''a.port=htons(8443);
    a.ip=inet_addr("192.168.29.1");
    if(setsockopt(server,1,25,"br-lan",7)<0)exit(22);''')
p=p.replace('        timeouts(fd);\n        void *ssl','        alarm(25);\n        timeouts(fd);\n        void *ssl')
a=p.index('                } else if(strncmp(req,"GET / HTTP/",11)==0)');b=p.index('                } else {',a+20)
p=p[:a]+'''                } else if(strncmp(req,"GET / HTTP/",11)==0) {
                    dashboard(ssl,"/",0);
                } else if(strncmp(req,"GET /status HTTP/",17)==0) {
                    dashboard(ssl,"/status",0);
                } else if(strncmp(req,"POST /action/",13)==0 && action_header(req)) {
                    const char *paths[]={"/action/hide24-0","/action/hide24-1","/action/hide5-0","/action/hide5-1","/action/gro0-0","/action/gro0-1","/action/gro1-0","/action/gro1-1","/action/vpn-retry","/action/vpn-disconnect","/action/save",0};
                    int matched=0;
                    for(int i=0;paths[i];i++){
                        unsigned int len=strlen(paths[i]);
                        if(!strncmp(req+5,paths[i],len)&&!strncmp(req+5+len," HTTP/",6)){dashboard(ssl,paths[i],1);matched=1;break;}
                    }
                    if(!matched)reply(ssl,"HTTP/1.1 400 Bad Request\\r\\nContent-Length: 0\\r\\nConnection: close\\r\\n\\r\\n");
'''+p[b:]
p=p.replace('        close(fd);\n    }\n}', '        close(fd);\n        alarm(0);\n    }\n}')
assert 'ADMIN_AUTH' not in p and 'a.port=htons(8443)' in p and 'alarm(0)' in p
Path('gateway-v05.c').write_text(p)
PY
cat >> gateway-stub.c <<'C'
int open(const char *p,int f,...){return -1;}
unsigned int alarm(unsigned int n){return 0;}
C
CC=arm-linux-gnueabihf-gcc
$CC -static -Os -s -mcpu=cortex-a7 -o utr-web backend.c
$CC -shared -nostdlib -fPIC -fno-builtin -mcpu=cortex-a7 -mfloat-abi=softfp -Wl,-soname,libc.so -o gateway-stub.so gateway-stub.c
$CC -Os -s -mcpu=cortex-a7 -mfloat-abi=softfp -fno-stack-protector -fno-builtin -fno-pie -no-pie -nostdlib -Wl,-e,_start -Wl,--dynamic-linker=/lib/ld-musl-arm.so.1 -o utr-gateway-lan gateway-v05.c gateway-stub.so
gzip -9 -c utr-web > utr-web.gz
cat > status.sh <<'SH'
#!/bin/sh
PATH=/usr/sbin:/usr/bin:/sbin:/bin
B=/etc/persistent/utr-enhanced/v05
printf '@@ system\n'; cat /etc/version; uptime; uname -m
printf '@@ memory\n'; grep -E '^(MemTotal|MemAvailable|MemFree):' /proc/meminfo
printf '@@ cpu\n'; head -1 /proc/stat
printf '@@ net\n'; I=$(ip route show table main | awk '/^default/ {for(i=1;i<NF;i++)if($i=="dev"){print $(i+1);exit}}'); case "$I" in eth0|ath4|ath5|usb0) printf '%s %s %s\n' "$I" "$(cat /sys/class/net/$I/statistics/rx_bytes)" "$(cat /sys/class/net/$I/statistics/tx_bytes)";; *) echo unavailable;; esac
printf '@@ settings\n'; cat "$B/settings"
printf '@@ wireless\n'; iwpriv ath0 get_hide_ssid; iwpriv ath1 get_hide_ssid
printf '@@ gro\n'; for i in eth0 eth1; do echo "$i"; ethtool -k "$i" | grep generic-receive-offload; done
printf '@@ vpn\n'; teleport-client-cli status
printf '@@ uplink\n'; ip route show table main | grep '^default'; for i in ath4 ath5; do iwconfig "$i" 2>/dev/null | grep -E 'Access Point:|Bit Rate=|Link Quality=' | sed 's/Encryption key:.*//'; done
printf '@@ clients\n'; for i in ath0 ath1; do echo "$i"; wlanconfig "$i" list sta; done
SH
cat > apply.sh <<'SH'
#!/bin/sh
PATH=/usr/sbin:/usr/bin:/sbin:/bin
B=/etc/persistent/utr-enhanced/v05
get(){ sed -n "s/^$1=//p" "$B/settings" | head -1; }
for item in 'ath0 hide24' 'ath1 hide5'; do set -- $item; v=$(get "$2"); case "$v" in 0|1) iwpriv "$1" get_hide_ssid 2>/dev/null | grep -q "get_hide_ssid:$v" || iwpriv "$1" hide_ssid "$v" >/dev/null 2>&1;; esac; done
for item in 'eth0 gro0' 'eth1 gro1'; do set -- $item; v=$(get "$2"); case "$v" in 0) s=off;; 1) s=on;; *) continue;; esac; ethtool -k "$1" | grep -q "generic-receive-offload: $s" || ethtool -K "$1" gro "$s" >/dev/null 2>&1; done
SH
cat > action.sh <<'SH'
#!/bin/sh
set -e
PATH=/usr/sbin:/usr/bin:/sbin:/bin
B=/etc/persistent/utr-enhanced/v05
case "$1" in
 hide24-[01]|hide5-[01]|gro0-[01]|gro1-[01]) k=${1%-*}; v=${1##*-}; sed "s/^$k=.*/$k=$v/" "$B/settings" > "$B/settings.new"; mv "$B/settings.new" "$B/settings"; "$B/apply.sh"; echo "$k=$v (desired state; check dashboard for actual driver state)";;
 vpn-retry) teleport-client-cli retry;;
 vpn-disconnect) teleport-client-cli disconnect;;
 save) tar -czf /tmp/utr-v05-save-size.tgz -C /etc persistent; n=$(wc -c < /tmp/utr-v05-save-size.tgz); c=$(wc -c < /tmp/system.cfg); [ $((n+c)) -le 300000 ] || { echo 'Archive exceeds conservative size limit'; exit 1; }; cfgmtd -f /tmp/system.cfg -w -p /etc/;;
 *) exit 1;;
esac
SH
cat > settings <<'SH'
hide24=1
hide5=1
gro0=1
gro1=1
SH
cat > service.sh <<'SH'
#!/bin/sh
PATH=/usr/sbin:/usr/bin:/sbin:/bin
B=/etc/persistent/utr-enhanced/v05
P=/var/run/utr-enhanced.pid
if [ -f "$P" ] && kill -0 "$(cat "$P")" 2>/dev/null; then exit 0; fi
echo $$ > "$P"
trap 'rm -f "$P"; exit 0' TERM INT
while true; do
 "$B/apply.sh"
 # UTR_RC3_BOOT_BEGIN
 # Drop WAN SSH, 8080 and 8443 before the admin UI listens.
 # Native Dropbear is already started by firmware init. Minute cron starts this loop later.
 if [ ! -s /tmp/utr93-boot-order ]; then
  _sshd=no
  if command -v netstat >/dev/null 2>&1 && netstat -lnt 2>/dev/null | grep -Eq ':22[[:space:]]'; then _sshd=yes; fi
  _up=$(cut -d. -f1 /proc/uptime 2>/dev/null || echo unknown)
  printf 'before-guard ssh22=%s uptime=%s\n' "$_sshd" "$_up" > /tmp/utr93-boot-order
 fi
 if [ -f "$B/health09.sh" ] && grep -q UTR_RC3_GUARD_BEGIN "$B/health09.sh"; then
  if ! /bin/sh "$B/health09.sh" --guard-only >/tmp/utr93-boot.log 2>&1; then
   killall utr-web utr-gateway-lan 2>/dev/null || true
   sleep 5
   continue
  fi
 fi
 # UTR_RC3_BOOT_END
 # Listener is additionally bound to br-lan; if firewall setup fails, stop it.
 if (iptables -N UTR_V05 2>/dev/null || iptables -L UTR_V05 -n >/dev/null) &&
    (iptables -C UTR_V05 -i br-lan -s 192.168.29.0/24 -j ACCEPT 2>/dev/null || iptables -I UTR_V05 1 -i br-lan -s 192.168.29.0/24 -j ACCEPT) &&
    (iptables -C UTR_V05 -j DROP 2>/dev/null || iptables -A UTR_V05 -j DROP) &&
    (iptables -C INPUT -p tcp --dport 8443 -j UTR_V05 2>/dev/null || iptables -I INPUT 1 -p tcp --dport 8443 -j UTR_V05); then
   if ! pidof utr-web >/dev/null; then gzip -dc "$B/utr-web.gz" > /tmp/utr-web.new && chmod 700 /tmp/utr-web.new && mv /tmp/utr-web.new /tmp/utr-web && /tmp/utr-web >/tmp/utr-web.log 2>&1 </dev/null & fi
   if ! pidof utr-gateway-lan >/dev/null; then "$B/utr-gateway-lan" >/tmp/utr-gateway-lan.log 2>&1 </dev/null & fi
 else killall utr-gateway-lan 2>/dev/null; fi
 sleep 5
done
SH
# Rollback is retained on laptop; it restores the previous files, not a stale entire router config.
cat > "$REL/rollback.sh" <<'SH'
#!/usr/bin/env bash
set -euo pipefail
cd "$(dirname "$0")"
ssh utr 'P=/var/run/utr-enhanced.pid; [ ! -f "$P" ] || kill "$(cat "$P")" 2>/dev/null || true; sleep 6; killall utr-web utr-gateway-lan 2>/dev/null || true; rm -rf /etc/persistent/utr-enhanced/v05; rm -f "$P"'
scp -O -r original/utr-enhanced utr:/etc/persistent/
ssh utr 'chmod 755 /etc/persistent/utr-enhanced/service.sh; nohup /etc/persistent/utr-enhanced/service.sh >/tmp/utr-enhanced.log 2>&1 </dev/null &'
ssh utr 'cfgmtd -f /tmp/system.cfg -w -p /etc/'
echo 'Previous watchdog and loopback dashboard restored. Use SSH tunnel to port 8080.'
SH
chmod 700 "$REL/rollback.sh"
for f in status.sh apply.sh action.sh service.sh; do sh -n "$f"; done
# Stage files first; only replace the live service after verifying size and syntax.
ssh utr 'mkdir -p /etc/persistent/utr-enhanced/v05; chmod 700 /etc/persistent/utr-enhanced/v05'
scp -O utr-web.gz utr-gateway-lan utr.crt utr.key auth-token settings status.sh apply.sh action.sh service.sh utr:/etc/persistent/utr-enhanced/v05/
ssh utr 'B=/etc/persistent/utr-enhanced/v05; chmod 700 "$B" "$B"/*.sh "$B/utr-gateway-lan"; chmod 600 "$B/utr.key" "$B/auth-token"; gzip -t "$B/utr-web.gz"'
# Stop old watchdog and listeners before changing runtime files. Restore previous
# persistent version automatically if any subsequent test fails.
rollback_on_error(){ rc=$?; trap - ERR; echo "Installation failed (exit $rc). Restoring previous version." >&2; "$REL/rollback.sh" || echo "Rollback needs manual attention: $REL/rollback.sh" >&2; exit "$rc"; }
trap rollback_on_error ERR
ssh utr '
set -e
B=/etc/persistent/utr-enhanced
P=/var/run/utr-enhanced.pid
if [ -f "$P" ]; then kill "$(cat "$P")" 2>/dev/null || true; fi
sleep 6
killall utr-web utr-gateway-lan utr-gateway https-test 2>/dev/null || true
rm -f "$P"
# Remove duplicate compressed v0.3 executable from persistent RAM only.
# Its verified source copy is retained on the laptop.
rm -f "$B/utr-web.gz"
cp "$B/v05/service.sh" "$B/service.sh"
chmod 755 "$B/service.sh"
tar -czf /tmp/utr-v05-size.tgz -C /etc persistent
n=$(wc -c < /tmp/utr-v05-size.tgz); c=$(wc -c < /tmp/system.cfg)
echo "Estimated archive + config: $((n+c)) bytes"
[ $((n+c)) -le 300000 ]
nohup "$B/service.sh" >/tmp/utr-enhanced.log 2>&1 </dev/null &
'
sleep 8
ssh utr 'netstat -lnt | grep "192.168.29.1:8443"; netstat -lnt | grep "127.0.0.1:8080"; iptables -L UTR_V05 -n -v'
URL=https://192.168.29.1:8443
CURL=(curl --silent --show-error --max-time 30 --cacert utr.crt)
# Store curl credentials in a protected file, not in command-line arguments.
printf 'user = "admin:%s"\n' "$(cat admin-password)" > curl-auth.conf
check(){ local expected=$1; shift; local code; code=$("${CURL[@]}" -o response.txt -w '%{http_code}' "$@"); echo "HTTP $code (expected $expected)"; test "$code" = "$expected"; }
check 401 "$URL/"
check 401 -u admin:incorrect "$URL/"
check 200 -K curl-auth.conf "$URL/"
grep -q 'UTR Enhanced' response.txt
check 200 -K curl-auth.conf "$URL/status"
grep -q '^@@ settings' response.txt
grep -q '^@@ vpn' response.txt
check 404 -K curl-auth.conf -X POST "$URL/action/gro1-1" || { echo 'Unexpected response to missing action header'; false; }
check 200 -K curl-auth.conf -X POST -H 'x-utr-action: 1' "$URL/action/gro1-1"
check 400 -K curl-auth.conf -X POST -H 'X-UTR-Action: 1' "$URL/action/not-allowed"
# Test watchdog recovery without changing the wireless connection.
ssh utr 'killall utr-web utr-gateway-lan; sleep 8; pidof utr-web; pidof utr-gateway-lan'
check 200 -K curl-auth.conf "$URL/status"
echo '=== COMMIT TO FLASH ==='
ssh utr 'cfgmtd -f /tmp/system.cfg -w -p /etc/'
ssh utr '
set -e
V=/tmp/utr-v05-verify
mkdir -p "$V"
cfgmtd -r -f "$V/system.cfg" -p "$V/"
for f in service.sh v05/utr-web.gz v05/utr-gateway-lan v05/auth-token v05/utr.key v05/utr.crt v05/settings v05/status.sh v05/apply.sh v05/action.sh v05/service.sh; do
 a=$(sha256sum "/etc/persistent/utr-enhanced/$f" | cut -d" " -f1)
 b=$(sha256sum "$V/persistent/utr-enhanced/$f" | cut -d" " -f1)
 [ "$a" = "$b" ] || exit 1
 echo "Verified $f"
done
rm -rf "$V"
'
trap - ERR
# Replace local active password only after successful commit.
cp admin-password "$HOME/utr-enhanced/web/certs/admin-password"
chmod 600 "$HOME/utr-enhanced/web/certs/admin-password"
rm -f curl-auth.conf response.txt
printf '\n=== UTR ENHANCED v0.5 INSTALLED ===\nURL: %s\nUsername: admin\nPassword file: %s\nRollback: %s\n' "$URL" "$HOME/utr-enhanced/web/certs/admin-password" "$REL/rollback.sh"
echo 'Reboot persistence and WAN-side rejection still require independent verification.'
