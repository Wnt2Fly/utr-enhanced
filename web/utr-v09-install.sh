#!/usr/bin/env bash
set -Eeuo pipefail
umask 077
cd "$HOME/utr-enhanced/web"
REL="$PWD/releases/v09-$(date +%Y%m%d-%H%M%S)"
mkdir -p "$REL/original" "$REL/build"
SOCK="$REL/ssh.sock"
# One authenticated connection for all installation operations.
ssh -M -S "$SOCK" -f -N -o ControlPersist=600 utr
trap 'ssh -S "$SOCK" -O exit utr >/dev/null 2>&1 || true' EXIT
r(){ ssh -S "$SOCK" utr "$@"; }
s(){ scp -O -o ControlPath="$SOCK" "$@"; }
r 'test "$(id -u)" = 0 && test -s /etc/persistent/utr-enhanced/v05/utr-web.gz'
s utr:/etc/persistent/utr-enhanced/v05/utr-web.gz "$REL/original/"
s utr:/etc/persistent/utr-enhanced/v05/status.sh "$REL/original/"
s utr:/etc/persistent/utr-enhanced/service.sh "$REL/original/"
s utr:/etc/persistent/utr-enhanced/v05/apply.sh "$REL/original/"
cd "$REL/build"
if grep -q "@@ interfaces" ../original/status.sh; then echo "v0.9 already installed; stopping"; exit 1; fi
cat > index.html <<'HTML'
<!doctype html><html lang="en"><meta charset="utf-8"><meta name="viewport" content="width=device-width,initial-scale=1"><title>UTR Enhanced v0.9</title><style>
:root{color-scheme:dark;--bg:#10151d;--panel:#1a2330;--line:#354152;--muted:#a6b6ca;--blue:#83b8ff;--green:#65d6a6}*{box-sizing:border-box}body{margin:0;background:var(--bg);color:#eef4fc;font:14px system-ui,sans-serif}aside{position:fixed;width:210px;inset:0 auto 0 0;padding:25px 16px;background:var(--panel);border-right:1px solid var(--line)}h1{font-size:20px;margin:0}small,.muted{color:var(--muted)}nav{display:grid;gap:8px;margin-top:28px}button{font:inherit;color:inherit;background:#293d58;border:1px solid #557299;border-radius:7px;padding:10px;cursor:pointer}nav button{text-align:left;background:transparent;border:0}nav button.active{background:#293d58;color:var(--blue)}main{margin-left:210px;padding:24px;max-width:1450px}header{display:flex;justify-content:space-between;align-items:center;margin-bottom:24px}h2{font-size:22px;margin:0}h3{font-size:15px;color:var(--blue);margin:0 0 14px}.grid{display:grid;grid-template-columns:repeat(auto-fit,minmax(min(100%,290px),1fr));gap:15px}section{background:var(--panel);border:1px solid var(--line);padding:20px;border-radius:12px;min-width:0}.metric{font-size:28px;font-weight:700}canvas{width:100%;height:135px;display:block;margin:12px 0}label{display:flex;justify-content:space-between;align-items:center;padding:12px 0;border-bottom:1px solid var(--line)}input{width:22px;height:22px;accent-color:var(--blue)}table{width:100%;border-collapse:collapse;text-align:left}td,th{padding:10px 8px;border-bottom:1px solid var(--line);white-space:nowrap}th{color:var(--muted);font-weight:500}.scroll{overflow:auto}.wide{grid-column:1/-1}.kv{display:grid;grid-template-columns:1fr 1fr;gap:12px;margin:12px 0}.kv span:nth-child(odd){color:var(--muted)}pre{white-space:pre-wrap;overflow-wrap:anywhere;font:12px/1.5 monospace}button:disabled,input:disabled{opacity:.5}.good{color:var(--green)}.bad{color:#fbbf24}#notice{white-space:pre-wrap;margin:15px 0;color:var(--blue)}[hidden]{display:none!important}@media(max-width:720px){aside{position:static;width:auto;padding:15px}nav{display:flex;overflow:auto;margin-top:12px}nav button{white-space:nowrap}main{margin:0;padding:14px}header{gap:10px}h2{font-size:19px}}
</style><aside><h1>UTR Enhanced</h1><small>Local administration · v0.9</small><nav id="nav"></nav><p id="sidevpn" class="muted">VPN status pending</p></aside><main><header><h2 id="heading">Overview</h2><small id="health">Connecting…</small></header><div id="notice" role="status"></div>
<div class="grid" data-page="Overview"><section><h3>CPU utilization</h3><div class="metric" id="cpuval">—</div><canvas id="cpu" width="600" height="160"></canvas><small id="cpusummary"></small></section><section><h3>Memory utilization</h3><div class="metric" id="memval">—</div><canvas id="mem" width="600" height="160"></canvas><small id="memsummary"></small></section><section><h3>Uplink throughput</h3><div class="metric" id="netval">—</div><canvas id="net" width="600" height="160"></canvas><small>Blue: receive · Green: transmit · Mbps</small></section><section><h3>Router</h3><div class="kv" id="syskv"></div></section><section><h3>Internet</h3><div class="kv" id="overviewuplink"></div></section><section><h3>Teleport</h3><div class="kv" id="overviewvpn"></div></section></div>
<div class="grid" data-page="Wireless" hidden><section><h3>Network visibility</h3><label>Hide 2.4 GHz<input id="hide24" type="checkbox" data-setting="hide24"></label><label>Hide 5 GHz<input id="hide5" type="checkbox" data-setting="hide5"></label><div class="kv" id="radiokv"></div><small>Changes can interrupt wireless clients. Save under System to retain settings.</small></section><section class="wide"><h3>Connected wireless stations</h3><div class="scroll"><table><thead><tr><th>Band</th><th>MAC</th><th>IP address</th><th>Channel</th><th>TX rate</th><th>RX rate</th><th>Signal</th></tr></thead><tbody id="clients"></tbody></table></div><details><summary>Driver diagnostics</summary><pre id="rawclients"></pre></details></section></div>
<div class="grid" data-page="Internet" hidden><section><h3>Active uplink</h3><div class="kv" id="uplinkkv"></div><details><summary>Driver details</summary><pre id="rawuplink"></pre></details></section><section><h3>WAN/LAN performance</h3><label>WAN GRO<input id="gro0" type="checkbox" data-setting="gro0"></label><label>LAN GRO<input id="gro1" type="checkbox" data-setting="gro1"></label><pre id="gro"></pre></section></div>
<div class="grid" data-page="Teleport" hidden><section><h3>Tunnel status</h3><div class="metric" id="vpnstate">—</div><div class="kv" id="vpnkv"></div><button data-action="vpn-retry">Retry connection</button> <button data-action="vpn-disconnect">Disconnect</button><p class="muted">Disconnect may send traffic outside the tunnel if killswitch is off.</p></section></div>
<div class="grid" data-page="System" hidden><section><h3>Configuration</h3><p class="muted">Settings apply immediately. Save writes them to flash. Unsaved settings may be lost on reboot.</p><button data-action="save">Save settings to flash</button> <button id="refresh">Refresh now</button></section><section><h3>System details</h3><pre id="system"></pre><pre id="memory"></pre><p class="muted">Stock firmware. No external services.</p></section></div><div class="grid" data-page="Diagnostics" hidden><section><h3>Connection health</h3><pre id="diagnostics">Waiting for sample</pre><small>Router-originated probes every 60 seconds; not proof of client VPN routing.</small></section><section><h3>Recovery policy</h3><pre id="healthmode"></pre><p class="muted">Monitor-only by default. Native UniFi remains responsible for uplink selection and captive portals.</p></section><section class="wide"><h3>Boot milestones</h3><pre id="boot"></pre><small>Kernel timestamps; first observed association is not necessarily AP readiness.</small></section></div><div class="grid" data-page="Performance" hidden><section class="wide"><h3>Interface accounting since interface creation</h3><div class="scroll"><table><thead><tr><th>Interface</th><th>Received</th><th>Sent</th><th>RX errors</th><th>TX errors</th><th>RX drops</th><th>TX drops</th></tr></thead><tbody id="ifstats"></tbody></table></div><small>Totals may overlap across interfaces; not billable usage or per-device accounting.</small></section><section><h3>Kernel resources</h3><pre id="resources"></pre></section><section><h3>Radio information</h3><pre id="radioinfo"></pre></section></div></main>
<script>
'use strict';const $=id=>document.getElementById(id);let busy=false,last=null,hist={cpu:[],mem:[],net:[]};const settings=['hide24','hide5','gro0','gro1'];for(const p of ['Overview','Wireless','Internet','Teleport','Diagnostics','Performance','System']){let b=document.createElement('button');b.textContent=p;b.onclick=()=>{document.querySelectorAll('[data-page]').forEach(x=>x.hidden=x.dataset.page!==p);document.querySelectorAll('nav button').forEach(x=>x.classList.toggle('active',x===b));$('heading').textContent=p};$('nav').append(b)}$('nav').firstChild.click();
function kv(id,rows){let e=$(id);e.replaceChildren();for(const [a,b] of rows){for(const t of [a,b]){let s=document.createElement('span');s.textContent=t??'—';e.append(s)}}}function bytes(n){if(!Number.isFinite(+n))return '—';let i=0,v=+n;while(v>=1024&&i<3){v/=1024;i++}return v.toFixed(i?1:0)+' '+['B','KiB','MiB','GiB'][i]}
function chart(id,values,max){let c=$(id),x=c.getContext('2d'),w=c.width,h=c.height,L=48,B=22,T=9;x.clearRect(0,0,w,h);x.font='13px system-ui';x.fillStyle='#a6b6ca';x.strokeStyle='#354152';for(let i=0;i<=4;i++){let y=T+(h-B-T)*i/4;x.beginPath();x.moveTo(L,y);x.lineTo(w-5,y);x.stroke();x.fillText((max*(1-i/4)).toFixed(max<10?1:0),2,y+4)}x.fillText('4 min ago',L,h-2);x.fillText('now',w-35,h-2);let lines=Array.isArray(values[0])?values[0].map((_,i)=>values.map(v=>v[i])):[values];lines.forEach((line,j)=>{x.strokeStyle=['#83b8ff','#65d6a6'][j];x.lineWidth=2;x.beginPath();line.forEach((v,i)=>{let a=L+(59-line.length+1+i)*(w-L-5)/59,b=T+(h-B-T)*(1-Math.max(0,Math.min(1,v/max)));i?x.lineTo(a,b):x.moveTo(a,b)});x.stroke()})}function push(id,v,max){let a=hist[id];a.push(v);if(a.length>60)a.shift();chart(id,a,max||Math.max(1,...a.flat())*1.1)}function avg(a){return a.length?(a.reduce((x,y)=>x+y,0)/a.length).toFixed(1):'—'}
function blocks(t){let b={};for(let part of t.split(/^@@ /m).slice(1)){let n=part.indexOf('\n');b[part.slice(0,n)]=part.slice(n+1).trim()}return b}function stations(raw,arp){let band='—',rows=[];for(let l of raw.split('\n')){if(l==='ath0'||l==='ath1'){band=l==='ath0'?'2.4 GHz':'5 GHz';continue}let a=l.trim().split(/\s+/);if(!/^([0-9a-f]{2}:){5}[0-9a-f]{2}$/i.test(a[0]))continue;rows.push([band,a[0],arp[a[0].toLowerCase()]||'—',a[2],a[3],a[4],a[5]+' dBm'])}let e=$('clients');e.replaceChildren();if(!rows.length)rows=[['No stations reported','—','—','—','—','—','—']];for(let r of rows){let tr=document.createElement('tr');for(let v of r){let td=document.createElement('td');td.textContent=v??'—';tr.append(td)}e.append(tr)}}
async function refresh(){if(busy)return;busy=true;try{let r=await fetch('/status',{cache:'no-store'});if(!r.ok)throw Error('HTTP '+r.status);let b=blocks(await r.text());for(const k of ['system','memory','gro'])$(k).textContent=b[k]||'Unavailable';$('rawclients').textContent=b.clients||'';$('rawuplink').textContent=b.uplink||'';let cfg=Object.fromEntries((b.settings||'').split('\n').map(l=>l.split('=')));for(let k of settings){$(k).checked=cfg[k]==='1';$(k).disabled=!(k in cfg)}let m=Object.fromEntries((b.memory||'').split('\n').map(l=>[l.split(':')[0],parseInt(l.split(':')[1])]));let pct=100*(1-m.MemAvailable/m.MemTotal);if(Number.isFinite(pct)){$('memval').textContent=pct.toFixed(1)+'%';$('memsummary').textContent=bytes(m.MemAvailable*1024)+' available / '+bytes(m.MemTotal*1024);push('mem',pct,100)}let c=(b.cpu||'').split(/\s+/).slice(1,9).map(Number),n=(b.net||'').split(/\s+/),now=performance.now()/1000,sum=c.reduce((a,v)=>a+v,0),idle=c[3]+c[4];if(last&&sum>last.sum){let u=100*(1-(idle-last.idle)/(sum-last.sum));$('cpuval').textContent=u.toFixed(1)+'%';push('cpu',u,100);$('cpusummary').textContent='Average '+avg(hist.cpu)+'% · Peak '+Math.max(...hist.cpu).toFixed(1)+'%'}if(last&&n.length===3&&n[0]===last.iface&&+n[1]>=last.rx&&+n[2]>=last.tx){let rx=(+n[1]-last.rx)*8/(now-last.time)/1e6,tx=(+n[2]-last.tx)*8/(now-last.time)/1e6;$('netval').textContent=rx.toFixed(2)+' ↓ / '+tx.toFixed(2)+' ↑';push('net',[rx,tx])}last={sum,idle,iface:n[0],rx:+n[1],tx:+n[2],time:now};let sys=(b.system||'').split('\n');kv('syskv',[['Firmware',sys[0]],['Uptime',sys[1]],['Architecture',sys[2]]]);let u=b.uplink||'',route=u.split('\n')[0],iface=route.match(/dev (\S+)/)?.[1],gw=route.match(/via (\S+)/)?.[1],src=route.match(/src (\S+)/)?.[1];let lines=u.split('\n'),signal=lines.filter(l=>l.includes('Signal level=')).at(-1)?.match(/Signal level=(-?\d+)/)?.[1];let ur=[['Interface',iface],['Gateway',gw],['Address',src]];if(iface==='ath5'&&signal)ur.push(['5 GHz signal',signal+' dBm']);kv('uplinkkv',ur);kv('overviewuplink',ur);let v={};try{v=JSON.parse(b.vpn)}catch{}let state=v.connected?'Connected':v.connecting?'Connecting':v.success?'Disconnected':'Unavailable';$('vpnstate').textContent=state;$('vpnstate').className='metric '+(v.connected?'good':'bad');$('sidevpn').textContent='Teleport: '+state;let age=v.stats?.last_handshake?Math.max(0,Math.round(Date.now()/1000-v.stats.last_handshake))+' s ago':'—';let vr=[['Status',state],['Killswitch',v.killswitch_enabled===true?'On':v.killswitch_enabled===false?'Off':'—'],['Received',bytes(v.stats?.rx_bytes)],['Sent',bytes(v.stats?.tx_bytes)],['Handshake',age]];kv('vpnkv',vr);kv('overviewvpn',vr);kv('radiokv',[['2.4 GHz actual',b.wireless?.match(/ath0\s+get_hide_ssid:([01])/)?.[1]==='1'?'Hidden':b.wireless?.match(/ath0\s+get_hide_ssid:0/)?'Visible':'—'],['5 GHz actual',b.wireless?.match(/ath1\s+get_hide_ssid:([01])/)?.[1]==='1'?'Hidden':b.wireless?.match(/ath1\s+get_hide_ssid:0/)?'Visible':'—']]);let arp={};for(let l of (b.arp||'').split('\n')){let a=l.trim().split(/\s+/);if(a[5]==='br-lan'&&a[2]==='0x2')arp[a[3].toLowerCase()]=a[0]}stations(b.clients||'',arp);for(const k of ['diagnostics','healthmode','boot','resources','radioinfo'])$(k).textContent=b[k]||'Unavailable';let it=$('ifstats');it.replaceChildren();for(let l of (b.interfaces||'').split('\n')){let a=l.trim().split(/\s+/);if(a.length!==7)continue;let tr=document.createElement('tr');for(let v of [a[0],bytes(a[1]),bytes(a[2]),...a.slice(3)]){let td=document.createElement('td');td.textContent=v;tr.append(td)}it.append(tr)}$('health').textContent='Updated ' +new Date().toLocaleTimeString()}catch(e){$('health').textContent='Unavailable: '+e.message}finally{busy=false}}
async function action(a){if(busy)return;if(a==='vpn-disconnect'&&!confirm('Disconnect Teleport? Traffic may leave the tunnel.'))return;if(a==='save'&&!confirm('Save settings to flash?'))return;busy=true;document.querySelectorAll('button,input').forEach(e=>e.disabled=true);try{let r=await fetch('/action/'+a,{method:'POST',headers:{'X-UTR-Action':'1'}});$('notice').textContent=(r.ok?'Completed: ':'Failed: ')+a+' · '+await r.text()}catch(e){$('notice').textContent=e.message}finally{busy=false;document.querySelectorAll('button,input').forEach(e=>e.disabled=false);refresh()}}for(let e of document.querySelectorAll('[data-setting]'))e.onchange=()=>action(e.dataset.setting+'-'+(e.checked?'1':'0'));for(let e of document.querySelectorAll('[data-action]'))e.onclick=()=>action(e.dataset.action);$('refresh').onclick=refresh;refresh();setInterval(refresh,4000);
</script></html>
HTML
python3 - <<'PY2'
from pathlib import Path
import json
Path('page.h').write_text('static const char page[] =\n'+'\n'.join(json.dumps(x,ensure_ascii=True) for x in Path('index.html').read_text().splitlines(keepends=True))+';\n')
PY2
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
arm-linux-gnueabihf-gcc -static -Os -s -mcpu=cortex-a7 -o utr-web backend.c
gzip -9 -c utr-web > utr-web.gz
cp ../original/status.sh status.sh
cat >> status.sh <<'SH'
printf '@@ diagnostics\n'; cat /tmp/utr09-health 2>/dev/null || echo 'Awaiting first health sample'
printf '@@ interfaces\n'
for i in eth0 eth1 ath0 ath1 ath4 ath5 usb0 wg0; do
 [ -d /sys/class/net/$i ] || continue
 printf '%s' "$i"
 for k in rx_bytes tx_bytes rx_errors tx_errors rx_dropped tx_dropped; do printf ' %s' "$(cat /sys/class/net/$i/statistics/$k 2>/dev/null)"; done
 printf '\n'
done
printf '@@ radioinfo\n'
for i in ath0 ath1 ath4 ath5; do
 echo "$i"
 iwconfig "$i" 2>/dev/null | awk '/ESSID:/{if(match($0,/ESSID:"[^"]*"/)) print substr($0,RSTART,RLENGTH)} /Frequency:|Link Quality=/{if($0 !~ /Encryption key/) print}'
done
printf '@@ boot\n'; dmesg | grep -E 'wg0: assigned|station associated at aid|wifi[01]: assigned ifindex' | head -12
printf '@@ resources\n'; echo 'Load averages:'; cat /proc/loadavg; echo 'Network backlog:'; cat /proc/sys/net/core/netdev_max_backlog; echo 'Connection tracking entries:'; cat /proc/sys/net/netfilter/nf_conntrack_count 2>/dev/null
printf '@@ healthmode\n'; cat /tmp/utr09-mode 2>/dev/null || echo 'Monitor only'
SH
sh -n status.sh
cp ../original/apply.sh apply.sh
# Append nonblocking health sampling to the existing watchdog's apply loop.
cat >> apply.sh <<'SH'
if [ -x "$B/health09.sh" ]; then
 now=$(cut -d. -f1 /proc/uptime)
 old=$(cat /tmp/utr09-last 2>/dev/null || echo 0)
 if [ "$((now-old))" -ge 60 ] || [ ! -f /tmp/utr09-last ]; then
  echo "$now" > /tmp/utr09-last
  "$B/health09.sh" >/tmp/utr09-worker.log 2>&1 </dev/null &
 fi
fi
SH
cat > health09.sh <<'SH'
#!/bin/sh
PATH=/usr/sbin:/usr/bin:/sbin:/bin
# Fixed targets only. No user-controlled shell arguments.
mkdir /tmp/utr09-lock 2>/dev/null || exit 0
trap 'rmdir /tmp/utr09-lock' EXIT
{
 date
 echo 'Internet ICMP (1.1.1.1):'
 if command -v timeout >/dev/null; then timeout 8 ping -c 2 -W 2 1.1.1.1 2>&1 | tail -4; else echo "Bounded ping unavailable"; fi
 echo 'DNS (example.com):'
 if command -v timeout >/dev/null && command -v nslookup >/dev/null; then
  timeout 5 nslookup example.com 2>&1 | tail -8
 else echo 'Bounded DNS probe unavailable'; fi

} > /tmp/utr09-health.new
mv /tmp/utr09-health.new /tmp/utr09-health
printf 'Monitor only; native Teleport recovery retained\n' > /tmp/utr09-mode
SH
sh -n apply.sh; sh -n health09.sh
cp ../original/service.sh service.sh
sh -n service.sh
cat > "$REL/rollback.sh" <<'SH'
#!/usr/bin/env bash
set -euo pipefail
cd "$(dirname "$0")"
scp -O original/utr-web.gz original/status.sh original/apply.sh utr:/etc/persistent/utr-enhanced/v05/
scp -O original/service.sh utr:/etc/persistent/utr-enhanced/service.sh
ssh utr 'rm -f /etc/persistent/utr-enhanced/v05/health09.sh; chmod 700 /etc/persistent/utr-enhanced/v05/status.sh /etc/persistent/utr-enhanced/v05/apply.sh; chmod 755 /etc/persistent/utr-enhanced/service.sh; killall utr-web 2>/dev/null || true; sleep 8; cfgmtd -f /tmp/system.cfg -w -p /etc/'
SH
chmod 700 "$REL/rollback.sh"
rollback(){ rc=$?; trap - ERR; echo "Upgrade failed; restoring previous files" >&2; s ../original/utr-web.gz ../original/status.sh ../original/apply.sh utr:/etc/persistent/utr-enhanced/v05/ || true; s ../original/service.sh utr:/etc/persistent/utr-enhanced/service.sh || true; r 'rm -f /etc/persistent/utr-enhanced/v05/health09.sh; chmod 700 /etc/persistent/utr-enhanced/v05/status.sh /etc/persistent/utr-enhanced/v05/apply.sh; chmod 755 /etc/persistent/utr-enhanced/service.sh; killall utr-web 2>/dev/null || true; sleep 8; cfgmtd -f /tmp/system.cfg -w -p /etc/' || true; exit "$rc"; }
trap rollback ERR
s utr-web.gz status.sh service.sh apply.sh health09.sh utr:/tmp/
r 'set -e; B=/etc/persistent/utr-enhanced; gzip -t /tmp/utr-web.gz; sh -n /tmp/status.sh; sh -n /tmp/service.sh; cp /tmp/utr-web.gz "$B/v05/utr-web.gz"; cp /tmp/status.sh "$B/v05/status.sh"; sh -n /tmp/apply.sh; sh -n /tmp/health09.sh; cp /tmp/apply.sh /tmp/health09.sh "$B/v05/"; chmod 700 "$B/v05/apply.sh" "$B/v05/health09.sh"; chmod 700 "$B/v05/status.sh"; cp /tmp/service.sh "$B/service.new"; chmod 755 "$B/service.new"; mv "$B/service.new" "$B/service.sh"; killall utr-web 2>/dev/null || true; sleep 8; netstat -lnt | grep "127.0.0.1:8080"'
printf 'user = "admin:%s"\n' "$(cat "$HOME/utr-enhanced/web/certs/admin-password")" > curl-auth.conf
URL=https://192.168.29.1:8443
C=(curl --silent --show-error --max-time 30 --cacert "$HOME/utr-enhanced/web/certs/utr.crt")
check(){ local code; local expected=$1; shift; code=$("${C[@]}" -o response.txt -w '%{http_code}' "$@"); echo "HTTP $code expected $expected"; test "$code" = "$expected"; }
check 401 "$URL/"
check 200 -K curl-auth.conf "$URL/"
grep -q 'v0.9' response.txt
check 200 -K curl-auth.conf "$URL/status"
grep -q '^@@ arp' response.txt
grep -q '^@@ interfaces' response.txt
grep -q '^@@ diagnostics' response.txt
check 404 -K curl-auth.conf -X POST "$URL/action/gro1-1"
check 400 -K curl-auth.conf -X POST -H 'X-UTR-Action: 1' "$URL/action/not-allowed"
r 'set -e; tar -czf /tmp/utr-v09-size.tgz -C /etc persistent; n=$(wc -c < /tmp/utr-v09-size.tgz); c=$(wc -c < /tmp/system.cfg); echo "Estimated archive + config: $((n+c))"; [ $((n+c)) -le 300000 ]; cfgmtd -f /tmp/system.cfg -w -p /etc/; V=/tmp/utr-v09-verify; mkdir -p "$V"; cfgmtd -r -f "$V/system.cfg" -p "$V/"; for f in service.sh v05/utr-web.gz v05/status.sh v05/apply.sh v05/health09.sh; do a=$(sha256sum "/etc/persistent/utr-enhanced/$f" | cut -d" " -f1); b=$(sha256sum "$V/persistent/utr-enhanced/$f" | cut -d" " -f1); [ "$a" = "$b" ] || exit 1; echo "Verified $f"; done; rm -rf "$V"'
trap - ERR
rm -f curl-auth.conf response.txt
# Run the updated wrapper once, even while the existing watchdog owns its PID.

if ssh -S none -o ControlMaster=no -o BatchMode=yes -o ConnectTimeout=5 utr 'id' ; then echo 'Passwordless SSH verified'; else echo 'SSH key repair not verified; password still works'; fi
printf '\n=== UTR ENHANCED v0.9 INSTALLED ===\nURL: %s\nRollback: %s\n' "$URL" "$REL/rollback.sh"
echo 'Existing admin password and TLS certificate unchanged. Reboot and WAN isolation tests remain.'
