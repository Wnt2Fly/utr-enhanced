#!/usr/bin/env bash
set -Eeuo pipefail
umask 077
cd "$HOME/utr-enhanced/web"
ROOT=$PWD
REL="$ROOT/releases/v11-$(date +%Y%m%d-%H%M%S)-$$"
mkdir -p "$REL/original" "$REL/build"
SOCK="$REL/ssh.sock"
ssh -M -S "$SOCK" -f -N -o ControlPersist=600 utr
trap 'ssh -S "$SOCK" -O exit utr >/dev/null 2>&1 || true' EXIT
r(){ ssh -S "$SOCK" utr "$@"; }
s(){ scp -O -o ControlPath="$SOCK" "$@"; }
B=/etc/persistent/utr-enhanced/v05
r 'test "$(id -u)" = 0 && test "$(cat /etc/version)" = BZ.6.6.118'
for f in utr-web.gz status.sh action.sh apply.sh health09.sh utr-gateway-lan settings; do s "utr:$B/$f" "$REL/original/"; done
s utr:/etc/persistent/utr-enhanced/service.sh "$REL/original/service.sh"
# Private full backup, including credentials, outside tracked source directories.
r 'tar -czf - -C /etc persistent' > "$REL/original/persistent.tar.gz"
s utr:/tmp/system.cfg "$REL/original/system.cfg"
gzip -t "$REL/original/persistent.tar.gz"
# Capture native API for offline validation; never execute guessed commands.
s utr:/usr/etc/utr_api.sh "$REL/original/native-utr-api.sh" || true
cd "$REL/build"
grep -q '^printf.*@@ uptime10' ../original/status.sh || { echo 'Requires v1.0 preview'; exit 1; }
if grep -q '@@ scan11' ../original/status.sh; then echo 'v1.1 already installed'; exit 1; fi
GATEWAY_SOURCE=$(find "$ROOT/releases" -path '*/build/gateway-v05.c' -type f | sort | tail -1)
[ -n "$GATEWAY_SOURCE" ] && [ -s "${GATEWAY_SOURCE%/*}/gateway-stub.c" ] || { echo 'Original v0.5 gateway build source is missing; no changes made.'; exit 1; }
cp "$GATEWAY_SOURCE" gateway.c
cp "${GATEWAY_SOURCE%/*}/gateway-stub.c" gateway-stub.c
python3 - <<'PY2'
from pathlib import Path
p=Path('gateway.c').read_text()
old='"/action/vpn-disconnect","/action/save",0'
new='"/action/vpn-disconnect","/action/save","/action/scan-cache","/action/vpn-kill-on","/action/vpn-kill-off","/action/recovery-on","/action/recovery-off",0'
assert p.count(old)==1 and 'br-lan' in p and 'auth-token' in p
Path('gateway.c').write_text(p.replace(old,new))
PY2
cat > index.html <<'HTML'
<!doctype html><html lang="en"><meta charset="utf-8"><meta name="viewport" content="width=device-width,initial-scale=1"><title>UTR Enhanced v1.1</title><style>
:root{color-scheme:dark;--bg:#10151d;--panel:#1a2330;--line:#354152;--muted:#a6b6ca;--blue:#83b8ff;--green:#65d6a6}*{box-sizing:border-box}body{margin:0;background:var(--bg);color:#eef4fc;font:14px system-ui,sans-serif}aside{position:fixed;width:210px;inset:0 auto 0 0;padding:25px 16px;background:var(--panel);border-right:1px solid var(--line)}h1{font-size:20px;margin:0}small,.muted{color:var(--muted)}nav{display:grid;gap:8px;margin-top:28px}button{font:inherit;color:inherit;background:#293d58;border:1px solid #557299;border-radius:7px;padding:10px;cursor:pointer}nav button{text-align:left;background:transparent;border:0}nav button.active{background:#293d58;color:var(--blue)}main{margin-left:210px;padding:24px;max-width:1450px}header{display:flex;justify-content:space-between;align-items:center;margin-bottom:24px}h2{font-size:22px;margin:0}h3{font-size:15px;color:var(--blue);margin:0 0 14px}.grid{display:grid;grid-template-columns:repeat(auto-fit,minmax(min(100%,290px),1fr));gap:15px}section{background:var(--panel);border:1px solid var(--line);padding:20px;border-radius:12px;min-width:0}.metric{font-size:28px;font-weight:700}canvas{width:100%;height:135px;display:block;margin:12px 0}label{display:flex;justify-content:space-between;align-items:center;padding:12px 0;border-bottom:1px solid var(--line)}input{width:22px;height:22px;accent-color:var(--blue)}table{width:100%;border-collapse:collapse;text-align:left}td,th{padding:10px 8px;border-bottom:1px solid var(--line);white-space:nowrap}th{color:var(--muted);font-weight:500}.scroll{overflow:auto}.wide{grid-column:1/-1}.kv{display:grid;grid-template-columns:1fr 1fr;gap:12px;margin:12px 0}.kv span:nth-child(odd){color:var(--muted)}pre{white-space:pre-wrap;overflow-wrap:anywhere;font:12px/1.5 monospace}button:disabled,input:disabled{opacity:.5}.good{color:var(--green)}.bad{color:#fbbf24}#notice{white-space:pre-wrap;margin:15px 0;color:var(--blue)}[hidden]{display:none!important}@media(max-width:720px){aside{position:static;width:auto;padding:15px}nav{display:flex;overflow:auto;margin-top:12px}nav button{white-space:nowrap}main{margin:0;padding:14px}header{gap:10px}h2{font-size:19px}}

:root[data-theme=light]{color-scheme:light;--bg:#edf2f7;--panel:#fff;--line:#cbd5e1;--muted:#475569;--blue:#185ca8;--green:#087749} :root[data-theme=light] body{color:#182536} :root[data-theme=light] button{background:#e3edf9;color:#182536} :root[data-theme=light] nav button{background:transparent} :root[data-theme=light] nav button.active{background:#dceafe;color:#185ca8} .kv{grid-template-columns:minmax(95px,1fr) minmax(0,1.2fr)} .kv span{overflow-wrap:anywhere} .toolbar{display:flex;gap:8px;flex-wrap:wrap;margin:12px 0} .metric{font-variant-numeric:tabular-nums} summary{cursor:pointer;color:var(--muted);margin-top:12px} .scroll{max-width:100%} .grid{grid-template-columns:repeat(auto-fit,minmax(min(100%,310px),1fr))} .tag{font-size:12px;color:var(--muted)} canvas{height:170px} #health{max-width:55%;text-align:right} .good{font-weight:600} :root[data-theme=light] .bad{color:#a45b00}
</style><aside><h1>UTR Enhanced</h1><small>Local administration · v1.1 travel preview</small><nav id="nav"></nav><div class="toolbar"><button id="theme">Light / dark</button></div><p id="sidevpn" class="muted">VPN status pending</p></aside><main><header><h2 id="heading">Overview</h2><small id="health">Connecting…</small></header><div id="notice" role="status"></div>
<div class="grid" data-page="Overview"><section><h3>CPU utilization</h3><div class="metric" id="cpuval">—</div><canvas id="cpu" width="600" height="160"></canvas><small id="cpusummary"></small></section><section><h3>Memory utilization</h3><div class="metric" id="memval">—</div><canvas id="mem" width="600" height="160"></canvas><small id="memsummary"></small></section><section><h3>Uplink throughput</h3><div class="metric" id="netval">—</div><canvas id="net" width="600" height="160"></canvas><small>Blue: receive · Green: transmit · Mbps</small></section><section><h3>Router</h3><div class="kv" id="syskv"></div></section><section><h3>Internet</h3><div class="kv" id="overviewuplink"></div></section><section><h3>Teleport</h3><div class="kv" id="overviewvpn"></div></section></div>
<div class="grid" data-page="Wireless" hidden><section><h3>Network visibility</h3><label>Hide 2.4 GHz<input id="hide24" type="checkbox" data-setting="hide24"></label><label>Hide 5 GHz<input id="hide5" type="checkbox" data-setting="hide5"></label><div class="kv" id="radiokv"></div><small>Changes can interrupt wireless clients. Save under System to retain settings.</small></section><section class="wide"><h3>Connected wireless stations</h3><div class="scroll"><table><thead><tr><th>Device</th><th>Band</th><th>MAC</th><th>IP address</th><th>Channel</th><th>TX rate</th><th>RX rate</th><th>Signal</th></tr></thead><tbody id="clients"></tbody></table></div><details><summary>Driver diagnostics</summary><pre id="rawclients"></pre></details></section></div>
<div class="grid" data-page="Internet" hidden><section><h3>Active uplink</h3><div class="kv" id="uplinkkv"></div><details><summary>Driver details</summary><pre id="rawuplink"></pre></details></section><section><h3>WAN/LAN performance</h3><label>WAN GRO<input id="gro0" type="checkbox" data-setting="gro0"></label><label>LAN GRO<input id="gro1" type="checkbox" data-setting="gro1"></label><div class="kv" id="linkkv"></div><details><summary>Driver output</summary><pre id="gro"></pre></details></section></div>
<div class="grid" data-page="Teleport" hidden><section><h3>Tunnel status</h3><div class="metric" id="vpnstate">—</div><div class="kv" id="vpnkv"></div><button data-action="vpn-retry">Retry connection</button> <button data-action="vpn-disconnect">Disconnect</button><p class="muted">Disconnect may send traffic outside the tunnel if killswitch is off.</p><div class="toolbar"><button data-action="vpn-kill-on">Enable killswitch</button><button data-action="vpn-kill-off">Disable killswitch</button></div><div class="toolbar"><button data-action="recovery-on">Enable automatic retry</button><button data-action="recovery-off">Disable automatic retry</button></div><div class="kv" id="recoverykv"></div><small>Recovery requires a previously connected tunnel, an open uplink and killswitch enabled. Manual disconnect disarms recovery.</small></section></div>
<div class="grid" data-page="System" hidden><section><h3>Configuration</h3><p class="muted">Settings apply immediately. Save writes them to flash. Unsaved settings may be lost on reboot.</p><button data-action="save">Save settings to flash</button> <button id="refresh">Refresh now</button><p><button id="export">Download diagnostic snapshot</button></p><small>Snapshot contains local network identifiers; keep it private. It is not a restorable configuration backup.</small></section><section><h3>System details</h3><div class="kv" id="systemkv"></div><details><summary>Raw system data</summary><pre id="system"></pre><pre id="memory"></pre></details><p class="muted">Stock firmware. No external services.</p></section></div><div class="grid" data-page="Diagnostics" hidden><section><h3>Connection health</h3><div class="kv" id="diagkv"></div><details><summary>Probe output</summary><pre id="diagnostics">Waiting for sample</pre></details><small>Router-originated probes every 60 seconds; not proof of client VPN routing.</small></section><section><h3>Recovery policy</h3><pre id="healthmode"></pre><p class="muted">Monitor-only by default. Native UniFi remains responsible for uplink selection and captive portals.</p></section><section class="wide"><h3>Boot milestones</h3><div class="kv" id="bootkv"></div><details><summary>Kernel events</summary><pre id="boot"></pre></details><small>Kernel timestamps; first observed association is not necessarily AP readiness.</small></section></div><div class="grid" data-page="Performance" hidden><section class="wide"><h3>Interface accounting since interface creation</h3><div class="scroll"><table><thead><tr><th>Network interface</th><th>Received</th><th>Sent</th><th>RX errors</th><th>TX errors</th><th>RX drops</th><th>TX drops</th></tr></thead><tbody id="ifstats"></tbody></table></div><small>Totals may overlap across interfaces; not billable usage or per-device accounting.</small></section><section><h3>Kernel resources</h3><div class="kv" id="resourcekv"></div><details><summary>Kernel output</summary><pre id="resources"></pre></details></section><section><h3>Radio information</h3><div class="scroll"><table><thead><tr><th>Radio</th><th>Channel</th><th>Signal</th><th>SNR</th></tr></thead><tbody id="radiotable"></tbody></table></div><details><summary>Driver output</summary><pre id="radioinfo"></pre></details></section></div><div class="grid" data-page="Travel" hidden><section class="wide"><h3>Nearby wireless networks — cached discovery</h3><div class="toolbar"><button data-action="scan-cache">Read current scan cache</button></div><p class="muted" id="scanage">No cache collected yet.</p><div class="scroll"><table><thead><tr><th>Network</th><th>Band</th><th>Channel</th><th>Signal</th><th>Security</th><th>BSSID</th></tr></thead><tbody id="scanrows"></tbody></table></div><small>Reads existing driver scan results without initiating an active scan. Results may be stale or empty. Use the UniFi app to select a new uplink or refresh its scan.</small></section><section><h3>Connection readiness</h3><div class="kv" id="travelkv"></div><p class="muted">A captive portal may require signing in through the native UniFi workflow. Router-originated probes do not establish whether client traffic uses Teleport.</p></section><section><h3>Session usage</h3><div class="kv" id="sessionkv"></div><button id="sessionreset">Reset session counters</button><p class="muted">Browser-session estimates, reset on refresh or interface change. Not provider billing or per-device usage.</p></section><section class="wide"><h3>Travel notes</h3><p class="muted">Keep a reminder of the hotel or ship network and login procedure. Stored only in this browser. Do not enter passwords or invitation tokens.</p><textarea id="travelnotes" maxlength="1000" rows="4" style="width:100%;background:var(--bg);color:inherit;border:1px solid var(--line);border-radius:7px;padding:10px"></textarea><div class="toolbar"><button id="notesave">Save notes locally</button></div></section></div></main>
<script>
'use strict';const $=id=>document.getElementById(id);let busy=false,last=null,hist={cpu:[],mem:[],net:[]};const settings=['hide24','hide5','gro0','gro1'];for(const p of ['Overview','Wireless','Internet','Teleport','Diagnostics','Performance','Travel','System']){let b=document.createElement('button');b.textContent=p;b.onclick=()=>{document.querySelectorAll('[data-page]').forEach(x=>x.hidden=x.dataset.page!==p);document.querySelectorAll('nav button').forEach(x=>x.classList.toggle('active',x===b));$('heading').textContent=p};$('nav').append(b)}$('nav').firstChild.click();
function kv(id,rows){let e=$(id);e.replaceChildren();for(const [a,b] of rows){for(const t of [a,b]){let s=document.createElement('span');s.textContent=t??'—';e.append(s)}}}function bytes(n){if(!Number.isFinite(+n))return '—';let i=0,v=+n;while(v>=1024&&i<3){v/=1024;i++}return v.toFixed(i?1:0)+' '+['B','KiB','MiB','GiB'][i]}
function chart(id,values,max){let c=$(id),x=c.getContext('2d'),w=c.width,h=c.height,L=48,B=22,T=9;x.clearRect(0,0,w,h);x.font='17px system-ui';x.fillStyle=getComputedStyle(document.documentElement).getPropertyValue('--muted');x.strokeStyle=getComputedStyle(document.documentElement).getPropertyValue('--line');for(let i=0;i<=4;i++){let y=T+(h-B-T)*i/4;x.beginPath();x.moveTo(L,y);x.lineTo(w-5,y);x.stroke();x.fillText((max*(1-i/4)).toFixed(max<10?1:0),2,y+4)}x.fillText('~4 min ago',L,h-2);x.fillText('now',w-35,h-2);let lines=Array.isArray(values[0])?values[0].map((_,i)=>values.map(v=>v[i])):[values];lines.forEach((line,j)=>{x.strokeStyle=['#83b8ff','#65d6a6'][j];x.lineWidth=2;x.beginPath();line.forEach((v,i)=>{let a=L+(59-line.length+1+i)*(w-L-5)/59,b=T+(h-B-T)*(1-Math.max(0,Math.min(1,v/max)));i?x.lineTo(a,b):x.moveTo(a,b)});x.stroke()})}function push(id,v,max){let a=hist[id];a.push(v);if(a.length>60)a.shift();chart(id,a,max||Math.max(1,...a.flat())*1.1)}function avg(a){return a.length?(a.reduce((x,y)=>x+y,0)/a.length).toFixed(1):'—'}
function blocks(t){let b={};for(let part of t.split(/^@@ /m).slice(1)){let n=part.indexOf('\n');b[part.slice(0,n)]=part.slice(n+1).trim()}return b}function stations(raw,arp,names={}){let band='—',rows=[];for(let l of raw.split('\n')){if(l==='ath0'||l==='ath1'){band=l==='ath0'?'2.4 GHz':'5 GHz';continue}let a=l.trim().split(/\s+/);if(!/^([0-9a-f]{2}:){5}[0-9a-f]{2}$/i.test(a[0]))continue;rows.push([names[a[0].toLowerCase()]||"Unknown device",band,a[0],arp[a[0].toLowerCase()]||'—',a[2],a[3],a[4],a[5]+' dBm'])}let e=$('clients');e.replaceChildren();if(!rows.length)rows=[['No stations reported','—','—','—','—','—','—','—']];for(let r of rows){let tr=document.createElement('tr');for(let v of r){let td=document.createElement('td');td.textContent=v??'—';tr.append(td)}e.append(tr)}}
async function refresh(){if(busy)return;busy=true;try{let r=await fetch('/status',{cache:'no-store'});if(!r.ok)throw Error('HTTP '+r.status);let b=blocks(await r.text());for(const k of ['system','memory','gro'])$(k).textContent=b[k]||'Unavailable';$('rawclients').textContent=b.clients||'';$('rawuplink').textContent=b.uplink||'';let cfg=Object.fromEntries((b.settings||'').split('\n').map(l=>l.split('=')));for(let k of settings){$(k).checked=cfg[k]==='1';$(k).disabled=!(k in cfg)}let m=Object.fromEntries((b.memory||'').split('\n').map(l=>[l.split(':')[0],parseInt(l.split(':')[1])]));let pct=100*(1-m.MemAvailable/m.MemTotal);if(Number.isFinite(pct)){$('memval').textContent=pct.toFixed(1)+'%';$('memsummary').textContent=bytes(m.MemAvailable*1024)+' available / '+bytes(m.MemTotal*1024);push('mem',pct,100)}let c=(b.cpu||'').split(/\s+/).slice(1,9).map(Number),n=(b.net||'').split(/\s+/),now=performance.now()/1000,sum=c.reduce((a,v)=>a+v,0),idle=c[3]+c[4];if(last&&sum>last.sum){let u=100*(1-(idle-last.idle)/(sum-last.sum));$('cpuval').textContent=u.toFixed(1)+'%';push('cpu',u,100);$('cpusummary').textContent='Average '+avg(hist.cpu)+'% · Peak '+Math.max(...hist.cpu).toFixed(1)+'%'}if(last&&n.length===3&&n[0]===last.iface&&+n[1]>=last.rx&&+n[2]>=last.tx){let rx=(+n[1]-last.rx)*8/(now-last.time)/1e6,tx=(+n[2]-last.tx)*8/(now-last.time)/1e6;$('netval').textContent=rx.toFixed(2)+' ↓ / '+tx.toFixed(2)+' ↑ Mbps';push('net',[rx,tx])}last={sum,idle,iface:n[0],rx:+n[1],tx:+n[2],time:now};let sys=(b.system||'').split('\n');kv('syskv',[['Firmware',sys[0]],['Uptime',duration(parseFloat(b.uptime10))],['Architecture',sys[2]]]);let u=b.uplink||'',route=u.split('\n')[0],iface=route.match(/dev (\S+)/)?.[1],gw=route.match(/via (\S+)/)?.[1],src=route.match(/src (\S+)/)?.[1];let lines=u.split('\n'),signal=lines.filter(l=>l.includes('Signal level=')).at(-1)?.match(/Signal level=(-?\d+)/)?.[1];let ur=[['Connection',ifaceName(iface)],['Gateway',gw],['Address',src]];let active=radioRows(b.radioinfo||'').find(x=>x.id===iface);if(active&&active.signal!==null)ur.push(['Signal',active.signal+' dBm'],['Signal quality',quality(active.signal)],['SNR',active.snr===null?'—':active.snr+' dB']);kv('uplinkkv',ur);kv('overviewuplink',ur);let v={};try{v=JSON.parse(b.vpn)}catch{}let state=v.connected?'Connected':v.connecting?'Connecting':v.success?'Disconnected':'Unavailable';$('vpnstate').textContent=state;$('vpnstate').className='metric '+(v.connected?'good':'bad');$('sidevpn').textContent='Teleport: '+state;let age=v.stats?.last_handshake?duration(Math.max(0,Math.round(Date.now()/1000-v.stats.last_handshake)))+' ago':'—';let vr=[['Status',state],['Killswitch',v.killswitch_enabled===true?'On':v.killswitch_enabled===false?'Off':'—'],['Received',bytes(v.stats?.rx_bytes)],['Sent',bytes(v.stats?.tx_bytes)],['Handshake',age]];kv('vpnkv',vr);kv('overviewvpn',vr);kv('radiokv',[['2.4 GHz actual',b.wireless?.match(/ath0\s+get_hide_ssid:([01])/)?.[1]==='1'?'Hidden':b.wireless?.match(/ath0\s+get_hide_ssid:0/)?'Visible':'—'],['5 GHz actual',b.wireless?.match(/ath1\s+get_hide_ssid:([01])/)?.[1]==='1'?'Hidden':b.wireless?.match(/ath1\s+get_hide_ssid:0/)?'Visible':'—']]);let arp={};for(let l of (b.arp||'').split('\n')){let a=l.trim().split(/\s+/);if(a[5]==='br-lan'&&a[2]==='0x2')arp[a[3].toLowerCase()]=a[0]}let names={};for(let line of (b.lease10||'').split('\n')){let a=line.split(/\s+/);if(a.length===3&&a[2]!=='*')names[a[0].toLowerCase()]=a[2]}stations(b.clients||'',arp,names);enhance(b);travelUpdate(b,v);for(const k of ['diagnostics','healthmode','boot','resources','radioinfo'])$(k).textContent=b[k]||'Unavailable';let it=$('ifstats');it.replaceChildren();for(let l of (b.interfaces||'').split('\n')){let a=l.trim().split(/\s+/);if(a.length!==7)continue;let tr=document.createElement('tr');for(let v of [ifaceName(a[0]),bytes(a[1]),bytes(a[2]),...a.slice(3)]){let td=document.createElement('td');td.textContent=v;tr.append(td)}it.append(tr)}$('health').textContent='Updated ' +new Date().toLocaleTimeString()}catch(e){$('health').textContent='Unavailable: '+e.message}finally{busy=false}}
async function action(a){if(busy){$('notice').textContent='A refresh is running; try again in a moment.';return;}if(a==='vpn-disconnect'&&!confirm('Disconnect Teleport? Traffic may leave the tunnel.'))return;if(a==='save'&&!confirm('Save settings to flash?'))return;if(a==='vpn-kill-off'&&!confirm('Disable killswitch? Traffic may escape the VPN.'))return;if(a==='vpn-kill-on'&&!confirm('Enable killswitch? Internet may stop if Teleport disconnects.'))return;busy=true;document.querySelectorAll('button,input').forEach(e=>e.disabled=true);try{let r=await fetch('/action/'+a,{method:'POST',headers:{'X-UTR-Action':'1'}});$('notice').textContent=(r.ok?'Completed: ':'Failed: ')+a+' · '+await r.text()}catch(e){$('notice').textContent=e.message}finally{busy=false;document.querySelectorAll('button,input').forEach(e=>e.disabled=false);refresh()}}for(let e of document.querySelectorAll('[data-setting]'))e.onchange=()=>action(e.dataset.setting+'-'+(e.checked?'1':'0'));for(let e of document.querySelectorAll('[data-action]'))e.onclick=()=>action(e.dataset.action);$('refresh').onclick=refresh;

let snapshot=null;
function ifaceName(i){return ({eth0:'Ethernet WAN',eth1:'Ethernet LAN',ath0:'2.4 GHz access point',ath1:'5 GHz access point',ath4:'2.4 GHz Wi-Fi uplink',ath5:'5 GHz Wi-Fi uplink',usb0:'USB uplink',wg0:'Teleport tunnel'})[i]||i||'Unavailable'}
function duration(n){if(!Number.isFinite(n))return '—';n=Math.floor(n);let d=Math.floor(n/86400),h=Math.floor(n%86400/3600),m=Math.floor(n%3600/60);return (d?d+'d ':'')+(h?h+'h ':'')+(m?m+'m ':'')+(n%60)+'s'}
function quality(n){return n>=-55?'Excellent':n>=-67?'Good':n>=-75?'Fair':'Weak'}
function radioRows(raw){let rows=[];for(let block of raw.split(/(?=^ath[0145]$)/m)){let id=block.match(/^ath[0145]$/m)?.[0];if(!id)continue;let freq=Number(block.match(/Frequency:([\d.]+)/)?.[1]),signal=Number(block.match(/Signal level=(-?\d+)/)?.[1]),noise=Number(block.match(/Noise level=(-?\d+)/)?.[1]);let associated=/Access Point:\s*(?:[0-9a-f]{2}:){5}[0-9a-f]{2}/i.test(block)&&!/Not-Associated/i.test(block);let client=id==='ath4'||id==='ath5';let channel=freq===2.484?14:freq>=2.4&&freq<2.5?Math.round((freq*1000-2407)/5):freq>=5&&freq<5.9?Math.round((freq*1000-5000)/5):null;let valid=client&&associated&&Number.isFinite(signal)&&signal>-96;rows.push({id,channel,signal:valid?signal:null,snr:valid&&Number.isFinite(noise)?signal-noise:null})}return rows}
function enhance(b){snapshot=b;let rr=radioRows(b.radioinfo||'');let t=$('radiotable');t.replaceChildren();for(let x of rr){let tr=document.createElement('tr');for(let v of [ifaceName(x.id),x.channel??'—',x.signal===null?'—':x.signal+' dBm',x.snr===null?'—':x.snr+' dB']){let td=document.createElement('td');td.textContent=v;tr.append(td)}t.append(tr)}let res=b.resources||'',load=res.match(/Load averages:\s*([^\n]+)/)?.[1]?.split(/\s+/)||[];let count=res.match(/Connection tracking entries:\s*(\d+)/)?.[1],limit=parseInt(b.capacity10);kv('resourcekv',[['Load (1 / 5 / 15 min)',load.slice(0,3).join(' / ')||'—'],['Packet queue limit',res.match(/Network backlog:\s*(\d+)/)?.[1]],['Tracked connections',count],['Connection limit',Number.isFinite(limit)?limit.toLocaleString():'—'],['Table utilization',count&&limit?(100*count/limit).toFixed(2)+'%':'—']]);let diag=b.diagnostics||'',loss=diag.match(/([\d.]+)% packet loss/),rtt=diag.match(/(?:rtt|round-trip).*?=\s*([\d.]+)\/([\d.]+)\/([\d.]+)/),dns=diag.split('DNS (example.com):')[1]||'';kv('diagkv',[['Last probe',diag.split('\n')[0]],['Internet ICMP',loss?(+loss[1]===100?'No response':+loss[1]===0?'Reachable':'Partial loss'):'Unavailable'],['Packet loss',loss?loss[1]+'%':'—'],['Average latency',rtt?rtt[2]+' ms':'—'],['DNS example.com',/Name:\s*example\.com/i.test(dns)&&/Address/i.test(dns)?'Resolved':'Unconfirmed']]);let boot=b.boot||'',milestones=[['First recorded radio event',/\[\s*([\d.]+)\].*wifi[01]: assigned/],['First recorded client',/\[\s*([\d.]+)\].*station associated/],['WireGuard interface created',/\[\s*([\d.]+)\].*wg0: assigned/]];kv('bootkv',milestones.map(([k,re])=>[k,boot.match(re)?Number(boot.match(re)[1]).toFixed(1)+' seconds':'Not in current log']));let lines=(b.link10||'').trim().split('\n');kv('linkkv',['eth0','eth1'].flatMap(i=>{let a=lines.filter(l=>l.startsWith(i+' ')).map(l=>l.split(' ')[1]);return [[ifaceName(i),a[0]==='1'?'Link up':a[0]==='0'?'Disconnected':'Unknown'],['Negotiated speed',+a[1]>0?a[1]+' Mbps':'—']]}));let sys=(b.system||'').split('\n');kv('systemkv',[['Firmware',sys[0]],['Uptime',duration(parseFloat(b.uptime10))],['Architecture',sys[2]],['Storage',b.storage10?'Temporary RAM filesystem available':'Unknown']]);}
$('theme').onclick=()=>{let t=document.documentElement.dataset.theme==='light'?'dark':'light';document.documentElement.dataset.theme=t;try{localStorage.setItem('utr-theme',t)}catch{}};try{document.documentElement.dataset.theme=localStorage.getItem('utr-theme')||'dark'}catch{}
$('export').onclick=()=>{if(!snapshot)return;let safe={};for(let k of ['system','memory','interfaces','resources','radioinfo','diagnostics','boot','uptime10','link10'])safe[k]=snapshot[k];let a=document.createElement('a'),u=URL.createObjectURL(new Blob([JSON.stringify(safe,null,2)],{type:'application/json'}));a.href=u;a.download='utr-diagnostics-'+new Date().toISOString().replace(/[:.]/g,'-')+'.json';a.click();setTimeout(()=>URL.revokeObjectURL(u),1000)};


let baseline=null;
function travelUpdate(b,v){
 const rows=[];let cur=null,band='—';
 function flush(){if(cur)rows.push(cur);cur=null}
 for(const line of (b.scan11||'').split('\n')){
  if(/^ath[45]$/.test(line)){flush();band=line==='ath4'?'2.4 GHz':'5 GHz';continue}
  const cell=line.match(/Cell\s+\d+\s+- Address:\s*((?:[\da-f]{2}:){5}[\da-f]{2})/i);
  if(cell){flush();cur={name:'Hidden / unnamed',band,bssid:cell[1],channel:'—',signal:null,security:'Unknown'};continue}
  if(!cur)continue;
  const name=line.match(/ESSID:"(.*)"/);if(name&&name[1])cur.name=name[1];
  const ch=line.match(/Channel\s+(\d+)/);if(ch)cur.channel=ch[1];
  const sig=line.match(/Signal level=(-?\d+)/);if(sig)cur.signal=Number(sig[1]);
  if(/Encryption key:off/.test(line))cur.security='Open';else if(/Encryption key:on/.test(line))cur.security='Encrypted';
  if(/WPA2|802\.11i/.test(line))cur.security='WPA2 / RSN';
  if(/Authentication Suites.*SAE/i.test(line))cur.security='SAE / WPA3 capable';
 }flush();rows.sort((a,b)=>(b.signal??-999)-(a.signal??-999));
 const t=$('scanrows');t.replaceChildren();for(const x of rows){let tr=document.createElement('tr');for(const value of [x.name,x.band,x.channel,x.signal===null?'—':x.signal+' dBm · '+quality(x.signal),x.security,x.bssid]){let td=document.createElement('td');td.textContent=value;tr.append(td)}t.append(tr)}
 $('scanage').textContent=(b.scanstamp11||'No cache collected yet')+' · '+rows.length+' reported access points';
 const policy=(b.recovery11||'').split('\n');kv('recoverykv',[['Policy',policy[0]||'Disabled'],['Last event',policy.slice(1).join(' ')||'None']]);
 kv('travelkv',[['Uplink',ifaceName((b.net||'').split(/\s+/)[0])],['Native internet state',v.internet_state||'Unavailable'],['Teleport',v.connected?'Connected':v.connecting?'Connecting':'Not connected'],['Killswitch',v.killswitch_enabled===true?'On':v.killswitch_enabled===false?'Off':'Unknown']]);
 let n=(b.net||'').split(/\s+/);if(n.length===3&&Number.isFinite(+n[1])&&Number.isFinite(+n[2])){let now={id:n[0],rx:+n[1],tx:+n[2],time:Date.now()};if(!baseline||baseline.id!==now.id||now.rx<baseline.rx||now.tx<baseline.tx)baseline=now;kv('sessionkv',[['Interface',ifaceName(now.id)],['Received',bytes(now.rx-baseline.rx)],['Sent',bytes(now.tx-baseline.tx)],['Duration',duration((now.time-baseline.time)/1000)]])}else kv('sessionkv',[['Interface','Unavailable']]);
}
$('sessionreset').onclick=()=>{baseline=null;refresh()};try{$('travelnotes').value=localStorage.getItem('utr-travel-notes')||''}catch{}$('notesave').onclick=()=>{try{localStorage.setItem('utr-travel-notes',$('travelnotes').value);$('notice').textContent='Travel notes saved in this browser.'}catch{$('notice').textContent='Browser storage unavailable.'}};

refresh();setInterval(refresh,4000);
</script></html>
HTML
python3 - <<'PY2'
from pathlib import Path
import json
Path('page.h').write_text('static const char page[] =\n'+'\n'.join(json.dumps(x,ensure_ascii=True).replace("?", r"\?") for x in Path('index.html').read_text().splitlines(keepends=True))+';\n')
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
if(!strncmp(req,"POST /action/",13)&&strstr(req,"\r\nX-UTR-Action: 1\r\n")){const char *actions[]={"hide24-0","hide24-1","hide5-0","hide5-1","gro0-0","gro0-1","gro1-0","gro1-1","vpn-retry","vpn-disconnect","save","scan-cache","vpn-kill-on","vpn-kill-off","recovery-on","recovery-off",0};for(int i=0;actions[i];i++){size_t l=strlen(actions[i]);if(!strncmp(req+13,actions[i],l)&&!strncmp(req+13+l," HTTP/",6)){char cmd[256];snprintf(cmd,sizeof cmd,"/etc/persistent/utr-enhanced/v05/action.sh %s >/tmp/utr-action-result 2>&1",actions[i]);int rc=system(cmd);header(fd,rc==0,"text/plain; charset=utf-8");command(fd,"cat /tmp/utr-action-result");return;}}}header(fd,0,"text/plain");txt(fd,"Unsupported request\n");}
int main(void){signal(SIGPIPE,SIG_IGN);int s=socket(AF_INET,SOCK_STREAM,0),one=1;if(s<0)return 1;setsockopt(s,SOL_SOCKET,SO_REUSEADDR,&one,sizeof one);struct sockaddr_in a={.sin_family=AF_INET,.sin_port=htons(8080),.sin_addr.s_addr=htonl(INADDR_LOOPBACK)};if(bind(s,(void*)&a,sizeof a)||listen(s,8))return 2;while(1){int f=accept(s,0,0);if(f<0)continue;struct timeval t={5,0};setsockopt(f,SOL_SOCKET,SO_RCVTIMEO,&t,sizeof t);setsockopt(f,SOL_SOCKET,SO_SNDTIMEO,&t,sizeof t);serve(f);close(f);}}
C
CC=arm-linux-gnueabihf-gcc
$CC -Wall -Wextra -Werror=trigraphs -static -Os -s -mcpu=cortex-a7 -o utr-web backend.c
gzip -9 -c utr-web > utr-web.gz
$CC -shared -nostdlib -fPIC -fno-builtin -mcpu=cortex-a7 -mfloat-abi=softfp -Wl,-soname,libc.so -o gateway-stub.so gateway-stub.c
$CC -Os -s -mcpu=cortex-a7 -mfloat-abi=softfp -fno-stack-protector -fno-builtin -fno-pie -no-pie -nostdlib -Wl,-e,_start -Wl,--dynamic-linker=/lib/ld-musl-arm.so.1 -o utr-gateway-lan gateway.c gateway-stub.so
cp ../original/status.sh status.sh
cat >> status.sh <<'SH'
printf '@@ scan11\n'; cat /tmp/utr11-scan 2>/dev/null || true
printf '@@ scanstamp11\n'; cat /tmp/utr11-scanstamp 2>/dev/null || true
printf '@@ recovery11\n'
if grep -qx 'recovery=1' "$B/settings"; then echo 'Enabled (conditional)'; else echo 'Disabled'; fi
cat /tmp/utr11-recovery-event 2>/dev/null || true
SH
cat > scan11.sh <<'SH'
#!/bin/sh
PATH=/usr/sbin:/usr/bin:/sbin:/bin
umask 077
mkdir /tmp/utr11-scan-lock 2>/dev/null || exit 0
trap 'rmdir /tmp/utr11-scan-lock' EXIT
if ! command -v timeout >/dev/null || ! command -v iwlist >/dev/null; then echo 'Cached scan utility unavailable' > /tmp/utr11-scanstamp; exit 0; fi
{
 for i in ath4 ath5; do
  echo "$i"
  timeout 4 iwlist "$i" scanning last 2>/dev/null | grep -E 'Cell [0-9]+ - Address:|ESSID:|Frequency:|Quality=|Encryption key:(on|off)|IE:.*(WPA|802.11i)|Authentication Suites' | head -400
 done
} > /tmp/utr11-scan.new
mv /tmp/utr11-scan.new /tmp/utr11-scan
echo "Cache collected $(date); original scan time unknown" > /tmp/utr11-scanstamp
SH
cat > recovery11.sh <<'SH'
#!/bin/sh
PATH=/usr/sbin:/usr/bin:/sbin:/bin
B=/etc/persistent/utr-enhanced/v05
umask 077
# Called by existing 60-second health sampler. No retries without explicit opt-in.
if ! grep -qx 'recovery=1' "$B/settings"; then rm -f /tmp/utr11-fails /tmp/utr11-seen; exit 0; fi
command -v timeout >/dev/null || exit 0
J=$(timeout 5 teleport-client-cli status 2>/dev/null) || exit 0
has(){ printf '%s' "$J" | grep -Eq "$1"; }
has '"success"[[:space:]]*:[[:space:]]*true' || exit 0
if has '"connected"[[:space:]]*:[[:space:]]*true'; then
 touch /tmp/utr11-seen; rm -f /tmp/utr11-fails; exit 0
fi
# Unknown state, captive portal, disabled killswitch, or connection in progress: no retry.
if [ ! -f /tmp/utr11-seen ] || ! has '"connected"[[:space:]]*:[[:space:]]*false' || ! has '"connecting"[[:space:]]*:[[:space:]]*false' || ! has '"internet_state"[[:space:]]*:[[:space:]]*"open"' || ! has '"killswitch_enabled"[[:space:]]*:[[:space:]]*true'; then
 rm -f /tmp/utr11-fails; exit 0
fi
n=$(cat /tmp/utr11-fails 2>/dev/null || echo 0); case "$n" in ''|*[!0-9]*) n=0;; esac
n=$((n+1)); echo "$n" > /tmp/utr11-fails
[ "$n" -ge 3 ] || exit 0
now=$(cut -d. -f1 /proc/uptime); old=$(cat /tmp/utr11-retry 2>/dev/null || echo 0)
case "$old" in ''|*[!0-9]*) old=0;; esac
[ "$old" = 0 ] || [ $((now-old)) -ge 300 ] || exit 0
# Recheck opt-in immediately before acting; serialized against manual controls.
mkdir /tmp/utr11-vpn-lock 2>/dev/null || exit 0
trap 'rmdir /tmp/utr11-vpn-lock' EXIT
grep -qx 'recovery=1' "$B/settings" || exit 0
# Refresh state under the lock to avoid retrying an already restored tunnel.
J=$(timeout 5 teleport-client-cli status 2>/dev/null) || exit 0
has '"connected"[[:space:]]*:[[:space:]]*false' && has '"connecting"[[:space:]]*:[[:space:]]*false' && has '"killswitch_enabled"[[:space:]]*:[[:space:]]*true' && has '"internet_state"[[:space:]]*:[[:space:]]*"open"' || exit 0
echo "$now" > /tmp/utr11-retry; rm -f /tmp/utr11-fails
if timeout 8 teleport-client-cli retry >/dev/null 2>&1; then
 echo "Automatic retry requested at $(date)" > /tmp/utr11-recovery-event
else echo "Automatic retry command failed at $(date)" > /tmp/utr11-recovery-event; fi
SH
cp ../original/health09.sh health09.sh
cat >> health09.sh <<'SH'
/etc/persistent/utr-enhanced/v05/recovery11.sh
SH
# Preserve old controls, add fixed allowlisted actions. No arbitrary shell parameters.
python3 - <<'PY2'
from pathlib import Path
p=Path('../original/action.sh').read_text()
old='case "$1" in'
new='''setrecovery(){
 sed '/^recovery=/d' "$B/settings" > "$B/settings.new"
 printf 'recovery=%s\\n' "$1" >> "$B/settings.new"
 mv "$B/settings.new" "$B/settings"
 rm -f /tmp/utr11-fails /tmp/utr11-seen
}
# Serialize native VPN changes against recovery; return busy instead of racing.
case "$1" in vpn-*|recovery-*)
 mkdir /tmp/utr11-vpn-lock 2>/dev/null || { echo 'VPN operation in progress; retry shortly'; exit 1; }
 trap 'rmdir /tmp/utr11-vpn-lock' EXIT;;
esac
case "$1" in
 scan-cache) "$B/scan11.sh" >/tmp/utr11-scan.log 2>&1 </dev/null & echo 'Cache collection requested; refresh in a few seconds';;
 recovery-on) setrecovery 1; echo 'Recovery enabled; save settings to retain it after reboot';;
 recovery-off) setrecovery 0; echo 'Recovery disabled; save settings to retain it after reboot';;
 vpn-kill-on) teleport-client-cli killswitch enable;;
 vpn-kill-off) setrecovery 0; teleport-client-cli killswitch disable;;'''
assert p.count(old)==1
p=p.replace(old,new).replace('vpn-disconnect) teleport-client-cli disconnect;;','vpn-disconnect) setrecovery 0; teleport-client-cli disconnect;;')
Path('action.sh').write_text(p)
PY2
cp ../original/settings settings
printf '\nrecovery=0\n' >> settings
for f in status.sh action.sh scan11.sh recovery11.sh health09.sh; do sh -n "$f"; done
# Rollback helper restores all modified files; private backups never leave laptop.
cat > "$REL/rollback.sh" <<'SH'
#!/usr/bin/env bash
set -Eeuo pipefail
cd "$(dirname "$0")"
B=/etc/persistent/utr-enhanced/v05
S="$PWD/rollback.sock"
ssh -M -S "$S" -f -N utr
trap 'ssh -S "$S" -O exit utr >/dev/null 2>&1 || true' EXIT
scp -O -o ControlPath="$S" original/{utr-web.gz,status.sh,action.sh,health09.sh,utr-gateway-lan,settings} utr:/tmp/
ssh -S "$S" utr 'set -e; B=/etc/persistent/utr-enhanced/v05; for f in utr-web.gz status.sh action.sh health09.sh utr-gateway-lan settings; do cp "/tmp/$f" "$B/$f.restore"; chmod 700 "$B/$f.restore"; mv "$B/$f.restore" "$B/$f"; rm -f "/tmp/$f"; done; rm -f "$B/scan11.sh" "$B/recovery11.sh"; killall utr-web utr-gateway-lan 2>/dev/null || true; sleep 8; cfgmtd -f /tmp/system.cfg -w -p /etc/'
SH
chmod 700 "$REL/rollback.sh"
rollback(){ local rc=$?; trap - ERR; echo 'Upgrade failed; restoring v1.0 preview' >&2; s ../original/{utr-web.gz,status.sh,action.sh,health09.sh,utr-gateway-lan,settings} utr:/tmp/ && r 'set -e; B=/etc/persistent/utr-enhanced/v05; for f in utr-web.gz status.sh action.sh health09.sh utr-gateway-lan settings; do cp "/tmp/$f" "$B/$f.restore"; chmod 700 "$B/$f.restore"; mv "$B/$f.restore" "$B/$f"; rm -f "/tmp/$f"; done; rm -f "$B/scan11.sh" "$B/recovery11.sh"; killall utr-web utr-gateway-lan 2>/dev/null || true; sleep 8; cfgmtd -f /tmp/system.cfg -w -p /etc/' || echo "Automatic rollback incomplete: $REL/rollback.sh" >&2; exit "$rc"; }
trap rollback ERR
s utr-web.gz status.sh action.sh health09.sh scan11.sh recovery11.sh utr-gateway-lan settings utr:/tmp/
r 'set -e; B=/etc/persistent/utr-enhanced/v05; gzip -t /tmp/utr-web.gz; for f in status.sh action.sh health09.sh scan11.sh recovery11.sh; do sh -n "/tmp/$f"; done; for f in utr-web.gz status.sh action.sh health09.sh scan11.sh recovery11.sh utr-gateway-lan settings; do cp "/tmp/$f" "$B/$f.new"; chmod 700 "$B/$f.new"; mv "$B/$f.new" "$B/$f"; rm -f "/tmp/$f"; done; killall utr-web utr-gateway-lan 2>/dev/null || true; sleep 10; netstat -lnt | grep "192.168.29.1:8443"; netstat -lnt | grep "127.0.0.1:8080"'
printf 'user = "admin:%s"\n' "$(cat "$ROOT/certs/admin-password")" > curl-auth.conf
URL=https://192.168.29.1:8443
C=(curl --silent --show-error --max-time 30 --cacert "$ROOT/certs/utr.crt")
check(){ local code expected=$1; shift; code=$("${C[@]}" -o response.txt -w '%{http_code}' "$@"); echo "HTTP $code expected $expected"; test "$code" = "$expected"; }
check 401 "$URL/"
check 401 -u admin:incorrect "$URL/"
check 200 -K curl-auth.conf "$URL/"
grep -q 'v1.1 travel preview' response.txt
check 200 -K curl-auth.conf "$URL/status"
grep -q '^@@ scan11' response.txt
grep -q '^@@ recovery11' response.txt
check 404 -K curl-auth.conf -X POST "$URL/action/recovery-on"
check 400 -K curl-auth.conf -X POST -H 'X-UTR-Action: 1' "$URL/action/not-allowed"
check 200 -K curl-auth.conf -X POST -H 'X-UTR-Action: 1' "$URL/action/recovery-off"
check 200 -K curl-auth.conf -X POST -H 'X-UTR-Action: 1' "$URL/action/scan-cache"
sleep 10
check 200 -K curl-auth.conf "$URL/status"
grep -q '^@@ scanstamp11' response.txt
# No disruptive VPN changes exercised during install.
r 'set -e; umask 077; T=/tmp/utr11-size.tgz; tar -czf "$T" -C /etc persistent; n=$(wc -c < "$T"); c=$(wc -c < /tmp/system.cfg); rm -f "$T"; echo "Estimated archive + config: $((n+c)) bytes"; [ $((n+c)) -le 300000 ]; cfgmtd -f /tmp/system.cfg -w -p /etc/; V=$(mktemp -d /tmp/utr11-verify.XXXXXX); trap '\''rm -rf "$V"'\'' EXIT; cfgmtd -r -f "$V/system.cfg" -p "$V/"; for f in utr-web.gz status.sh action.sh health09.sh scan11.sh recovery11.sh utr-gateway-lan settings; do a=$(sha256sum "/etc/persistent/utr-enhanced/v05/$f" | cut -d" " -f1); b=$(sha256sum "$V/persistent/utr-enhanced/v05/$f" | cut -d" " -f1); [ "$a" = "$b" ] || exit 1; echo "Verified $f"; done'
trap - ERR
rm -f curl-auth.conf response.txt
printf '\n=== UTR ENHANCED v1.1 TRAVEL PREVIEW INSTALLED ===\nURL: %s\nPrivate backup: %s/original\nRollback: %s/rollback.sh\n' "$URL" "$REL" "$REL"
echo 'Automatic recovery defaults OFF. Native killswitch unchanged. Cached scanning only; uplink changes and captive portal login remain in UniFi app.'
echo 'Validate unattended reboot, WAN rejection, native VPN controls and UTR-LR separately.'
