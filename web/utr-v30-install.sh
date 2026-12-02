#!/usr/bin/env bash
# UTR Enhanced 3.0 preview: upgrade from the installed 2.0 preview.
set -Eeuo pipefail
umask 077
cd "$HOME/utr-enhanced/web"
ROOT=$PWD
REL="$ROOT/releases/v30-$(date +%Y%m%d-%H%M%S)-$$"
mkdir -p "$REL/original" "$REL/build"
# A short socket path avoids Unix domain socket pathname limits.
SOCK=$(mktemp -d /tmp/utr30-ssh.XXXXXX)/s
ssh -M -S "$SOCK" -f -N -o ControlPersist=600 utr
trap 'rm -f "$REL/build/curl-auth.conf" "$REL/build/response.txt"; ssh -S "$SOCK" -O exit utr >/dev/null 2>&1 || true; rmdir "${SOCK%/*}" 2>/dev/null || true' EXIT
r(){ ssh -S "$SOCK" utr "$@"; }
s(){ scp -O -o ControlPath="$SOCK" "$@"; }
B=/etc/persistent/utr-enhanced/v05
FILES=(utr-web.gz utr-gateway-lan status.sh action.sh health09.sh)
r 'test "$(id -u)" = 0 && test "$(cat /etc/version)" = BZ.6.6.118 && test -x /etc/persistent/utr-enhanced/v05/connect20.sh && test ! -e /etc/persistent/utr-enhanced/v05/display30.sh'
for f in "${FILES[@]}"; do s "utr:$B/$f" "$REL/original/"; done
r 'tar -czf - -C /etc persistent' > "$REL/original/persistent.tar.gz"
s utr:/tmp/system.cfg "$REL/original/system.cfg"
gzip -t "$REL/original/persistent.tar.gz"
grep -q '@@ portal20' "$REL/original/status.sh" || { echo 'Requires installed 2.0 preview'; exit 1; }
# Reconstruct the verified gateway lineage from Git-tracked original sources.
cd "$REL/build"
cp "$ROOT/gateway.c" "$ROOT/gateway-stub.c" .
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
cp gateway-v05.c gateway.c
python3 - <<'PY2'
from pathlib import Path
p=Path('gateway.c').read_text()
old='"/action/vpn-disconnect","/action/save",0'
new='"/action/vpn-disconnect","/action/save","/action/scan-cache","/action/vpn-kill-on","/action/vpn-kill-off","/action/recovery-on","/action/recovery-off","/action/reconnect20","/action/active-scan20","/action/portal-on20","/action/portal-off20","/action/reboot20","/action/connect20",0'
assert p.count(old)==1
p=p.replace(old,new)
p=p.replace('static void dashboard(void *ssl,const char *path,int post)', r'''static const char *payload; static unsigned int payload_len;
static int length20(char *req){char *p=strstr(req,"\r\n");int len=-1;if(!p)return -1;p+=2;while(*p&&*p!='\r'){char *e=strstr(p,"\r\n");if(!e)return -1;const char *name="content-length:";int match=1;for(int i=0;i<15;i++){if(p+i>=e){match=0;break;}unsigned char c=p[i];if(c>='A'&&c<='Z')c+=32;if(c!=name[i])match=0;}if(match){if(len>=0)return -1;char *q=p+15;while(q<e&&*q==' ')q++;if(q==e)return -1;len=0;for(;q<e;q++){if(*q<'0'||*q>'9')return -1;len=len*10+*q-'0';if(len>256)return -1;}}p=e+2;}return len;}
static void dashboard(void *ssl,const char *path,int post)''')
# replacement uses literal C source escaping
p=p.replace('char req[256]; unsigned int pos=0;', 'char req[512]; unsigned int pos=0; char length[4]={0}; unsigned int z=payload_len; int k=0; if(z>=100)length[k++]=\'0\'+z/100; if(z>=10)length[k++]=\'0\'+(z/10)%10; length[k++]=\'0\'+z%10;')
p=p.replace(r'post?"X-UTR-Action: 1\r\nContent-Length: 0\r\n":"","\r\n",0',r'post?"X-UTR-Action: 1\r\nContent-Length: ":"",post?length:"",post?"\r\n":"","\r\n",0')
p=p.replace('req[pos]=0;','if(payload_len){for(unsigned int i=0;i<payload_len;i++)req[pos++]=payload[i];}req[pos]=0;',1)
old='dashboard(ssl,paths[i],1);matched=1;break;'
new=r'''payload=0;payload_len=0;if(!strncmp(paths[i],"/action/connect20",17)){int len=length20(req);char *body=strstr(req,"\r\n\r\n")+4;int off=body-req;if(len<3||len>256||off+len>=(int)sizeof(req)){reply(ssl,"HTTP/1.1 400 Bad Request\r\nContent-Length: 0\r\nConnection: close\r\n\r\n");matched=1;break;}while(total-off<len){int got=SSL_read(ssl,req+total,len-(total-off));if(got<=0)break;total+=got;}if(total-off!=len){reply(ssl,"HTTP/1.1 400 Bad Request\r\nContent-Length: 0\r\nConnection: close\r\n\r\n");matched=1;break;}payload=body;payload_len=len;}dashboard(ssl,paths[i],1);payload=0;payload_len=0;matched=1;break;'''
assert old in p
p=p.replace(old,new)
assert 'post?length' in p and 'payload_len' in p
Path('gateway.c').write_text(p)

PY2
python3 - <<'PY'
from pathlib import Path
p=Path('gateway.c'); s=p.read_text()
a='"/action/connect20",0'; b='"/action/connect20","/action/display30","/action/profile30","/action/bench30","/action/device30","/action/power30-disabled","/action/power30-auto","/action/power30-forced","/action/queue30-1000","/action/queue30-2048","/action/queue30-4096",0'
assert s.count(a)==1, 'unexpected gateway action list'
s=s.replace(a,b)
a='if(!strncmp(paths[i],"/action/connect20",17))'; b='if(!strncmp(paths[i],"/action/connect20",17)||!strncmp(paths[i],"/action/display30",17)||!strncmp(paths[i],"/action/profile30",17)||!strncmp(paths[i],"/action/bench30",15)||!strncmp(paths[i],"/action/device30",16))'
assert s.count(a)==1, 'unexpected gateway body parser'
s=s.replace(a,b)
s=s.replace("if(len<3||len>256", "if(len<2||len>256")
p.write_text(s)
PY
cat > index.html <<'HTML'
<!doctype html><html lang="en"><meta charset="utf-8"><meta name="viewport" content="width=device-width,initial-scale=1"><title>UTR Enhanced 3.0</title><style>
:root{color-scheme:dark;--bg:#10151d;--panel:#1a2330;--line:#354152;--muted:#a6b6ca;--blue:#83b8ff;--green:#65d6a6}*{box-sizing:border-box}body{margin:0;background:var(--bg);color:#eef4fc;font:14px system-ui,sans-serif}aside{position:fixed;width:210px;inset:0 auto 0 0;padding:25px 16px;background:var(--panel);border-right:1px solid var(--line)}h1{font-size:20px;margin:0}small,.muted{color:var(--muted)}nav{display:grid;gap:8px;margin-top:28px}button{font:inherit;color:inherit;background:#293d58;border:1px solid #557299;border-radius:7px;padding:10px;cursor:pointer}nav button{text-align:left;background:transparent;border:0}nav button.active{background:#293d58;color:var(--blue)}main{margin-left:210px;padding:24px;max-width:1450px}header{display:flex;justify-content:space-between;align-items:center;margin-bottom:24px}h2{font-size:22px;margin:0}h3{font-size:15px;color:var(--blue);margin:0 0 14px}.grid{display:grid;grid-template-columns:repeat(auto-fit,minmax(min(100%,290px),1fr));gap:15px}section{background:var(--panel);border:1px solid var(--line);padding:20px;border-radius:12px;min-width:0}.metric{font-size:28px;font-weight:700}canvas{width:100%;height:135px;display:block;margin:12px 0}label{display:flex;justify-content:space-between;align-items:center;padding:12px 0;border-bottom:1px solid var(--line)}input{width:22px;height:22px;accent-color:var(--blue)}table{width:100%;border-collapse:collapse;text-align:left}td,th{padding:10px 8px;border-bottom:1px solid var(--line);white-space:nowrap}th{color:var(--muted);font-weight:500}.scroll{overflow:auto}.wide{grid-column:1/-1}.kv{display:grid;grid-template-columns:1fr 1fr;gap:12px;margin:12px 0}.kv span:nth-child(odd){color:var(--muted)}pre{white-space:pre-wrap;overflow-wrap:anywhere;font:12px/1.5 monospace}button:disabled,input:disabled{opacity:.5}.good{color:var(--green)}.bad{color:#fbbf24}#notice{white-space:pre-wrap;margin:15px 0;color:var(--blue)}[hidden]{display:none!important}@media(max-width:720px){aside{position:static;width:auto;padding:15px}nav{display:flex;overflow:auto;margin-top:12px}nav button{white-space:nowrap}main{margin:0;padding:14px}header{gap:10px}h2{font-size:19px}}

:root[data-theme=light]{color-scheme:light;--bg:#edf2f7;--panel:#fff;--line:#cbd5e1;--muted:#475569;--blue:#185ca8;--green:#087749} :root[data-theme=light] body{color:#182536} :root[data-theme=light] button{background:#e3edf9;color:#182536} :root[data-theme=light] nav button{background:transparent} :root[data-theme=light] nav button.active{background:#dceafe;color:#185ca8} .kv{grid-template-columns:minmax(95px,1fr) minmax(0,1.2fr)} .kv span{overflow-wrap:anywhere} .toolbar{display:flex;gap:8px;flex-wrap:wrap;margin:12px 0} .metric{font-variant-numeric:tabular-nums} summary{cursor:pointer;color:var(--muted);margin-top:12px} .scroll{max-width:100%} .grid{grid-template-columns:repeat(auto-fit,minmax(min(100%,310px),1fr))} .tag{font-size:12px;color:var(--muted)} canvas{height:170px} #health{max-width:55%;text-align:right} .good{font-weight:600} :root[data-theme=light] .bad{color:#a45b00}

:root{--bg:#0c1320;--panel:#152132;--line:#2b3b50;--blue:#84bfff;--muted:#a4b4c8}aside{width:236px;padding:24px 18px;background:linear-gradient(165deg,var(--panel),var(--bg));overflow-y:auto}main{margin-left:236px;padding:32px;max-width:1600px}nav button{display:flex;align-items:center;gap:12px;font-weight:550;padding:12px;border-radius:9px}nav button svg,h3 svg{width:20px;height:20px;flex:none}nav button.active{box-shadow:inset 3px 0 var(--blue)}section{box-shadow:0 5px 18px #0001;padding:22px}h3{display:flex;align-items:center;gap:9px;color:inherit;font-size:16px}h3 svg{color:var(--blue)}header{border-bottom:1px solid var(--line);padding-bottom:18px}h2{font-size:28px;letter-spacing:-.5px}.metric{font-size:32px;letter-spacing:-1px}button:hover{filter:brightness(1.15)}button:focus-visible,input:focus-visible,select:focus-visible{outline:2px solid var(--blue)}.field{display:block;border:0;padding:8px 0}.field input,.field select{display:block;width:100%;height:auto;margin-top:7px;background:var(--bg);color:inherit;border:1px solid var(--line);border-radius:7px;padding:10px;font:inherit}.callout{border-left:3px solid var(--blue);padding:10px 14px;background:var(--bg);border-radius:6px;line-height:1.5}.brand{display:flex;align-items:center;gap:10px}.brand svg{width:30px;height:30px;color:var(--blue)}@media(max-width:720px){aside{width:auto;padding:14px;overflow:visible}main{margin:0;padding:14px}nav button{gap:6px;padding:9px}nav button svg{width:17px;height:17px}h2{font-size:21px}}
.topology{display:flex;align-items:center;justify-content:space-around;gap:12px;padding:15px 0}.topology>div{display:grid;justify-items:center;gap:8px;text-align:center;min-width:0}.statusicon{display:grid;place-items:center;width:58px;height:58px;border:1px solid var(--line);border-radius:18px;color:var(--blue);background:var(--bg)}.statusicon svg{width:30px;height:30px}.connector{color:var(--muted);font-size:24px}.topology small{overflow-wrap:anywhere}.callout[hidden]{display:none}@media(max-width:500px){.statusicon{width:42px;height:42px}.statusicon svg{width:23px;height:23px}.connector{font-size:16px}.topology{gap:5px}} 
/* Compact, locally rendered status console */
:root{--cyan:#35c9ee;--purple:#b19aff;--amber:#f6bd60;--red:#f87583;--green:#54d6a0}aside{width:202px;padding:14px 10px}main{margin-left:202px;padding:16px 18px;max-width:none}nav{gap:3px;margin-top:15px}nav button{padding:8px 9px;gap:9px;font-size:13px}header{margin-bottom:11px;padding-bottom:10px}h2{font-size:23px}h3{font-size:14px;margin-bottom:9px;gap:7px}section{padding:13px 15px;border-radius:9px;box-shadow:none;align-self:start}.grid{gap:10px;grid-template-columns:repeat(auto-fit,minmax(min(100%,255px),1fr));align-items:start}.kv{gap:6px 10px;margin:8px 0;font-size:13px}.metric{font-size:26px;letter-spacing:-.4px}td,th{padding:6px 8px;font-size:12px}.topology{padding:4px 0;gap:8px}.topology>div{gap:4px}.statusicon{width:40px;height:40px;border-radius:11px}.statusicon svg{width:23px;height:23px}.connector{font-size:18px}.topology>div:first-child .statusicon{color:var(--green)}.topology>div:last-child .statusicon{color:var(--cyan)}#notice{margin:5px 0}#notice:empty{display:none}.toolbar{margin:7px 0;gap:6px}button{padding:7px 10px}label{padding:8px 0}.field{padding:5px 0}.field input,.field select{padding:7px;margin-top:4px}canvas{height:115px;margin:5px 0}p{margin:7px 0}details{margin-top:6px}.callout{padding:7px 10px}.accent-cyan h3 svg,.accent-cyan .metric{color:var(--cyan)}.accent-vpn h3 svg{color:var(--purple)}.accent-health h3 svg{color:var(--amber)}.accent-local h3 svg{color:var(--green)}.display-preview{max-width:240px;aspect-ratio:240/135;background:#080e18;color:#f4f8ff;border:5px solid #344459;border-radius:13px;padding:9px 12px;display:grid;align-content:space-between;gap:5px;margin:12px auto;font-size:12px}.display-preview strong{font-size:22px;line-height:1.1}.display-preview .display-accent{color:var(--display-color,#56aaff)}.formgrid{display:grid;grid-template-columns:repeat(auto-fit,minmax(125px,1fr));gap:6px 10px}.caprow{display:flex;justify-content:space-between;gap:10px;border-bottom:1px solid var(--line);padding:6px 0}.caprow span:last-child{color:var(--muted);text-align:right}.meter30{height:6px;background:var(--line);border-radius:8px;overflow:hidden;margin:5px 0}.meter30 i{display:block;height:100%;background:var(--cyan);width:0;transition:width .2s}.warning30{color:var(--amber)}:root[data-theme=light]{--cyan:#087da1;--purple:#7147c4;--amber:#a45e00;--green:#087749;--red:#ba253e}@media(max-width:720px){aside{width:auto;padding:10px;position:static}main{margin:0;padding:10px}nav{margin-top:8px}nav button{padding:7px;gap:5px}.grid{grid-template-columns:repeat(auto-fit,minmax(min(100%,230px),1fr))}section{padding:12px}header{margin-bottom:8px}h2{font-size:20px}}</style><aside><div class="brand"><svg viewBox="0 0 24 24" fill="none" stroke="currentColor" stroke-width="1.7"><rect x="2" y="10" width="20" height="10" rx="3"/><path d="M6 10V4m12 6V4M6 15h2m3 0h2m3 0h2"/></svg><h1>UTR Enhanced</h1></div><small>Local administration · 3.0 preview</small><nav id="nav"></nav><div class="toolbar"><button id="theme">Light / dark</button></div><p id="sidevpn" class="muted">VPN status pending</p></aside><main><header><h2 id="heading">Overall Status</h2><small id="health">Connecting…</small></header><div id="notice" role="status"></div>
<div class="grid" data-page="Overall Status"><section class="wide"><h3>Connection at a glance</h3><div class="topology"><div><span class="statusicon" data-status-icon="Internet"></span><strong>Internet</strong><small id="stInternet">Checking…</small></div><span class="connector">→</span><div><span class="statusicon" data-status-icon="Overall Status"></span><strong>Travel Router</strong><small id="stRouter">Checking…</small></div><span class="connector">→</span><div><span class="statusicon" data-status-icon="Wireless"></span><strong>Clients</strong><small id="stClients">Checking…</small></div></div><p id="stWarning" class="callout" hidden></p></section><section><h3>Internet uplink</h3><div class="metric" id="stUplink">—</div><div class="kv" id="stWan"></div></section><section><h3>VPN protection</h3><div class="metric" id="stVPN">—</div><div class="kv" id="stTunnel"></div></section><section><h3>Live traffic</h3><div class="metric" id="stTraffic">—</div><small>Active WAN interface · current sample</small></section><section><h3>System health</h3><div class="kv" id="stSystem"></div></section><section><h3>Local network</h3><div class="kv" id="stLocal"></div></section><section><h3>Connection health</h3><div class="kv" id="stHealth"></div></section></div>
<div class="grid" data-page="Overview" hidden><section><h3>CPU utilization</h3><div class="metric" id="cpuval">—</div><canvas id="cpu" width="600" height="160"></canvas><small id="cpusummary"></small></section><section><h3>Memory utilization</h3><div class="metric" id="memval">—</div><canvas id="mem" width="600" height="160"></canvas><small id="memsummary"></small></section><section><h3>Uplink throughput</h3><div class="metric" id="netval">—</div><canvas id="net" width="600" height="160"></canvas><small>Blue: receive · Green: transmit · Mbps</small></section><section><h3>Router</h3><div class="kv" id="syskv"></div></section><section><h3>Internet</h3><div class="kv" id="overviewuplink"></div></section><section><h3>Teleport</h3><div class="kv" id="overviewvpn"></div></section></div>
<div class="grid" data-page="Wireless" hidden><section><h3>Network visibility</h3><label>Hide 2.4 GHz<input id="hide24" type="checkbox" data-setting="hide24"></label><label>Hide 5 GHz<input id="hide5" type="checkbox" data-setting="hide5"></label><div class="kv" id="radiokv"></div><small>Changes can interrupt wireless clients. Save under System to retain settings.</small></section><section class="wide"><h3>Connected wireless stations</h3><div class="scroll"><table><thead><tr><th>Device</th><th>Band</th><th>MAC</th><th>IP address</th><th>Channel</th><th>TX rate</th><th>RX rate</th><th>Signal</th></tr></thead><tbody id="clients"></tbody></table></div><details><summary>Driver diagnostics</summary><pre id="rawclients"></pre></details></section></div>
<div class="grid" data-page="Internet" hidden><section><h3>Active uplink</h3><div class="kv" id="uplinkkv"></div><details><summary>Driver details</summary><pre id="rawuplink"></pre></details></section><section><h3>WAN/LAN performance</h3><label>WAN GRO<input id="gro0" type="checkbox" data-setting="gro0"></label><label>LAN GRO<input id="gro1" type="checkbox" data-setting="gro1"></label><div class="kv" id="linkkv"></div><details><summary>Driver output</summary><pre id="gro"></pre></details></section></div>
<div class="grid" data-page="Teleport" hidden><section><h3>Tunnel status</h3><div class="metric" id="vpnstate">—</div><div class="kv" id="vpnkv"></div><button data-action="vpn-retry">Retry connection</button> <button data-action="vpn-disconnect">Disconnect</button><p class="muted">Disconnect may send traffic outside the tunnel if killswitch is off.</p><div class="toolbar"><button data-action="vpn-kill-on">Enable killswitch</button><button data-action="vpn-kill-off">Disable killswitch</button></div><div class="toolbar"><button data-action="recovery-on">Enable automatic retry</button><button data-action="recovery-off">Disable automatic retry</button></div><div class="kv" id="recoverykv"></div><small>Recovery requires a previously connected tunnel, an open uplink and killswitch enabled. Manual disconnect disarms recovery.</small></section><section><h3>Saved VPN profiles</h3><div id="vpnProfiles30" class="kv"></div><form id="vpnProfileForm30"><label class="field">Profile<select id="vpnSelect30"><option value="">No profile selected</option></select></label><button type="submit">Connect selected profile</button></form><small>Native WireGuard, OpenVPN and Teleport profiles when the API exposes a recognized ID, name and type. No configuration secrets are sent to the browser. Connecting can replace the active VPN.</small></section></div>
<div class="grid" data-page="System" hidden><section><h3>Configuration</h3><p class="muted">Settings apply immediately. Save writes them to flash. Unsaved settings may be lost on reboot.</p><button data-action="save">Save settings to flash</button> <button id="refresh">Refresh now</button><p><button id="export">Download diagnostic snapshot</button></p><small>Snapshot contains local network identifiers; keep it private. It is not a restorable configuration backup.</small></section><section><h3>System details</h3><div class="kv" id="systemkv"></div><details><summary>Raw system data</summary><pre id="system"></pre><pre id="memory"></pre></details><p class="muted">Stock firmware. No external services.</p></section></div><div class="grid" data-page="Diagnostics" hidden><section><h3>Connection health</h3><div class="kv" id="diagkv"></div><details><summary>Probe output</summary><pre id="diagnostics">Waiting for sample</pre></details><small>Router-originated probes every 60 seconds; not proof of client VPN routing.</small></section><section><h3>Recovery policy</h3><pre id="healthmode"></pre><p class="muted">Monitor-only by default. Native UniFi remains responsible for uplink selection and captive portals.</p></section><section class="wide"><h3>Boot milestones</h3><div class="kv" id="bootkv"></div><details><summary>Kernel events</summary><pre id="boot"></pre></details><small>Kernel timestamps; first observed association is not necessarily AP readiness.</small></section></div><div class="grid" data-page="Performance" hidden><section class="wide"><h3>Interface accounting since interface creation</h3><div class="scroll"><table><thead><tr><th>Network interface</th><th>Received</th><th>Sent</th><th>RX errors</th><th>TX errors</th><th>RX drops</th><th>TX drops</th></tr></thead><tbody id="ifstats"></tbody></table></div><small>Totals may overlap across interfaces; not billable usage or per-device accounting.</small></section><section><h3>Kernel resources</h3><div class="kv" id="resourcekv"></div><details><summary>Kernel output</summary><pre id="resources"></pre></details></section><section><h3>Radio information</h3><div class="scroll"><table><thead><tr><th>Radio</th><th>Channel</th><th>Signal</th><th>SNR</th></tr></thead><tbody id="radiotable"></tbody></table></div><details><summary>Driver output</summary><pre id="radioinfo"></pre></details></section></div><div class="grid" data-page="Travel" hidden><section class="wide"><h3>Connect to a wireless uplink</h3><p class="callout">Uses the native UniFi connection API. Changing uplink can interrupt internet and VPN traffic. Credentials are sent in an authenticated HTTPS POST body, not a URL.</p><label class="field">Network name (SSID)<input id="ssid20" autocomplete="off" maxlength="32"></label><label class="field">Security<select id="security20"><option value="open">Open network</option><option value="psk">Personal WPA / WPA2 / WPA3</option></select></label><label class="field">Network password<input id="psk20" type="password" autocomplete="new-password" maxlength="64"></label><div class="toolbar"><button id="connect20">Connect</button><button data-action="reconnect20">Reconnect current uplink</button><button data-action="active-scan20">Request active scan</button></div><small>Active scanning can interrupt traffic; cached results may lag. Enterprise setup remains in UniFi.</small></section><section><h3>Captive portal</h3><pre id="portal20">Waiting for status</pre><button data-action="portal-on20">Force detection (10 minutes)</button> <button data-action="portal-off20">Clear override</button><p>After forcing detection, open a new browser tab to <a href="http://neverssl.com" target="_blank" rel="noopener noreferrer">an HTTP page</a> to trigger the network's login. Never enter credentials on an unexpected portal.</p></section><section class="wide"><h3>Nearby wireless networks — cached discovery</h3><div class="toolbar"><button data-action="scan-cache">Read current scan cache</button></div><p class="muted" id="scanage">No cache collected yet.</p><div class="scroll"><table><thead><tr><th>Network</th><th>Band</th><th>Channel</th><th>Signal</th><th>Security</th><th>BSSID</th></tr></thead><tbody id="scanrows"></tbody></table></div><small>Reads existing driver scan results without initiating an active scan. Results may be stale or empty. Use the active scan or connection form above when needed.</small></section><section><h3>Connection readiness</h3><div class="kv" id="travelkv"></div><p class="muted">A captive portal may require signing in through the native UniFi workflow. Router-originated probes do not establish whether client traffic uses Teleport.</p></section><section><h3>Session usage</h3><div class="kv" id="sessionkv"></div><button id="sessionreset">Reset session counters</button><p class="muted">Browser-session estimates, reset on refresh or interface change. Not provider billing or per-device usage.</p></section><section class="wide"><h3>Travel notes</h3><p class="muted">Keep a reminder of the hotel or ship network and login procedure. Stored only in this browser. Do not enter passwords or invitation tokens.</p><textarea id="travelnotes" maxlength="1000" rows="4" style="width:100%;background:var(--bg);color:inherit;border:1px solid var(--line);border-radius:7px;padding:10px"></textarea><div class="toolbar"><button id="notesave">Save notes locally</button></div></section></div>
<div class="grid" data-page="Administration" hidden><section><h3>SSH access</h3><div class="kv" id="ssh20"></div><p class="callout">Native SSH enablement and persistent password changes remain in UniFi. The watchdog attempts to restore existing authorized public keys. Do not disable your recovery access.</p></section><section><h3>Security and certificates</h3><p>HTTPS is restricted to the LAN. Keep the private certificate key and backups off shared systems.</p><button id="certhelp20">Certificate trust instructions</button><p id="certtext20" class="muted"></p></section><section><h3>Router maintenance</h3><button data-action="save">Save settings to flash</button><p><button data-action="reboot20">Restart router</button></p><small>Restart interrupts all connections. No factory reset is exposed.</small></section></div></main><div class="grid" data-page="Display" hidden><section><h3>Physical display preview</h3><div class="display-preview" id="lcdPreview"><span class="display-accent">UTR ENHANCED · PREVIEW</span><strong id="lcdUplink">Waiting</strong><span id="lcdVpn">VPN unknown</span><span id="lcdTraffic">— Mbps</span></div><small>Browser concept preview only. Stock display content is unchanged. Actual framebuffer access must be validated.</small><div class="kv" id="fb30"></div></section><section><h3>Native display settings</h3><div id="lcmUnavailable" class="callout" hidden>Native display API unavailable on this firmware.</div><form id="lcdForm"><div class="formgrid"><label class="field">Brightness (%)<input id="lcdBrightness" type="number" min="1" max="100" required></label><label class="field">Timeout (seconds)<input id="lcdTimeout" type="number" min="20" max="300" required></label><label class="field">Theme<select id="lcdTheme"><option>blue</option><option>aqua</option><option>green</option><option>pink</option><option>yellow</option><option>orange</option><option>purple</option></select></label><label class="field">Motion sensitivity<input id="lcdMotion" type="number" min="1" max="5" required></label><label class="field">Night mode begins<input id="lcdStart" type="time" required></label><label class="field">Night mode ends<input id="lcdEnd" type="time" required></label><label class="field">Time zone (IANA or auto)<input id="lcdZone" maxlength="64" required></label></div><label>Raise to wake<input id="lcdWake" type="checkbox"></label><div class="toolbar"><button type="submit">Apply native display settings</button><button type="button" id="lcdReload">Reload settings</button></div></form><small>Equal night-mode times disable night mode. The native firmware owns persistence.</small></section></div>
<div class="grid" data-page="Advanced" hidden><section><h3>Native device settings</h3><form id="deviceForm30"><label class="field">Device name (1–16 ASCII characters)<input id="deviceName30" maxlength="16" required pattern="[A-Za-z0-9_. -]{1,16}"></label><button type="submit">Apply device name</button></form><div class="kv" id="powerkv30"></div><div class="toolbar" id="powerButtons30"><button data-action="power30-disabled">Normal</button><button data-action="power30-auto">Auto</button><button data-action="power30-forced">Low power</button></div><small>Power mode changes are available only when native firmware reports support.</small></section><section><h3>Router-originated throughput benchmark</h3><form id="benchForm30"><label class="field">Private IPv4 iperf3 server<input id="benchHost30" placeholder="192.168.2.4" required maxlength="15"></label><div class="formgrid"><label class="field">Streams<select id="benchStreams30"><option>1</option><option>4</option></select></label><label class="field">Direction<select id="benchDir30"><option value="send">Send</option><option value="receive">Receive</option></select></label></div><button type="submit">Run 10-second benchmark</button></form><pre id="benchResult30">No benchmark run</pre><small>Uses an existing iperf3 server on a private IP, TCP port 5201. Tests router-originated traffic, not client forwarding throughput. Can temporarily increase latency.</small></section><section><h3>Remembered Wi-Fi networks</h3><div id="savedWifi30"></div><small>Names only, when the native API exposes a recognized SSID field. To connect use the Travel page and supply credentials if required.</small></section><section><h3>Network capabilities</h3><div id="caps30"></div><small>Detected utilities, not proof of support for every operation.</small></section><section><h3>Packet queue tuning</h3><div class="kv" id="queue30"></div><div class="toolbar"><button data-action="queue30-1000">Default (1000)</button><button data-action="queue30-2048">2048</button><button data-action="queue30-4096">4096</button></div><small>Runtime-only experimental values. No established routing improvement; reboot restores stock settings.</small></section><section class="wide"><h3>Routing and firewall inspection</h3><div class="formgrid"><div><details><summary>IPv4 routing tables</summary><pre id="routes30"></pre></details><details><summary>Policy routing</summary><pre id="rules30"></pre></details><details><summary>IPv6 routes</summary><pre id="ipv630"></pre></details></div><div><details><summary>Firewall input counters</summary><pre id="firewall30"></pre></details><details><summary>Queue disciplines</summary><pre id="qdisc30"></pre></details><details><summary>DHCP leases</summary><pre id="leases30"></pre></details></div></div><small>Read-only inspection. Stock firewall and routing ownership is retained.</small></section><section><h3>Radio driver capabilities</h3><pre id="radio30"></pre><small>Read-only, with no SSID keys or wireless credentials.</small></section><section><h3>Development and recovery</h3><p>Native SSH and VPN profile mutation are not enabled until their persistence and response formats are verified. Use the existing UniFi app and SSH for these functions.</p><button id="export30">Export advanced diagnostic snapshot</button></section></div>
<script>
'use strict';const icons={"Overview": "<rect x=\"3\" y=\"3\" width=\"7\" height=\"7\" rx=\"1\"/><rect x=\"14\" y=\"3\" width=\"7\" height=\"7\" rx=\"1\"/><rect x=\"3\" y=\"14\" width=\"7\" height=\"7\" rx=\"1\"/><rect x=\"14\" y=\"14\" width=\"7\" height=\"7\" rx=\"1\"/>", "Wireless": "<path d=\"M2 8a16 16 0 0 1 20 0M5 12a11 11 0 0 1 14 0M9 16a5 5 0 0 1 6 0\"/><circle cx=\"12\" cy=\"20\" r=\"1\"/>", "Internet": "<circle cx=\"12\" cy=\"12\" r=\"9\"/><ellipse cx=\"12\" cy=\"12\" rx=\"4\" ry=\"9\"/><path d=\"M3 12h18\"/>", "Teleport": "<path d=\"M12 2 21 6v6c0 5-5 8-9 10-4-2-9-5-9-10V6zM8 12l3 3 5-6\"/>", "Diagnostics": "<path d=\"M2 12h5l3-8 4 16 3-8h5\"/>", "Performance": "<path d=\"M4 19a9 9 0 1 1 16 0M12 14l5-6\"/><circle cx=\"12\" cy=\"14\" r=\"1\"/>", "Travel": "<rect x=\"4\" y=\"7\" width=\"16\" height=\"14\" rx=\"2\"/><path d=\"M9 7V3h6v4M8 7v14M16 7v14\"/>", "System": "<rect x=\"3\" y=\"4\" width=\"18\" height=\"16\" rx=\"2\"/><path d=\"M7 9l3 3-3 3M13 15h4\"/>", "Administration": "<circle cx=\"8\" cy=\"8\" r=\"4\"/><path d=\"M11 11l10 10m-3-3 3-3m-6 0 3-3\"/>"};Object.assign(icons,{Display:'<rect x="2" y="3" width="20" height="14" rx="2"/><path d="M8 21h8m-4-4v4"/>',Advanced:'<path d="M4 6h16M4 12h16M4 18h16"/><circle cx="9" cy="6" r="2"/><circle cx="15" cy="12" r="2"/><circle cx="8" cy="18" r="2"/>',Traffic:'<path d="M7 3v18m-4-4 4 4 4-4M17 21V3m-4 4 4-4 4 4"/>',Health:'<path d="M2 12h5l3-7 4 14 3-7h5"/>',Clients:'<circle cx="9" cy="8" r="3"/><path d="M3 21v-3a6 6 0 0 1 12 0v3m2-16a3 3 0 0 1 0 6m0 4a5 5 0 0 1 4 6"/>'});
function icon(n){return '<svg viewBox="0 0 24 24" fill="none" stroke="currentColor" stroke-width="1.7" stroke-linecap="round" stroke-linejoin="round" aria-hidden="true">'+(icons[n]||icons.System)+'</svg>'}const $=id=>document.getElementById(id);let busy=false,last=null,hist={cpu:[],mem:[],net:[]};const settings=['hide24','hide5','gro0','gro1'];icons['Overall Status']=icons.Overview;for(const p of ['Overall Status','Overview','Wireless','Internet','Teleport','Diagnostics','Performance','Travel','System','Administration','Display','Advanced']){let b=document.createElement('button');b.innerHTML=icon(p)+"<span></span>";b.lastChild.textContent=p;b.onclick=()=>{document.querySelectorAll('[data-page]').forEach(x=>x.hidden=x.dataset.page!==p);document.querySelectorAll('nav button').forEach(x=>x.classList.toggle('active',x===b));$('heading').textContent=p};$('nav').append(b)}$('nav').firstChild.click();for(const e of document.querySelectorAll('[data-status-icon]'))e.innerHTML=icon(e.dataset.statusIcon);
function kv(id,rows){let e=$(id);e.replaceChildren();for(const [a,b] of rows){for(const t of [a,b]){let s=document.createElement('span');s.textContent=t??'—';e.append(s)}}}function bytes(n){if(!Number.isFinite(+n))return '—';let i=0,v=+n;while(v>=1024&&i<3){v/=1024;i++}return v.toFixed(i?1:0)+' '+['B','KiB','MiB','GiB'][i]}
function chart(id,values,max){let c=$(id),x=c.getContext('2d'),w=c.width,h=c.height,L=48,B=22,T=9;x.clearRect(0,0,w,h);x.font='17px system-ui';x.fillStyle=getComputedStyle(document.documentElement).getPropertyValue('--muted');x.strokeStyle=getComputedStyle(document.documentElement).getPropertyValue('--line');for(let i=0;i<=4;i++){let y=T+(h-B-T)*i/4;x.beginPath();x.moveTo(L,y);x.lineTo(w-5,y);x.stroke();x.fillText((max*(1-i/4)).toFixed(max<10?1:0),2,y+4)}x.fillText('~4 min ago',L,h-2);x.fillText('now',w-35,h-2);let lines=Array.isArray(values[0])?values[0].map((_,i)=>values.map(v=>v[i])):[values];lines.forEach((line,j)=>{x.strokeStyle=['#83b8ff','#65d6a6'][j];x.lineWidth=2;x.beginPath();line.forEach((v,i)=>{let a=L+(59-line.length+1+i)*(w-L-5)/59,b=T+(h-B-T)*(1-Math.max(0,Math.min(1,v/max)));i?x.lineTo(a,b):x.moveTo(a,b)});x.stroke()})}function push(id,v,max){let a=hist[id];a.push(v);if(a.length>60)a.shift();chart(id,a,max||Math.max(1,...a.flat())*1.1)}function avg(a){return a.length?(a.reduce((x,y)=>x+y,0)/a.length).toFixed(1):'—'}
function blocks(t){let b={};for(let part of t.split(/^@@ /m).slice(1)){let n=part.indexOf('\n');b[part.slice(0,n)]=part.slice(n+1).trim()}return b}function stations(raw,arp,names={}){let band='—',rows=[];for(let l of raw.split('\n')){if(l==='ath0'||l==='ath1'){band=l==='ath0'?'2.4 GHz':'5 GHz';continue}let a=l.trim().split(/\s+/);if(!/^([0-9a-f]{2}:){5}[0-9a-f]{2}$/i.test(a[0]))continue;rows.push([names[a[0].toLowerCase()]||"Unknown device",band,a[0],arp[a[0].toLowerCase()]||'—',a[2],a[3],a[4],a[5]+' dBm'])}let e=$('clients');e.replaceChildren();if(!rows.length)rows=[['No stations reported','—','—','—','—','—','—','—']];for(let r of rows){let tr=document.createElement('tr');for(let v of r){let td=document.createElement('td');td.textContent=v??'—';tr.append(td)}e.append(tr)}}
async function refresh(){if(busy)return;busy=true;try{let r=await fetch('/status',{cache:'no-store'});if(!r.ok)throw Error('HTTP '+r.status);let b=blocks(await r.text());for(const k of ['system','memory','gro'])$(k).textContent=b[k]||'Unavailable';$('rawclients').textContent=b.clients||'';$('rawuplink').textContent=b.uplink||'';let cfg=Object.fromEntries((b.settings||'').split('\n').map(l=>l.split('=')));for(let k of settings){$(k).checked=cfg[k]==='1';$(k).disabled=!(k in cfg)}let m=Object.fromEntries((b.memory||'').split('\n').map(l=>[l.split(':')[0],parseInt(l.split(':')[1])]));let pct=100*(1-m.MemAvailable/m.MemTotal);if(Number.isFinite(pct)){$('memval').textContent=pct.toFixed(1)+'%';$('memsummary').textContent=bytes(m.MemAvailable*1024)+' available / '+bytes(m.MemTotal*1024);push('mem',pct,100)}let c=(b.cpu||'').split(/\s+/).slice(1,9).map(Number),n=(b.net||'').split(/\s+/),now=performance.now()/1000,sum=c.reduce((a,v)=>a+v,0),idle=c[3]+c[4];if(last&&sum>last.sum){let u=100*(1-(idle-last.idle)/(sum-last.sum));$('cpuval').textContent=u.toFixed(1)+'%';push('cpu',u,100);$('cpusummary').textContent='Average '+avg(hist.cpu)+'% · Peak '+Math.max(...hist.cpu).toFixed(1)+'%'}if(last&&n.length===3&&n[0]===last.iface&&+n[1]>=last.rx&&+n[2]>=last.tx){let rx=(+n[1]-last.rx)*8/(now-last.time)/1e6,tx=(+n[2]-last.tx)*8/(now-last.time)/1e6;$('netval').textContent=rx.toFixed(2)+' ↓ / '+tx.toFixed(2)+' ↑ Mbps';push('net',[rx,tx])}last={sum,idle,iface:n[0],rx:+n[1],tx:+n[2],time:now};let sys=(b.system||'').split('\n');kv('syskv',[['Firmware',sys[0]],['Uptime',duration(parseFloat(b.uptime10))],['Architecture',sys[2]]]);let u=b.uplink||'',route=u.split('\n')[0],iface=route.match(/dev (\S+)/)?.[1],gw=route.match(/via (\S+)/)?.[1],src=route.match(/src (\S+)/)?.[1];let lines=u.split('\n'),signal=lines.filter(l=>l.includes('Signal level=')).at(-1)?.match(/Signal level=(-?\d+)/)?.[1];let ur=[['Connection',ifaceName(iface)],['Gateway',gw],['Address',src]];let active=radioRows(b.radioinfo||'').find(x=>x.id===iface);if(active&&active.signal!==null)ur.push(['Signal',active.signal+' dBm'],['Signal quality',quality(active.signal)],['SNR',active.snr===null?'—':active.snr+' dB']);kv('uplinkkv',ur);kv('overviewuplink',ur);let v={};try{v=JSON.parse(b.vpn)}catch{}let state=v.connected?'Connected':v.connecting?'Connecting':v.success?'Disconnected':'Unavailable';$('vpnstate').textContent=state;$('vpnstate').className='metric '+(v.connected?'good':'bad');$('sidevpn').textContent='Teleport: '+state;let age=v.stats?.last_handshake?duration(Math.max(0,Math.round(Date.now()/1000-v.stats.last_handshake)))+' ago':'—';let vr=[['Status',state],['Killswitch',v.killswitch_enabled===true?'On':v.killswitch_enabled===false?'Off':'—'],['Received',bytes(v.stats?.rx_bytes)],['Sent',bytes(v.stats?.tx_bytes)],['Handshake',age]];kv('vpnkv',vr);kv('overviewvpn',vr);kv('radiokv',[['2.4 GHz actual',b.wireless?.match(/ath0\s+get_hide_ssid:([01])/)?.[1]==='1'?'Hidden':b.wireless?.match(/ath0\s+get_hide_ssid:0/)?'Visible':'—'],['5 GHz actual',b.wireless?.match(/ath1\s+get_hide_ssid:([01])/)?.[1]==='1'?'Hidden':b.wireless?.match(/ath1\s+get_hide_ssid:0/)?'Visible':'—']]);let arp={};for(let l of (b.arp||'').split('\n')){let a=l.trim().split(/\s+/);if(a[5]==='br-lan'&&a[2]==='0x2')arp[a[3].toLowerCase()]=a[0]}let names={};for(let line of (b.lease10||'').split('\n')){let a=line.split(/\s+/);if(a.length===3&&a[2]!=='*')names[a[0].toLowerCase()]=a[2]}stations(b.clients||'',arp,names);enhance(b);travelUpdate(b,v);update20(b);update30(b);for(const k of ['diagnostics','healthmode','boot','resources','radioinfo'])$(k).textContent=b[k]||'Unavailable';let it=$('ifstats');it.replaceChildren();for(let l of (b.interfaces||'').split('\n')){let a=l.trim().split(/\s+/);if(a.length!==7)continue;let tr=document.createElement('tr');for(let v of [ifaceName(a[0]),bytes(a[1]),bytes(a[2]),...a.slice(3)]){let td=document.createElement('td');td.textContent=v;tr.append(td)}it.append(tr)}$('health').textContent='Updated ' +new Date().toLocaleTimeString()}catch(e){$('health').textContent='Unavailable: '+e.message}finally{busy=false}}
async function action(a){if(busy){$('notice').textContent='A refresh is running; try again in a moment.';return;}if(['reboot20','reconnect20','active-scan20','portal-on20','portal-off20'].includes(a)&&!confirm('This operation may interrupt network access. Continue?'))return;if(a.startsWith('power30-')&&!confirm('Apply native radio power mode? Connectivity may briefly change.'))return;if(a==='vpn-disconnect'&&!confirm('Disconnect Teleport? Traffic may leave the tunnel.'))return;if(a==='save'&&!confirm('Save settings to flash?'))return;if(a==='vpn-kill-off'&&!confirm('Disable killswitch? Traffic may escape the VPN.'))return;if(a==='vpn-kill-on'&&!confirm('Enable killswitch? Internet may stop if Teleport disconnects.'))return;busy=true;document.querySelectorAll('button,input').forEach(e=>e.disabled=true);try{let r=await fetch('/action/'+a,{method:'POST',headers:{'X-UTR-Action':'1'}});$('notice').textContent=(r.ok?'Completed: ':'Failed: ')+a+' · '+await r.text()}catch(e){$('notice').textContent=e.message}finally{busy=false;document.querySelectorAll('button,input').forEach(e=>e.disabled=false);refresh()}}for(let e of document.querySelectorAll('[data-setting]'))e.onchange=()=>action(e.dataset.setting+'-'+(e.checked?'1':'0'));for(let e of document.querySelectorAll('[data-action]'))e.onclick=()=>action(e.dataset.action);$('refresh').onclick=refresh;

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


function update20(b){$('portal20').textContent=b.portal20||'Unavailable';kv('ssh20',[['Native service',b.ssh20||'Unknown'],['Account','ui'],['Port','22']]);let v={};try{v=JSON.parse(b.vpn)}catch{}let iface=(b.net||'').split(/\s+/)[0],route=(b.uplink||'').split('\n')[0],gw=route.match(/via (\S+)/)?.[1],ip=route.match(/src (\S+)/)?.[1],rr=radioRows(b.radioinfo||'').find(x=>x.id===iface),ssid=(b.ssid20||'').split('\n').find(l=>l.startsWith(iface+' '))?.slice(iface.length+1),state=v.internet_state||'Unknown';let wireless=new Set((b.clients||'').split('\n').map(l=>l.trim().split(/\s+/)[0]).filter(x=>/^([0-9a-f]{2}:){5}[0-9a-f]{2}$/i.test(x)).map(x=>x.toLowerCase()));let arp=new Set((b.arp||'').split('\n').map(l=>l.trim().split(/\s+/)).filter(a=>a[5]==='br-lan'&&a[2]==='0x2').map(a=>a[3].toLowerCase()));$('stInternet').textContent=state==='open'?'Open uplink':state;$('stRouter').textContent='Dashboard online';$('stClients').textContent=wireless.size+' Wi-Fi stations';$('stUplink').textContent=ssid||ifaceName(iface);$('stVPN').textContent=v.connected?'Connected':v.connecting?'Connecting':'Not connected';$('stVPN').className='metric '+(v.connected?'good':'');$('stTraffic').textContent=$('netval').textContent;kv('stWan',[['Connection',ifaceName(iface)],['WAN IP',ip||b.wanip20],['Gateway',gw],['Signal',rr&&rr.signal!==null?rr.signal+' dBm':'—'],['DNS',(b.dns20||'').replace(/\n/g,', ')||'—']]);kv('stTunnel',[['Killswitch',v.killswitch_enabled===true?'Enabled':v.killswitch_enabled===false?'Disabled':'Unknown'],['Endpoint',v.endpoint],['Received',bytes(v.stats?.rx_bytes)],['Sent',bytes(v.stats?.tx_bytes)],['Handshake',v.stats?.last_handshake?duration(Math.max(0,Date.now()/1000-v.stats.last_handshake))+' ago':'—']]);kv('stSystem',[['Firmware',(b.system||'').split('\n')[0]],['Uptime',duration(parseFloat(b.uptime10))],['CPU',$('cpuval').textContent],['Memory',$('memval').textContent],['SSH',b.ssh20]]);kv('stLocal',[['Wi-Fi stations',String(wireless.size)],['Known LAN ARP entries',String(arp.size)],['2.4 GHz',b.wireless?.match(/ath0\s+get_hide_ssid:1/)?'Hidden':b.wireless?.match(/ath0\s+get_hide_ssid:0/)?'Visible':'Unknown'],['5 GHz',b.wireless?.match(/ath1\s+get_hide_ssid:1/)?'Hidden':b.wireless?.match(/ath1\s+get_hide_ssid:0/)?'Visible':'Unknown']]);let d=b.diagnostics||'',loss=d.match(/([\d.]+)% packet loss/),rtt=d.match(/(?:rtt|round-trip).*?=\s*([\d.]+)\/([\d.]+)\/([\d.]+)/);kv('stHealth',[['Native internet state',state],['Probe loss',loss?loss[1]+'%':'—'],['Average latency',rtt?rtt[2]+' ms':'—']]);let w=$('stWarning');w.hidden=state==='open'&&v.connected;w.textContent=state!=='open'?'Internet is not reported open. Check Travel for captive portal status.':'Teleport is not connected. Client traffic may not be protected.'}
for(const h of document.querySelectorAll('h3')){let p=h.closest('[data-page]')?.dataset.page||'System';h.insertAdjacentHTML('afterbegin',icon(p))}
$('certhelp20').onclick=()=>{$('certtext20').textContent='Import the exact certificate from your private laptop certs directory into your trusted certificate store only after verifying its fingerprint. Do not trust an arbitrary certificate from a hotel network.'};
$('connect20').onclick=async()=>{if(busy)return;let ssid=$('ssid20').value,mode=$('security20').value,psk=$('psk20').value;let enc=s=>new TextEncoder().encode(s),b64=s=>btoa(String.fromCharCode(...enc(s)));if(!ssid||enc(ssid).length>32||/[\x00-\x1f\x7f]/.test(ssid)||mode==='psk'&&(!(enc(psk).length>=8&&enc(psk).length<=63)&&!(/^[0-9a-f]{64}$/i.test(psk))||/[\x00-\x1f\x7f]/.test(psk))){$('notice').textContent='Check SSID and password lengths.';return}if(!confirm('Switch uplink? Internet and VPN may disconnect.'))return;busy=true;try{let r=await fetch('/action/connect20',{method:'POST',headers:{'X-UTR-Action':'1','Content-Type':'text/plain'},body:b64(ssid)+'\n'+(mode==='psk'?b64(psk):'')+'\n'});$('notice').textContent=(r.ok?'Requested: ':'Failed: ')+await r.text()}catch(e){$('notice').textContent='Connection request interrupted; check native status.'}finally{$('psk20').value='';busy=false;refresh()}};


const lcdFields=['lcdBrightness','lcdTimeout','lcdTheme','lcdMotion','lcdStart','lcdEnd','lcdZone','lcdWake'];let lcdLoaded=false,lcdDirty=false;
const lcdColors={blue:'#56aaff',aqua:'#35d5d7',green:'#54d6a0',pink:'#f080bd',yellow:'#e9cd58',orange:'#f5a255',purple:'#b19aff'};
function lcdPreview(){let p=$('lcdPreview');p.style.setProperty('--display-color',lcdColors[$('lcdTheme').value]||lcdColors.blue);p.style.opacity=0.35+0.65*(Number($('lcdBrightness').value)||100)/100;}
for(let k of lcdFields)$(k).addEventListener('input',()=>{lcdDirty=true;lcdPreview()});
$('lcdReload').onclick=()=>{lcdLoaded=false;lcdDirty=false;refresh()};
function update30(b){
 let l={};try{l=JSON.parse(b.lcm30||'{}')}catch{}let supported=Number.isInteger(l.brightness)&&Number.isInteger(l.screen_timeout);$('lcmUnavailable').hidden=supported;$('lcdForm').querySelectorAll('input,select,button').forEach(e=>e.disabled=!supported);
 if(supported&&!lcdDirty&&!lcdLoaded){let m={lcdBrightness:l.brightness,lcdTimeout:l.screen_timeout,lcdTheme:l.theme,lcdMotion:l.motion_sensitivity,lcdStart:l.night_mode_begins,lcdEnd:l.night_mode_ends,lcdZone:l.timezone||'auto'};for(let [k,v] of Object.entries(m))$(k).value=v??'';$('lcdWake').checked=l.raise_to_wakeup===true;lcdLoaded=true;lcdPreview()}
 let profiles=[],saved=[];try{profiles=JSON.parse(b.profiles30||'[]');saved=JSON.parse(b.savedwifi30||'[]')}catch{}
 let sel=$('vpnSelect30'),old=sel.value;sel.replaceChildren();let placeholder=document.createElement('option');placeholder.value='';placeholder.textContent='Select a saved profile';sel.append(placeholder);for(let x of profiles){let o=document.createElement('option');o.value=x.type+':'+x.id;o.textContent=x.name+' · '+x.type;sel.append(o)}sel.value=old;kv('vpnProfiles30',[['Recognized profiles',profiles.length],['Listing','Native API · names only']]);let w=$('savedWifi30');w.replaceChildren();for(let x of saved){let row=document.createElement('div');row.className='caprow';let z=document.createElement('span');z.textContent=x;let btn=document.createElement('button');btn.textContent='Use name';btn.onclick=()=>{document.querySelectorAll('nav button').forEach(e=>{if(e.textContent==='Travel')e.click()});$('ssid20').value=x};row.append(z,btn);w.append(row)}if(!saved.length)w.textContent='No recognized entries / not yet sampled';
 let power={},device={};try{power=JSON.parse(b.power30||'{}');device=JSON.parse(b.device30||'{}')}catch{}kv('powerkv30',[['Low-power mode',power.supported?'Supported':'Unsupported / unknown'],['Configured mode',power.mode||'—']]);$('powerButtons30').querySelectorAll('button').forEach(e=>e.disabled=!power.supported);if(!deviceDirty&&device.device_name!==undefined)$('deviceName30').value=device.device_name;$('benchResult30').textContent=b.bench30||'No benchmark run';
 $('lcdUplink').textContent=$('stUplink').textContent;$('lcdVpn').textContent='VPN: '+$('stVPN').textContent;$('lcdTraffic').textContent=$('stTraffic').textContent;
 kv('fb30',[['Framebuffer',b.fb30||'Not detected'],['Renderer','Stock Ubiquiti']]);
 let c=$('caps30');c.replaceChildren();for(let line of (b.caps30||'').split('\n')){if(!line)continue;let [name,...rest]=line.split(' '),row=document.createElement('div');row.className='caprow';let a=document.createElement('span'),z=document.createElement('span');a.textContent=name;z.textContent=rest.join(' ');row.append(a,z);c.append(row)}
 for(let k of ['routes30','rules30','ipv630','firewall30','qdisc30','leases30','radio30'])$(k).textContent=b[k]||'Unavailable';kv('queue30',[['Current backlog',b.queue30||'Unknown']]);
 for(let [id,source] of [['cpuMeter30','cpuval'],['memMeter30','memval']]){let v=parseFloat($(source).textContent);$(id).style.width=(Number.isFinite(v)?Math.max(0,Math.min(100,v)):0)+'%'}
 $('stInternet').className=/open/i.test($('stInternet').textContent)?'good':'bad';$('stClients').className='good';
}
$('lcdForm').onsubmit=async e=>{e.preventDefault();if(busy)return;let data=[$('lcdBrightness').value,$('lcdTimeout').value,$('lcdTheme').value,$('lcdMotion').value,$('lcdStart').value,$('lcdEnd').value,$('lcdWake').checked?'true':'false',$('lcdZone').value].join('\n')+'\n';busy=true;try{let r=await fetch('/action/display30',{method:'POST',headers:{'X-UTR-Action':'1','Content-Type':'text/plain'},body:data});$('notice').textContent=(r.ok?'Display settings applied: ':'Display settings rejected: ')+await r.text();if(r.ok){lcdDirty=false;lcdLoaded=false}}catch(e){$('notice').textContent=e.message}finally{busy=false;refresh()}};
let deviceDirty=false;$('deviceName30').oninput=()=>deviceDirty=true;
async function post30(path,data){if(busy)return false;busy=true;try{let r=await fetch('/action/'+path,{method:'POST',headers:{'X-UTR-Action':'1','Content-Type':'text/plain'},body:data});$('notice').textContent=(r.ok?'Accepted: ':'Rejected: ')+await r.text();return r.ok}catch(e){$('notice').textContent=e.message;return false}finally{busy=false;refresh()}}
$('vpnProfileForm30').onsubmit=async e=>{e.preventDefault();let x=$('vpnSelect30').value.split(':');if(x.length!==2||!x[0]||!x[1])return;if(confirm('Switch native VPN profile? Existing tunnel and internet may be interrupted.'))await post30('profile30',x.join('\n')+'\n')};
$('deviceForm30').onsubmit=async e=>{e.preventDefault();if(await post30('device30',$('deviceName30').value+'\n'))deviceDirty=false};
$('benchForm30').onsubmit=async e=>{e.preventDefault();if(confirm('Run a 10-second router throughput test?'))await post30('bench30',[$('benchHost30').value,$('benchStreams30').value,$('benchDir30').value].join('\n')+'\n')};
$('export30').onclick=()=>{if(!snapshot)return;let d={};for(let k of ['routes30','rules30','ipv630','firewall30','qdisc30','leases30','radio30','caps30','fb30','queue30'])d[k]=snapshot[k];let a=document.createElement('a'),url=URL.createObjectURL(new Blob([JSON.stringify(d,null,2)],{type:'application/json'}));a.href=url;a.download='utr-advanced-diagnostics.json';a.click();setTimeout(()=>URL.revokeObjectURL(url),1000)};
for(let [id,ic,cl] of [['stUplink','Wireless','accent-cyan'],['stVPN','Teleport','accent-vpn'],['stTraffic','Traffic','accent-cyan'],['stSystem','Health','accent-health'],['stLocal','Clients','accent-local'],['stHealth','Diagnostics','accent-health']]){let s=$(id).closest('section'),h=s.querySelector('h3');s.classList.add(cl);h.querySelector('svg')?.remove();h.insertAdjacentHTML('afterbegin',icon(ic))}
$('stSystem').insertAdjacentHTML('afterend','<small>CPU</small><div class="meter30"><i id="cpuMeter30"></i></div><small>Memory</small><div class="meter30"><i id="memMeter30"></i></div>');

refresh();setInterval(refresh,5000);
</script></html>
HTML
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
if((!strncmp(req,"POST /action/connect20 HTTP/",strlen("POST /action/connect20 HTTP/"))||!strncmp(req,"POST /action/display30 HTTP/",strlen("POST /action/display30 HTTP/"))||!strncmp(req,"POST /action/profile30 HTTP/",strlen("POST /action/profile30 HTTP/"))||!strncmp(req,"POST /action/bench30 HTTP/",strlen("POST /action/bench30 HTTP/"))||!strncmp(req,"POST /action/device30 HTTP/",strlen("POST /action/device30 HTTP/")))&&strstr(req,"\r\nX-UTR-Action: 1\r\n")){
char *body=strstr(req,"\r\n\r\n")+4;char *cl=strstr(req,"\r\nContent-Length: ");if(!cl||cl>=body){header(fd,0,"text/plain");return;}char *end;long len=strtol(cl+18,&end,10);if(len<2||len>256||strncmp(end,"\r\n",2)){header(fd,0,"text/plain");return;}while(n-(body-req)<len){int r=recv(fd,req+n,sizeof(req)-1-n,0);if(r<=0)return;n+=r;}const char *cmd="/etc/persistent/utr-enhanced/v05/connect20.sh >/dev/null 2>&1";
if(!strncmp(req,"POST /action/display30 HTTP/",strlen("POST /action/display30 HTTP/")))cmd="/etc/persistent/utr-enhanced/v05/display30.sh >/dev/null 2>&1";
else if(!strncmp(req,"POST /action/profile30 HTTP/",strlen("POST /action/profile30 HTTP/")))cmd="/etc/persistent/utr-enhanced/v05/tools30.sh profile >/dev/null 2>&1";
else if(!strncmp(req,"POST /action/bench30 HTTP/",strlen("POST /action/bench30 HTTP/")))cmd="/etc/persistent/utr-enhanced/v05/tools30.sh benchmark >/dev/null 2>&1";
else if(!strncmp(req,"POST /action/device30 HTTP/",strlen("POST /action/device30 HTTP/")))cmd="/etc/persistent/utr-enhanced/v05/tools30.sh device >/dev/null 2>&1";
FILE *p=popen(cmd,"w");if(!p){header(fd,0,"text/plain");return;}fwrite(body,1,(size_t)len,p);int rc=pclose(p);header(fd,rc==0,"text/plain");txt(fd,rc==0?"Native operation accepted; check live status\n":"Invalid or unavailable request\n");return;}
if(!strncmp(req,"POST /action/",13)&&strstr(req,"\r\nX-UTR-Action: 1\r\n")){const char *actions[]={"hide24-0","hide24-1","hide5-0","hide5-1","gro0-0","gro0-1","gro1-0","gro1-1","vpn-retry","vpn-disconnect","save","scan-cache","vpn-kill-on","vpn-kill-off","recovery-on","recovery-off","reconnect20","active-scan20","portal-on20","portal-off20","reboot20","queue30-1000","queue30-2048","queue30-4096","power30-disabled","power30-auto","power30-forced",0};for(int i=0;actions[i];i++){size_t l=strlen(actions[i]);if(!strncmp(req+13,actions[i],l)&&!strncmp(req+13+l," HTTP/",6)){char cmd[256];snprintf(cmd,sizeof cmd,"/etc/persistent/utr-enhanced/v05/action.sh %s >/tmp/utr-action-result 2>&1",actions[i]);int rc=system(cmd);header(fd,rc==0,"text/plain; charset=utf-8");command(fd,"cat /tmp/utr-action-result");return;}}}header(fd,0,"text/plain");txt(fd,"Unsupported request\n");}
int main(void){signal(SIGPIPE,SIG_IGN);int s=socket(AF_INET,SOCK_STREAM,0),one=1;if(s<0)return 1;setsockopt(s,SOL_SOCKET,SO_REUSEADDR,&one,sizeof one);struct sockaddr_in a={.sin_family=AF_INET,.sin_port=htons(8080),.sin_addr.s_addr=htonl(INADDR_LOOPBACK)};if(bind(s,(void*)&a,sizeof a)||listen(s,8))return 2;while(1){int f=accept(s,0,0);if(f<0)continue;struct timeval t={5,0};setsockopt(f,SOL_SOCKET,SO_RCVTIMEO,&t,sizeof t);setsockopt(f,SOL_SOCKET,SO_SNDTIMEO,&t,sizeof t);serve(f);close(f);}}
C
CC=arm-linux-gnueabihf-gcc
python3 - <<'PY'
from pathlib import Path
import json
Path('page.h').write_text('static const char page[] =\n'+'\n'.join(json.dumps(x,ensure_ascii=True).replace('?',r'\?') for x in Path('index.html').read_text().splitlines(keepends=True))+';\n')
PY
$CC -Wall -Wextra -Werror=trigraphs -static -Os -s -mcpu=cortex-a7 -o utr-web backend.c
gzip -9 -c utr-web > utr-web.gz
$CC -shared -nostdlib -fPIC -fno-builtin -mcpu=cortex-a7 -mfloat-abi=softfp -Wl,-soname,libc.so -o gateway-stub.so gateway-stub.c
$CC -Werror=trigraphs -Os -s -mcpu=cortex-a7 -mfloat-abi=softfp -fno-stack-protector -fno-builtin -fno-pie -no-pie -nostdlib -Wl,-e,_start -Wl,--dynamic-linker=/lib/ld-musl-arm.so.1 -o utr-gateway-lan gateway.c gateway-stub.so
cat > display30.sh <<'DISPLAY'
#!/bin/sh
set -eu
PATH=/usr/sbin:/usr/bin:/sbin:/bin
umask 077
IFS= read -r brightness; IFS= read -r screen; IFS= read -r theme; IFS= read -r motion
IFS= read -r begins; IFS= read -r ends; IFS= read -r wake; IFS= read -r zone
extra=''; if IFS= read -r extra || [ -n "$extra" ]; then exit 1; fi
num(){ case "$1" in ''|*[!0-9]*) return 1;; esac; [ ${#1} -le 3 ] && [ "$1" -ge "$2" ] && [ "$1" -le "$3" ]; }
num "$brightness" 1 100; num "$screen" 20 300; num "$motion" 1 5
case "$theme" in blue|aqua|green|pink|yellow|orange|purple) ;; *) exit 1;; esac
case "$wake" in true|false) ;; *) exit 1;; esac
for t in "$begins" "$ends"; do printf '%s\n' "$t" | grep -Eq '^([01][0-9]|2[0-3]):[0-5][0-9]$' || exit 1; done
[ ${#zone} -le 64 ]; case "$zone" in auto) ;; ''|*[!A-Za-z0-9_+/-]*|/*|*//*|*/|*..*) exit 1;; *) printf '%s\n' "$zone" | grep -Eq '^[A-Za-z_]+(/[A-Za-z0-9_+-]+)+$' || exit 1;; esac
# Native API applies configuration, not arbitrary shell commands.
[ -x /usr/etc/utr_api.sh ]
reply=$(timeout 15 /usr/etc/utr_api.sh set-lcm-config --brightness "$brightness" --screen-timeout "$screen" --theme "$theme" --motion-sensitivity "$motion" --night-mode-begins "$begins" --night-mode-ends "$ends" --raise-to-wakeup "$wake" --timezone "$zone")
printf '%s\n' "$reply" | grep -Eq '"status"[[:space:]]*:[[:space:]]*"success"'
DISPLAY
cat > tools30.sh <<'TOOLS'
#!/bin/sh
set -eu
PATH=/usr/sbin:/usr/bin:/sbin:/bin
umask 077
extra=''
end_input(){ if IFS= read -r extra || [ -n "$extra" ]; then exit 1; fi; }
case "${1:-}" in
 profile)
  IFS= read -r type; IFS= read -r id; end_input
  case "$type" in wireguard|openvpn|teleport) ;; *) exit 1;; esac
  printf '%s\n' "$id" | grep -Eq '^[A-Za-z0-9][A-Za-z0-9_-]{0,63}$' || exit 1
  command -v jq >/dev/null
  # Verify the supplied ID/type belongs to the native saved profile set, without writing secrets to disk.
  timeout 5 /usr/etc/utr_api.sh saved-vpns --list 2>/dev/null | jq -e --arg t "$type" --arg i "$id" '[..|objects|select((.id // .profile_id // .uuid)==$i and (.type // .vpn_type)==$t)]|length>0' >/dev/null || exit 1
  timeout 15 /usr/etc/utr_api.sh saved-vpns --connect "$type" "$id" >/dev/null 2>&1;;
 device)
  IFS= read -r name; end_input
  printf '%s\n' "$name" | grep -Eq '^[A-Za-z0-9_. -]{1,16}$' || exit 1
  reply=$(timeout 15 /usr/etc/utr_api.sh set-device-name "$name")
  printf '%s\n' "$reply" | grep -Eq '"status"[[:space:]]*:[[:space:]]*"success"';;
 benchmark)
  IFS= read -r host; IFS= read -r streams; IFS= read -r direction; end_input
  printf '%s\n' "$host" | awk -F. 'NF==4{ok=1;for(i=1;i<=4;i++)if($i!~/^(0|[1-9][0-9]?[0-9]?)$/ || $i>255)ok=0;if(ok&&($1==10||($1==172&&$2>=16&&$2<=31)||($1==192&&$2==168)))yes=1}END{exit !yes}' || exit 1
  case "$streams" in 1|4) ;; *) exit 1;; esac
  case "$direction" in send|receive) ;; *) exit 1;; esac
  command -v iperf3 >/dev/null; command -v timeout >/dev/null
  mkdir /tmp/utr30-bench-lock 2>/dev/null || exit 1
  printf 'Benchmark running; results appear after approximately 10 seconds.\n' > /tmp/utr30-bench
  (
   trap 'rmdir /tmp/utr30-bench-lock 2>/dev/null || true' EXIT
   if [ "$direction" = receive ]; then timeout 20 iperf3 -c "$host" -p 5201 -t 10 -P "$streams" -R -i 0 > /tmp/utr30-bench.new 2>&1 || true
   else timeout 20 iperf3 -c "$host" -p 5201 -t 10 -P "$streams" -i 0 > /tmp/utr30-bench.new 2>&1 || true; fi
   mv /tmp/utr30-bench.new /tmp/utr30-bench
  ) </dev/null >/dev/null 2>&1 &;;
 *) exit 1;;
esac
TOOLS
cp ../original/status.sh status.sh
cat >> status.sh <<'STATUS'
# 3.0 display and advanced controls. No raw configuration or keys exposed.
printf '@@ lcm30\n'
timeout 3 /usr/etc/utr_api.sh get-lcm-config 2>/dev/null || echo '{}'
printf '@@ queue30\n'; cat /proc/sys/net/core/netdev_max_backlog 2>/dev/null || true
printf '@@ bench30\n'; if [ -r /tmp/utr30-bench ]; then tail -20 /tmp/utr30-bench; fi
printf '@@ device30\n'; timeout 3 /usr/etc/utr_api.sh get-device-name 2>/dev/null || echo '{}'
printf '@@ power30\n'; if command -v jq >/dev/null; then timeout 3 /usr/etc/utr_api.sh get-low-perf-status 2>/dev/null | jq -c '{supported:(.supported==true),mode:(.mode // .configured_mode // null)}' 2>/dev/null || echo '{}'; else echo '{}'; fi
if [ -r /tmp/utr30-advanced ]; then cat /tmp/utr30-advanced; fi
STATUS
cp ../original/health09.sh health09.sh
cat >> health09.sh <<'HEALTH'
# Collect low-frequency diagnostics alongside the established health sampler.
(
 umask 077
 printf '@@ fb30\n'
 for x in /sys/class/graphics/fb*; do [ -d "$x" ] || continue; printf '%s ' "${x##*/}"; cat "$x/name" "$x/virtual_size" "$x/bits_per_pixel" 2>/dev/null | tr '\n' ' '; echo; done
 printf '@@ profiles30\n'
 if command -v jq >/dev/null 2>&1; then timeout 5 /usr/etc/utr_api.sh saved-vpns --list 2>/dev/null | jq -c '[..|objects|{id:(.id // .profile_id // .uuid),name:(.name // .profile_name),type:(.type // .vpn_type)}|select((.id|type)=="string" and (.name|type)=="string" and (.type|type)=="string")|select(.type=="wireguard" or .type=="openvpn" or .type=="teleport")|select(.id|test("^[A-Za-z0-9][A-Za-z0-9_-]{0,63}$"))|.name |= .[0:80]]|unique_by(.type,.id)|.[0:50]' 2>/dev/null || echo '[]'; else echo '[]'; fi
 printf '@@ savedwifi30\n'
 if command -v jq >/dev/null 2>&1; then timeout 5 /usr/etc/utr_api.sh uplink-saved-networks 2>/dev/null | jq -c '[..|objects|.ssid?|select(type=="string")|.[0:80]]|unique|.[0:50]' 2>/dev/null || echo '[]'; else echo '[]'; fi
 printf '@@ caps30\n'
 for t in ip iptables ip6tables tc iperf3 ethtool iwpriv wlanconfig dnsmasq wg openvpn; do if command -v "$t" >/dev/null 2>&1; then echo "$t Available"; else echo "$t Not-detected"; fi; done
 printf '@@ routes30\n'; ip -4 route show table all 2>/dev/null | head -80
 printf '@@ rules30\n'; ip rule show 2>/dev/null | head -40
 printf '@@ ipv630\n'; ip -6 route show 2>/dev/null | head -40
 printf '@@ firewall30\n'; iptables -L INPUT -n -v 2>/dev/null | head -50
 printf '@@ qdisc30\n'; if command -v tc >/dev/null 2>&1; then tc qdisc show 2>/dev/null | head -50; fi
 printf '@@ leases30\n'; for f in /tmp/dhcp.leases /var/lib/misc/dnsmasq.leases; do if [ -r "$f" ]; then awk 'NF>=4{print $3,$2,$4}' "$f" | head -100; break; fi; done
 printf '@@ radio30\n'; for i in ath0 ath1; do echo "$i"; for op in get_chwidth get_hide_ssid get_nss get_shortgi get_bintval get_dtim get_ldpc get_ampdu get_amsdu; do iwpriv "$i" "$op" 2>/dev/null || true; done; done
) > /tmp/utr30-advanced.new
mv /tmp/utr30-advanced.new /tmp/utr30-advanced
HEALTH
python3 - <<'PY'
from pathlib import Path
p=Path('../original/action.sh').read_text()
needle=' *) exit 1;;'
assert p.count(needle)==1
p=p.replace(needle,''' power30-disabled|power30-auto|power30-forced) command -v jq >/dev/null; timeout 5 /usr/etc/utr_api.sh get-low-perf-status | jq -e '.supported==true' >/dev/null; timeout 15 /usr/etc/utr_api.sh set-low-perf-mode "${1##*-}";;
 queue30-1000|queue30-2048|queue30-4096) v=${1##*-}; sysctl -w "net.core.netdev_max_backlog=$v";;
'''+needle)
Path('action.sh').write_text(p)
PY
for f in status.sh action.sh health09.sh display30.sh tools30.sh; do sh -n "$f"; done
# Backup and recovery only replace changed application files, never old network configuration.
cat > "$REL/rollback.sh" <<'ROLLBACK'
#!/usr/bin/env bash
set -Eeuo pipefail
cd "$(dirname "$0")"
S=$(mktemp -d /tmp/utr30-rollback.XXXXXX)/s
ssh -M -S "$S" -f -N utr
trap 'ssh -S "$S" -O exit utr >/dev/null 2>&1 || true; rmdir "${S%/*}" 2>/dev/null || true' EXIT
scp -O -o ControlPath="$S" original/{utr-web.gz,utr-gateway-lan,status.sh,action.sh,health09.sh} utr:/tmp/
ssh -S "$S" utr 'set -e; B=/etc/persistent/utr-enhanced/v05; for f in utr-web.gz utr-gateway-lan status.sh action.sh health09.sh; do cp "/tmp/$f" "$B/$f.restore"; chmod 700 "$B/$f.restore"; mv "$B/$f.restore" "$B/$f"; rm -f "/tmp/$f"; done; rm -f "$B/display30.sh" "$B/tools30.sh"; killall utr-web utr-gateway-lan 2>/dev/null || true; sleep 10; cfgmtd -f /tmp/system.cfg -w -p /etc/'
ROLLBACK
chmod 700 "$REL/rollback.sh"
rollback(){ local rc=$?; trap - ERR; echo 'Upgrade failed; attempting to restore 2.0' >&2; s ../original/{utr-web.gz,utr-gateway-lan,status.sh,action.sh,health09.sh} utr:/tmp/ && r 'set -e; B=/etc/persistent/utr-enhanced/v05; for f in utr-web.gz utr-gateway-lan status.sh action.sh health09.sh; do cp "/tmp/$f" "$B/$f.restore"; chmod 700 "$B/$f.restore"; mv "$B/$f.restore" "$B/$f"; rm -f "/tmp/$f"; done; rm -f "$B/display30.sh" "$B/tools30.sh"; killall utr-web utr-gateway-lan 2>/dev/null || true; sleep 10; cfgmtd -f /tmp/system.cfg -w -p /etc/' || echo "Automatic rollback incomplete; run $REL/rollback.sh" >&2; exit "$rc"; }
# Check the conservative storage budget before changing active files.
NEW=$(wc -c < utr-web.gz); OLD=$(wc -c < ../original/utr-web.gz)
CUR=$(r 'umask 077; T=$(mktemp /tmp/utr30-size.XXXXXX); tar -czf "$T" -C /etc persistent; n=$(wc -c < "$T"); c=$(wc -c < /tmp/system.cfg); rm -f "$T"; echo $((n+c))')
[[ "$CUR" =~ ^[0-9]+$ ]]; test $((CUR+NEW-OLD+20000)) -le 300000 || { echo 'Conservative storage precheck failed'; exit 1; }
# Use the existing router certificate and Basic authorization token via authenticated SSH.
# No plaintext password, certificate private key or token is printed or committed.
s "utr:$B/utr.crt" ./router-cert.crt
TOKEN=$(r 'cat /etc/persistent/utr-enhanced/v05/auth-token')
[[ "$TOKEN" =~ ^[A-Za-z0-9+/]{40,100}={0,2}$ ]] || { echo 'Invalid router authorization token'; exit 1; }
printf 'header = "Authorization: Basic %s"\n' "$TOKEN" > curl-auth.conf
unset TOKEN
chmod 600 curl-auth.conf
URL=https://192.168.29.1:8443
C=(curl --silent --show-error --max-time 30 --cacert "$PWD/router-cert.crt")
# Verify the existing installation before uploading any new application files.
CODE=$("${C[@]}" -o /dev/null -w '%{http_code}' -K curl-auth.conf "$URL/")
[[ "$CODE" == 200 ]] || { echo "Existing web authentication precheck failed: HTTP $CODE"; exit 1; }
echo 'Existing web certificate and authentication verified'
trap rollback ERR
s "${FILES[@]}" display30.sh tools30.sh utr:/tmp/
r 'set -e; B=/etc/persistent/utr-enhanced/v05; gzip -t /tmp/utr-web.gz; for f in status.sh action.sh health09.sh display30.sh tools30.sh; do sh -n "/tmp/$f"; done; for f in utr-web.gz utr-gateway-lan status.sh action.sh health09.sh display30.sh tools30.sh; do cp "/tmp/$f" "$B/$f.new"; chmod 700 "$B/$f.new"; mv "$B/$f.new" "$B/$f"; rm -f "/tmp/$f"; done; killall utr-web utr-gateway-lan 2>/dev/null || true; sleep 10; netstat -lnt | grep "192.168.29.1:8443"; netstat -lnt | grep "127.0.0.1:8080"'

check(){ local code expected=$1; shift; code=$("${C[@]}" -o response.txt -w '%{http_code}' "$@"); echo "HTTP $code expected $expected"; test "$code" = "$expected"; }
check 401 "$URL/"
check 401 -u admin:incorrect "$URL/"
check 200 -K curl-auth.conf "$URL/"
grep -q '3.0 preview' response.txt; grep -q 'lcdForm' response.txt
check 200 -K curl-auth.conf "$URL/status"
grep -q '^@@ lcm30' response.txt; grep -q '^@@ queue30' response.txt
check 400 -K curl-auth.conf -X POST -H 'X-UTR-Action: 1' --data-binary $'invalid\ninvalid\n' "$URL/action/display30"
check 404 -K curl-auth.conf -X POST "$URL/action/display30"
for endpoint in profile30 bench30 device30; do check 400 -K curl-auth.conf -X POST -H 'X-UTR-Action: 1' --data-binary $'!\n!\n' "$URL/action/$endpoint"; done
check 400 -K curl-auth.conf -X POST -H 'X-UTR-Action: 1' "$URL/action/not-allowed"
# No actual display or network mutation is performed by the tests.
r 'set -e; umask 077; T=$(mktemp /tmp/utr30-size.XXXXXX); tar -czf "$T" -C /etc persistent; n=$(wc -c < "$T"); c=$(wc -c < /tmp/system.cfg); rm -f "$T"; echo "Estimated archive + config: $((n+c)) bytes"; [ $((n+c)) -le 300000 ]; cfgmtd -f /tmp/system.cfg -w -p /etc/; V=$(mktemp -d /tmp/utr30-verify.XXXXXX); trap '\''rm -rf "$V"'\'' EXIT; cfgmtd -r -f "$V/system.cfg" -p "$V/"; for f in utr-web.gz utr-gateway-lan status.sh action.sh health09.sh display30.sh tools30.sh; do a=$(sha256sum "/etc/persistent/utr-enhanced/v05/$f" | cut -d" " -f1); b=$(sha256sum "$V/persistent/utr-enhanced/v05/$f" | cut -d" " -f1); [ "$a" = "$b" ]; echo "Verified $f"; done'
trap - ERR
rm -f curl-auth.conf response.txt
printf '\n=== UTR ENHANCED 3.0 PREVIEW INSTALLED ===\nURL: %s\nPrivate backup: %s/original\nRollback: %s/rollback.sh\n' "$URL" "$REL" "$REL"
echo 'Native display settings require on-device testing. Custom framebuffer rendering and full network configuration are not enabled.'
echo 'Existing authentication and firewall retained; WAN rejection and reboot persistence require independent validation.'
