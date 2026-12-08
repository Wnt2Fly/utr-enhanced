#!/usr/bin/env bash
# UTR Enhanced 0.9 Public Beta 3: upgrade from validated 8.0.
set -Eeuo pipefail
umask 077
mode600(){ local mode; mode=$(stat -c %a "$1" 2>/dev/null || stat -f %OLp "$1"); [[ "$mode" == 600 ]]; }
cd "$HOME/utr-enhanced/web"
ROOT=$PWD
. "$ROOT/../tools/storage-budget.sh"
REL="$ROOT/releases/v90-$(date +%Y%m%d-%H%M%S)-$$"
mkdir -p "$REL/original" "$REL/build"
# A short socket path avoids Unix domain socket pathname limits.
SOCK=$(mktemp -d /tmp/utr30-ssh.XXXXXX)/s
ssh -M -S "$SOCK" -f -N -o ControlPersist=600 utr
trap 'rm -f "$REL/build/curl-auth.conf" "$REL/build/curl-login.conf" "$REL/build/curl-verifier.conf" "$REL/build/curl-verifier-login.conf" "$REL/build/cookie90" "$REL/build/response.txt" "$REL/build/playlist94.saved" "$REL/build/playlist94.request" "$REL/build/display94.headers"; ssh -S "$SOCK" -O exit utr >/dev/null 2>&1 || true; rmdir "${SOCK%/*}" 2>/dev/null || true' EXIT
r(){ ssh -S "$SOCK" utr "$@"; }
s(){ scp -O -o ControlPath="$SOCK" "$@"; }
B=/etc/persistent/utr-enhanced/v05
FILES=(utr-web.gz utr-gateway-lan status.sh action.sh health09.sh display30.sh tools30.sh)
r 'test "$(id -u)" = 0 && test "$(cat /etc/version)" = BZ.6.6.118 && test -x /etc/persistent/utr-enhanced/v05/connect20.sh && test -x /etc/persistent/utr-enhanced/v05/display30.sh && command -v flock >/dev/null' || { echo "Preflight failed: verify supported firmware and SSH access."; exit 1; }
for f in "${FILES[@]}"; do s "utr:$B/$f" "$REL/original/"; done
s utr:/etc/persistent/utr-enhanced/service.sh "$REL/original/service.sh"
s "utr:$B/apply.sh" "$REL/original/apply.sh"
s "utr:$B/connect20.sh" "$REL/original/connect20.sh"
if ! s "utr:$B/service.sh" "$REL/original/service-v05.sh"; then : > "$REL/original/service-v05.sh"; fi
s "utr:$B/auth-token" "$REL/original/auth-token"
s "utr:$B/utr.key" "$REL/original/utr.key"
r 'tar -czf - -C /etc persistent' > "$REL/original/persistent.tar.gz"
s utr:/tmp/system.cfg "$REL/original/system.cfg"
gzip -t "$REL/original/persistent.tar.gz"
chmod 600 "$REL/original/auth-token" "$REL/original/utr.key" "$REL/original/persistent.tar.gz" "$REL/original/system.cfg"
for f in auth-token utr.key persistent.tar.gz system.cfg; do mode600 "$REL/original/$f" || { echo "Backup $f is not mode 0600"; exit 1; }; done
r 'B=/etc/persistent/utr-enhanced/v05; chmod 600 "$B/auth-token" "$B/utr.key"; for f in auth-token utr.key; do m=$(stat -c %a "$B/$f"); [ "$m" = 600 ] || { echo "mode 0600 required on $f"; exit 1; }; done'
grep -q '@@ tunnel80' "$REL/original/status.sh" || { echo 'Requires installed 8.0 or later preview'; exit 1; }
# Reconstruct the verified gateway lineage from Git-tracked original sources.
cd "$REL/build"
cp "$ROOT/gateway.c" "$ROOT/gateway-stub.c" .
python3 - <<'PY'
from pathlib import Path
p=Path('gateway.c').read_text()
p=p.replace('#include "auth.h"','extern int open(const char *,int,...);\nextern unsigned int alarm(unsigned int);\nstatic char expected[256];')
p=p.replace('const char expected[]="Authorization: Basic " ADMIN_AUTH;', '''const char prefix[]="Authorization: Basic "; unsigned int plen=strlen(prefix); for(unsigned int i=0;i<plen;i++)expected[i]=prefix[i]; int af=open("/etc/persistent/utr-enhanced/v05/auth-token",0); if(af<0)return 0; int nr=read(af,expected+plen,sizeof(expected)-plen-1);close(af);if(nr<40||nr>100)return 0;expected[plen+nr]=0;unsigned int expected_len=strlen(expected);''')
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
                } else if(strncmp(req,"GET /screen40 HTTP/",19)==0) {
                    dashboard(ssl,"/screen40",0);
                } else if(strncmp(req,"GET /lcm40 HTTP/",16)==0) {
                    dashboard(ssl,"/lcm40",0);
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
p=p.replace('char req[256]; unsigned int pos=0;', 'char req[1024]; unsigned int pos=0; char length[4]={0}; unsigned int z=payload_len; int k=0; if(z>=100)length[k++]=\'0\'+z/100; if(z>=10)length[k++]=\'0\'+(z/10)%10; length[k++]=\'0\'+z%10;')
p=p.replace(r'post?"X-UTR-Action: 1\r\nContent-Length: 0\r\n":"","\r\n",0',r'"X-UTR-Auth: ",s90_credential,"\r\n",post?"X-UTR-Action: 1\r\nContent-Length: ":"",post?length:"",post?"\r\n":"","\r\n",0')
p=p.replace('req[pos]=0;','if(payload_len){for(unsigned int i=0;i<payload_len;i++)req[pos++]=payload[i];}req[pos]=0;',1)
old='dashboard(ssl,paths[i],1);matched=1;break;'
new=r'''payload=0;payload_len=0;if(!strncmp(paths[i],"/action/connect20",17)){int len=length20(req);char *body=strstr(req,"\r\n\r\n")+4;int off=body-req;if(len<3||len>256||off+len>=(int)sizeof(req)){reply(ssl,"HTTP/1.1 400 Bad Request\r\nContent-Length: 0\r\nConnection: close\r\n\r\n");matched=1;break;}while(total-off<len){int got=SSL_read(ssl,req+total,len-(total-off));if(got<=0)break;total+=got;}if(total-off!=len){reply(ssl,"HTTP/1.1 400 Bad Request\r\nContent-Length: 0\r\nConnection: close\r\n\r\n");matched=1;break;}payload=body;payload_len=len;}dashboard(ssl,paths[i],1);payload=0;payload_len=0;matched=1;break;'''
assert old in p
p=p.replace(old,new)
assert 'post?length' in p and 'payload_len' in p and 'X-UTR-Auth' in p
Path('gateway.c').write_text(p)

PY2
python3 - <<'PY'
from pathlib import Path
p=Path('gateway.c'); s=p.read_text()
a='"/action/connect20",0'; b='"/action/connect20","/action/display30","/action/profile30","/action/bench30","/action/device30","/action/power30-disabled","/action/power30-auto","/action/power30-forced","/action/queue30-1000","/action/queue30-2048","/action/queue30-4096","/action/screen40-status","/action/screen40-traffic","/action/screen40-system","/action/screen40-cycle","/action/screen40-stock","/action/playlist40",0'
assert s.count(a)==1, 'unexpected gateway action list'
s=s.replace(a,b)
a='if(!strncmp(paths[i],"/action/connect20",17))'; b='if(!strncmp(paths[i],"/action/connect20",17)||!strncmp(paths[i],"/action/display30",17)||!strncmp(paths[i],"/action/profile30",17)||!strncmp(paths[i],"/action/bench30",15)||!strncmp(paths[i],"/action/device30",16)||!strncmp(paths[i],"/action/playlist40",18))'
assert s.count(a)==1, 'unexpected gateway body parser'
s=s.replace(a,b)
s=s.replace("if(len<3||len>256", "if(len<2||len>256")
p.write_text(s)
PY
python3 "$ROOT/patch-gateway90.py" gateway.c
cat > index.html <<'HTML'
<!doctype html><html lang="en"><meta charset="utf-8"><meta name="viewport" content="width=device-width,initial-scale=1"><title>UTR Enhanced 0.9 Beta 3</title><style>
:root{color-scheme:dark;--bg:#10151d;--panel:#1a2330;--line:#354152;--muted:#a6b6ca;--blue:#83b8ff;--green:#65d6a6}*{box-sizing:border-box}body{margin:0;background:var(--bg);color:#eef4fc;font:14px system-ui,sans-serif}aside{position:fixed;width:210px;inset:0 auto 0 0;padding:25px 16px;background:var(--panel);border-right:1px solid var(--line)}h1{font-size:20px;margin:0}small,.muted{color:var(--muted)}nav{display:grid;gap:8px;margin-top:28px}button{font:inherit;color:inherit;background:#293d58;border:1px solid #557299;border-radius:7px;padding:10px;cursor:pointer}nav button{text-align:left;background:transparent;border:0}nav button.active{background:#293d58;color:var(--blue)}main{margin-left:210px;padding:24px;max-width:1450px}header{display:flex;justify-content:space-between;align-items:center;margin-bottom:24px}h2{font-size:22px;margin:0}h3{font-size:15px;color:var(--blue);margin:0 0 14px}.grid{display:grid;grid-template-columns:repeat(auto-fit,minmax(min(100%,290px),1fr));gap:15px}section{background:var(--panel);border:1px solid var(--line);padding:20px;border-radius:12px;min-width:0}.metric{font-size:28px;font-weight:700}canvas{width:100%;height:135px;display:block;margin:12px 0}label{display:flex;justify-content:space-between;align-items:center;padding:12px 0;border-bottom:1px solid var(--line)}input{width:22px;height:22px;accent-color:var(--blue)}table{width:100%;border-collapse:collapse;text-align:left}td,th{padding:10px 8px;border-bottom:1px solid var(--line);white-space:nowrap}th{color:var(--muted);font-weight:500}.scroll{overflow:auto}.wide{grid-column:1/-1}.kv{display:grid;grid-template-columns:1fr 1fr;gap:12px;margin:12px 0}.kv span:nth-child(odd){color:var(--muted)}pre{white-space:pre-wrap;overflow-wrap:anywhere;font:12px/1.5 monospace}button:disabled,input:disabled{opacity:.5}.good{color:var(--green)}.bad{color:#fbbf24}#notice{white-space:pre-wrap;margin:15px 0;color:var(--blue)}[hidden]{display:none!important}@media(max-width:720px){aside{position:static;width:auto;padding:15px}nav{display:flex;overflow:auto;margin-top:12px}nav button{white-space:nowrap}main{margin:0;padding:14px}header{gap:10px}h2{font-size:19px}}

:root[data-theme=light]{color-scheme:light;--bg:#edf2f7;--panel:#fff;--line:#cbd5e1;--muted:#475569;--blue:#185ca8;--green:#087749} :root[data-theme=light] body{color:#182536} :root[data-theme=light] button{background:#e3edf9;color:#182536} :root[data-theme=light] nav button{background:transparent} :root[data-theme=light] nav button.active{background:#dceafe;color:#185ca8} .kv{grid-template-columns:minmax(95px,1fr) minmax(0,1.2fr)} .kv span{overflow-wrap:anywhere} .toolbar{display:flex;gap:8px;flex-wrap:wrap;margin:12px 0} .metric{font-variant-numeric:tabular-nums} summary{cursor:pointer;color:var(--muted);margin-top:12px} .scroll{max-width:100%} .grid{grid-template-columns:repeat(auto-fit,minmax(min(100%,310px),1fr))} .tag{font-size:12px;color:var(--muted)} canvas{height:170px} #health{max-width:55%;text-align:right} .good{font-weight:600} :root[data-theme=light] .bad{color:#a45b00}

:root{--bg:#0c1320;--panel:#152132;--line:#2b3b50;--blue:#84bfff;--muted:#a4b4c8}aside{width:236px;padding:24px 18px;background:linear-gradient(165deg,var(--panel),var(--bg));overflow-y:auto}main{margin-left:236px;padding:32px;max-width:1600px}nav button{display:flex;align-items:center;gap:12px;font-weight:550;padding:12px;border-radius:9px}nav button svg,h3 svg{width:20px;height:20px;flex:none}nav button.active{box-shadow:inset 3px 0 var(--blue)}section{box-shadow:0 5px 18px #0001;padding:22px}h3{display:flex;align-items:center;gap:9px;color:inherit;font-size:16px}h3 svg{color:var(--blue)}header{border-bottom:1px solid var(--line);padding-bottom:18px}h2{font-size:28px;letter-spacing:-.5px}.metric{font-size:32px;letter-spacing:-1px}button:hover{filter:brightness(1.15)}button:focus-visible,input:focus-visible,select:focus-visible{outline:2px solid var(--blue)}.field{display:block;border:0;padding:8px 0}.field input,.field select{display:block;width:100%;height:auto;margin-top:7px;background:var(--bg);color:inherit;border:1px solid var(--line);border-radius:7px;padding:10px;font:inherit}.callout{border-left:3px solid var(--blue);padding:10px 14px;background:var(--bg);border-radius:6px;line-height:1.5}.brand{display:flex;align-items:center;gap:10px}.brand svg{width:30px;height:30px;color:var(--blue)}@media(max-width:720px){aside{width:auto;padding:14px;overflow:visible}main{margin:0;padding:14px}nav button{gap:6px;padding:9px}nav button svg{width:17px;height:17px}h2{font-size:21px}}
.topology{display:flex;align-items:center;justify-content:space-around;gap:12px;padding:15px 0}.topology>div{display:grid;justify-items:center;gap:8px;text-align:center;min-width:0}.statusicon{display:grid;place-items:center;width:58px;height:58px;border:1px solid var(--line);border-radius:18px;color:var(--blue);background:var(--bg)}.statusicon svg{width:30px;height:30px}.connector{color:var(--muted);font-size:24px}.topology small{overflow-wrap:anywhere}.callout[hidden]{display:none}@media(max-width:500px){.statusicon{width:42px;height:42px}.statusicon svg{width:23px;height:23px}.connector{font-size:16px}.topology{gap:5px}} 
/* Compact, locally rendered status console */
:root{--cyan:#35c9ee;--purple:#b19aff;--amber:#f6bd60;--red:#f87583;--green:#54d6a0}aside{width:202px;padding:14px 10px}main{margin-left:202px;padding:16px 18px;max-width:none}nav{gap:3px;margin-top:15px}nav button{padding:8px 9px;gap:9px;font-size:13px}header{margin-bottom:11px;padding-bottom:10px}h2{font-size:23px}h3{font-size:14px;margin-bottom:9px;gap:7px}section{padding:13px 15px;border-radius:9px;box-shadow:none;align-self:start}.grid{gap:10px;grid-template-columns:repeat(auto-fit,minmax(min(100%,255px),1fr));align-items:start}.kv{gap:6px 10px;margin:8px 0;font-size:13px}.metric{font-size:26px;letter-spacing:-.4px}td,th{padding:6px 8px;font-size:12px}.topology{padding:4px 0;gap:8px}.topology>div{gap:4px}.statusicon{width:40px;height:40px;border-radius:11px}.statusicon svg{width:23px;height:23px}.connector{font-size:18px}.topology>div:first-child .statusicon{color:var(--green)}.topology>div:last-child .statusicon{color:var(--cyan)}#notice{margin:5px 0}#notice:empty{display:none}.toolbar{margin:7px 0;gap:6px}button{padding:7px 10px}label{padding:8px 0}.field{padding:5px 0}.field input,.field select{padding:7px;margin-top:4px}canvas{height:115px;margin:5px 0}p{margin:7px 0}details{margin-top:6px}.callout{padding:7px 10px}.accent-cyan h3 svg,.accent-cyan .metric{color:var(--cyan)}.accent-vpn h3 svg{color:var(--purple)}.accent-health h3 svg{color:var(--amber)}.accent-local h3 svg{color:var(--green)}.display-preview{max-width:240px;aspect-ratio:240/135;background:#080e18;color:#f4f8ff;border:5px solid #344459;border-radius:13px;padding:9px 12px;display:grid;align-content:space-between;gap:5px;margin:12px auto;font-size:12px}.display-preview strong{font-size:22px;line-height:1.1}.display-preview .display-accent{color:var(--display-color,#56aaff)}.formgrid{display:grid;grid-template-columns:repeat(auto-fit,minmax(125px,1fr));gap:6px 10px}.caprow{display:flex;justify-content:space-between;gap:10px;border-bottom:1px solid var(--line);padding:6px 0}.caprow span:last-child{color:var(--muted);text-align:right}.meter30{height:6px;background:var(--line);border-radius:8px;overflow:hidden;margin:5px 0}.meter30 i{display:block;height:100%;background:var(--cyan);width:0;transition:width .2s}.warning30{color:var(--amber)}:root[data-theme=light]{--cyan:#087da1;--purple:#7147c4;--amber:#a45e00;--green:#087749;--red:#ba253e}@media(max-width:720px){aside{width:auto;padding:10px;position:static}main{margin:0;padding:10px}nav{margin-top:8px}nav button{padding:7px;gap:5px}.grid{grid-template-columns:repeat(auto-fit,minmax(min(100%,230px),1fr))}section{padding:12px}header{margin-bottom:8px}h2{font-size:20px}}
main{min-width:0;width:calc(100% - 202px);overflow-wrap:anywhere}.grid{min-width:0;grid-template-columns:repeat(auto-fit,minmax(min(100%,260px),1fr))}section{min-width:0}.formgrid{grid-template-columns:repeat(auto-fit,minmax(min(100%,145px),1fr))}.formgrid>*{min-width:0}.field input,.field select{min-width:0;max-width:100%}pre{max-width:100%;overflow:auto}.metric{font-size:24px}.topology{padding:0;gap:6px}.statusicon{width:36px;height:36px}.display-preview{display:none}#screen40{display:block;width:135px;height:240px;image-rendering:pixelated;margin:8px auto;border-radius:8px;outline:4px solid #344459;background:#080e18}#screenButtons40 button{flex:1 1 95px}.screen-controls{display:grid;gap:6px}.screen-note{color:var(--amber)}[data-page="Display"]{grid-template-columns:repeat(auto-fit,minmax(min(100%,300px),1fr))}@media(max-width:720px){main{width:100%}}
/* Cohesive page layouts: bounded workspace, predictable columns, full-width tables. */
main{width:auto;max-width:1500px;padding:20px 24px;min-width:0}header{gap:12px}header>*{min-width:0}.grid{grid-template-columns:repeat(2,minmax(0,1fr));gap:14px;align-items:start}section{padding:16px;min-width:0}section.wide{grid-column:1/-1}.kv{grid-template-columns:minmax(0,1fr) minmax(0,1fr);gap:7px 14px}.kv span{min-width:0}h3{font-size:15px;margin-bottom:12px}.metric{font-size:26px}canvas{height:150px}input:not([type=checkbox]):not([type=radio]),select{width:100%;height:auto;min-height:34px;background:var(--bg);color:inherit;border:1px solid var(--line);border-radius:6px;padding:7px 9px;font:inherit}input[type=checkbox]{width:18px;height:18px;flex:none;margin:0;accent-color:var(--blue)}.field{align-items:stretch}.formgrid{grid-template-columns:repeat(2,minmax(0,1fr))}.topology{max-width:740px;margin:auto;padding:8px 0}.topology>div{flex:1}.topology .connector{flex:0}.scroll{overflow-x:auto}.scroll table{min-width:100%}pre{overflow:auto;max-height:360px}.playlist-row{display:grid;grid-template-columns:22px minmax(0,1fr) 96px 32px 32px;align-items:center;gap:7px;padding:7px 0;border-bottom:1px solid var(--line)}.playlist-row select{min-width:0;padding:5px;font-size:12px}.playlist-name{display:flex;gap:8px;align-items:center;min-width:0}.playlist-name svg{width:19px;height:19px;flex:none}.playlist-row button{padding:5px;min-width:30px}.playlist-heading{display:flex;justify-content:space-between;gap:10px;color:var(--muted);font-size:12px;margin:8px 0}#screen40{width:135px;height:240px;max-width:100%;margin:12px auto;image-rendering:auto} [data-page="Display"]{grid-template-columns:minmax(0,1fr) minmax(0,1fr)}[data-page="Display"] section:first-child{grid-row:span 2}[data-page="Travel"] section:first-child{grid-column:auto}[data-page="Wireless"] section:first-child{grid-column:1/-1}[data-page="Wireless"] section:first-child label{max-width:360px}[data-page="Wireless"] section:first-child .kv{max-width:420px}[data-page="Performance"] section:last-child{min-width:0}[data-page="Advanced"] section:nth-child(7){grid-column:auto}.section-note{font-size:12px;color:var(--muted)}
@media(min-width:1250px){[data-page="Overall Status"],[data-page="Overview"],[data-page="Administration"],[data-page="Advanced"]{grid-template-columns:repeat(3,minmax(0,1fr))}}
@media(max-width:1050px){[data-page="Display"]{grid-template-columns:1fr}[data-page="Display"] section:first-child{grid-row:auto}}
@media(max-width:850px){.grid,[data-page="Display"]{grid-template-columns:1fr}main{padding:14px}.formgrid{grid-template-columns:repeat(2,minmax(0,1fr))}}
@media(max-width:720px){main{width:100%;margin:0;padding:12px}aside{position:static;width:auto}nav{display:flex;overflow-x:auto}.grid{gap:10px}.playlist-row{grid-template-columns:20px minmax(0,1fr) 77px 28px 28px;gap:4px}.playlist-row button{min-width:0}.playlist-name{gap:4px}}
.vpnbranch80{display:flex;align-items:center;justify-content:center;gap:10px;flex-wrap:wrap;border-top:1px dashed var(--line);margin-top:9px;padding-top:10px}.vpnbranch80 strong{color:var(--purple)}.state80{font-size:13px;font-weight:650}.state80.off{color:var(--red)}.state80.wait{color:var(--amber)}.state80.on{color:var(--green)}#mobileNav80{display:none}@media(max-width:720px){#mobileNav80{display:block;width:100%;margin-top:10px;text-align:left}nav{display:grid;grid-template-columns:repeat(2,minmax(0,1fr));overflow:visible;gap:3px}nav button{white-space:normal;min-width:0}nav button span{overflow-wrap:anywhere}nav.collapsed80{display:none}}
a{color:var(--blue);overflow-wrap:anywhere}#project91{font-size:12px;margin-top:12px}#about91 .toolbar{flex-wrap:wrap}</style><aside><div class="brand"><svg viewBox="0 0 24 24" fill="none" stroke="currentColor" stroke-width="1.7"><rect x="2" y="10" width="20" height="10" rx="3"/><path d="M6 10V4m12 6V4M6 15h2m3 0h2m3 0h2"/></svg><h1>UTR Enhanced</h1></div><small>Local administration · 0.9 Beta 3</small><button id="mobileNav80" aria-controls="nav" aria-expanded="true">Navigation ▾</button><nav id="nav"></nav><div class="toolbar"><button id="theme">Light / dark</button><button id="logout90">Sign out</button></div><p id="sidevpn" class="muted">VPN status pending</p><footer class="muted" id="project91"><a href="https://github.com/Wnt2Fly/utr-enhanced" target="_blank" rel="noopener noreferrer">UTR Enhanced · GitHub</a></footer></aside><main><header><h2 id="heading">Overall Status</h2><small id="health">Connecting…</small></header><div id="notice" role="status"></div>
<div class="grid" data-page="Overall Status"><section class="wide"><h3>Connection at a glance</h3><div class="topology"><div><span class="statusicon" data-status-icon="Internet"></span><strong>Internet</strong><small id="stInternet">Checking…</small></div><span class="connector">→</span><div><span class="statusicon" data-status-icon="Overall Status"></span><strong>Travel Router</strong><small id="stRouter">Checking…</small></div><span class="connector">→</span><div><span class="statusicon" data-status-icon="Wireless"></span><strong>Clients</strong><small id="stClients">Checking…</small></div></div><div class="vpnbranch80"><span class="statusicon" data-status-icon="Teleport"></span><strong>Teleport tunnel</strong><span id="topVpn80" class="state80 wait">Checking…</span><span id="topSite80"></span></div><p id="stWarning" class="callout" hidden></p></section><section><h3>Internet uplink</h3><div class="metric" id="stUplink">—</div><div class="kv" id="stWan"></div></section><section><h3>Teleport status</h3><div class="metric" id="stVPN">—</div><div class="kv" id="stTunnel"></div><div class="toolbar"><button data-action="vpn-retry">Retry Teleport</button><button id="vpnOpen80">VPN details</button></div><small>Native connection status; client traffic routing is not independently verified.</small></section><section><h3>Live traffic</h3><div class="metric" id="stTraffic">—</div><small>Active WAN interface · current sample</small></section><section><h3>System health</h3><div class="kv" id="stSystem"></div></section><section><h3>Local network</h3><div class="kv" id="stLocal"></div></section><section><h3>Connection health</h3><div class="kv" id="stHealth"></div></section></div>
<div class="grid" data-page="Overview" hidden><section><h3>CPU utilization</h3><div class="metric" id="cpuval">—</div><canvas id="cpu" width="600" height="160"></canvas><small id="cpusummary"></small></section><section><h3>Memory utilization</h3><div class="metric" id="memval">—</div><canvas id="mem" width="600" height="160"></canvas><small id="memsummary"></small></section><section><h3>Uplink throughput</h3><div class="metric" id="netval">—</div><canvas id="net" width="600" height="160"></canvas><small>Blue: receive · Green: transmit · Mbps</small></section><section><h3>Router</h3><div class="kv" id="syskv"></div></section><section><h3>Internet</h3><div class="kv" id="overviewuplink"></div></section><section><h3>Teleport</h3><div class="kv" id="overviewvpn"></div></section></div>
<div class="grid" data-page="Wireless" hidden><section><h3>Network visibility</h3><label>Hide 2.4 GHz<input id="hide24" type="checkbox" data-setting="hide24"></label><label>Hide 5 GHz<input id="hide5" type="checkbox" data-setting="hide5"></label><div class="kv" id="radiokv"></div><small>Changes can interrupt wireless clients. Save under System to retain settings.</small></section><section class="wide"><h3>Connected wireless stations</h3><div class="scroll"><table><thead><tr><th>Device</th><th>Band</th><th>MAC</th><th>IP address</th><th>Channel</th><th>TX rate</th><th>RX rate</th><th>Signal</th></tr></thead><tbody id="clients"></tbody></table></div><details><summary>Driver diagnostics</summary><pre id="rawclients"></pre></details></section><section><h3>Client labels</h3><form id="aliasForm80"><label class="field">MAC address<input id="aliasMac80" required maxlength="17" placeholder="02:00:00:00:00:01"></label><label class="field">Name (letters, numbers, spaces, . _ -)<input id="aliasName80" maxlength="40" required></label><div class="toolbar"><button type="submit">Save label</button><button type="button" id="aliasRemove80">Remove label</button></div></form><div class="kv" id="aliases80"></div><small>Labels override DHCP names in UTR Enhanced only. Up to 32 labels; save settings to flash to retain them after reboot.</small></section></div>
<div class="grid" data-page="Internet" hidden><section><h3>Active uplink</h3><div class="kv" id="uplinkkv"></div><details><summary>Driver details</summary><pre id="rawuplink"></pre></details></section><section><h3>WAN/LAN performance</h3><label>WAN GRO<input id="gro0" type="checkbox" data-setting="gro0"></label><label>LAN GRO<input id="gro1" type="checkbox" data-setting="gro1"></label><div class="kv" id="linkkv"></div><details><summary>Driver output</summary><pre id="gro"></pre></details></section><section><h3>LAN DHCP configuration</h3><div id="lan50" class="kv"></div><small>Native DHCP settings; editing not enabled until apply and rollback paths are verified.</small></section></div>
<div class="grid" data-page="Teleport" hidden><section><h3>Tunnel status</h3><div class="metric" id="vpnstate">—</div><div class="kv" id="vpnkv"></div><button data-action="vpn-retry">Retry connection</button> <button data-action="vpn-disconnect">Disconnect</button><p class="muted">Disconnect may send traffic outside the tunnel if killswitch is off.</p><div class="toolbar"><button data-action="vpn-kill-on">Enable killswitch</button><button data-action="vpn-kill-off">Disable killswitch</button></div><div class="toolbar"><button data-action="recovery-on">Enable automatic retry</button><button data-action="recovery-off">Disable automatic retry</button></div><div class="kv" id="recoverykv"></div><small>Recovery requires a previously connected tunnel, an open uplink and killswitch enabled. Manual disconnect disarms recovery.</small></section><section><h3>Saved VPN profiles</h3><div id="vpnProfiles30" class="kv"></div><div id="vpnSite50" class="kv"></div><form id="vpnProfileForm30"><label class="field">Profile<select id="vpnSelect30"><option value="">No profile selected</option></select></label><button type="submit">Connect selected profile</button></form><div class="toolbar"><button id="rename50" type="button">Rename inactive profile</button><button id="delete50" type="button">Delete inactive profile</button></div><small>Rename/delete only inactive, unselected profiles. Save settings to flash afterward.</small><small>Native WireGuard, OpenVPN and Teleport profiles when the API exposes a recognized ID, name and type. No configuration secrets are sent to the browser. Connecting can replace the active VPN.</small></section></div>
<div class="grid" data-page="System" hidden><section><h3>Configuration</h3><p class="muted">Settings apply immediately. Save writes them to flash. Unsaved settings may be lost on reboot.</p><button data-action="save">Save settings to flash</button> <button id="refresh">Refresh now</button><p><button id="export">Download diagnostic snapshot</button></p><small>Snapshot contains local network identifiers; keep it private. It is not a restorable configuration backup.</small></section><section><h3>System details</h3><div class="kv" id="systemkv"></div><details><summary>Raw system data</summary><pre id="system"></pre><pre id="memory"></pre></details><p class="muted">Stock firmware. No external services.</p></section></div><div class="grid" data-page="Diagnostics" hidden><section><h3>Connection health</h3><div class="kv" id="diagkv"></div><details><summary>Probe output</summary><pre id="diagnostics">Waiting for sample</pre></details><small>Router-originated probes every 60 seconds; not proof of client VPN routing.</small><label class="field">Test destination (IPv4 or hostname)<input id="diagTarget60" value="1.1.1.1" maxlength="100"></label><label class="field">DNS lookup name<input id="dnsTarget60" value="example.com" maxlength="100"></label><p><button id="runDiag50">Run ping and DNS tests</button></p><pre id="diag50">No manual test run</pre></section><section><h3>Recovery policy</h3><pre id="healthmode"></pre><p class="muted">Monitor-only by default. Native UniFi remains responsible for uplink selection and captive portals.</p></section><section class="wide"><h3>Boot milestones</h3><div class="kv" id="bootkv"></div><details><summary>Kernel events</summary><pre id="boot"></pre></details><small>Kernel timestamps; first observed association is not necessarily AP readiness.</small></section></div><div class="grid" data-page="Performance" hidden><section class="wide"><h3>Interface accounting since interface creation</h3><div class="scroll"><table><thead><tr><th>Network interface</th><th>Received</th><th>Sent</th><th>RX errors</th><th>TX errors</th><th>RX drops</th><th>TX drops</th></tr></thead><tbody id="ifstats"></tbody></table></div><small>Totals may overlap across interfaces; not billable usage or per-device accounting.</small></section><section><h3>Kernel resources</h3><div class="kv" id="resourcekv"></div><details><summary>Kernel output</summary><pre id="resources"></pre></details></section><section><h3>Radio information</h3><div class="scroll"><table><thead><tr><th>Radio</th><th>Channel</th><th>Signal</th><th>SNR</th></tr></thead><tbody id="radiotable"></tbody></table></div><details><summary>Driver output</summary><pre id="radioinfo"></pre></details></section></div><div class="grid" data-page="Travel" hidden><section class="wide"><h3>Connect to a wireless uplink</h3><p class="callout">Uses the native UniFi connection API. Changing uplink can interrupt internet and VPN traffic. Credentials are sent in an authenticated HTTPS POST body, not a URL.</p><label class="field">Network name (SSID)<input id="ssid20" autocomplete="off" maxlength="32"></label><label class="field">Security<select id="security20"><option value="open">Open network</option><option value="psk">Personal WPA / WPA2 / WPA3</option></select></label><label class="field">Network password<input id="psk20" type="password" autocomplete="new-password" maxlength="64"></label><div class="toolbar"><button id="connect20">Connect</button><button data-action="reconnect20">Reconnect current uplink</button><button data-action="active-scan20">Request active scan</button></div><small>Active scanning can interrupt traffic; cached results may lag. Enterprise setup remains in UniFi.</small></section><section><h3>Captive portal</h3><pre id="portal20">Waiting for status</pre><button data-action="portal-on20">Force detection (10 minutes)</button> <button data-action="portal-off20">Clear override</button><p>After forcing detection, open a new browser tab to <a href="http://neverssl.com" target="_blank" rel="noopener noreferrer">an HTTP page</a> to trigger the network's login. Never enter credentials on an unexpected portal.</p></section><section class="wide"><h3>Nearby wireless networks — cached discovery</h3><div class="toolbar"><button data-action="scan-cache">Read current scan cache</button></div><p class="muted" id="scanage">No cache collected yet.</p><div class="scroll"><table><thead><tr><th>Network</th><th>Band</th><th>Channel</th><th>Signal</th><th>Security</th><th>BSSID</th></tr></thead><tbody id="scanrows"></tbody></table></div><small>Reads existing driver scan results without initiating an active scan. Results may be stale or empty. Use the active scan or connection form above when needed.</small></section><section><h3>Connection readiness</h3><div class="kv" id="travelkv"></div><p class="muted">A captive portal may require signing in through the native UniFi workflow. Router-originated probes do not establish whether client traffic uses Teleport.</p></section><section><h3>Session usage</h3><div class="kv" id="sessionkv"></div><button id="sessionreset">Reset session counters</button><p class="muted">Browser-session estimates, reset on refresh or interface change. Not provider billing or per-device usage.</p></section><section class="wide"><h3>Travel notes</h3><p class="muted">Keep a reminder of the hotel or ship network and login procedure. Stored only in this browser. Do not enter passwords or invitation tokens.</p><textarea id="travelnotes" maxlength="1000" rows="4" style="width:100%;background:var(--bg);color:inherit;border:1px solid var(--line);border-radius:7px;padding:10px"></textarea><div class="toolbar"><button id="notesave">Save notes locally</button></div></section></div>
<div class="grid" data-page="Administration" hidden><section><h3>SSH access</h3><div class="kv" id="ssh20"></div><p class="callout">Native SSH enablement and persistent password changes remain in UniFi. The watchdog attempts to restore existing authorized public keys. Do not disable your recovery access.</p></section><section><h3>Security and certificates</h3><p>HTTPS is restricted to the LAN. Keep the private certificate key and backups off shared systems.</p><button id="certhelp20">Certificate trust instructions</button><p id="certtext20" class="muted"></p><h3>Web administrator password</h3><form id="password79"><label class="field">New password (24–64 letters, digits, or . _ -)<input id="pw79" type="password" autocomplete="new-password" minlength="24" maxlength="64" required></label><label class="field">Confirm password<input id="pwAgain79" type="password" autocomplete="new-password" required></label><button type="submit">Change web password</button></form><small>Runtime change; sign in with the new password and save settings to flash. SSH remains available for recovery. Use a trusted certificate before submitting credentials.</small></section><section><h3>Router maintenance</h3><button data-action="save">Save settings to flash</button><p><button data-action="reboot20">Restart router</button></p><small>Restart interrupts all connections. No factory reset is exposed.</small></section><section id="about91" class="wide"><h3>Management security</h3><div id="guard93" class="kv"></div><small>LAN-only management; IPv4 and IPv6 rules are checked live. DNS and VPN transport are unchanged.</small><h3>About UTR Enhanced</h3><p>0.9 Beta 3</p><p>Independent local administration and LCD customization for UniFi Travel Router.</p><p>Copyright © 2026 Todd McCartney · Original project code: MIT license. Third-party components retain their own terms.</p><div class="toolbar"><a href="https://github.com/Wnt2Fly/utr-enhanced" target="_blank" rel="noopener noreferrer">GitHub project</a> · <a href="https://github.com/Wnt2Fly/utr-enhanced/issues" target="_blank" rel="noopener noreferrer">Report an issue</a> · <a href="https://github.com/Wnt2Fly/utr-enhanced/releases" target="_blank" rel="noopener noreferrer">Releases</a> · <a href="https://github.com/Wnt2Fly/utr-enhanced/blob/main/LICENSE" target="_blank" rel="noopener noreferrer">MIT license</a> · <a href="https://github.com/Wnt2Fly/utr-enhanced/blob/main/THIRD-PARTY-NOTICES.md" target="_blank" rel="noopener noreferrer">Third-party notices</a> · <a href="https://github.com/Wnt2Fly/utr-enhanced/security/policy" target="_blank" rel="noopener noreferrer">Security policy</a></div><p class="muted">Not affiliated with, endorsed by, or supported by Ubiquiti Inc. UniFi and Ubiquiti are trademarks of their respective owners. Links open only when selected; no automatic update checks.</p></section></div><div class="grid" data-page="Display" hidden><section><h3>Live physical display</h3><canvas id="screen40" width="135" height="240" aria-label="Physical LCD mirror"></canvas><div class="toolbar"><button id="capture40">Refresh screen</button><label style="gap:8px">Live mirror<input id="live40" type="checkbox" checked></label></div><small id="screenInfo40">Waiting for capture</small><div class="vpnbranch80"><span data-status-icon="Teleport" class="statusicon"></span><strong>Teleport</strong><span id="displayVpn80" class="state80 wait">Checking…</span><span id="displaySite80"></span></div><div class="display-preview" id="lcdPreview" style="display:none"><span class="display-accent">UTR ENHANCED · PREVIEW</span><strong id="lcdUplink">Waiting</strong><span id="lcdVpn">VPN unknown</span><span id="lcdTraffic">— Mbps</span></div><div class="screen-controls"><h3>Custom screen playlist</h3><div class="formgrid"><label class="field">LCD background<select id="bgMode60"><option value="solid">Solid color</option><option value="gradient">Original gradient</option></select></label><label class="field">Solid color<input type="color" id="bgColor60" value="#000000" style="width:100%;height:36px"></label></div><div id="playlist40"></div><div class="toolbar"><button id="apply79">Save &amp; Apply custom mode</button><button id="play40">Preview 120s</button><button data-screen40="stock">Use stock display</button></div><small>Choose screens, reorder, and set 3–60 seconds each. Save & Apply stores the playlist on the router and starts continuous custom rendering until you select stock or reboot. Save settings to flash under System to retain the playlist. Stock mode starts after reboot. Custom mode suspends native display behavior, including motion and timeout; wake the LCD first.</small><div id="mode40" role="status"></div></div><div class="kv" id="fb30"></div></section><section><h3>Native display settings</h3><div id="lcmUnavailable" class="callout" hidden>Native display API unavailable on this firmware.</div><form id="lcdForm"><div class="formgrid"><label class="field">Brightness (%)<input id="lcdBrightness" type="number" min="1" max="100" required></label><label class="field">Timeout (seconds)<input id="lcdTimeout" type="number" min="20" max="300" required></label><label class="field">Theme<select id="lcdTheme"><option>blue</option><option>aqua</option><option>green</option><option>pink</option><option>yellow</option><option>orange</option><option>purple</option></select></label><label class="field">Motion sensitivity<input id="lcdMotion" type="number" min="1" max="5" required></label><label class="field">Night mode begins<input id="lcdStart" type="time" required></label><label class="field">Night mode ends<input id="lcdEnd" type="time" required></label><label class="field">Time zone (IANA or auto)<input id="lcdZone" maxlength="64" required></label></div><label>Raise to wake<input id="lcdWake" type="checkbox"></label><div class="toolbar"><button type="submit">Apply native display settings</button><button type="button" id="lcdReload">Reload settings</button></div></form><small>Equal night-mode times disable night mode. The native firmware owns persistence.</small></section></div>
<div class="grid" data-page="Advanced" hidden><section><h3>Native device settings</h3><form id="deviceForm30"><label class="field">Device name (1–16 ASCII characters)<input id="deviceName30" maxlength="16" required pattern="[A-Za-z0-9_. -]{1,16}"></label><button type="submit">Apply device name</button></form><div class="kv" id="powerkv30"></div><div class="toolbar" id="powerButtons30"><button data-action="power30-disabled">Normal</button><button data-action="power30-auto">Auto</button><button data-action="power30-forced">Low power</button></div><small>Power mode changes are available only when native firmware reports support.</small></section><section><h3>Router-originated throughput benchmark</h3><form id="benchForm30"><label class="field">Private IPv4 iperf3 server<input id="benchHost30" placeholder="192.168.2.4" required maxlength="15"></label><div class="formgrid"><label class="field">Streams<select id="benchStreams30"><option>1</option><option>4</option></select></label><label class="field">Direction<select id="benchDir30"><option value="send">Send</option><option value="receive">Receive</option></select></label></div><button type="submit">Run 10-second benchmark</button></form><pre id="benchResult30">No benchmark run</pre><small>Uses an existing iperf3 server on a private IP, TCP port 5201. Tests router-originated traffic, not client forwarding throughput. Can temporarily increase latency.</small></section><section><h3>Remembered Wi-Fi networks</h3><div id="savedWifi30"></div><small>Names only, when the native API exposes a recognized SSID field. To connect use the Travel page and supply credentials if required.</small></section><section><h3>Network capabilities</h3><div id="caps30"></div><small>Detected utilities, not proof of support for every operation.</small></section><section><h3>Packet queue tuning</h3><div class="kv" id="queue30"></div><div class="toolbar"><button data-action="queue30-1000">Default (1000)</button><button data-action="queue30-2048">2048</button><button data-action="queue30-4096">4096</button></div><small>Runtime-only experimental values. No established routing improvement; reboot restores stock settings.</small></section><section class="wide"><h3>Routing and firewall inspection</h3><div class="formgrid"><div><details><summary>IPv4 routing tables</summary><pre id="routes30"></pre></details><details><summary>Policy routing</summary><pre id="rules30"></pre></details><details><summary>IPv6 routes</summary><pre id="ipv630"></pre></details></div><div><details><summary>Firewall input counters</summary><pre id="firewall30"></pre></details><details><summary>Queue disciplines</summary><pre id="qdisc30"></pre></details><details><summary>DHCP leases</summary><pre id="leases30"></pre></details></div></div><small>Read-only inspection. Stock firewall and routing ownership is retained.</small></section><section><h3>Radio driver capabilities</h3><pre id="radio30"></pre><small>Read-only, with no SSID keys or wireless credentials.</small></section><section><h3>Development and recovery</h3><p>Native SSH and VPN profile mutation are not enabled until their persistence and response formats are verified. Use the existing UniFi app and SSH for these functions.</p><button id="export30">Export advanced diagnostic snapshot</button></section></div>
</main><script>
'use strict';const icons={"Overview": "<rect x=\"3\" y=\"3\" width=\"7\" height=\"7\" rx=\"1\"/><rect x=\"14\" y=\"3\" width=\"7\" height=\"7\" rx=\"1\"/><rect x=\"3\" y=\"14\" width=\"7\" height=\"7\" rx=\"1\"/><rect x=\"14\" y=\"14\" width=\"7\" height=\"7\" rx=\"1\"/>", "Wireless": "<path d=\"M2 8a16 16 0 0 1 20 0M5 12a11 11 0 0 1 14 0M9 16a5 5 0 0 1 6 0\"/><circle cx=\"12\" cy=\"20\" r=\"1\"/>", "Internet": "<circle cx=\"12\" cy=\"12\" r=\"9\"/><ellipse cx=\"12\" cy=\"12\" rx=\"4\" ry=\"9\"/><path d=\"M3 12h18\"/>", "Teleport": "<path d=\"M12 2 21 6v6c0 5-5 8-9 10-4-2-9-5-9-10V6zM8 12l3 3 5-6\"/>", "Diagnostics": "<path d=\"M2 12h5l3-8 4 16 3-8h5\"/>", "Performance": "<path d=\"M4 19a9 9 0 1 1 16 0M12 14l5-6\"/><circle cx=\"12\" cy=\"14\" r=\"1\"/>", "Travel": "<rect x=\"4\" y=\"7\" width=\"16\" height=\"14\" rx=\"2\"/><path d=\"M9 7V3h6v4M8 7v14M16 7v14\"/>", "System": "<rect x=\"3\" y=\"4\" width=\"18\" height=\"16\" rx=\"2\"/><path d=\"M7 9l3 3-3 3M13 15h4\"/>", "Administration": "<circle cx=\"8\" cy=\"8\" r=\"4\"/><path d=\"M11 11l10 10m-3-3 3-3m-6 0 3-3\"/>"};Object.assign(icons,{Display:'<rect x="2" y="3" width="20" height="14" rx="2"/><path d="M8 21h8m-4-4v4"/>',Advanced:'<path d="M4 6h16M4 12h16M4 18h16"/><circle cx="9" cy="6" r="2"/><circle cx="15" cy="12" r="2"/><circle cx="8" cy="18" r="2"/>',Traffic:'<path d="M7 3v18m-4-4 4 4 4-4M17 21V3m-4 4 4-4 4 4"/>',Health:'<path d="M2 12h5l3-7 4 14 3-7h5"/>',Clients:'<circle cx="9" cy="8" r="3"/><path d="M3 21v-3a6 6 0 0 1 12 0v3m2-16a3 3 0 0 1 0 6m0 4a5 5 0 0 1 4 6"/>'});
function icon(n){return '<svg viewBox="0 0 24 24" fill="none" stroke="currentColor" stroke-width="1.7" stroke-linecap="round" stroke-linejoin="round" aria-hidden="true">'+(icons[n]||icons.System)+'</svg>'}const $=id=>document.getElementById(id);let busy=false,refreshing90=false,pending90=0,last=null,hist={cpu:[],mem:[],net:[]};const settings=['hide24','hide5','gro0','gro1'];icons['Overall Status']=icons.Overview;for(const p of ['Overall Status','Overview','Wireless','Internet','Teleport','Diagnostics','Performance','Travel','System','Administration','Display','Advanced']){let b=document.createElement('button');b.innerHTML=icon(p)+"<span></span>";b.lastChild.textContent=p;b.onclick=()=>{document.querySelectorAll('[data-page]').forEach(x=>x.hidden=x.dataset.page!==p);document.querySelectorAll('nav button').forEach(x=>x.classList.toggle('active',x===b));$('heading').textContent=p};$('nav').append(b)}$('nav').firstChild.click();for(const e of document.querySelectorAll('[data-status-icon]'))e.innerHTML=icon(e.dataset.statusIcon);
function kv(id,rows){let e=$(id);e.replaceChildren();for(const [a,b] of rows){for(const t of [a,b]){let s=document.createElement('span');s.textContent=t??'—';e.append(s)}}}function bytes(n){if(n===null||n===undefined||n===''||!Number.isFinite(+n)||+n<0)return '—';let i=0,v=+n;while(v>=1024&&i<3){v/=1024;i++}return v.toFixed(i?1:0)+' '+['B','KiB','MiB','GiB'][i]}
function chart(id,values,max){let c=$(id),x=c.getContext('2d'),w=c.width,h=c.height,L=48,B=22,T=9;x.clearRect(0,0,w,h);x.font='17px system-ui';x.fillStyle=getComputedStyle(document.documentElement).getPropertyValue('--muted');x.strokeStyle=getComputedStyle(document.documentElement).getPropertyValue('--line');for(let i=0;i<=4;i++){let y=T+(h-B-T)*i/4;x.beginPath();x.moveTo(L,y);x.lineTo(w-5,y);x.stroke();x.fillText((max*(1-i/4)).toFixed(max<10?1:0),2,y+4)}x.fillText('~4 min ago',L,h-2);x.fillText('now',w-35,h-2);let lines=Array.isArray(values[0])?values[0].map((_,i)=>values.map(v=>v[i])):[values];lines.forEach((line,j)=>{x.strokeStyle=['#83b8ff','#65d6a6'][j];x.lineWidth=2;x.beginPath();line.forEach((v,i)=>{let a=L+(59-line.length+1+i)*(w-L-5)/59,b=T+(h-B-T)*(1-Math.max(0,Math.min(1,v/max)));i?x.lineTo(a,b):x.moveTo(a,b)});x.stroke()})}function push(id,v,max){let a=hist[id];a.push(v);if(a.length>60)a.shift();chart(id,a,max||Math.max(1,...a.flat())*1.1)}function avg(a){return a.length?(a.reduce((x,y)=>x+y,0)/a.length).toFixed(1):'—'}
function blocks(t){let b={};for(let part of t.split(/^@@ /m).slice(1)){let n=part.indexOf('\n');b[part.slice(0,n)]=part.slice(n+1).trim()}return b}function stations(raw,arp,names={}){let band='—',rows=[];for(let l of raw.split('\n')){if(l==='ath0'||l==='ath1'){band=l==='ath0'?'2.4 GHz':'5 GHz';continue}let a=l.trim().split(/\s+/);if(!/^([0-9a-f]{2}:){5}[0-9a-f]{2}$/i.test(a[0]))continue;rows.push([names[a[0].toLowerCase()]||"Unknown device",band,a[0],arp[a[0].toLowerCase()]||'—',a[2],a[3],a[4],a[5]+' dBm'])}let e=$('clients');e.replaceChildren();if(!rows.length)rows=[['No stations reported','—','—','—','—','—','—','—']];for(let r of rows){let tr=document.createElement('tr');for(let v of r){let td=document.createElement('td');td.textContent=v??'—';tr.append(td)}e.append(tr)}}
const rawFetch90=window.fetch.bind(window);let queue90=Promise.resolve();
window.fetch=(path,opts={})=>{let mut=(opts.method||'GET').toUpperCase()==='POST';if(mut)pending90++;let task=queue90.then(async()=>{let r=await rawFetch90(path,opts);if(r.status!==401)await r.clone().arrayBuffer();if(r.status===401){location.replace('/login');throw Error('Session expired; sign in again.')}return r});queue90=task.catch(()=>{});return task.finally(()=>{if(mut)pending90--})};
$('logout90').onclick=async()=>{try{await fetch('/logout',{method:'POST',headers:{'X-UTR-Action':'1'}})}finally{location.replace('/login')}};
async function refresh(){if(busy||refreshing90||pending90)return;refreshing90=true;try{let r=await fetch('/status',{cache:'no-store'});if(!r.ok)throw Error('HTTP '+r.status);let b=blocks(await r.text());for(const k of ['system','memory','gro'])$(k).textContent=b[k]||'Unavailable';$('rawclients').textContent=b.clients||'';$('rawuplink').textContent=b.uplink||'';let cfg=Object.fromEntries((b.settings||'').split('\n').map(l=>l.split('=')));for(let k of settings){$(k).checked=cfg[k]==='1';$(k).disabled=!(k in cfg)}let m=Object.fromEntries((b.memory||'').split('\n').map(l=>[l.split(':')[0],parseInt(l.split(':')[1])]));let pct=100*(1-m.MemAvailable/m.MemTotal);if(Number.isFinite(pct)){$('memval').textContent=pct.toFixed(1)+'%';$('memsummary').textContent=bytes(m.MemAvailable*1024)+' available / '+bytes(m.MemTotal*1024);push('mem',pct,100)}let c=(b.cpu||'').split(/\s+/).slice(1,9).map(Number),n=(b.net||'').split(/\s+/),now=performance.now()/1000,sum=c.reduce((a,v)=>a+v,0),idle=c[3]+c[4];if(last&&sum>last.sum){let u=100*(1-(idle-last.idle)/(sum-last.sum));$('cpuval').textContent=u.toFixed(1)+'%';push('cpu',u,100);$('cpusummary').textContent='Average '+avg(hist.cpu)+'% · Peak '+Math.max(...hist.cpu).toFixed(1)+'%'}if(last&&n.length===3&&n[0]===last.iface&&+n[1]>=last.rx&&+n[2]>=last.tx){let rx=(+n[1]-last.rx)*8/(now-last.time)/1e6,tx=(+n[2]-last.tx)*8/(now-last.time)/1e6;$('netval').textContent=rx.toFixed(2)+' ↓ / '+tx.toFixed(2)+' ↑ Mbps';push('net',[rx,tx])}last={sum,idle,iface:n[0],rx:+n[1],tx:+n[2],time:now};let sys=(b.system||'').split('\n');kv('syskv',[['Firmware',sys[0]],['Uptime',duration(parseFloat(b.uptime10))],['Architecture',sys[2]]]);let u=b.uplink||'',route=u.split('\n')[0],iface=route.match(/dev (\S+)/)?.[1],gw=route.match(/via (\S+)/)?.[1],src=route.match(/src (\S+)/)?.[1];let lines=u.split('\n'),signal=lines.filter(l=>l.includes('Signal level=')).at(-1)?.match(/Signal level=(-?\d+)/)?.[1];let ur=[['Connection',ifaceName(iface)],['Gateway',gw],['Address',src]];let active=radioRows(b.radioinfo||'').find(x=>x.id===iface);if(active&&active.signal!==null)ur.push(['Signal',active.signal+' dBm'],['Signal quality',quality(active.signal)],['SNR',active.snr===null?'—':active.snr+' dB']);kv('uplinkkv',ur);kv('overviewuplink',ur);let v={};try{v=JSON.parse(b.vpn)}catch{}let state=v.connected?'Connected':v.connecting?'Connecting':v.success?'Disconnected':'Unavailable';$('vpnstate').textContent=state;$('vpnstate').className='metric '+(v.connected?'good':'bad');$('sidevpn').textContent='Teleport: '+state;let age=v.stats?.last_handshake?duration(Math.max(0,Math.round(Date.now()/1000-v.stats.last_handshake)))+' ago':'—';let vr=[['Status',state],['Killswitch',v.killswitch_enabled===true?'On':v.killswitch_enabled===false?'Off':'—'],['Received',bytes(v.stats?.rx_bytes)],['Sent',bytes(v.stats?.tx_bytes)],['Handshake',age]];kv('vpnkv',vr);kv('overviewvpn',vr);kv('radiokv',[['2.4 GHz actual',b.wireless?.match(/ath0\s+get_hide_ssid:([01])/)?.[1]==='1'?'Hidden':b.wireless?.match(/ath0\s+get_hide_ssid:0/)?'Visible':'—'],['5 GHz actual',b.wireless?.match(/ath1\s+get_hide_ssid:([01])/)?.[1]==='1'?'Hidden':b.wireless?.match(/ath1\s+get_hide_ssid:0/)?'Visible':'—']]);let arp={};for(let l of (b.arp||'').split('\n')){let a=l.trim().split(/\s+/);if(a[5]==='br-lan'&&a[2]==='0x2')arp[a[3].toLowerCase()]=a[0]}let names={};for(let line of (b.lease10||'').split('\n')){let a=line.split(/\s+/);if(a.length===3&&a[2]!=='*')names[a[0].toLowerCase()]=a[2]}Object.assign(names,aliases80(b));stations(b.clients||'',arp,names);enhance(b);travelUpdate(b,v);update20(b);update30(b);update80(b,v);for(const k of ['diagnostics','healthmode','boot','resources','radioinfo'])$(k).textContent=b[k]||'Unavailable';let it=$('ifstats');it.replaceChildren();for(let l of (b.interfaces||'').split('\n')){let a=l.trim().split(/\s+/);if(a.length!==7)continue;let tr=document.createElement('tr');for(let v of [ifaceName(a[0]),bytes(a[1]),bytes(a[2]),...a.slice(3)]){let td=document.createElement('td');td.textContent=v;tr.append(td)}it.append(tr)}$('health').textContent='Updated ' +new Date().toLocaleTimeString()}catch(e){$('health').textContent='Unavailable: '+e.message}finally{refreshing90=false}}
async function action(a){if(busy||pending90){$('notice').textContent='Another administrative operation is in progress.';return;}if(['reboot20','reconnect20','active-scan20','portal-on20','portal-off20'].includes(a)&&!confirm('This operation may interrupt network access. Continue?'))return;if(a.startsWith('power30-')&&!confirm('Apply native radio power mode? Connectivity may briefly change.'))return;if(a==='vpn-disconnect'&&!confirm('Disconnect Teleport? Traffic may leave the tunnel.'))return;if(a==='save'&&!confirm('Save settings to flash?'))return;if(a==='vpn-kill-off'&&!confirm('Disable killswitch? Traffic may escape the VPN.'))return;if(a==='vpn-kill-on'&&!confirm('Enable killswitch? Internet may stop if Teleport disconnects.'))return;busy=true;$('notice').textContent=a==='save'?'Save queued; saving and verifying flash. Do not disconnect or reboot…':'Applying '+a+'…';document.querySelectorAll('button,input').forEach(e=>e.disabled=true);try{let r=await fetch('/action/'+a,{method:'POST',headers:{'X-UTR-Action':'1'}});$('notice').textContent=(r.ok?'Completed: ':'Failed: ')+a+' · '+await r.text()}catch(e){$('notice').textContent=e.message}finally{busy=false;document.querySelectorAll('button,input').forEach(e=>e.disabled=false);refresh()}}for(let e of document.querySelectorAll('[data-setting]'))e.onchange=()=>action(e.dataset.setting+'-'+(e.checked?'1':'0'));for(let e of document.querySelectorAll('[data-action]'))e.onclick=()=>action(e.dataset.action);$('refresh').onclick=refresh;

let snapshot=null;
function ifaceName(i){return ({eth0:'Ethernet WAN',eth1:'Ethernet LAN',ath0:'2.4 GHz access point',ath1:'5 GHz access point',ath4:'2.4 GHz Wi-Fi uplink',ath5:'5 GHz Wi-Fi uplink',usb0:'USB uplink',wg0:'Teleport tunnel'})[i]||i||'Unavailable'}
function duration(n){if(!Number.isFinite(n))return '—';n=Math.floor(n);let d=Math.floor(n/86400),h=Math.floor(n%86400/3600),m=Math.floor(n%3600/60);return (d?d+'d ':'')+(h?h+'h ':'')+(m?m+'m ':'')+(n%60)+'s'}
function quality(n){return n>=-55?'Excellent':n>=-67?'Good':n>=-75?'Fair':'Weak'}
function radioRows(raw){let rows=[];for(let block of raw.split(/(?=^ath[0145]$)/m)){let id=block.match(/^ath[0145]$/m)?.[0];if(!id)continue;let freq=Number(block.match(/Frequency:([\d.]+)/)?.[1]),signal=Number(block.match(/Signal level=(-?\d+)/)?.[1]),noise=Number(block.match(/Noise level=(-?\d+)/)?.[1]);let associated=/Access Point:\s*(?:[0-9a-f]{2}:){5}[0-9a-f]{2}/i.test(block)&&!/Not-Associated/i.test(block);let client=id==='ath4'||id==='ath5';let channel=freq===2.484?14:freq>=2.4&&freq<2.5?Math.round((freq*1000-2407)/5):freq>=5&&freq<5.9?Math.round((freq*1000-5000)/5):null;let valid=client&&associated&&Number.isFinite(signal)&&signal>-96;rows.push({id,channel,signal:valid?signal:null,snr:valid&&Number.isFinite(noise)?signal-noise:null})}return rows}
function enhance(b){snapshot=b;let g93=Object.fromEntries((b.guard93||'').split('\n').map(x=>x.split('=')));kv('guard93',[['IPv4 management',g93.iptables==='protected'?'Protected':'Unverified'],['IPv6 management',g93.ip6tables==='protected'?'Protected':'Unverified']]);let rr=radioRows(b.radioinfo||'');let t=$('radiotable');t.replaceChildren();for(let x of rr){let tr=document.createElement('tr');for(let v of [ifaceName(x.id),x.channel??'—',x.signal===null?'—':x.signal+' dBm',x.snr===null?'—':x.snr+' dB']){let td=document.createElement('td');td.textContent=v;tr.append(td)}t.append(tr)}let res=b.resources||'',load=res.match(/Load averages:\s*([^\n]+)/)?.[1]?.split(/\s+/)||[];let count=res.match(/Connection tracking entries:\s*(\d+)/)?.[1],limit=parseInt(b.capacity10);kv('resourcekv',[['Load (1 / 5 / 15 min)',load.slice(0,3).join(' / ')||'—'],['Packet queue limit',res.match(/Network backlog:\s*(\d+)/)?.[1]],['Tracked connections',count],['Connection limit',Number.isFinite(limit)?limit.toLocaleString():'—'],['Table utilization',count&&limit?(100*count/limit).toFixed(2)+'%':'—']]);let diag=b.diagnostics||'',loss=diag.match(/([\d.]+)% packet loss/),rtt=diag.match(/(?:rtt|round-trip).*?=\s*([\d.]+)\/([\d.]+)\/([\d.]+)/),dns=diag.split('DNS (example.com):')[1]||'';kv('diagkv',[['Last probe',diag.split('\n')[0]],['Internet ICMP',loss?(+loss[1]===100?'No response':+loss[1]===0?'Reachable':'Partial loss'):'Unavailable'],['Packet loss',loss?loss[1]+'%':'—'],['Average latency',rtt?rtt[2]+' ms':'—'],['DNS example.com',/Name:\s*example\.com/i.test(dns)&&/Address/i.test(dns)?'Resolved':'Unconfirmed']]);let boot=b.boot||'',milestones=[['First recorded radio event',/\[\s*([\d.]+)\].*wifi[01]: assigned/],['First recorded client',/\[\s*([\d.]+)\].*station associated/],['WireGuard interface created',/\[\s*([\d.]+)\].*wg0: assigned/]];kv('bootkv',milestones.map(([k,re])=>[k,boot.match(re)?Number(boot.match(re)[1]).toFixed(1)+' seconds':'Not in current log']));let lines=(b.link10||'').trim().split('\n');kv('linkkv',['eth0','eth1'].flatMap(i=>{let a=lines.filter(l=>l.startsWith(i+' ')).map(l=>l.split(' ')[1]);return [[ifaceName(i),a[0]==='1'?'Link up':a[0]==='0'?'Disconnected':'Unknown'],['Negotiated speed',a[0]==='1'&&+a[1]>0&&+a[1]<65535?a[1]+' Mbps':'—']]}));let sys=(b.system||'').split('\n');kv('systemkv',[['Firmware',sys[0]],['Uptime',duration(parseFloat(b.uptime10))],['Architecture',sys[2]],['Storage',b.storage10?'Temporary RAM filesystem available':'Unknown']]);}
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
let loaded79=false;function update30(b){
 if($('lcdboot94')&&b.lcdboot94&&!busy){$('lcdboot94').checked=b.lcdboot94.trim()==='enabled';$('lcdboot94').disabled=false;}
 if(!loaded79&&b.playlist79){loaded79=true;let lines=b.playlist79.trim().split('\n');let bg=lines.shift();if(bg==='B:G'||/^B:[0-9a-fA-F]{6}$/.test(bg)){let selected=lines.map(l=>l.match(/^([1-8]):([0-9]{1,2})$/)).filter(Boolean).map(m=>({id:+m[1],on:true,sec:+m[2]}));if(selected.length&&new Set(selected.map(p=>p.id)).size===selected.length&&selected.every(p=>p.sec>=3&&p.sec<=60)){playlist40=[...selected,...playlist40.filter(p=>!selected.some(q=>q.id===p.id)).map(p=>({...p,on:false}))];$('bgMode60').value=bg==='B:G'?'gradient':'solid';$('bgColor60').value=bg==='B:G'?'#000000':'#'+bg.slice(2);saveBg60();showPlaylist40();}}}
 let l={};try{l=JSON.parse(b.lcm30||'{}')}catch{}if(lcmDirect40)l=lcmDirect40;let supported=Number.isInteger(l.brightness)&&Number.isInteger(l.screen_timeout);$('lcmUnavailable').hidden=supported;$('lcdForm').querySelectorAll('input,select,button').forEach(e=>e.disabled=!supported);
 if(supported&&!lcdDirty&&!lcdLoaded){let m={lcdBrightness:l.brightness,lcdTimeout:l.screen_timeout,lcdTheme:l.theme,lcdMotion:l.motion_sensitivity,lcdStart:l.night_mode_begins,lcdEnd:l.night_mode_ends,lcdZone:l.timezone||'auto'};for(let [k,v] of Object.entries(m))$(k).value=v??'';$('lcdWake').checked=l.raise_to_wakeup===true;lcdLoaded=true;lcdPreview()}
 let profiles=[],saved=[];try{profiles=JSON.parse(b.profiles30||'[]');saved=JSON.parse(b.savedwifi30||'[]')}catch{}
 let sel=$('vpnSelect30'),old=sel.value;sel.replaceChildren();let placeholder=document.createElement('option');placeholder.value='';placeholder.textContent='Select a saved profile';sel.append(placeholder);for(let x of profiles){let o=document.createElement('option');o.value=x.type+':'+x.id;o.textContent=x.name+' · '+x.type+(x.active?' · Active':x.selected?' · Selected':'');sel.append(o)}sel.value=old;kv('vpnProfiles30',[['Recognized profiles',profiles.length],['Listing','Native API · names only']]);let w=$('savedWifi30');w.replaceChildren();for(let x of saved){let row=document.createElement('div');row.className='caprow';let z=document.createElement('span');z.textContent=x;let btn=document.createElement('button');btn.textContent='Use name';btn.onclick=()=>{document.querySelectorAll('nav button').forEach(e=>{if(e.textContent==='Travel')e.click()});$('ssid20').value=x};row.append(z,btn);w.append(row)}if(!saved.length)w.textContent='No recognized entries / not yet sampled';
 let chosen=profiles.find(x=>x.type+':'+x.id===sel.value);for(let id of ['rename50','delete50'])$(id).disabled=!chosen||chosen.active||chosen.selected;kv('vpnSite50',(b.vpnsite50||'').split('\n').filter(Boolean).map(l=>{let i=l.indexOf('=');return [l.slice(0,i).replace('teleport.site','Teleport site'),l.slice(i+1)]}));kv('lan50',(b.lan50||'').split('\n').filter(Boolean).map(l=>{let i=l.indexOf('=');return [l.slice(0,i).replace(/^dhcpd\.\d+\./,''),l.slice(i+1)]}));$('diag50').textContent=b.diag50||'No manual test run';let power={},device={};try{power=JSON.parse(b.power30||'{}');device=JSON.parse(b.device30||'{}')}catch{}kv('powerkv30',[['Low-power mode',power.supported?'Supported':'Unsupported / unknown'],['Configured mode',power.mode||'—']]);$('powerButtons30').querySelectorAll('button').forEach(e=>e.disabled=!power.supported);if(!deviceDirty&&device.device_name!==undefined)$('deviceName30').value=device.device_name;$('benchResult30').textContent=b.bench30||'No benchmark run';
 $('lcdUplink').textContent=$('stUplink').textContent;$('lcdVpn').textContent='VPN: '+$('stVPN').textContent;$('lcdTraffic').textContent=$('stTraffic').textContent;
 kv('fb30',[['Framebuffer',b.fb30||'Not detected'],['Renderer','See live mode above']]);
 let c=$('caps30');c.replaceChildren();for(let line of (b.caps30||'').split('\n')){if(!line)continue;let [name,...rest]=line.split(' '),row=document.createElement('div');row.className='caprow';let a=document.createElement('span'),z=document.createElement('span');a.textContent=name;z.textContent=rest.join(' ');row.append(a,z);c.append(row)}
 for(let k of ['routes30','rules30','ipv630','firewall30','qdisc30','leases30','radio30'])$(k).textContent=b[k]||'Unavailable';kv('queue30',[['Current backlog',b.queue30||'Unknown']]);
 for(let [id,source] of [['cpuMeter30','cpuval'],['memMeter30','memval']]){let v=parseFloat($(source).textContent);$(id).style.width=(Number.isFinite(v)?Math.max(0,Math.min(100,v)):0)+'%'}
 $('stInternet').className=/open/i.test($('stInternet').textContent)?'good':'bad';$('stClients').className='good';
}
$('lcdForm').onsubmit=async e=>{e.preventDefault();if(busy)return;let data=[$('lcdBrightness').value,$('lcdTimeout').value,$('lcdTheme').value,$('lcdMotion').value,$('lcdStart').value,$('lcdEnd').value,$('lcdWake').checked?'true':'false',$('lcdZone').value].join('\n')+'\n';busy=true;try{let r=await fetch('/action/display30',{method:'POST',headers:{'X-UTR-Action':'1','Content-Type':'text/plain'},body:data});$('notice').textContent=(r.ok?'Display settings applied: ':'Display settings rejected: ')+await r.text();if(r.ok){lcdDirty=false;lcdLoaded=false}}catch(e){$('notice').textContent=e.message}finally{busy=false;refresh()}};
let deviceDirty=false;$('deviceName30').oninput=()=>deviceDirty=true;
async function post30(path,data){if(busy)return false;busy=true;try{let r=await fetch('/action/'+path,{method:'POST',headers:{'X-UTR-Action':'1','Content-Type':'text/plain'},body:data});$('notice').textContent=(r.ok?'Accepted: ':'Rejected: ')+await r.text();return r.ok}catch(e){$('notice').textContent=e.message;return false}finally{busy=false;refresh()}}
$('vpnProfileForm30').onsubmit=async e=>{e.preventDefault();let x=$('vpnSelect30').value.split(':');if(x.length!==2||!x[0]||!x[1])return;if(confirm('Switch native VPN profile? Existing tunnel and internet may be interrupted.'))await post30('profile30',x.join('\n')+'\n')};
$('vpnSelect30').onchange=()=>{let p=[];try{p=JSON.parse(snapshot.profiles30||'[]')}catch{}let x=p.find(x=>x.type+':'+x.id===$('vpnSelect30').value);for(let id of ['rename50','delete50'])$(id).disabled=!x||x.active||x.selected;};$('rename50').onclick=async()=>{let x=$('vpnSelect30').value.split(':');if(x.length!==2)return;let n=prompt('New profile name (letters, numbers, spaces, . _ -)');if(n&&/^[A-Za-z0-9][A-Za-z0-9 ._-]{0,63}$/.test(n))await post30('profile30',[...x,'rename',n].join('\n')+'\n')};$('delete50').onclick=async()=>{let x=$('vpnSelect30').value.split(':');if(x.length===2&&confirm('Delete this inactive VPN profile? This cannot be undone without a backup.'))await post30('profile30',[...x,'delete'].join('\n')+'\n')};$('runDiag50').onclick=()=>{let p=$('diagTarget60').value.trim(),d=$('dnsTarget60').value.trim(),valid=x=>/^[A-Za-z0-9][A-Za-z0-9.-]{0,99}$/.test(x)&&!x.endsWith('-');if(!valid(p)||!valid(d)){alert('Enter a valid hostname or IPv4 address');return}post30('bench30','diagnostic\n'+p+'\n'+d+'\n')};$('deviceForm30').onsubmit=async e=>{e.preventDefault();if(await post30('device30',$('deviceName30').value+'\n'))deviceDirty=false};
$('benchForm30').onsubmit=async e=>{e.preventDefault();if(confirm('Run a 10-second router throughput test?'))await post30('bench30',[$('benchHost30').value,$('benchStreams30').value,$('benchDir30').value].join('\n')+'\n')};
$('export30').onclick=()=>{if(!snapshot)return;let d={};for(let k of ['routes30','rules30','ipv630','firewall30','qdisc30','leases30','radio30','caps30','fb30','queue30'])d[k]=snapshot[k];let a=document.createElement('a'),url=URL.createObjectURL(new Blob([JSON.stringify(d,null,2)],{type:'application/json'}));a.href=url;a.download='utr-advanced-diagnostics.json';a.click();setTimeout(()=>URL.revokeObjectURL(url),1000)};
for(let [id,ic,cl] of [['stUplink','Wireless','accent-cyan'],['stVPN','Teleport','accent-vpn'],['stTraffic','Traffic','accent-cyan'],['stSystem','Health','accent-health'],['stLocal','Clients','accent-local'],['stHealth','Diagnostics','accent-health']]){let s=$(id).closest('section'),h=s.querySelector('h3');s.classList.add(cl);h.querySelector('svg')?.remove();h.insertAdjacentHTML('afterbegin',icon(ic))}
$('stSystem').insertAdjacentHTML('afterend','<small>CPU</small><div class="meter30"><i id="cpuMeter30"></i></div><small>Memory</small><div class="meter30"><i id="memMeter30"></i></div>');


let lcmDirect40=null,captureBusy40=false,lastLcm40=0;
async function capture40(force=false){if(captureBusy40||document.querySelector('[data-page="Display"]').hidden)return;if(!force&&!$('live40').checked)return;captureBusy40=true;try{let r=await fetch('/screen40',{cache:'no-store'});if(!r.ok)throw Error('HTTP '+r.status);let a=await r.arrayBuffer();if(a.byteLength!==64800)throw Error('Unexpected frame size '+a.byteLength);let dv=new DataView(a),ctx=$('screen40').getContext('2d'),img=ctx.createImageData(135,240);for(let i=0;i<32400;i++){let v=dv.getUint16(i*2,true);img.data[i*4]=Math.round((v>>11)*255/31);img.data[i*4+1]=Math.round(((v>>5)&63)*255/63);img.data[i*4+2]=Math.round((v&31)*255/31);img.data[i*4+3]=255}ctx.putImageData(img,0,0);$('screenInfo40').textContent='Live LCD capture · '+new Date().toLocaleTimeString();$('mode40').textContent=r.headers.get('X-UTR-Display')==='custom'?'Custom display active':'Stock / idle';}catch(e){$('screenInfo40').textContent=e.message}finally{captureBusy40=false}}
async function readLcm40(){if(document.querySelector('[data-page="Display"]').hidden||Date.now()-lastLcm40<4000)return;lastLcm40=Date.now();try{let r=await fetch('/lcm40',{cache:'no-store'});if(!r.ok)throw Error('HTTP '+r.status);let l=await r.json();if(!Number.isInteger(l.brightness))throw Error('Invalid native response');lcmDirect40=l;let b=snapshot||{};update30(b);}catch(e){$('lcmUnavailable').textContent='Native display read failed: '+e.message;}}
$('capture40').onclick=()=>capture40(true);$('lcdReload').addEventListener('click',()=>{lastLcm40=0;lcmDirect40=null;readLcm40()});$('lcdForm').addEventListener('submit',()=>{lcmDirect40=null;lastLcm40=0});
for(let btn of document.querySelectorAll('[data-screen40]'))btn.onclick=async()=>{let mode=btn.dataset.screen40;if(mode!=='stock'&&!confirm('Wake the screen first. Start a 120-second custom preview?'))return;try{let r=await fetch('/action/screen40-'+mode,{method:'POST',headers:{'X-UTR-Action':'1'}});$('mode40').textContent=await r.text();if(!r.ok)throw Error('Request rejected');}catch(e){$('mode40').textContent=e.message}setTimeout(()=>capture40(true),1000)};
const names40=['Network','Traffic','System','Teleport status','Clock','Branding','Route status','Memory'];
let playlist40=names40.map((n,i)=>({id:i+1,on:i<4,sec:6}));try{let p=JSON.parse(localStorage.getItem('utr-playlist40-v2'));if(Array.isArray(p)&&p.length===8&&new Set(p.map(x=>x.id)).size===8&&p.every(x=>Number.isInteger(x.id)&&x.id>=1&&x.id<=8&&Number.isInteger(x.sec)&&x.sec>=3&&x.sec<=60&&typeof x.on==='boolean'))playlist40=p}catch{}
function showPlaylist40(){let root=$('playlist40');root.replaceChildren();playlist40.forEach((p,i)=>{let row=document.createElement('div');row.className='playlist-row';let check=document.createElement('input');check.type='checkbox';check.checked=p.on;check.onchange=()=>{p.on=check.checked;savePlaylist40()};let label=document.createElement('span');label.className='playlist-name';label.insertAdjacentHTML('beforeend',icon(['Wireless','Performance','System','Teleport','Diagnostics','Overall Status','Internet','Advanced'][p.id-1]));label.append(document.createTextNode(names40[p.id-1]));let sec=document.createElement('select');for(let n of [...new Set([3,5,6,10,15,20,30,45,60,p.sec])].sort((a,b)=>a-b)){let opt=document.createElement('option');opt.value=n;opt.textContent=n+' sec';sec.append(opt)}sec.value=p.sec;sec.title='Screen duration';sec.setAttribute('aria-label',names40[p.id-1]+' duration');check.setAttribute('aria-label','Enable '+names40[p.id-1]);sec.onchange=()=>{p.sec=Math.max(3,Math.min(60,Math.round(Number(sec.value)||6)));sec.value=p.sec;savePlaylist40()};row.append(check,label,sec);for(let delta of [-1,1]){let b=document.createElement('button');b.textContent=delta<0?'↑':'↓';b.setAttribute('aria-label',(delta<0?'Move up ':'Move down ')+names40[p.id-1]);b.disabled=i+delta<0||i+delta>=playlist40.length;b.onclick=()=>{[playlist40[i],playlist40[i+delta]]=[playlist40[i+delta],playlist40[i]];savePlaylist40();showPlaylist40()};row.append(b)}root.append(row)})}
function savePlaylist40(){try{localStorage.setItem('utr-playlist40-v2',JSON.stringify(playlist40))}catch{}}
let bg60={mode:'solid',color:'#000000'};try{let x=JSON.parse(localStorage.getItem('utr-bg60'));if(x&&['solid','gradient'].includes(x.mode)&&/^#[0-9a-f]{6}$/i.test(x.color))bg60=x}catch{};$('bgMode60').value=bg60.mode;$('bgColor60').value=bg60.color;function saveBg60(){bg60={mode:$('bgMode60').value,color:$('bgColor60').value};$('bgColor60').disabled=bg60.mode==='gradient';try{localStorage.setItem('utr-bg60',JSON.stringify(bg60))}catch{}}$('bgMode60').onchange=saveBg60;$('bgColor60').onchange=saveBg60;saveBg60();
$('play40').onclick=async()=>{let pages=playlist40.filter(p=>p.on);if(!pages.length){$('mode40').textContent='Select at least one screen';return}if(!confirm('Wake the physical display. Start 120-second preview?'))return;try{let r=await fetch('/action/playlist40',{method:'POST',headers:{'X-UTR-Action':'1'},body:'B:'+(bg60.mode==='gradient'?'G':bg60.color.slice(1))+'\n'+pages.map(p=>p.id+':'+p.sec).join('\n')+'\n'});$('mode40').textContent=await r.text()}catch(e){$('mode40').textContent=e.message}};showPlaylist40();
$('apply79').onclick=async()=>{let pages=playlist40.filter(p=>p.on);if(!pages.length){$('mode40').textContent='Select at least one screen';return}if(!confirm('Custom mode stays active until stock mode or reboot (boot option is separate). Native timeout and motion behavior are suspended. Continue?'))return;let payload='A\nB:'+(bg60.mode==='gradient'?'G':bg60.color.slice(1))+'\n'+pages.map(p=>p.id+':'+p.sec).join('\n')+'\n';try{let r=await fetch('/action/playlist40',{method:'POST',headers:{'X-UTR-Action':'1'},body:payload});$('mode40').textContent=await r.text()}catch(e){$('mode40').textContent=e.message}};
$('apply79').insertAdjacentHTML('afterend','<p><label><input type="checkbox" id="lcdboot94" disabled> Start saved custom playlist on boot (experimental)</label></p><small>Apply a playlist first, then enable and Save settings to flash. Native timeout and motion remain suspended while custom mode runs. Restore Stock always stops the current session.</small>');
$('lcdboot94').onchange=async()=>{let el=$('lcdboot94'),wanted=el.checked;el.disabled=true;if(wanted&&!confirm('Enable experimental automatic custom display at boot? Native timeout and motion are suspended.')){el.checked=false;el.disabled=false;return;}let ok=await post30('device30','lcdboot94\n'+(wanted?'1':'0')+'\n');if(!ok)el.checked=!wanted;else $('notice').textContent='Boot display setting changed. Save settings to flash to retain it.';el.disabled=false;};
$('password79').onsubmit=async e=>{e.preventDefault();let pw=$('pw79').value;if(pw!==$('pwAgain79').value||!/^[A-Za-z0-9._-]{24,64}$/.test(pw)){ $('notice').textContent='Passwords must match and contain 24–64 allowed characters.';return;}if(!confirm('Change the web password now? Keep your SSH session available.'))return;let data='password\n'+pw+'\n';$('pw79').value=$('pwAgain79').value='';pw='';try{let r=await fetch('/action/device30',{method:'POST',headers:{'X-UTR-Action':'1'},body:data});if(r.ok){location.replace('/login');return}$('notice').textContent=await r.text()}catch(e){$('notice').textContent=e.message}};
setInterval(()=>{if(!busy&&!pending90&&!refreshing90){capture40();readLcm40()}},2500);


(()=>{const group=(page,order)=>{let root=document.querySelector('[data-page="'+page+'"]');if(!root)return;let cards=[...root.querySelectorAll(':scope > section')];for(let i of order)if(cards[i])root.append(cards[i]);};group('Travel',[2,0,1,3,4,5]);group('Advanced',[0,2,1,4,3,5,6,7]);const titles={'CPU utilization':'Performance','Memory utilization':'System','Uplink throughput':'Internet','Router':'System','Internet':'Internet','Teleport':'Teleport','Radio information':'Wireless','Saved VPN profiles':'Teleport','Network capabilities':'Advanced','Remembered Wi-Fi networks':'Wireless','Packet queue tuning':'Performance','Router-originated throughput benchmark':'Performance','Routing and firewall inspection':'Internet','Radio driver capabilities':'Wireless','Development and recovery':'Administration','Security and certificates':'Teleport','Router maintenance':'System','Session usage':'Performance','Captive portal':'Internet','Nearby wireless networks — cached discovery':'Wireless'};for(const h of document.querySelectorAll('section h3')){let t=h.textContent.trim(),i=titles[t];if(i){h.querySelector('svg')?.remove();h.insertAdjacentHTML('afterbegin',icon(i));}}})();

$('mobileNav80').onclick=()=>{let c=$('nav').classList.toggle('collapsed80');$('mobileNav80').setAttribute('aria-expanded',String(!c));$('mobileNav80').textContent=c?'Navigation ▸':'Navigation ▾'};
$('vpnOpen80').onclick=()=>[...$('nav').querySelectorAll('button')].find(e=>e.textContent.trim()==='Teleport').click();
function aliases80(b){let out=Object.create(null);for(let l of (b.alias80||'').split('\n')){let m=l.match(/^((?:[0-9a-f]{2}:){5}[0-9a-f]{2})\t([A-Za-z0-9][A-Za-z0-9 ._-]{0,39})$/);if(m)out[m[1]]=m[2]}return out}
let observed80=null;
function update80(b,v){
 const cfg=Object.fromEntries((b.vpnsite50||'').split('\n').filter(l=>l.includes('=')).map(l=>[l.slice(0,l.indexOf('=')),l.slice(l.indexOf('=')+1)]));
 const state=v.success===true?(v.connected===true?'Connected':v.connecting===true?'Connecting':'Disconnected'):'Unavailable';
 const site=cfg['teleport.site']||'Not configured';const enabled=cfg['teleport.status']==='enabled';
 const tone=state==='Connected'?'on':state==='Disconnected'?'off':'wait';
 for(let id of ['topVpn80','displayVpn80']){$(id).textContent=state;$(id).className='state80 '+tone}
 for(let id of ['topSite80','displaySite80'])$(id).textContent=enabled?site:'Teleport not enabled in configuration';
 for(let id of ['stVPN','vpnstate']){$(id).textContent=state;$(id).className='metric state80 '+tone;$(id).style.fontSize='26px'};$('sidevpn').textContent='Teleport: '+state;$('sidevpn').className='state80 '+tone;
 if(state==='Connected'){if(observed80===null)observed80=Date.now()}else observed80=null;
 const net=Object.fromEntries((b.tunnel80||'').split('\n').filter(l=>l.includes('=')).map(l=>[l.slice(0,l.indexOf('=')),l.slice(l.indexOf('=')+1)]));
 let age=Number(v.stats?.last_handshake),hs=Number.isFinite(age)&&age>0&&age<=Date.now()/1000+5?duration(Math.max(0,Date.now()/1000-age))+' ago':'—';
 let rows=[['Site',enabled?site:'Not enabled'],['Tunnel interface',v.ifname||'—'],['Tunnel IPv4',net.address||'—'],['Killswitch',v.killswitch_enabled===true?'Enabled':v.killswitch_enabled===false?'Disabled':'Unknown'],['Endpoint',v.endpoint||'—'],['Received',bytes(v.stats?.rx_bytes)],['Sent',bytes(v.stats?.tx_bytes)],['Handshake',hs],['Observed connected',observed80===null?'—':duration((Date.now()-observed80)/1000)],['Router IPv4 route',net.route||'Unknown'],['Client routing','Not independently tested']];
 kv('stTunnel',rows);kv('vpnkv',[['Status',state],...rows]);kv('overviewvpn',[['Status',state],...rows.slice(0,4)]);
 kv('aliases80',Object.entries(aliases80(b)).length?Object.entries(aliases80(b)):[['Stored labels','None']]);
}
async function aliasWrite80(remove){let mac=$('aliasMac80').value.trim().toLowerCase(),name=$('aliasName80').value.trim();if(!/^(?:[0-9a-f]{2}:){5}[0-9a-f]{2}$/.test(mac)||(!remove&&!/^[A-Za-z0-9][A-Za-z0-9 ._-]{0,39}$/.test(name))){$('notice').textContent='Enter a valid MAC and label.';return}if(busy||pending90){$('notice').textContent='Another administrative operation is in progress.';return}busy=true;try{let r=await fetch('/action/device30',{method:'POST',headers:{'X-UTR-Action':'1'},body:'alias\n'+mac+'\n'+(remove?'-':name)+'\n'});$('notice').textContent=r.ok?'Client label updated. Save settings to flash to retain it.':await r.text()}catch(e){$('notice').textContent=e.message}finally{busy=false;refresh()}}
$('aliasForm80').onsubmit=e=>{e.preventDefault();aliasWrite80(false)};$('aliasRemove80').onclick=()=>aliasWrite80(true);
refresh();setInterval(refresh,5000);
</script></html>
HTML
cat > font40.h <<'FONT40'
/* Pre-rasterized DejaVu Sans glyph coverage and original icon artwork. */
struct glyph40 { unsigned short off; unsigned char w,h; signed char left,top; unsigned char advance; };
static const struct glyph40 glyph40[3][95]={
{{0,3,1,0,0,3},{1,4,7,0,-7,4},{8,5,7,0,-7,5},{17,8,7,0,-7,8},{31,6,8,0,-7,6},{43,10,7,0,-7,10},{61,8,7,0,-7,8},{75,3,7,0,-7,3},{81,4,9,0,-8,4},{90,4,9,0,-8,4},{99,5,7,0,-7,5},{108,8,7,0,-7,8},{122,3,2,0,-1,3},{124,4,3,0,-3,4},{127,3,1,0,-1,3},{128,4,8,0,-7,3},{136,6,7,0,-7,6},{147,6,7,0,-7,6},{158,6,7,0,-7,6},{169,6,7,0,-7,6},{180,6,7,0,-7,6},{191,6,7,0,-7,6},{202,6,7,0,-7,6},{213,6,7,0,-7,6},{224,6,7,0,-7,6},{235,6,7,0,-7,6},{246,3,5,0,-5,3},{250,3,6,0,-5,3},{255,8,6,0,-6,8},{267,8,5,0,-5,8},{277,8,6,0,-6,8},{289,5,7,0,-7,5},{298,10,9,0,-7,10},{321,7,7,0,-7,7},{334,7,7,0,-7,7},{347,7,7,0,-7,7},{360,8,7,0,-7,8},{374,6,7,0,-7,6},{385,6,7,0,-7,6},{396,8,7,0,-7,8},{410,8,7,0,-7,8},{424,3,7,0,-7,3},{430,4,9,-1,-7,3},{439,7,7,0,-7,7},{452,6,7,0,-7,6},{463,9,7,0,-7,9},{479,7,7,0,-7,7},{492,8,7,0,-7,8},{506,6,7,0,-7,6},{517,8,8,0,-7,8},{533,7,7,0,-7,7},{546,6,7,0,-7,6},{557,8,7,-1,-7,6},{571,7,7,0,-7,7},{584,7,7,0,-7,7},{597,10,7,0,-7,10},{615,7,7,0,-7,7},{628,8,7,-1,-7,6},{642,7,7,0,-7,7},{655,4,9,0,-8,4},{664,4,8,0,-7,3},{672,4,9,0,-8,4},{681,8,7,0,-7,8},{695,7,2,-1,0,5},{699,5,8,0,-8,5},{709,6,5,0,-5,6},{717,6,8,0,-8,6},{729,6,5,0,-5,6},{737,6,8,0,-8,6},{749,6,5,0,-5,6},{757,4,8,0,-8,4},{765,6,7,0,-5,6},{776,6,8,0,-8,6},{788,3,8,0,-8,3},{794,4,10,-1,-8,3},{804,6,8,0,-8,6},{816,3,8,0,-8,3},{822,10,5,0,-5,10},{835,6,5,0,-5,6},{843,6,5,0,-5,6},{851,6,7,0,-5,6},{862,6,7,0,-5,6},{873,5,5,0,-5,4},{880,5,5,0,-5,5},{887,4,7,0,-7,4},{894,6,5,0,-5,6},{902,6,5,0,-5,6},{910,8,5,0,-5,8},{920,6,5,0,-5,6},{928,6,7,0,-5,6},{939,5,5,0,-5,5},{946,6,9,0,-8,6},{960,3,10,0,-8,3},{968,6,9,0,-8,6},{982,8,5,0,-5,8}},
{{992,6,1,0,0,6},{994,7,12,0,-12,7},{1015,8,12,0,-12,8},{1039,13,12,0,-12,13},{1078,11,14,0,-12,11},{1117,16,12,0,-12,16},{1165,14,12,0,-12,14},{1207,5,12,0,-12,5},{1222,7,14,0,-12,7},{1247,7,14,0,-12,7},{1272,9,12,0,-12,8},{1299,13,10,0,-10,13},{1332,6,5,0,-3,6},{1340,7,6,0,-6,7},{1351,6,3,0,-3,6},{1356,6,13,0,-12,6},{1376,11,12,0,-12,11},{1409,11,12,0,-12,11},{1442,11,12,0,-12,11},{1475,11,12,0,-12,11},{1508,11,12,0,-12,11},{1541,11,12,0,-12,11},{1574,11,12,0,-12,11},{1607,11,12,0,-12,11},{1640,11,12,0,-12,11},{1673,11,12,0,-12,11},{1706,6,9,0,-9,6},{1720,6,11,0,-9,6},{1737,13,10,0,-10,13},{1770,13,8,0,-8,13},{1796,13,10,0,-10,13},{1829,9,12,0,-12,9},{1856,16,14,0,-12,16},{1912,13,12,0,-12,12},{1951,12,12,0,-12,12},{1987,12,12,0,-12,12},{2023,13,12,0,-12,13},{2062,11,12,0,-12,11},{2095,11,12,0,-12,11},{2128,13,12,0,-12,13},{2167,13,12,0,-12,13},{2206,6,12,0,-12,6},{2224,7,15,-1,-12,6},{2251,13,12,0,-12,12},{2290,10,12,0,-12,10},{2320,16,12,0,-12,16},{2368,13,12,0,-12,13},{2407,14,12,0,-12,14},{2449,12,12,0,-12,12},{2485,14,14,0,-12,14},{2534,12,12,0,-12,12},{2570,12,12,0,-12,12},{2606,11,12,0,-12,11},{2639,13,12,0,-12,13},{2678,13,12,0,-12,12},{2717,18,12,0,-12,18},{2771,13,12,0,-12,12},{2810,13,12,-1,-12,12},{2849,12,12,0,-12,12},{2885,7,14,0,-12,7},{2910,6,13,0,-12,6},{2930,7,14,0,-12,7},{2955,13,12,0,-12,13},{2994,8,4,0,0,8},{3002,8,13,0,-13,8},{3028,11,9,0,-9,11},{3053,11,12,0,-12,11},{3086,9,9,0,-9,9},{3107,11,12,0,-12,11},{3140,11,9,0,-9,11},{3165,8,12,0,-12,7},{3189,11,12,0,-9,11},{3222,11,12,0,-12,11},{3255,5,12,0,-12,5},{3270,6,15,-1,-12,5},{3293,11,12,0,-12,11},{3326,5,12,0,-12,5},{3341,17,9,0,-9,17},{3380,11,9,0,-9,11},{3405,11,9,0,-9,11},{3430,11,12,0,-9,11},{3463,11,12,0,-9,11},{3496,8,9,0,-9,8},{3514,10,9,0,-9,10},{3537,8,11,0,-11,8},{3559,11,9,0,-9,11},{3584,11,9,0,-9,10},{3609,15,9,0,-9,15},{3643,11,9,0,-9,10},{3668,11,12,0,-9,10},{3701,9,9,0,-9,9},{3722,11,15,0,-12,11},{3764,6,16,0,-12,6},{3788,11,15,0,-12,11},{3830,13,7,0,-7,13}},
{{3853,8,1,0,0,8},{3855,11,18,0,-18,11},{3905,13,18,0,-18,12},{3964,20,18,0,-18,20},{4054,17,23,0,-19,17},{4152,24,18,0,-18,24},{4260,21,18,0,-18,21},{4355,7,18,0,-18,7},{4387,11,21,0,-18,11},{4445,11,21,0,-18,11},{4503,13,18,0,-18,13},{4562,20,15,0,-15,20},{4637,9,8,0,-5,9},{4655,10,9,0,-9,10},{4678,9,5,0,-5,9},{4690,9,20,0,-18,9},{4735,17,18,0,-18,17},{4812,17,18,0,-18,17},{4889,17,18,0,-18,17},{4966,17,18,0,-18,17},{5043,17,18,0,-18,17},{5120,17,18,0,-18,17},{5197,17,18,0,-18,17},{5274,17,18,0,-18,17},{5351,17,18,0,-18,17},{5428,17,18,0,-18,17},{5505,10,13,0,-13,10},{5538,10,16,0,-13,10},{5578,20,14,0,-14,20},{5648,20,12,0,-12,20},{5708,20,14,0,-14,20},{5778,14,18,0,-18,14},{5841,24,21,0,-18,24},{5967,19,18,0,-18,19},{6053,18,18,0,-18,18},{6134,18,18,0,-18,18},{6215,20,18,0,-18,20},{6305,16,18,0,-18,16},{6377,16,18,0,-18,16},{6449,20,18,0,-18,20},{6539,20,18,0,-18,20},{6629,9,18,0,-18,9},{6670,11,23,-2,-18,9},{6734,20,18,0,-18,19},{6824,15,18,0,-18,15},{6892,24,18,0,-18,24},{7000,20,18,0,-18,20},{7090,20,18,0,-18,20},{7180,18,18,0,-18,18},{7261,20,22,0,-18,20},{7371,18,18,0,-18,18},{7452,17,18,0,-18,17},{7529,17,18,0,-18,16},{7606,19,18,0,-18,19},{7692,19,18,0,-18,19},{7778,26,18,0,-18,26},{7895,19,18,0,-18,18},{7981,19,18,-1,-18,17},{8067,17,18,0,-18,17},{8144,11,21,0,-18,11},{8202,9,20,0,-18,9},{8247,11,21,0,-18,11},{8305,20,18,0,-18,20},{8395,12,6,0,0,12},{8413,12,19,0,-19,12},{8470,16,13,0,-13,16},{8522,17,18,0,-18,17},{8599,14,13,0,-13,14},{8645,17,18,0,-18,17},{8722,16,13,0,-13,16},{8774,11,18,0,-18,10},{8824,17,18,0,-13,17},{8901,17,18,0,-18,17},{8978,8,18,0,-18,8},{9014,9,23,-1,-18,8},{9066,17,18,0,-18,16},{9143,8,18,0,-18,8},{9179,25,13,0,-13,25},{9261,17,13,0,-13,17},{9317,16,13,0,-13,16},{9369,17,18,0,-13,17},{9446,17,18,0,-13,17},{9523,12,13,0,-13,12},{9562,14,13,0,-13,14},{9608,11,17,0,-17,11},{9655,17,13,0,-13,17},{9711,16,13,0,-13,16},{9763,22,13,0,-13,22},{9835,16,13,0,-13,15},{9887,16,18,0,-13,16},{9959,14,13,0,-13,14},{10005,17,22,0,-18,17},{10099,9,24,0,-18,9},{10153,17,22,0,-18,17},{10247,20,11,0,-11,20}}};
static const unsigned char atlas40[]={
0,36,36,36,20,20,0,36,152,96,130,9,0,0,0,0,0,128,21,128,24,248,191,80,8,253,63,32,6,32,2,64,
128,63,92,128,10,144,6,100,253,2,4,120,32,144,72,1,137,8,128,103,30,64,37,3,72,34,96,224,1,224,1,36,
2,36,0,152,48,9,38,29,29,244,54,8,130,0,0,0,0,32,20,8,12,8,12,8,20,32,8,24,36,48,48,48,
36,20,8,101,225,130,75,89,0,0,0,0,64,2,64,2,64,2,252,127,64,2,64,2,64,2,28,2,62,0,0,12,
96,32,36,24,8,9,6,2,244,194,97,9,153,144,9,201,97,244,2,188,0,8,128,0,8,128,0,8,248,7,244,146,
112,0,6,36,160,128,1,253,7,244,130,96,0,6,47,0,86,96,248,2,128,2,38,84,130,36,254,11,36,64,2,252,
195,0,252,1,116,0,6,116,253,1,224,135,2,12,144,46,29,202,161,228,2,253,7,48,64,2,24,192,0,6,48,0,
244,194,96,12,70,47,13,218,160,248,2,248,145,96,9,138,175,0,10,52,188,1,24,0,0,24,24,0,0,28,2,0,
100,144,6,108,0,144,6,0,100,0,0,252,127,0,0,252,127,0,0,0,0,104,0,144,6,0,120,144,6,104,0,0,
0,189,1,10,9,12,48,0,0,3,144,111,64,7,41,8,0,146,184,82,197,112,146,184,26,8,0,64,7,9,144,111,
0,208,1,152,0,34,96,20,252,75,2,102,64,2,252,6,67,194,144,240,31,12,13,67,195,127,0,224,11,10,149,0,
36,0,9,0,10,5,190,0,252,11,12,41,12,48,12,48,12,48,12,41,252,11,252,203,0,12,192,127,12,192,0,252,
11,252,199,0,12,192,63,12,192,0,12,0,224,27,44,36,9,0,9,62,9,48,44,52,224,27,12,36,12,36,12,36,
252,47,12,36,12,36,12,36,12,195,48,12,195,0,48,48,48,48,48,48,48,36,30,12,9,147,192,10,240,1,220,1,
211,193,192,1,12,192,0,12,192,0,12,192,0,252,11,44,176,176,144,194,133,9,35,38,140,150,48,77,194,0,9,44,
36,11,201,73,50,150,76,38,131,202,192,2,224,11,44,40,9,48,9,96,9,48,44,40,224,11,252,194,160,12,202,47,
12,192,0,12,0,224,11,44,40,9,48,9,96,9,48,44,40,224,11,0,29,252,2,131,194,160,240,11,12,6,67,195,
128,1,248,210,80,9,64,42,0,89,160,248,6,252,63,64,2,64,2,64,2,64,2,64,2,64,2,12,24,3,198,128,
49,96,12,24,71,71,126,0,6,100,2,199,144,96,24,48,3,168,0,29,0,6,10,150,160,96,76,10,131,89,37,148,
160,65,10,14,176,224,0,12,12,137,1,42,64,7,112,2,134,145,128,1,24,36,48,12,144,6,128,2,64,2,64,2,
64,2,253,31,64,2,36,64,2,32,0,6,224,255,1,60,8,8,8,8,8,8,8,60,2,6,9,8,24,36,32,96,
60,48,48,48,48,48,48,48,60,128,7,160,13,36,36,0,0,0,0,0,0,0,0,0,0,255,3,24,128,0,0,0,
0,0,0,0,0,252,1,32,248,151,112,184,6,8,128,0,8,128,46,28,202,128,28,138,46,244,211,0,9,208,0,244,
3,0,5,80,0,133,107,9,150,80,9,134,107,244,146,96,253,155,0,244,7,180,24,12,126,12,12,12,12,184,150,96,
9,149,96,184,6,96,248,1,8,128,0,8,128,46,28,134,80,8,133,80,12,0,48,12,195,48,48,0,0,48,48,48,
48,48,36,29,8,128,0,8,128,36,152,192,3,152,129,96,12,195,48,12,195,48,236,246,193,161,36,8,6,131,96,48,
8,6,3,232,194,97,8,133,80,8,5,244,210,96,9,217,96,244,2,232,194,161,12,200,161,232,130,0,8,0,184,150,
96,9,149,96,184,6,80,0,5,232,112,192,0,2,8,0,248,37,128,10,144,253,1,8,8,190,8,8,12,184,8,133,
80,8,197,96,184,6,6,198,48,88,66,26,176,0,133,146,136,98,156,53,104,40,52,28,9,66,26,160,128,26,9,6,
5,198,48,88,1,10,160,0,2,45,0,253,2,2,2,2,254,2,128,3,9,144,0,9,120,0,9,144,0,9,128,3,
8,130,32,8,130,32,8,2,120,0,9,144,0,9,128,3,9,144,0,9,120,0,0,0,244,81,68,46,0,0,0,0,
0,0,224,3,248,0,62,128,15,224,3,248,0,62,64,11,0,0,248,0,62,128,15,116,44,116,44,116,44,116,44,0,
0,0,0,0,0,0,0,0,0,0,0,0,0,0,0,0,56,44,0,176,180,0,208,209,1,252,255,127,240,255,255,1,
44,44,0,180,116,0,255,255,31,252,255,127,0,15,11,0,44,29,0,116,120,0,0,28,0,0,7,0,249,27,208,255,
31,248,93,6,62,7,64,255,26,0,250,31,0,156,15,22,231,131,255,191,64,254,6,0,28,0,0,7,0,228,7,224,
1,44,30,176,0,45,45,56,0,45,45,29,0,44,30,11,0,228,135,7,0,0,208,210,27,0,224,180,56,0,116,120,
116,0,44,120,116,0,14,180,56,64,11,208,27,0,190,1,0,248,127,0,208,11,5,0,189,0,0,192,31,0,0,254,
7,46,248,253,241,193,11,191,15,188,208,191,128,47,248,7,244,255,255,0,248,91,47,116,208,65,7,29,0,0,0,0,
0,0,0,0,0,0,128,11,240,1,62,192,11,244,1,61,128,15,224,3,244,0,125,0,47,128,15,192,7,224,2,244,
0,124,0,62,64,31,192,11,240,2,248,0,62,192,11,240,2,125,128,15,240,1,61,0,64,3,36,77,146,255,7,248,
3,185,127,36,77,2,52,0,0,0,0,0,0,0,0,0,0,0,0,0,180,0,0,208,2,0,64,11,0,0,45,0,
244,255,191,208,255,255,2,64,11,0,0,45,0,0,180,0,0,208,2,0,244,65,31,244,129,11,60,0,252,11,255,2,
0,0,0,0,0,0,0,244,65,31,244,1,0,11,116,128,3,44,208,1,14,176,64,7,56,192,3,45,224,1,15,0,
128,191,0,248,255,128,47,189,240,3,63,252,128,95,47,224,215,11,248,241,3,126,252,192,15,190,244,2,254,63,0,254,
2,144,127,0,253,31,64,230,7,0,244,1,0,125,0,64,31,0,208,7,0,244,1,0,125,0,64,31,0,255,255,192,
255,63,144,191,0,254,255,128,69,191,0,64,47,0,224,11,0,252,0,208,31,0,253,1,208,31,0,253,1,128,255,191,
224,255,47,144,191,1,253,255,65,6,190,0,128,31,192,255,1,240,191,0,64,190,0,64,47,0,208,11,6,249,194,255,
63,144,191,2,0,252,2,128,191,0,244,47,0,222,11,208,242,2,60,188,128,11,47,244,192,11,253,255,95,255,255,7,
0,47,0,192,11,244,255,7,253,255,65,15,0,208,3,0,244,191,1,253,255,65,6,190,0,0,63,0,192,15,22,248,
130,255,127,64,254,2,64,190,2,244,255,2,127,80,224,7,0,252,254,1,255,255,194,47,253,240,7,126,248,129,31,189,
244,3,254,127,0,253,6,252,255,15,255,255,3,0,190,0,192,15,0,244,2,0,126,0,208,11,0,248,1,0,63,0,
224,7,0,252,0,64,47,0,144,191,1,253,255,130,31,253,224,71,47,224,255,2,248,191,128,31,189,240,3,62,252,128,
15,126,244,67,255,127,64,254,6,144,191,0,253,191,192,31,126,240,2,47,188,192,15,127,248,67,255,255,64,190,63,0,
192,11,9,249,65,255,31,64,190,1,244,66,47,244,2,0,0,0,0,244,66,47,244,2,244,66,47,244,2,0,0,0,
0,244,66,47,244,129,11,60,0,0,0,164,0,0,253,2,144,191,1,248,27,0,244,2,0,128,191,1,0,144,191,1,
0,208,47,0,0,164,0,0,0,0,244,255,191,208,255,255,2,0,0,0,0,0,0,244,255,191,208,255,255,2,0,0,
0,0,0,0,100,0,0,208,111,0,0,249,111,0,0,249,31,0,0,190,0,144,255,1,249,111,0,253,6,0,100,0,
0,0,0,0,0,228,47,240,255,130,129,15,0,126,0,253,0,253,1,252,1,244,2,0,0,64,47,0,189,0,244,2,
0,228,111,0,64,27,228,1,208,1,64,7,176,224,123,29,52,120,125,44,40,44,120,40,44,45,116,56,44,45,120,40,
40,44,120,28,52,120,125,10,176,224,251,2,208,1,0,0,64,27,144,1,0,232,111,0,0,254,0,0,252,11,0,244,
63,0,240,251,1,208,219,11,128,31,63,0,63,248,1,189,208,11,248,255,63,240,255,255,209,11,208,139,31,0,63,248,
255,6,248,255,15,248,129,31,248,65,47,248,129,31,248,255,11,248,255,31,248,65,47,248,1,63,248,65,63,248,255,47,
248,255,6,0,254,27,208,255,47,244,11,37,248,2,0,252,0,0,252,0,0,252,0,0,252,0,0,248,2,0,244,11,
36,208,255,47,0,254,27,248,191,6,224,255,191,128,31,244,7,126,64,63,248,1,252,225,7,224,135,31,128,31,126,0,
127,248,1,253,224,7,253,129,255,255,2,254,175,1,248,255,11,254,255,130,31,0,224,7,0,248,1,0,254,255,129,255,
127,224,7,0,248,1,0,126,0,128,255,191,224,255,47,248,255,11,254,255,130,31,0,224,7,0,248,1,0,254,255,129,
255,127,224,7,0,248,1,0,126,0,128,31,0,224,7,0,0,250,43,64,255,255,66,191,64,6,190,0,0,252,0,0,
240,3,0,192,15,248,15,63,224,63,248,2,252,208,47,240,3,253,255,15,128,255,6,248,1,252,224,7,240,131,31,192,
15,126,0,63,248,1,252,224,255,255,131,255,255,15,126,0,63,248,1,252,224,7,240,131,31,192,15,126,0,63,248,129,
31,248,129,31,248,129,31,248,129,31,248,129,31,248,129,31,224,7,248,1,126,128,31,224,7,248,1,126,128,31,224,7,
248,1,126,128,31,244,199,191,240,6,0,248,1,190,224,7,190,128,31,190,0,126,190,0,248,191,0,224,255,0,128,255,
7,0,190,127,0,248,245,7,224,71,127,128,31,244,7,126,64,127,248,1,128,31,0,248,1,128,31,0,248,1,128,31,
0,248,1,128,31,0,248,1,128,31,0,248,255,139,255,191,248,7,224,31,248,15,240,31,248,31,244,31,248,47,248,31,
248,62,189,31,248,185,110,31,248,245,95,31,248,241,79,31,248,225,75,31,248,209,67,31,248,1,64,31,248,1,64,31,
248,3,252,224,47,240,131,255,192,15,254,11,63,248,62,252,224,231,242,131,95,223,15,126,184,63,248,209,255,224,7,254,
131,31,244,15,126,128,63,64,254,6,0,253,255,3,244,7,254,128,31,192,31,252,0,244,210,15,64,47,253,0,244,194,
15,64,47,248,1,252,65,127,224,15,208,255,63,0,228,111,0,248,255,6,248,255,31,248,129,47,248,1,63,248,1,63,
248,129,47,248,255,31,248,255,6,248,1,0,248,1,0,248,1,0,248,1,0,64,254,10,0,253,255,7,244,7,254,128,
31,192,31,252,0,244,194,15,64,47,253,0,244,194,15,64,47,248,1,252,65,127,224,11,208,255,63,0,228,191,0,0,
64,31,0,0,208,7,248,255,6,248,255,15,248,129,31,248,129,31,248,129,31,248,255,7,248,255,7,248,209,15,248,129,
31,248,65,63,248,1,127,248,1,189,128,255,6,244,255,11,248,65,10,248,0,0,248,6,0,244,255,2,208,255,11,0,
229,31,0,128,31,104,208,31,248,255,11,164,191,1,255,255,239,255,255,11,240,3,0,252,0,0,63,0,192,15,0,240,
3,0,252,0,0,63,0,192,15,0,240,3,0,252,0,248,1,189,224,7,244,130,31,208,11,126,64,47,248,1,189,224,
7,244,130,31,208,11,190,128,47,244,2,126,192,31,253,0,254,255,2,144,191,1,126,0,252,244,2,244,194,15,224,7,
126,192,15,244,66,47,192,15,126,0,126,252,0,244,246,2,192,239,7,0,253,15,0,240,47,0,128,63,0,125,128,31,
224,211,11,252,2,47,252,208,63,244,130,15,237,131,31,244,225,121,248,64,47,159,203,15,240,243,180,189,0,126,11,223,
7,224,191,240,127,0,253,7,254,3,192,63,208,47,0,252,3,253,2,253,0,190,224,11,253,0,127,252,1,244,251,2,
128,255,3,0,252,7,0,240,31,0,224,255,0,208,219,11,192,15,126,128,31,240,67,47,64,47,248,1,252,209,15,244,
2,190,240,7,240,231,11,64,255,15,0,248,31,0,192,47,0,0,126,0,0,248,1,0,224,7,0,128,31,0,0,126,
0,252,255,47,252,255,47,0,208,31,0,244,7,0,252,2,0,254,0,128,127,0,208,31,0,240,11,0,248,2,0,253,
255,63,253,255,63,248,31,254,135,15,224,3,248,0,62,128,15,224,3,248,0,62,128,15,224,3,248,31,254,7,15,224,
1,45,192,3,56,64,7,176,0,14,208,1,44,128,3,116,0,11,252,15,255,3,248,0,62,128,15,224,3,248,0,62,
128,15,224,3,248,0,62,252,15,255,3,0,248,1,0,248,31,0,184,244,1,120,0,30,0,0,0,0,0,0,0,0,
0,0,0,0,0,0,0,0,0,0,0,0,0,0,0,0,0,0,0,0,0,0,0,0,255,255,120,0,224,0,128,2,
0,0,0,0,0,0,0,0,0,0,0,0,0,0,0,0,0,0,0,0,248,191,0,254,255,0,0,125,128,255,47,252,
255,75,47,244,210,11,190,240,255,47,228,219,11,248,0,0,62,0,128,15,0,224,231,11,248,255,11,190,224,135,31,244,
226,7,189,248,65,47,190,224,135,255,191,224,231,11,144,191,208,255,199,47,84,47,0,189,0,244,2,192,47,20,253,127,
144,191,0,0,128,15,0,224,3,0,248,64,175,62,244,255,15,127,244,211,11,252,244,2,62,189,192,15,127,244,67,255,
255,64,191,62,144,191,1,253,255,193,31,189,244,255,63,253,255,79,47,0,192,31,164,208,255,47,144,191,1,144,63,240,
63,244,2,254,63,254,63,244,2,244,2,244,2,244,2,244,2,244,2,244,2,208,171,15,253,255,195,31,253,244,2,63,
189,128,79,47,240,195,31,253,208,255,63,208,175,15,25,244,67,255,127,64,254,6,248,0,0,62,0,128,15,0,224,231,
11,248,255,11,190,240,131,31,248,224,3,62,248,128,15,62,224,131,15,248,224,3,62,248,224,3,0,62,248,224,131,15,
62,248,224,131,15,62,224,3,62,0,0,62,224,3,62,224,3,62,224,3,62,224,3,62,240,227,47,190,0,248,0,0,
62,0,128,15,0,224,67,127,248,244,3,126,63,128,255,3,224,191,0,248,190,0,62,190,128,15,190,224,3,126,248,224,
131,15,62,248,224,131,15,62,248,224,131,15,62,248,249,226,27,224,255,255,255,128,47,253,225,7,126,240,67,31,248,192,
11,125,224,3,47,244,129,15,188,208,7,62,240,66,31,248,192,11,125,0,248,249,2,254,255,130,47,252,224,7,62,248,
128,15,62,224,131,15,248,224,3,62,248,128,15,144,191,1,253,255,193,31,253,244,2,126,189,128,95,47,224,199,31,253,
208,255,31,144,191,1,248,249,2,254,255,130,47,248,225,7,189,248,65,47,126,208,139,47,248,225,255,47,248,249,2,62,
0,128,15,0,224,3,0,208,171,15,253,255,195,31,253,244,2,63,189,128,79,47,240,195,31,253,208,255,63,208,175,15,
0,224,3,0,248,0,0,62,248,248,248,254,248,7,248,1,248,0,248,0,248,0,248,0,248,0,224,111,192,255,31,188,
144,193,91,0,244,191,0,80,47,24,244,194,255,31,228,111,0,244,1,244,1,254,127,254,127,244,1,244,1,244,1,244,
1,244,2,240,63,208,63,248,128,15,62,224,131,15,248,224,3,62,248,128,15,62,240,131,31,254,208,255,63,208,155,15,
126,128,79,47,240,130,15,125,208,199,15,240,246,1,248,62,0,253,11,0,255,1,128,63,0,125,240,130,15,47,252,240,
131,79,63,188,224,227,94,31,244,125,235,3,188,203,187,0,254,226,47,128,127,244,7,208,15,253,0,189,208,11,126,188,
0,190,15,0,255,1,128,63,0,244,47,0,191,31,224,199,15,189,208,11,126,128,15,47,240,130,15,61,208,135,11,240,
242,1,244,62,0,252,11,0,254,0,64,47,0,208,7,64,255,0,208,11,0,252,255,242,255,11,208,31,192,31,192,31,
192,31,128,31,64,255,191,253,255,2,0,228,7,64,255,1,208,7,0,248,0,0,62,0,128,15,0,244,3,192,127,0,
240,47,0,192,15,0,224,3,0,248,0,0,125,0,64,255,1,64,127,0,176,0,11,176,0,11,176,0,11,176,0,11,
176,0,11,176,0,11,176,0,11,176,0,11,240,11,0,252,11,0,240,3,0,248,0,0,62,0,128,15,0,224,7,0,
224,31,0,253,7,128,31,0,224,3,0,248,0,0,63,0,252,11,0,191,0,0,0,0,0,64,190,65,66,255,255,11,
25,228,11,0,0,0,0,0,0,0,0,0,0,0,0,128,191,0,224,47,0,248,11,0,254,2,128,191,0,224,47,0,
248,11,0,254,2,64,127,0,208,31,0,244,3,0,252,0,0,0,0,0,0,0,248,11,0,254,2,128,191,0,224,47,
0,224,131,31,128,15,126,0,62,248,1,248,224,7,224,131,31,128,15,126,0,62,248,1,0,0,0,0,0,0,0,0,
0,0,0,0,0,0,0,0,0,0,0,0,0,0,0,0,0,0,0,0,0,0,0,0,0,0,0,0,0,0,47,244,
1,0,64,31,248,0,0,128,15,184,0,0,128,15,188,0,0,192,11,125,0,192,255,255,255,31,192,255,255,255,31,192,
255,255,255,31,0,240,2,31,0,0,240,65,31,0,0,244,129,15,0,244,255,255,255,3,244,255,255,255,3,244,255,255,
255,3,0,125,224,3,0,0,62,224,2,0,0,46,240,1,0,0,47,244,1,0,0,128,7,0,0,0,30,0,0,0,
120,0,0,64,254,107,0,128,255,255,15,128,255,255,63,0,255,121,228,0,252,226,1,0,240,159,7,0,192,255,111,0,
0,253,255,111,0,208,255,255,7,0,228,255,47,0,0,94,255,0,0,120,248,3,108,224,245,15,240,255,255,47,192,255,
255,47,0,164,255,27,0,0,224,1,0,0,128,7,0,0,0,30,0,0,0,120,0,0,128,191,0,0,31,0,240,255,
3,128,15,0,248,225,11,208,7,0,252,192,15,240,2,0,189,192,15,248,0,0,189,192,15,124,0,0,252,192,15,46,
0,0,248,225,75,31,0,0,240,255,195,11,254,2,128,191,224,195,255,31,0,0,244,225,75,47,0,0,184,240,3,63,
0,0,125,240,3,126,0,0,47,240,3,126,0,128,15,240,3,63,0,208,7,224,75,47,0,224,2,192,255,31,0,244,
1,0,254,2,0,144,191,6,0,0,224,255,63,0,0,208,255,255,0,0,128,191,80,2,0,0,255,1,0,0,0,248,
11,0,0,0,208,127,0,0,0,64,255,7,0,0,128,255,127,128,63,128,255,255,3,254,0,255,240,63,252,2,253,2,
255,251,7,248,11,240,255,11,208,63,0,255,15,0,255,7,249,63,0,248,255,255,255,2,128,255,255,251,47,0,164,191,
70,255,1,224,3,248,0,62,128,15,224,3,248,0,62,0,0,0,0,0,0,0,0,0,0,0,0,0,0,0,0,0,
0,0,0,0,248,2,64,127,0,224,15,0,253,1,128,63,0,240,11,0,253,2,128,127,0,224,31,0,252,3,0,255,
0,192,63,0,224,31,0,248,7,0,253,2,0,191,0,128,63,0,208,31,0,240,11,0,244,7,0,248,2,224,11,0,
244,7,0,252,2,0,253,1,0,191,0,128,63,0,224,31,0,244,11,0,253,2,0,191,0,192,63,0,240,11,0,253,
2,64,191,0,224,31,0,248,3,0,191,0,208,31,0,252,2,64,127,0,224,11,0,0,120,0,0,224,1,128,129,7,
70,127,158,47,224,255,31,0,253,11,0,254,255,65,127,158,47,24,120,96,0,224,1,0,128,7,0,0,0,0,0,0,
0,0,0,0,0,0,0,0,0,0,0,0,0,0,0,0,0,0,0,0,125,0,0,0,0,125,0,0,0,0,125,0,
0,0,0,125,0,0,0,0,125,0,0,0,0,125,0,0,208,255,255,255,11,208,255,255,255,11,208,255,255,255,11,0,
0,125,0,0,0,0,125,0,0,0,0,125,0,0,0,0,125,0,0,0,0,125,0,0,0,0,125,0,0,224,47,128,
191,0,254,2,248,11,224,15,192,31,64,47,0,62,0,248,255,130,255,47,248,255,2,0,0,0,0,0,0,0,0,0,
0,0,0,0,0,0,224,47,128,191,0,254,2,248,11,224,47,0,0,240,2,208,7,128,15,0,47,0,125,0,248,0,
240,2,192,7,64,15,0,46,0,188,0,244,1,224,3,192,11,64,31,0,62,0,188,0,244,1,224,3,192,11,0,0,
228,111,0,0,253,255,11,0,252,255,191,0,248,31,253,7,240,31,224,47,208,63,64,255,128,191,0,252,7,254,2,240,
31,248,11,192,191,224,47,0,255,130,191,0,252,7,254,2,240,31,244,15,208,63,192,127,128,191,0,254,71,255,1,240,
255,255,2,64,255,255,2,0,144,191,1,0,64,249,63,0,64,255,255,0,0,253,255,3,0,164,245,15,0,0,208,63,
0,0,64,255,0,0,0,253,3,0,0,244,15,0,0,208,63,0,0,64,255,0,0,0,253,3,0,0,244,15,0,0,
208,63,0,0,64,255,0,0,0,253,3,0,244,255,255,15,208,255,255,63,64,255,255,255,0,64,250,111,0,192,255,255,
11,0,255,255,191,0,188,65,255,7,32,0,244,31,0,0,192,127,0,0,0,255,1,0,0,253,3,0,0,253,11,0,
0,253,11,0,0,253,11,0,0,253,11,0,0,253,11,0,0,253,11,0,0,254,7,0,0,252,255,255,11,240,255,255,
47,192,255,255,191,0,64,250,111,0,128,255,255,31,0,254,255,255,0,104,64,255,7,0,0,244,31,0,0,208,127,0,
0,208,191,0,64,255,191,0,0,253,191,1,0,244,255,47,0,0,144,255,1,0,0,252,11,0,0,224,47,0,0,192,
191,64,22,144,255,1,253,255,255,3,244,255,255,2,64,250,175,1,0,0,64,255,3,0,0,255,15,0,0,254,63,0,
0,253,255,0,0,248,254,3,0,244,247,15,0,240,199,63,0,224,11,255,0,208,15,252,3,192,31,240,15,128,47,192,
63,0,127,0,255,0,252,255,255,191,240,255,255,255,194,255,255,255,11,0,0,255,0,0,0,252,3,0,0,240,15,0,
208,255,255,11,64,255,255,47,0,253,255,191,0,244,3,0,0,208,15,0,0,64,63,0,0,0,253,254,6,0,244,255,
255,1,208,255,255,15,64,22,228,191,0,0,0,255,3,0,0,248,15,0,0,224,63,0,0,192,255,0,26,144,255,2,
252,255,255,3,240,255,255,2,64,233,191,1,0,0,144,191,6,0,244,255,127,0,244,255,255,1,240,111,64,6,224,47,
0,0,192,127,0,0,64,255,249,27,0,253,255,255,2,244,255,255,31,208,255,145,255,64,255,2,253,7,253,7,240,31,
240,31,192,127,192,191,64,255,1,253,7,254,2,224,255,255,7,0,254,255,7,0,144,191,2,0,244,255,255,47,208,255,
255,191,64,255,255,255,2,0,0,253,7,0,0,248,15,0,0,240,47,0,0,208,63,0,0,192,191,0,0,64,255,1,
0,0,254,2,0,0,253,7,0,0,248,15,0,0,240,31,0,0,208,63,0,0,192,191,0,0,64,255,0,0,0,254,
2,0,0,253,7,0,0,0,249,175,1,0,254,255,47,0,254,255,255,1,252,11,253,11,240,31,224,47,192,127,128,191,
0,254,66,255,1,224,255,255,1,0,254,255,1,0,255,255,47,0,255,66,255,2,253,3,244,15,244,11,192,127,208,63,
64,255,64,255,66,255,3,248,255,255,11,192,255,255,11,0,228,191,6,0,0,249,111,0,0,254,255,7,0,254,255,127,
0,253,11,254,3,248,15,240,31,224,47,128,191,128,191,0,254,3,254,3,252,15,244,47,248,63,128,255,255,255,0,252,
255,255,3,64,254,246,15,0,0,224,47,0,0,192,127,0,26,208,191,0,248,255,255,0,224,255,191,0,0,249,111,0,
0,208,63,0,253,3,208,63,0,253,3,208,63,0,0,0,0,0,0,0,0,208,63,0,253,3,208,63,0,253,3,208,
63,0,208,63,0,253,3,208,63,0,253,3,208,63,0,0,0,0,0,0,0,0,208,63,0,253,3,208,63,0,253,3,
224,31,0,190,0,240,3,64,31,0,0,0,0,64,10,0,0,0,244,11,0,0,144,255,11,0,64,254,191,1,0,248,
255,6,0,144,255,47,0,0,208,191,1,0,0,208,191,1,0,0,144,255,31,0,0,0,248,255,6,0,0,64,254,191,
1,0,0,144,255,11,0,0,0,244,11,0,0,0,64,10,208,255,255,255,11,208,255,255,255,11,208,255,255,255,11,0,
0,0,0,0,0,0,0,0,0,0,0,0,0,0,208,255,255,255,11,208,255,255,255,11,208,255,255,255,11,0,0,0,
0,0,0,0,0,0,0,0,0,0,0,0,144,1,0,0,0,208,47,0,0,0,208,255,6,0,0,64,254,191,1,0,
0,144,255,111,0,0,0,228,255,6,0,0,64,254,11,0,0,0,254,11,0,0,228,255,6,0,144,255,111,0,64,254,
191,1,0,208,255,6,0,0,208,47,0,0,0,144,1,0,0,0,244,255,10,64,255,255,7,244,255,255,64,22,244,31,
0,0,255,1,0,240,31,0,192,191,0,0,255,7,0,248,31,0,208,127,0,0,254,2,0,240,31,0,0,0,0,0,
0,0,0,0,255,1,0,240,31,0,0,255,1,0,240,31,0,0,0,249,175,0,0,0,208,255,255,11,0,0,248,23,
144,127,0,0,126,0,0,249,1,128,31,0,0,224,3,192,7,244,215,195,7,224,2,254,255,67,15,240,65,47,248,3,
15,244,128,15,240,3,31,244,192,15,224,3,31,180,192,11,224,3,31,244,192,15,224,67,15,244,128,15,240,131,11,240,
65,47,248,231,3,224,2,254,255,255,1,208,7,244,215,27,0,128,31,0,0,0,0,0,126,0,0,9,0,0,248,22,
144,47,0,0,208,255,255,11,0,0,0,249,111,0,0,0,224,255,0,0,0,252,191,0,0,64,255,63,0,0,224,255,
31,0,0,252,255,11,0,64,255,253,3,0,224,47,255,1,0,252,135,191,0,64,255,208,63,0,224,47,240,31,0,253,
7,248,11,128,255,0,253,3,240,255,255,255,1,253,255,255,255,128,255,255,255,127,240,47,0,240,47,253,7,0,248,143,
255,0,0,253,7,224,255,191,6,0,254,255,255,2,224,255,255,127,0,254,2,253,11,224,47,128,255,0,254,2,248,11,
224,47,208,191,0,254,255,255,2,224,255,255,31,0,254,255,255,7,224,47,144,255,0,254,2,240,31,224,47,0,255,2,
254,2,240,47,224,47,144,255,1,254,255,255,15,224,255,255,127,0,254,255,111,0,0,144,254,27,0,144,255,255,15,64,
255,255,255,0,253,111,80,15,224,127,0,128,64,255,2,0,0,244,31,0,0,128,255,0,0,0,248,15,0,0,128,255,
0,0,0,248,15,0,0,64,255,1,0,0,244,47,0,0,0,254,7,0,8,208,255,6,245,0,244,255,255,15,0,249,
255,255,0,0,233,191,1,224,255,191,1,0,224,255,255,47,0,224,255,255,255,1,224,47,144,255,3,224,47,0,254,11,
224,47,0,248,15,224,47,0,244,31,224,47,0,240,47,224,47,0,240,47,224,47,0,240,47,224,47,0,240,47,224,47,
0,244,31,224,47,0,248,15,224,47,0,254,11,224,47,144,255,3,224,255,255,255,1,224,255,255,47,0,224,255,191,2,
0,224,255,255,31,224,255,255,31,224,255,255,31,224,47,0,0,224,47,0,0,224,47,0,0,224,47,0,0,224,255,255,
15,224,255,255,15,224,255,255,15,224,47,0,0,224,47,0,0,224,47,0,0,224,47,0,0,224,47,0,0,224,255,255,
47,224,255,255,47,224,255,255,47,224,255,255,31,224,255,255,31,224,255,255,31,224,47,0,0,224,47,0,0,224,47,0,
0,224,47,0,0,224,255,255,15,224,255,255,15,224,255,255,15,224,47,0,0,224,47,0,0,224,47,0,0,224,47,0,
0,224,47,0,0,224,47,0,0,224,47,0,0,224,47,0,0,0,144,254,107,0,0,248,255,255,7,64,255,255,255,7,
208,255,6,228,7,224,127,0,0,6,244,47,0,0,0,244,31,0,0,0,248,15,0,0,0,248,15,192,255,15,248,15,
192,255,15,248,15,192,255,15,244,31,0,244,15,244,47,0,244,15,224,127,0,244,15,208,255,6,248,15,64,255,255,255,
15,0,249,255,255,11,0,144,254,107,0,224,47,0,248,15,224,47,0,248,15,224,47,0,248,15,224,47,0,248,15,224,
47,0,248,15,224,47,0,248,15,224,47,0,248,15,224,255,255,255,15,224,255,255,255,15,224,255,255,255,15,224,47,0,
248,15,224,47,0,248,15,224,47,0,248,15,224,47,0,248,15,224,47,0,248,15,224,47,0,248,15,224,47,0,248,15,
224,47,0,248,15,224,47,128,191,0,254,2,248,11,224,47,128,191,0,254,2,248,11,224,47,128,191,0,254,2,248,11,
224,47,128,191,0,254,2,248,11,224,47,128,191,0,0,254,2,128,191,0,224,47,0,248,11,0,254,2,128,191,0,224,
47,0,248,11,0,254,2,128,191,0,224,47,0,248,11,0,254,2,128,191,0,224,47,0,248,11,0,254,2,192,191,0,
244,47,64,254,7,253,191,64,255,11,208,111,0,0,224,47,0,253,15,224,47,64,255,3,224,47,208,255,0,224,47,244,
63,0,224,47,253,15,0,224,111,255,3,0,224,255,255,0,0,224,255,63,0,0,224,255,31,0,0,224,255,63,0,0,
224,255,255,0,0,224,175,255,3,0,224,47,254,15,0,224,47,248,47,0,224,47,224,191,0,224,47,128,255,2,224,47,
0,254,11,224,47,0,248,47,224,47,0,0,248,11,0,0,254,2,0,128,191,0,0,224,47,0,0,248,11,0,0,254,
2,0,128,191,0,0,224,47,0,0,248,11,0,0,254,2,0,128,191,0,0,224,47,0,0,248,11,0,0,254,2,0,
128,255,255,191,224,255,255,47,248,255,255,11,224,255,0,64,255,11,224,255,2,128,255,11,224,255,3,192,255,11,224,255,
7,208,255,11,224,255,11,240,255,11,224,239,15,244,251,11,224,223,47,248,250,11,224,159,63,252,249,11,224,31,127,253,
248,11,224,31,190,191,248,11,224,31,253,127,248,11,224,31,252,47,248,11,224,31,244,31,248,11,224,31,240,15,248,11,
224,31,224,11,248,11,224,31,0,0,248,11,224,31,0,0,248,11,224,31,0,0,248,11,224,191,0,244,15,224,255,0,
244,15,224,255,2,244,15,224,255,3,244,15,224,255,11,244,15,224,255,15,244,15,224,239,47,244,15,224,159,63,244,15,
224,31,191,244,15,224,31,254,244,15,224,31,252,246,15,224,31,248,251,15,224,31,240,255,15,224,31,208,255,15,224,31,
192,255,15,224,31,64,255,15,224,31,0,255,15,224,31,0,253,15,0,144,255,10,0,0,253,255,191,0,64,255,255,255,
2,208,255,65,254,11,240,63,0,248,31,244,47,0,240,47,248,15,0,224,63,248,15,0,224,63,248,15,0,208,63,248,
15,0,208,63,248,15,0,224,63,248,15,0,224,63,244,31,0,240,47,240,63,0,248,31,208,255,65,254,11,64,255,255,
255,2,0,253,255,191,0,0,144,255,10,0,224,255,255,6,0,254,255,255,2,224,255,255,191,0,254,2,253,31,224,47,
64,255,2,254,2,240,47,224,47,64,255,2,254,2,253,31,224,255,255,191,0,254,255,255,2,224,255,255,6,0,254,2,
0,0,224,47,0,0,0,254,2,0,0,224,47,0,0,0,254,2,0,0,224,47,0,0,0,254,2,0,0,0,144,255,
10,0,0,253,255,191,0,64,255,255,255,2,208,255,65,254,11,224,63,0,248,31,244,47,0,240,47,248,15,0,224,63,
248,15,0,224,63,248,15,0,208,63,248,15,0,208,127,248,15,0,224,63,248,15,0,224,63,244,31,0,240,47,240,63,
0,248,31,208,255,65,254,11,64,255,255,255,2,0,253,255,191,0,0,144,255,47,0,0,0,192,127,0,0,0,64,255,
0,0,0,0,254,2,0,0,0,248,7,224,255,191,6,0,254,255,255,1,224,255,255,127,0,254,2,254,11,224,47,192,
191,0,254,2,248,11,224,47,192,191,0,254,2,254,3,224,255,255,31,0,254,255,63,0,224,255,255,15,0,254,66,255,
2,224,47,208,127,0,254,2,252,15,224,47,64,255,1,254,2,240,47,224,47,0,253,7,254,2,192,191,0,249,191,6,
0,254,255,127,0,253,255,255,1,252,27,228,7,244,15,0,20,208,63,0,0,64,255,2,0,0,252,191,6,0,208,255,
255,6,0,253,255,191,0,64,250,255,3,0,0,249,31,0,0,192,191,128,0,0,255,1,111,65,254,7,252,255,255,11,
240,255,255,11,0,233,255,6,0,255,255,255,255,253,255,255,255,247,255,255,255,31,0,252,7,0,0,240,31,0,0,192,
127,0,0,0,255,1,0,0,252,7,0,0,240,31,0,0,192,127,0,0,0,255,1,0,0,252,7,0,0,240,31,0,
0,192,127,0,0,0,255,1,0,0,252,7,0,0,240,31,0,0,192,127,0,0,224,47,0,253,7,248,11,64,255,1,
254,2,208,127,128,191,0,244,31,224,47,0,253,7,248,11,64,255,1,254,2,208,127,128,191,0,244,31,224,47,0,253,
7,248,11,64,255,1,254,2,208,127,128,191,0,244,31,224,63,0,253,3,244,15,128,255,0,252,31,248,47,0,254,255,
255,3,0,254,255,127,0,0,233,191,1,0,254,2,0,244,95,255,1,0,254,195,191,0,192,191,224,63,0,244,31,244,
31,0,254,3,252,11,192,127,0,254,3,244,15,64,255,1,254,2,128,191,192,127,0,208,63,244,15,0,240,31,254,2,
0,248,203,127,0,0,253,247,15,0,0,255,255,2,0,128,255,127,0,0,208,255,15,0,0,240,255,2,0,0,248,63,
0,0,253,3,192,191,0,248,203,127,0,253,11,192,127,248,11,224,255,0,252,67,255,0,254,31,208,63,244,15,240,255,
1,254,2,255,65,191,47,240,31,224,47,244,246,3,255,1,254,130,31,63,244,15,208,63,252,225,135,191,0,252,199,15,
190,248,11,192,127,189,208,203,127,0,248,235,11,252,253,3,64,255,126,192,239,63,0,240,255,3,248,255,2,0,255,63,
64,255,31,0,224,255,2,244,255,0,0,253,31,0,255,15,0,208,255,1,224,191,0,252,11,0,253,7,253,7,192,191,
0,254,3,248,15,0,255,66,255,1,64,255,241,47,0,128,255,254,7,0,192,255,127,0,0,208,255,11,0,0,224,255,
1,0,0,252,127,0,0,128,255,63,0,0,244,255,47,0,0,255,246,31,0,224,63,248,15,0,253,7,252,11,192,191,
0,253,7,248,31,0,254,67,255,2,0,255,2,252,15,0,248,31,253,11,64,255,2,254,7,240,63,0,255,3,254,7,
64,255,194,191,0,128,255,248,15,0,192,255,255,1,0,208,255,47,0,0,224,255,7,0,0,244,191,0,0,0,248,15,
0,0,0,254,3,0,0,128,255,0,0,0,224,63,0,0,0,248,15,0,0,0,254,3,0,0,128,255,0,0,0,224,
63,0,0,248,255,255,255,224,255,255,255,131,255,255,255,15,0,0,252,47,0,0,248,47,0,0,244,63,0,0,244,127,
0,0,240,127,0,0,224,191,0,0,224,255,0,0,208,255,1,0,208,255,1,0,192,255,2,0,128,255,2,0,64,255,
3,0,0,255,255,255,127,252,255,255,255,241,255,255,255,7,240,255,7,252,255,1,255,127,192,63,0,240,15,0,252,3,
0,255,0,192,63,0,240,15,0,252,3,0,255,0,192,63,0,240,15,0,252,3,0,255,0,192,63,0,240,15,0,252,
3,0,255,127,192,255,31,240,255,7,47,0,248,0,208,7,0,47,0,248,0,208,7,0,47,0,248,0,208,7,0,47,
0,184,0,208,3,0,31,0,188,0,224,3,64,31,0,188,0,224,3,64,31,0,188,244,255,3,253,255,64,255,63,0,
240,15,0,252,3,0,255,0,192,63,0,240,15,0,252,3,0,255,0,192,63,0,240,15,0,252,3,0,255,0,192,63,
0,240,15,0,252,3,0,255,64,255,63,208,255,15,244,255,3,0,0,254,0,0,0,128,255,2,0,0,224,255,11,0,
0,244,235,47,0,0,253,65,127,0,64,127,0,253,1,208,11,0,224,7,0,0,0,0,0,0,0,0,0,0,0,0,
0,0,0,0,0,0,0,0,0,0,0,0,0,0,0,0,0,0,0,0,0,0,0,0,0,0,0,0,0,0,0,0,
0,0,0,0,0,0,0,0,0,0,0,0,0,0,0,0,0,0,0,0,0,0,0,255,255,255,255,255,255,244,2,0,
208,11,0,64,31,0,0,125,0,0,0,0,0,0,0,0,0,0,0,0,0,0,0,0,0,0,0,0,0,0,0,0,
0,0,0,0,0,0,0,0,0,0,0,0,0,0,0,0,0,0,0,0,0,0,64,250,111,0,224,255,255,2,224,255,
255,11,160,1,249,15,0,0,240,31,64,254,255,31,240,255,255,31,248,255,255,31,252,11,240,31,252,11,249,31,248,255,
255,31,240,255,251,31,128,191,241,31,240,31,0,0,192,127,0,0,0,255,1,0,0,252,7,0,0,240,31,0,0,192,
127,248,11,0,255,254,255,1,252,255,255,15,240,127,208,191,192,191,0,254,3,255,1,244,15,252,7,208,63,240,31,64,
255,192,191,0,254,3,255,7,253,11,252,255,255,15,240,239,255,31,192,127,248,11,0,0,233,111,0,248,255,47,224,255,
255,66,255,7,37,248,15,0,192,191,0,0,252,7,0,192,191,0,0,248,15,0,64,255,7,37,224,255,255,2,248,255,
47,0,233,111,0,0,0,192,127,0,0,0,255,1,0,0,252,7,0,0,240,31,0,0,192,127,0,248,27,255,1,252,
255,253,7,248,255,255,31,244,47,244,127,224,63,64,255,193,191,0,253,7,255,1,240,31,252,11,208,127,224,47,64,255,
65,255,66,255,7,248,255,255,31,192,255,223,127,0,248,27,255,1,0,249,111,0,128,255,255,2,224,255,255,11,244,31,
244,31,248,11,208,47,252,255,255,63,252,255,255,63,252,255,255,63,248,11,0,0,244,31,64,25,224,255,255,47,128,255,
255,47,0,233,191,6,0,249,47,224,255,11,253,255,66,255,0,208,47,128,255,255,231,255,255,249,255,127,208,47,0,244,
11,0,253,2,64,191,0,208,47,0,244,11,0,253,2,64,191,0,208,47,0,244,11,0,0,254,198,127,0,255,127,255,
1,254,255,255,7,253,11,253,31,248,15,208,127,240,47,64,255,193,127,0,252,7,255,2,244,31,248,11,208,127,208,191,
208,255,1,254,255,255,7,240,255,247,31,0,254,198,63,0,0,64,255,0,89,64,255,2,244,255,255,3,208,255,255,6,
0,233,191,1,0,240,31,0,0,192,127,0,0,0,255,1,0,0,252,7,0,0,240,31,0,0,192,127,248,11,0,255,
253,255,1,252,255,255,11,240,191,224,63,192,191,0,255,1,255,1,252,7,252,7,240,31,240,31,192,127,192,127,0,255,
1,255,1,252,7,252,7,240,31,240,31,192,127,192,127,0,255,1,240,31,240,31,240,31,240,31,0,0,240,31,240,31,
240,31,240,31,240,31,240,31,240,31,240,31,240,31,240,31,240,31,240,31,240,31,192,127,0,255,1,252,7,240,31,0,
0,0,255,1,252,7,240,31,192,127,0,255,1,252,7,240,31,192,127,0,255,1,252,7,240,31,192,127,0,255,1,252,
3,248,15,254,47,248,63,224,47,0,240,31,0,0,192,127,0,0,0,255,1,0,0,252,7,0,0,240,31,0,0,192,
127,64,255,1,255,65,255,1,252,71,255,1,240,95,255,1,192,191,255,1,0,255,255,0,0,252,255,3,0,240,255,63,
0,192,127,255,3,0,255,241,63,0,252,7,255,3,240,31,240,63,192,127,64,255,3,240,31,240,31,240,31,240,31,240,
31,240,31,240,31,240,31,240,31,240,31,240,31,240,31,240,31,240,31,240,31,240,31,240,31,240,31,240,95,190,1,254,
2,192,191,255,111,255,63,0,255,255,255,255,255,2,252,31,253,47,248,15,240,47,224,63,208,63,192,127,128,191,0,255,
0,255,1,254,2,252,3,252,7,248,11,240,15,240,31,224,47,192,63,192,127,128,191,0,255,0,255,1,254,2,252,3,
252,7,248,11,240,15,240,31,224,47,192,63,0,240,31,254,2,192,127,255,127,0,255,255,255,2,252,47,248,15,240,47,
192,127,192,127,0,255,1,255,1,252,7,252,7,240,31,240,31,192,127,192,127,0,255,1,255,1,252,7,252,7,240,31,
240,31,192,127,0,0,249,111,0,128,255,255,7,224,255,255,31,244,47,244,47,248,15,208,127,252,11,192,127,252,7,192,
127,252,11,192,127,248,11,208,127,244,47,244,47,224,255,255,31,128,255,255,7,0,249,111,0,240,31,254,2,192,191,255,
127,0,255,255,255,3,252,31,244,47,240,47,128,255,192,127,0,253,3,255,1,244,15,252,7,208,63,240,47,128,255,192,
255,65,255,2,255,255,255,3,252,251,255,7,240,31,254,2,192,127,0,0,0,255,1,0,0,252,7,0,0,240,31,0,
0,192,127,0,0,0,0,254,198,127,0,255,127,255,1,254,255,255,7,253,11,253,31,248,15,208,127,240,47,64,255,193,
127,0,252,7,255,2,244,31,248,11,208,127,208,191,208,255,1,254,255,255,7,240,255,247,31,0,254,198,127,0,0,0,
255,1,0,0,252,7,0,0,240,31,0,0,192,127,0,0,0,255,1,240,95,190,240,239,191,240,255,191,240,191,145,240,
63,0,240,31,0,240,31,0,240,31,0,240,31,0,240,31,0,240,31,0,240,31,0,240,31,0,64,254,107,0,255,255,
31,248,255,255,129,127,64,25,248,7,0,64,255,175,1,224,255,255,1,144,254,47,0,0,252,131,22,208,63,248,255,255,
131,255,255,31,144,254,43,0,224,47,0,248,11,0,254,2,128,191,0,254,255,191,255,255,239,255,255,131,191,0,224,47,
0,248,11,0,254,2,128,191,0,224,47,0,248,15,0,253,255,2,255,191,0,254,47,240,15,192,63,192,63,0,255,0,
255,0,252,3,252,3,240,15,240,15,192,63,192,63,0,255,0,255,0,252,3,252,3,244,15,240,31,224,63,192,191,208,
255,0,254,255,255,3,240,255,247,15,0,254,194,63,0,253,2,192,63,252,3,208,47,248,7,224,31,244,15,244,15,240,
31,248,11,208,47,252,3,192,63,253,2,128,127,254,1,64,191,255,0,0,255,191,0,0,253,63,0,0,252,47,0,0,
248,31,0,252,3,248,3,252,135,127,192,127,192,63,244,11,253,7,253,66,191,224,191,224,31,240,15,190,15,255,0,254,
241,250,241,15,208,111,95,95,191,0,253,250,241,250,7,192,191,15,254,63,0,248,191,224,255,2,64,255,11,253,47,0,
240,127,192,255,1,0,255,3,248,15,0,252,7,240,47,244,15,248,11,224,47,253,3,128,191,255,1,0,255,191,0,0,
253,47,0,0,252,31,0,0,254,63,0,64,255,191,0,192,127,254,2,224,47,252,7,248,11,244,15,253,7,224,47,253,
2,192,63,252,3,208,47,248,7,240,31,244,15,244,11,224,31,248,7,208,47,252,3,192,63,253,2,64,127,254,1,0,
255,191,0,0,254,127,0,0,252,63,0,0,248,47,0,0,244,31,0,0,240,11,0,0,248,7,0,224,255,3,0,224,
255,1,0,224,111,0,0,248,255,255,130,255,255,47,248,255,255,2,0,244,31,0,208,127,0,64,255,1,0,253,7,0,
244,31,0,208,127,0,64,255,1,0,252,255,255,194,255,255,47,252,255,255,2,0,0,249,15,0,0,253,63,0,0,252,
255,0,0,244,31,0,0,208,47,0,0,64,191,0,0,0,253,2,0,0,244,11,0,0,224,47,0,0,208,127,0,0,
252,191,0,0,240,191,0,0,192,255,15,0,0,208,127,0,0,0,254,2,0,0,244,11,0,0,208,47,0,0,64,191,
0,0,0,253,7,0,0,240,255,3,0,128,255,15,0,0,228,63,0,192,11,0,47,0,188,0,240,2,192,11,0,47,
0,188,0,240,2,192,11,0,47,0,188,0,240,2,192,11,0,47,0,188,0,240,2,192,11,0,47,0,188,0,240,2,
192,11,0,47,0,188,0,240,2,192,191,1,0,0,255,47,0,0,252,255,0,0,0,253,7,0,0,224,31,0,0,128,
127,0,0,0,254,1,0,0,248,7,0,0,208,47,0,0,64,255,1,0,0,248,255,0,0,128,255,3,0,192,255,15,
0,64,255,1,0,0,254,2,0,0,248,7,0,0,224,31,0,0,128,127,0,0,64,255,1,0,240,255,3,0,192,255,
11,0,0,255,6,0,0,0,0,0,0,0,0,249,6,0,9,128,255,127,144,11,208,255,255,255,11,208,6,249,255,2,
80,0,144,111,0,0,0,0,0,0,0,0,0,0,0,0,0,0,0,0,0,0,0,0,0,0,0,0,0,0,0,0,
0,0,0,0,0,0,0,0,0,0,0,0,0,0,0,0,0,0,0,0,0,0,0,0,0,0,0,0,0,0,0,0,
0,0,0,0,0,0,0,0,0,0,0,0,0,0,0,0,0,0,0,0,0,0,0,0,0,0,0,0,0,0,0,0,
0,0,0,0,0,0,0,0,0,0,0,0,0,0,0,0,0,0,0,0,0,0,0,0,0,0,0,0,0,0,0,0,
0,0,0,0,0,0,0,0,0,0,0,0,0,0,0,0,0,0,0,0,0,0,0,0,0,0,0,0,0,0,0,0,
0,0,0,0,0,0,0,0,0,0,0,0,0,0,0,0,0,0,0,0,0,0,0,0,0,0,0,0,0,0,0,0,
0,0,0,0,0,0,0,0,0,0,0,0,0,0,0,0,0,0,0,0,164,254,191,90,0,0,0,0,0,0,0,0,
0,0,0,228,255,255,255,255,27,0,0,0,0,0,0,0,0,0,144,255,255,255,255,255,255,6,0,0,0,0,0,0,
0,0,249,255,255,255,255,255,255,111,0,0,0,0,0,0,0,128,255,255,107,1,64,233,255,255,6,0,0,0,0,0,
0,244,255,111,0,0,0,0,229,255,47,0,0,0,0,0,0,254,191,1,0,0,0,0,64,254,255,1,0,0,0,0,
208,255,27,0,0,0,0,0,0,228,255,7,0,0,0,0,244,255,1,0,0,0,0,0,0,64,254,47,0,0,0,0,
253,47,0,0,0,0,0,0,0,0,248,191,0,0,0,64,255,7,0,0,144,250,191,6,0,0,208,255,2,0,0,208,
255,1,0,64,254,255,255,255,2,0,0,254,11,0,0,224,127,0,0,248,255,255,255,255,111,0,0,248,11,0,0,128,
31,0,64,255,255,255,255,255,255,2,0,224,2,0,0,0,5,0,224,255,175,5,80,249,255,31,0,64,0,0,0,0,
0,0,253,255,1,0,0,64,254,127,0,0,0,0,0,0,0,64,255,31,0,0,0,0,228,255,2,0,0,0,0,0,
0,208,255,2,0,0,0,0,64,255,11,0,0,0,0,0,0,240,127,0,0,0,0,0,0,253,31,0,0,0,0,0,
0,208,31,0,0,0,0,0,0,228,11,0,0,0,0,0,0,64,7,0,64,250,175,1,0,192,1,0,0,0,0,0,
0,0,0,0,228,255,255,31,0,0,0,0,0,0,0,0,0,0,0,0,254,255,255,191,1,0,0,0,0,0,0,0,
0,0,0,208,255,255,255,255,7,0,0,0,0,0,0,0,0,0,0,244,255,6,144,255,31,0,0,0,0,0,0,0,
0,0,0,244,111,0,0,248,31,0,0,0,0,0,0,0,0,0,0,208,7,0,0,208,7,0,0,0,0,0,0,0,
0,0,0,64,1,0,0,64,1,0,0,0,0,0,0,0,0,0,0,0,0,0,0,0,0,0,0,0,0,0,0,0,
0,0,0,0,0,0,0,0,0,0,0,0,0,0,0,0,0,0,0,0,0,0,0,0,0,0,0,0,0,0,0,0,
0,0,0,0,0,208,11,0,0,0,0,0,0,0,0,0,0,0,0,0,0,244,47,0,0,0,0,0,0,0,0,0,
0,0,0,0,0,252,127,0,0,0,0,0,0,0,0,0,0,0,0,0,0,252,127,0,0,0,0,0,0,0,0,0,
0,0,0,0,0,248,63,0,0,0,0,0,0,0,0,0,0,0,0,0,0,224,27,0,0,0,0,0,0,0,0,0,
0,0,0,0,0,64,1,0,0,0,0,0,0,0,0,0,0,0,0,0,0,0,0,0,0,0,0,0,0,0,0,0,
0,0,0,0,0,0,0,0,0,0,0,0,0,0,0,0,0,0,0,0,0,0,0,0,0,0,0,0,0,0,0,0,
0,0,0,0,0,0,0,0,0,0,0,0,0,0,0,0,0,0,0,0,0,0,0,0,0,0,0,0,0,0,0,0,
0,0,0,0,0,0,0,0,0,0,0,0,0,0,0,0,0,0,0,0,0,0,0,0,0,0,0,0,0,0,0,0,
0,0,0,0,0,0,0,0,0,0,0,0,0,0,0,0,0,0,0,0,0,0,0,0,0,0,0,0,0,0,0,0,
0,0,0,0,0,0,0,0,0,0,0,0,0,0,0,0,0,0,0,0,0,0,0,0,0,0,0,0,0,0,0,0,
0,0,0,0,0,0,0,0,0,0,0,0,0,0,0,0,0,0,0,0,0,0,0,0,0,0,0,0,0,0,0,0,
0,0,0,0,0,0,0,0,0,0,0,0,0,0,0,0,0,0,0,0,0,0,0,0,0,0,0,0,0,0,0,0,
0,0,0,0,0,0,0,0,0,0,0,0,0,0,0,0,0,0,0,0,0,0,0,0,0,0,0,0,0,0,0,0,
0,0,0,0,0,0,0,0,0,0,0,0,0,0,0,0,0,0,0,0,0,0,0,0,0,0,0,0,0,0,0,0,
0,0,0,0,0,0,0,0,0,0,0,0,0,0,0,0,0,0,0,0,0,0,0,0,0,0,0,0,0,0,0,0,
0,0,0,0,0,0,0,0,0,0,0,0,0,0,0,0,0,0,0,0,0,0,0,0,0,0,0,0,0,0,0,0,
0,64,30,0,0,0,0,0,0,228,1,0,0,0,0,0,0,192,63,0,0,0,0,0,0,253,7,0,0,0,0,0,
0,192,127,0,0,0,0,0,64,255,31,0,0,0,0,0,0,128,127,0,0,0,0,0,208,255,127,0,0,0,0,0,
0,128,127,0,0,0,0,0,244,255,255,1,0,0,0,0,0,128,127,0,0,0,0,0,253,255,255,7,0,0,0,0,
0,128,127,0,0,0,0,64,255,255,255,31,0,0,0,0,0,128,127,0,0,0,0,208,255,254,247,127,0,0,0,0,
0,128,127,0,0,0,0,244,191,252,211,255,1,0,0,0,0,128,127,0,0,0,0,253,47,252,67,255,7,0,0,0,
0,128,127,0,0,0,64,255,11,252,3,253,31,0,0,0,0,128,127,0,0,0,208,255,2,252,3,244,127,0,0,0,
0,128,127,0,0,0,240,191,0,252,3,208,255,0,0,0,0,128,127,0,0,0,240,47,0,252,3,64,255,1,0,0,
0,128,127,0,0,0,208,11,0,252,3,0,189,0,0,0,0,128,127,0,0,0,0,1,0,252,3,0,16,0,0,0,
0,128,127,0,0,0,0,0,0,252,3,0,0,0,0,0,0,128,127,0,0,0,0,0,0,252,3,0,0,0,0,0,
0,128,127,0,0,0,0,0,0,252,3,0,0,0,0,0,0,128,127,0,0,0,0,0,0,252,3,0,0,0,0,0,
0,128,127,0,0,0,0,0,0,252,3,0,0,0,0,0,0,128,127,0,0,0,0,0,0,252,3,0,0,0,0,0,
0,128,127,0,0,0,0,0,0,252,3,0,0,0,0,0,0,128,127,0,0,0,0,0,0,252,3,0,0,0,0,0,
0,128,127,0,0,0,0,0,0,252,3,0,0,0,0,0,0,128,127,0,0,0,0,0,0,252,3,0,0,0,0,0,
0,128,127,0,0,0,0,0,0,252,3,0,0,0,0,0,0,128,127,0,0,0,0,0,0,252,3,0,0,0,0,0,
0,128,127,0,0,0,0,0,0,252,3,0,0,0,0,0,0,128,127,0,0,0,0,0,0,252,3,0,0,0,0,0,
0,128,127,0,0,0,0,0,0,252,3,0,0,0,0,0,0,128,127,0,0,0,0,0,0,252,3,0,0,0,0,121,
0,128,127,0,144,7,0,0,0,252,3,0,0,0,0,255,1,128,127,0,244,15,0,0,0,252,3,0,0,0,0,255,
7,128,127,0,253,31,0,0,0,252,3,0,0,0,0,253,31,128,127,64,255,11,0,0,0,252,3,0,0,0,0,244,
127,128,127,208,255,2,0,0,0,252,3,0,0,0,0,208,255,129,127,244,191,0,0,0,0,252,3,0,0,0,0,64,
255,135,127,252,47,0,0,0,0,252,3,0,0,0,0,0,253,159,127,255,11,0,0,0,0,252,3,0,0,0,0,0,
244,255,255,255,2,0,0,0,0,252,3,0,0,0,0,0,208,255,255,191,0,0,0,0,0,252,3,0,0,0,0,0,
64,255,255,47,0,0,0,0,0,252,3,0,0,0,0,0,0,253,255,11,0,0,0,0,0,252,3,0,0,0,0,0,
0,244,255,2,0,0,0,0,0,252,7,0,0,0,0,0,0,208,191,0,0,0,0,0,0,252,7,0,0,0,0,0,
0,64,47,0,0,0,0,0,0,244,2,0,0,0,0,0,0,0,4,0,0,0,0,0,0,64,0,0,0,0,0,0,
0,0,0,0,0,0,0,0,0,0,0,0,0,0,0,0,0,0,0,0,0,0,0,0,0,0,0,0,0,0,0,0,
0,0,0,0,0,0,0,0,0,0,0,0,0,0,0,0,0,0,0,0,0,0,0,0,0,0,0,0,0,0,0,0,
0,0,0,0,0,0,0,0,0,0,0,0,0,0,0,0,0,0,0,0,0,0,0,0,0,0,0,0,0,0,0,0,
0,0,0,0,0,0,0,0,0,0,0,0,0,0,0,0,0,0,0,0,0,0,0,0,0,0,0,0,0,0,0,0,
0,0,0,0,0,0,0,0,0,0,0,0,0,0,0,0,0,0,0,0,0,0,0,0,0,0,0,0,0,0,0,0,
0,0,0,0,0,0,0,0,0,0,0,0,0,0,0,0,0,0,0,0,0,0,0,0,0,0,0,0,0,0,0,0,
0,0,224,0,128,3,128,3,0,14,0,0,0,0,0,0,0,0,240,1,192,7,192,7,0,31,0,0,0,0,0,0,
0,0,224,1,128,7,128,7,0,30,0,0,0,0,0,0,0,0,224,1,128,7,128,7,0,30,0,0,0,0,0,0,
0,0,224,1,128,7,128,7,0,30,0,0,0,0,0,0,0,0,224,1,128,7,128,7,0,30,0,0,0,0,0,0,
0,0,224,1,128,7,128,7,0,30,0,0,0,0,0,0,0,0,224,1,128,7,128,7,0,30,0,0,0,0,0,0,
0,0,224,1,128,7,128,7,0,30,0,0,0,0,0,0,0,208,255,255,255,255,255,255,255,255,11,0,0,0,0,0,
0,244,255,255,255,255,255,255,255,255,47,0,0,0,0,0,0,252,255,255,255,255,255,255,255,255,127,0,0,0,0,0,
0,252,0,0,0,0,0,0,0,0,126,0,0,0,0,0,0,252,0,0,0,0,0,0,0,0,126,0,0,0,0,174,
170,254,0,0,0,0,0,0,0,0,254,170,170,0,0,255,255,255,0,0,0,0,0,0,0,0,254,255,255,1,0,84,
85,253,0,0,0,0,0,0,0,0,126,85,21,0,0,0,0,252,0,0,0,0,0,0,0,0,126,0,0,0,0,0,
0,252,0,0,0,0,0,0,0,0,126,0,0,0,0,0,0,252,0,0,253,255,255,191,0,0,126,0,0,0,0,0,
0,252,0,64,255,255,255,255,2,0,126,0,0,0,0,0,0,252,0,192,255,255,255,255,7,0,126,0,0,0,0,0,
0,252,0,192,15,0,0,224,7,0,126,0,0,0,0,174,170,254,0,192,15,0,0,224,7,0,254,170,170,0,0,255,
255,255,0,192,15,0,0,224,7,0,254,255,255,1,0,84,85,253,0,192,15,0,0,224,7,0,126,85,21,0,0,0,
0,252,0,192,15,0,0,224,7,0,126,0,0,0,0,0,0,252,0,192,15,0,0,224,7,0,126,0,0,0,0,0,
0,252,0,192,15,0,0,224,7,0,126,0,0,0,0,0,0,252,0,192,15,0,0,224,7,0,126,0,0,0,0,0,
0,252,0,192,15,0,0,224,7,0,126,0,0,0,0,174,170,254,0,192,15,0,0,224,7,0,254,170,170,0,0,255,
255,255,0,192,15,0,0,224,7,0,254,255,255,1,0,84,85,253,0,192,15,0,0,224,7,0,126,85,21,0,0,0,
0,252,0,192,175,170,170,250,7,0,126,0,0,0,0,0,0,252,0,128,255,255,255,255,3,0,126,0,0,0,0,0,
0,252,0,0,254,255,255,191,1,0,126,0,0,0,0,0,0,252,0,0,84,85,85,21,0,0,126,0,0,0,0,0,
0,252,0,0,0,0,0,0,0,0,126,0,0,0,0,0,0,252,0,0,0,0,0,0,0,0,126,0,0,0,0,174,
170,254,0,0,0,0,0,0,0,0,254,170,170,0,0,255,255,255,0,0,0,0,0,0,0,0,254,255,255,1,0,84,
85,253,0,0,0,0,0,0,0,0,126,85,21,0,0,0,0,252,0,0,0,0,0,0,0,0,126,0,0,0,0,0,
0,252,170,170,170,170,170,170,170,170,127,0,0,0,0,0,0,248,255,255,255,255,255,255,255,255,63,0,0,0,0,0,
0,224,255,255,255,255,255,255,255,255,27,0,0,0,0,0,0,64,245,85,213,87,213,87,85,95,1,0,0,0,0,0,
0,0,224,1,128,7,128,7,0,30,0,0,0,0,0,0,0,0,224,1,128,7,128,7,0,30,0,0,0,0,0,0,
0,0,224,1,128,7,128,7,0,30,0,0,0,0,0,0,0,0,224,1,128,7,128,7,0,30,0,0,0,0,0,0,
0,0,224,1,128,7,128,7,0,30,0,0,0,0,0,0,0,0,224,1,128,7,128,7,0,30,0,0,0,0,0,0,
0,0,224,1,128,7,128,7,0,30,0,0,0,0,0,0,0,0,240,0,192,3,192,3,0,15,0,0,0,0,0,0,
0,0,64,0,0,1,0,1,0,4,0,0,0,0,0,0,0,0,0,0,0,0,0,0,0,0,0,0,0,0,0,0,
0,0,0,0,0,0,0,0,0,0,0,0,0,0,0,0,0,0,0,0,0,0,0,0,0,0,0,0,0,0,0,0,
0,0,0,0,0,0,0,0,0,0,0,0,0,0,0,0,0,0,0,0,0,0,0,0,0,0,0,0,0,0,0,0,
0,0,0,0,0,0,0,0,0,0,0,0,0,0,0,0,0,0,0,0,0,64,1,0,0,0,0,0,0,0,0,0,
0,0,0,0,0,228,27,0,0,0,0,0,0,0,0,0,0,0,0,0,64,254,255,6,0,0,0,0,0,0,0,0,
0,0,0,0,249,255,255,111,0,0,0,0,0,0,0,0,0,0,0,144,255,111,228,255,7,0,0,0,0,0,0,0,
0,0,64,254,191,1,64,254,191,1,0,0,0,0,0,0,0,0,228,255,27,0,0,228,255,27,0,0,0,0,0,0,
0,64,254,127,0,0,0,0,249,255,6,0,0,0,0,0,0,249,255,6,0,0,0,0,144,255,111,0,0,0,0,0,
144,255,111,0,0,0,0,0,0,228,255,7,0,0,0,0,254,191,1,0,0,0,0,0,0,64,254,191,1,0,0,192,
255,27,0,0,0,0,0,0,0,0,228,255,7,0,0,224,127,0,0,0,0,0,0,0,0,0,0,249,11,0,0,208,
11,0,0,0,0,0,0,0,0,0,0,224,11,0,0,208,11,0,0,0,0,0,0,0,0,0,0,208,11,0,0,208,
11,0,0,0,0,0,0,0,0,0,0,224,7,0,0,192,15,0,0,0,0,0,0,0,0,0,0,224,7,0,0,192,
15,0,0,0,0,0,0,0,0,0,0,224,7,0,0,128,31,0,0,0,0,0,0,0,144,7,0,240,3,0,0,128,
31,0,0,0,0,0,0,0,244,15,0,240,3,0,0,128,31,0,0,0,0,0,0,0,252,31,0,240,3,0,0,64,
47,0,0,0,0,0,0,0,254,11,0,244,2,0,0,128,31,0,0,0,0,0,0,128,255,1,0,244,2,0,0,64,
47,0,0,0,0,0,0,224,191,0,0,244,2,0,0,64,47,0,0,0,0,0,0,248,47,0,0,248,2,0,0,64,
47,0,0,0,0,0,0,254,11,0,0,248,1,0,0,0,63,0,64,30,0,0,128,255,2,0,0,248,1,0,0,0,
63,0,192,127,0,0,224,191,0,0,0,248,1,0,0,0,126,0,192,255,1,0,248,47,0,0,0,252,0,0,0,0,
126,0,64,255,7,0,253,11,0,0,0,252,0,0,0,0,126,0,0,253,31,64,255,2,0,0,0,252,0,0,0,0,
189,0,0,244,127,208,255,0,0,0,0,189,0,0,0,0,189,0,0,208,255,245,127,0,0,0,0,126,0,0,0,0,
248,1,0,64,255,255,31,0,0,0,0,63,0,0,0,0,244,3,0,0,253,255,7,0,0,0,128,47,0,0,0,0,
224,11,0,0,244,255,1,0,0,0,208,15,0,0,0,0,192,15,0,0,208,127,0,0,0,0,224,7,0,0,0,0,
128,47,0,0,64,31,0,0,0,0,244,3,0,0,0,0,0,63,0,0,0,0,0,0,0,0,252,1,0,0,0,0,
0,190,0,0,0,0,0,0,0,0,189,0,0,0,0,0,0,252,1,0,0,0,0,0,0,0,127,0,0,0,0,0,
0,244,2,0,0,0,0,0,0,128,47,0,0,0,0,0,0,240,11,0,0,0,0,0,0,224,15,0,0,0,0,0,
0,208,111,0,0,0,0,0,0,248,11,0,0,0,0,0,0,128,255,1,0,0,0,0,64,254,2,0,0,0,0,0,
0,0,253,7,0,0,0,0,208,191,0,0,0,0,0,0,0,0,244,47,0,0,0,0,244,31,0,0,0,0,0,0,
0,0,128,191,0,0,0,0,254,7,0,0,0,0,0,0,0,0,0,254,7,0,0,128,191,0,0,0,0,0,0,0,
0,0,0,244,31,0,0,244,47,0,0,0,0,0,0,0,0,0,0,208,191,0,0,253,7,0,0,0,0,0,0,0,
0,0,0,0,254,2,128,255,1,0,0,0,0,0,0,0,0,0,0,0,248,31,224,47,0,0,0,0,0,0,0,0,
0,0,0,0,208,127,253,11,0,0,0,0,0,0,0,0,0,0,0,0,64,255,255,1,0,0,0,0,0,0,0,0,
0,0,0,0,0,249,127,0,0,0,0,0,0,0,0,0,0,0,0,0,0,224,27,0,0,0,0,0,0,0,0,0,
0,0,0,0,0,64,1,0,0,0,0,0,0,0,0,0,0,0,0,0,0,0,0,0,0,0,0,0,0,0,0,0,
0,0,0,0,0,0,0,0,0,0,0,0,0,0,0,0,0,0,0,0,0,0,0,0,0,0,0,0,0,0,0,0,
0,0,0,0,0,0,0,0,0,0,0,0,0,0,0,0,0,0,0,0,0,0,0,0,0,0,0,0,0,0,0,0,
0,0,0,0,0,0,0,0,0,0,0,0,0,0,0,0,0,0,0,0,0,0,0,0,0,0,0,0,0,0,0,0,
0,0,0,0,0,0,0,0,0,0,0,0,0,0,0,0,0,0,0,0,0,0,0,0,0,0,0,0,0,0,0,0,
0,0,0,0,144,254,191,22,0,0,0,0,0,0,0,0,0,0,0,144,255,255,255,255,6,0,0,0,0,0,0,0,
0,0,0,249,255,255,255,255,111,0,0,0,0,0,0,0,0,0,144,255,255,255,255,255,255,6,0,0,0,0,0,0,
0,0,248,255,111,5,64,249,255,47,0,0,0,0,0,0,0,0,254,191,1,0,0,64,254,255,1,0,0,0,0,0,
0,208,255,27,0,0,0,0,224,255,7,0,0,0,0,0,0,244,255,1,0,0,0,0,64,254,31,0,0,0,0,0,
0,253,47,0,0,64,1,0,0,244,127,0,0,0,0,0,0,255,7,0,0,208,11,0,0,208,255,1,0,0,0,0,
128,255,1,0,0,208,11,0,0,64,255,3,0,0,0,0,208,127,0,0,0,208,11,0,0,0,253,11,0,0,0,0,
240,47,0,0,0,208,11,0,0,0,244,31,0,0,0,0,248,15,0,0,0,208,11,0,0,0,224,63,0,0,0,0,
253,7,0,0,0,208,11,0,0,0,192,191,0,0,0,0,254,2,0,0,0,208,11,0,0,0,64,255,0,0,0,64,
255,1,0,0,0,208,11,0,0,0,0,255,1,0,0,128,191,0,0,0,0,208,11,0,0,0,0,254,2,0,0,192,
127,0,0,0,0,208,11,0,0,0,0,252,3,0,0,192,63,0,0,0,0,208,11,0,0,0,0,248,7,0,0,208,
47,0,0,0,0,208,11,0,0,0,0,244,11,0,0,224,31,0,0,0,0,208,11,0,0,0,0,244,11,0,0,224,
31,0,0,0,0,208,11,0,0,0,0,240,15,0,0,240,31,0,0,0,0,208,11,0,0,0,0,240,15,0,0,240,
15,0,0,0,0,208,11,0,0,0,0,224,31,0,0,240,15,0,0,0,0,208,15,0,0,0,0,224,31,0,0,240,
15,0,0,0,0,208,127,0,0,0,0,224,31,0,0,240,15,0,0,0,0,64,254,7,0,0,0,224,31,0,0,240,
15,0,0,0,0,0,244,111,0,0,0,240,31,0,0,224,31,0,0,0,0,0,64,255,6,0,0,240,15,0,0,224,
31,0,0,0,0,0,0,248,111,0,0,244,15,0,0,208,47,0,0,0,0,0,0,144,255,6,0,244,11,0,0,208,
63,0,0,0,0,0,0,0,249,47,0,248,7,0,0,192,127,0,0,0,0,0,0,0,144,47,0,252,7,0,0,128,
191,0,0,0,0,0,0,0,0,10,0,253,3,0,0,64,255,0,0,0,0,0,0,0,0,0,0,255,2,0,0,0,
255,2,0,0,0,0,0,0,0,0,64,255,0,0,0,0,253,3,0,0,0,0,0,0,0,0,192,191,0,0,0,0,
252,11,0,0,0,0,0,0,0,0,224,63,0,0,0,0,244,47,0,0,0,0,0,0,0,0,244,47,0,0,0,0,
224,127,0,0,0,0,0,0,0,0,252,15,0,0,0,0,192,255,1,0,0,0,0,0,0,0,254,7,0,0,0,0,
64,255,7,0,0,0,0,0,0,128,255,1,0,0,0,0,0,253,31,0,0,0,0,0,0,244,191,0,0,0,0,0,
0,244,191,0,0,0,0,0,0,254,47,0,0,0,0,0,0,208,255,7,0,0,0,0,144,255,11,0,0,0,0,0,
0,64,255,127,0,0,0,0,249,255,1,0,0,0,0,0,0,0,248,255,107,0,0,229,255,127,0,0,0,0,0,0,
0,0,208,255,255,175,250,255,255,11,0,0,0,0,0,0,0,0,0,254,255,255,255,255,191,1,0,0,0,0,0,0,
0,0,0,144,255,255,255,255,11,0,0,0,0,0,0,0,0,0,0,0,164,255,255,91,0,0,0,0,0,0,0,0,
0,0,0,0,0,80,21,0,0,0,0,0,0,0,0,0,0,0,0,0,0,0,0,0,0,0,0,0,0,0,0,0,
0,0,0,0,0,0,0,0,0,0,0,0,0,0,0,0,0,0,0,0,0,0,0,0,0,0,0,0,0,0,0,0,
0,0,0,0,0,0,0,0,0,0,0,0,0,0,0,0,0,0,0,0,0,0,0,0,0,0,0,0,0,0,0,0,
0,0,0,0,0,0,0,0,0,0,0,0,0,0,0,0,0,0,0,0,0,0,0,0,0,0,0,0,0,0,0,0,
0,0,0,0,0,0,0,0,0,0,0,0,0,0,0,0,0,0,0,0,0,0,0,0,0,0,0,0,0,0,0,0,
0,0,0,0,0,0,0,0,0,0,0,0,0,0,0,0,0,0,0,0,0,0,0,0,0,0,0,0,0,0,0,0,
0,0,0,0,0,0,0,0,0,0,0,0,0,0,0,0,0,0,0,0,0,0,0,0,0,0,0,0,0,0,0,0,
0,0,0,0,0,0,0,0,0,0,0,0,0,0,0,0,0,0,0,0,0,0,0,0,0,0,0,0,0,0,0,0,
0,0,0,0,0,0,0,0,0,0,0,0,0,0,0,0,0,0,0,0,0,0,0,0,0,0,0,0,0,0,0,0,
0,0,0,0,0,0,0,0,0,0,0,0,0,0,0,0,0,0,0,0,0,0,0,0,0,0,0,0,0,0,0,0,
0,0,0,0,0,0,0,0,0,0,0,0,0,0,0,0,253,255,255,255,255,255,255,255,255,255,255,191,0,0,0,64,
255,255,255,255,255,255,255,255,255,255,255,255,2,0,0,192,255,255,255,255,255,255,255,255,255,255,255,255,7,0,0,192,
15,0,0,0,0,0,0,0,0,0,0,224,7,0,0,192,15,0,5,0,20,0,80,0,0,0,0,224,7,0,0,192,
15,64,47,0,189,0,244,2,0,0,0,224,7,0,0,192,15,128,47,0,190,0,248,2,0,0,0,224,7,0,0,192,
15,64,31,0,125,0,244,1,0,0,0,224,7,0,0,192,15,64,31,0,125,0,244,1,0,0,0,224,7,0,0,192,
15,128,47,0,190,0,248,2,0,0,0,224,7,0,0,192,15,64,47,0,189,0,244,2,0,0,0,224,7,0,0,192,
15,0,10,0,40,0,160,0,0,0,0,224,7,0,0,192,15,0,0,0,0,0,0,0,0,0,0,224,7,0,0,192,
15,0,0,0,0,0,0,0,0,0,0,224,7,0,0,192,15,0,0,0,0,0,0,0,0,0,0,224,7,0,0,192,
15,80,85,85,85,85,85,85,85,85,5,224,7,0,0,192,15,244,255,255,255,255,255,255,255,255,47,224,7,0,0,192,
15,244,255,255,255,255,255,255,255,255,47,224,7,0,0,192,15,160,170,170,170,170,170,170,170,170,10,224,7,0,0,192,
15,0,0,0,0,0,0,0,0,0,0,224,7,0,0,192,15,0,0,0,0,0,0,0,0,0,0,224,7,0,0,192,
15,0,0,0,0,0,0,0,0,0,0,224,7,0,0,192,15,0,0,0,0,0,0,0,0,0,0,224,7,0,0,192,
15,0,0,0,0,0,0,0,0,0,0,224,7,0,0,192,15,0,0,0,0,0,0,0,0,0,0,224,7,0,0,192,
15,0,0,0,0,0,0,0,0,0,0,224,7,0,0,192,15,0,0,0,0,0,0,0,0,0,0,224,7,0,0,192,
15,0,0,0,0,0,0,0,0,0,0,224,7,0,0,192,15,0,0,0,0,0,0,0,0,0,0,224,7,0,0,192,
15,0,0,0,0,0,0,0,0,0,0,224,7,0,0,192,15,0,0,0,0,0,0,0,0,0,0,224,7,0,0,192,
175,170,170,170,170,170,170,170,170,170,170,250,7,0,0,128,255,255,255,255,255,255,255,255,255,255,255,255,3,0,0,0,
254,255,255,255,255,255,255,255,255,255,255,191,1,0,0,0,84,85,85,85,85,85,85,85,85,85,85,21,0,0,0,0,
0,0,0,0,0,0,0,0,0,0,0,0,0,0,0,0,0,0,0,0,0,0,0,0,0,0,0,0,0,0,0,0,
0,0,0,0,0,0,0,0,0,0,0,0,0,0,0,0,0,0,0,0,0,0,0,0,0,0,0,0,0,0,0,0,
0,0,0,0,0,0,0,0,0,0,0,0,0,0,0,0,0,0,0,0,0,0,0,0,0,0,0,0,0,0,0,0,
0,0,0,0,0,0,0,0,0,0,0,0,0,0,0,0,0,0,0,0,0,0,0,0,0,0,0,0,0,0,0,0,
0,0,0,0,0,0,0,0,0,0,0,0,0,0,0,0,0,0,0,0,0,0,0,0,0,0,0,0,0,0,0,0,
0,0,0,0,0,0,0,0,0,0,0,0,0,0,0,0,0,0,0,0,0,0,0,0,0,0,0,0,0,0,0,0,
0,0,0,0,0,0,0,0,0,0,0,0,0,0,0,0,0,0,0,0,0,0,0,0,0,0,0,0,0,0,0,0,
0,0,0,0,0,0,0,0,0,0,0,0,0,0,0,0,0,0,0,0,0,0,0,0,0,0,0,0,0,0,0,0,
0,0,0,0,0,0,0,0,0,0,0,0,0,0,0,0,0,0,0,0,0,0,0,0,0,0,0,0,0,0,0,0,
0,0,0,0,0,0,0,0,0,0,0,0,0,0,0,0,0,0,0,0,0,0,0,0,0,0,0,0,0,0,0,0,
0,0,0,0,0,0,0,0,0,0,0,0,0,0,0,64,190,1,0,0,0,0,0,0,0,0,64,190,1,0,0,208,
255,11,0,0,0,0,0,0,0,0,208,255,11,0,0,244,255,31,0,0,0,0,0,0,0,0,244,255,31,0,0,248,
134,127,85,85,85,85,85,85,85,85,249,134,63,0,0,252,0,255,255,255,255,255,255,255,255,255,255,0,127,0,0,252,
0,254,255,255,255,255,255,255,255,255,255,0,126,0,0,248,66,191,170,170,170,170,170,170,170,170,254,66,63,0,0,244,
239,47,0,0,0,0,0,0,0,0,244,239,47,0,0,224,255,15,0,0,0,0,0,0,0,0,224,255,11,0,0,64,
255,47,0,0,0,0,0,0,0,0,244,255,2,0,0,0,148,63,0,0,0,0,0,0,0,0,248,22,0,0,0,0,
0,190,0,0,0,0,0,0,0,0,253,0,0,0,0,0,0,252,0,0,0,0,0,0,0,0,126,0,0,0,0,0,
0,248,2,0,0,0,0,0,0,64,63,0,0,0,0,0,0,240,7,0,0,0,0,0,0,128,31,0,0,0,0,0,
0,208,11,0,0,0,0,0,0,208,11,0,0,0,0,0,0,192,31,0,0,0,0,0,0,240,7,0,0,0,0,0,
0,64,63,0,0,0,0,0,0,248,2,0,0,0,0,0,0,0,126,0,0,0,0,0,0,252,0,0,0,0,0,0,
0,0,253,0,0,0,0,0,0,190,0,0,0,0,0,0,0,0,248,2,0,0,0,0,0,63,0,0,0,0,0,0,
0,0,240,3,0,0,0,0,128,47,0,0,0,0,0,0,0,0,224,11,0,0,0,0,208,15,0,0,0,0,0,0,
0,0,192,15,0,0,0,0,224,7,0,0,0,0,0,0,0,0,128,47,0,0,0,0,244,3,0,0,0,0,0,0,
0,0,0,127,0,0,0,0,252,1,0,0,0,0,0,0,0,0,0,189,0,0,0,0,189,0,0,0,0,0,0,0,
0,0,0,248,1,0,0,0,127,0,0,0,0,0,0,0,0,0,0,244,3,0,0,128,47,0,0,0,0,0,0,0,
0,0,0,224,7,0,0,192,15,0,0,0,0,0,0,0,0,0,0,208,15,0,0,224,11,0,0,0,0,0,0,0,
0,0,0,128,47,0,0,244,3,0,0,0,0,0,0,0,0,0,0,0,63,0,0,248,1,0,0,0,0,0,0,0,
0,0,0,0,189,0,0,253,0,0,0,0,0,0,0,0,0,0,0,0,252,1,0,127,0,0,0,0,0,0,0,0,
0,0,0,0,244,2,64,47,0,0,0,0,0,0,0,0,0,0,0,0,240,7,192,31,0,0,0,0,0,0,0,0,
0,0,0,0,208,15,224,11,0,0,0,0,0,0,0,0,0,0,0,0,128,47,244,3,0,0,0,0,0,0,0,0,
0,0,0,0,64,255,255,2,0,0,0,0,0,0,0,0,0,0,0,0,0,254,255,0,0,0,0,0,0,0,0,0,
0,0,0,0,64,255,255,1,0,0,0,0,0,0,0,0,0,0,0,0,128,111,248,3,0,0,0,0,0,0,0,0,
0,0,0,0,192,15,240,7,0,0,0,0,0,0,0,0,0,0,0,0,192,15,224,7,0,0,0,0,0,0,0,0,
0,0,0,0,128,47,244,3,0,0,0,0,0,0,0,0,0,0,0,0,64,255,254,2,0,0,0,0,0,0,0,0,
0,0,0,0,0,254,191,0,0,0,0,0,0,0,0,0,0,0,0,0,0,244,47,0,0,0,0,0,0,0,0,0,
0,0,0,0,0,64,1,0,0,0,0,0,0,0,0,0,0,0,0,0,0,0,0,0,0,0,0,0,0,0,0,0,
0,0,0,0,0,0,0,0,0,0,0,0,0,0,0,0,0,0,0,0,0,0,0,0,0,0,0,0,0,0,0,0,
0,0,0,0,0,0,0,0,0,0,0,0,0,0,0,0,0,0,0,0,0,0,0,0,0,0,0,0,0,0,0,0,
0,0,0,0,0,0,0,0,0,0,0,0,0,0,0,0,0,0,0,0,0,0,0,0,0,0,0,0,0,0,0,0,
0,0,0,0,0,0,0,0,0,0,0,0,0,0,0,0,0,0,0,0,0,0,0,0,0,0,0,0,0,0,0,0,
0,0,0,0,0,0,0,0,0,0,0,0,0,0,0,0,0,0,0,0,0,0,0,0,0,0,0,0,0,0,0,0,
0,0,0,0,0,0,0,0,0,0,0,0,0,0,0,0,0,0,0,0,0,0,0,0,0,0,0,0,0,0,0,0,
0,0,0,0,0,0,0,0,0,0,0,0,0,0,0,0,0,0,0,0,0,0,0,0,0,0,0,0,0,0,0,0,
0,0,0,0,0,0,0,0,0,0,0,0,0,0,0,0,0,0,0,0,0,0,0,0,0,0,0,0,0,0,0,0,
0,0,0,0,0,0,0,0,0,0,0,0,0,0,0,0,0,0,0,0,0,0,0,0,0,0,0,0,0,0,0,0,
0,0,0,0,0,0,0,0,0,0,0,0,0,0,0,0,0,0,0,0,0,0,0,0,0,0,0,0,0,0,0,0,
0,0,0,0,0,0,0,0,0,0,0,0,0,0,0,0,0,0,0,0,0,0,0,0,0,0,0,0,0,0,0,0,
0,0,0,0,0,0,0,0,0,0,0,0,0,0,0,208,255,255,255,255,255,255,255,255,255,255,255,255,11,0,0,244,
255,255,255,255,255,255,255,255,255,255,255,255,47,0,0,252,255,255,255,255,255,255,255,255,255,255,255,255,127,0,0,252,
0,0,0,0,0,0,0,0,0,0,0,0,126,0,0,252,0,0,0,0,0,0,0,0,0,0,0,0,126,0,0,252,
0,0,0,0,0,0,0,0,0,0,0,0,126,0,0,252,0,244,2,64,47,0,244,2,64,47,0,244,127,0,0,252,
0,253,11,208,191,0,253,11,208,191,0,253,127,0,0,252,0,31,31,240,241,1,31,31,240,241,1,31,127,0,0,252,
0,15,30,240,224,1,15,30,240,224,1,15,126,0,0,252,0,15,30,240,224,1,15,30,240,224,1,15,126,0,0,252,
0,15,30,240,224,1,15,30,240,224,1,15,126,0,0,252,0,15,30,240,224,1,15,30,240,224,1,15,126,0,0,252,
0,15,30,240,224,1,15,30,240,224,1,15,126,0,0,252,0,15,30,240,224,1,15,30,240,224,1,15,126,0,0,252,
0,15,30,240,224,1,15,30,240,224,1,15,126,0,0,252,0,15,30,240,224,1,15,30,240,224,1,15,126,0,0,252,
0,190,15,224,251,0,190,15,224,251,0,190,127,0,0,252,0,248,6,128,111,0,248,6,128,111,0,248,127,0,0,252,
0,80,0,0,5,0,80,0,0,5,0,80,126,0,0,252,0,0,0,0,0,0,0,0,0,0,0,0,126,0,0,252,
0,0,0,0,0,0,0,0,0,0,0,0,126,0,0,252,0,0,0,0,0,0,0,0,0,0,0,0,126,0,0,252,
170,170,170,170,170,170,170,170,170,170,170,170,127,0,0,248,255,255,255,255,255,255,255,255,255,255,255,255,63,0,0,224,
255,255,255,255,255,255,255,255,255,255,255,255,27,0,0,64,213,87,85,125,85,213,87,85,125,85,213,87,1,0,0,0,
128,7,0,120,0,128,7,0,120,0,128,7,0,0,0,0,128,7,0,120,0,128,7,0,120,0,128,7,0,0,0,0,
128,7,0,120,0,128,7,0,120,0,128,7,0,0,0,0,128,7,0,120,0,128,7,0,120,0,128,7,0,0,0,0,
128,7,0,120,0,128,7,0,120,0,128,7,0,0,0,0,128,7,0,120,0,128,7,0,120,0,128,7,0,0,0,0,
192,3,0,60,0,192,3,0,60,0,192,3,0,0,0,0,0,1,0,16,0,0,1,0,16,0,0,1,0,0,0,0,
0,0,0,0,0,0,0,0,0,0,0,0,0,0,0,0,0,0,0,0,0,0,0,0,0,0,0,0,0,0,0,0,
0,0,0,0,0,0,0,0,0,0,0,0,0,0,0,0,0,0,0,0,0,0,0,0,0,0,0,0,0,0,0,0,
0,0,0,0,0,0,0,0,0,0,0,0,0,0,0,0,0,0,0,0,0,0,0,0,0,0,0,0,0,0,0,0,
0,0,0,0,0,0,0,0,0,0,0,0,0,0,0,0,0,0,0,0,0,0,0,0,0,0,0,0,0,0,0,0,
0,0,0,0,0,0,0,0,0,0,0,0,0,0,0,0,0,0,0,0,0,0,0,0,0,0,0,0,0,0,0,0,
0,0,0,0,0,0,0,0,0,0,0,0,0,0,0,0,0,0,0,0,0,0,0,0,0,0,0,0,0,0};
#define ICON_OFFSET40 10302
FONT40
cat > renderer40.h <<'RENDER40'
#include <stdint.h>
#include <fcntl.h>
#include <sys/file.h>
#include <sys/stat.h>
#include <poll.h>
#include <time.h>
#include <dirent.h>
#include <errno.h>
#include <stdlib.h>
#include <sys/prctl.h>
#include "font40.h"
#define FB40 "/dev/fb0"
#define LOCK40 "/tmp/utr40-display.lock"
#define STOP40 "/tmp/utr40-display.stop"
#define N40 64800
static uint16_t pixels40[135*240];
static uint16_t rgb40(unsigned r,unsigned g,unsigned b){return ((r>>3)<<11)|((g>>2)<<5)|(b>>3);}
static void rect40(int x,int y,int w,int h,uint16_t c){for(int j=y;j<y+h&&j<240;j++)for(int i=x;i<x+w&&i<135;i++)if(i>=0&&j>=0)pixels40[j*135+i]=c;}
static void blend40(int x,int y,uint16_t c,unsigned a){if(x<0||x>=135||y<0||y>=240||!a)return;uint16_t *p=&pixels40[y*135+x],v=*p;if(a==3){*p=c;return;}unsigned r=(((c>>11)*a+(v>>11)*(3-a)+1)/3),g=((((c>>5)&63)*a+((v>>5)&63)*(3-a)+1)/3),b=(((c&31)*a+(v&31)*(3-a)+1)/3);*p=(r<<11)|(g<<5)|b;}
static unsigned glyphidx40(unsigned ch){return ch>=32&&ch<=126?ch-32:'?'-32;}
static int fontidx40(int scale){return scale<=1?0:scale==2?1:2;}
static int width40(const char*s,int fi){int n=0;for(;*s;s++)n+=glyph40[fi][glyphidx40((unsigned char)*s)].advance;return n;}
static void text40(int x,int y,const char*s,int scale,uint16_t c){int fi=fontidx40(scale),base=y+(fi==0?10:fi==1?16:24);for(;*s&&x<135;s++){const struct glyph40*g=&glyph40[fi][glyphidx40((unsigned char)*s)];for(int j=0;j<g->h;j++)for(int i=0;i<g->w;i++){unsigned n=j*g->w+i,a=(atlas40[g->off+n/4]>>(2*(n%4)))&3;blend40(x+g->left+i,base+g->top+j,c,a);}x+=g->advance;}}
static void center40(int y,const char*s,int scale,uint16_t c){while(scale>1&&width40(s,fontidx40(scale))>129)scale--;int x=(135-width40(s,fontidx40(scale)))/2;text40(x<3?3:x,y,s,scale,c);}
static int frame40(int fd,void*p,int wr){if(lseek(fd,0,SEEK_SET)<0)return -1;size_t n=0;while(n<N40){ssize_t r=wr?write(fd,(char*)p+n,N40-n):read(fd,(char*)p+n,N40-n);if(r<0&&errno==EINTR)continue;if(r<=0)return -1;n+=(size_t)r;}return 0;}
static int geometry40(void){char b[64];FILE*f=fopen("/sys/class/graphics/fb0/virtual_size","r");if(!f)return 0;int ok=fgets(b,sizeof b,f)&&!strncmp(b,"135,240",7);fclose(f);f=fopen("/sys/class/graphics/fb0/bits_per_pixel","r");if(!f)return 0;ok=ok&&fgets(b,sizeof b,f)&&atoi(b)==16;fclose(f);f=fopen("/sys/class/graphics/fb0/stride","r");if(!f)return 0;ok=ok&&fgets(b,sizeof b,f)&&atoi(b)==270;fclose(f);return ok;}
struct proc40{pid_t pid;unsigned long long start;};
static unsigned long long identity40(pid_t pid,const char*name){char p[64],b[1024],comm[64];snprintf(p,sizeof p,"/proc/%d/stat",pid);FILE*f=fopen(p,"r");if(!f)return 0;int ok=fgets(b,sizeof b,f)!=NULL;fclose(f);if(!ok)return 0;char *a=strchr(b,'('),*z=strrchr(b,')');if(!a||!z||z<=a||z-a>63)return 0;memcpy(comm,a+1,z-a-1);comm[z-a-1]=0;if(strcmp(comm,name))return 0;char *save=NULL,*t=strtok_r(z+2," ",&save);for(int i=3;i<22&&t;i++)t=strtok_r(NULL," ",&save);return t?strtoull(t,NULL,10):0;}
static struct proc40 find40(const char*name){struct proc40 p={0,0};DIR*d=opendir("/proc");if(!d)return p;struct dirent*e;while((e=readdir(d))){char *end;long v=strtol(e->d_name,&end,10);if(*end||v<2)continue;unsigned long long s=identity40(v,name);if(s){if(p.pid){p.pid=0;p.start=0;break;}p.pid=v;p.start=s;}}closedir(d);return p;}
static int same40(struct proc40 p,const char*n){return p.pid>1&&p.start&&identity40(p.pid,n)==p.start;}
static int sig40(struct proc40 p,const char*n,int sig){return same40(p,n)?kill(p.pid,sig):-1;}static int own40(struct proc40 p,struct proc40 q){char tmp[]="/tmp/utr40-owned.XXXXXX";int f=mkstemp(tmp);if(f<0)return -1;char b[96];int n=snprintf(b,sizeof b,"lcm-display %d %llu\nulcmd %d %llu\n",(int)p.pid,p.start,(int)q.pid,q.start);if(n<0||n>=(int)sizeof b||write(f,b,(size_t)n)!=n){close(f);unlink(tmp);return -1;}if(close(f)||rename(tmp,"/tmp/utr40-owned")){unlink(tmp);return -1;}return 0;}
static void wan40(char *dev){strcpy(dev,"unknown");FILE*f=fopen("/proc/net/route","r");if(!f)return;char b[256],i[16];unsigned dest,flags;while(fgets(b,sizeof b,f)){unsigned gateway;if(sscanf(b,"%15s %x %x %x",i,&dest,&gateway,&flags)==4&&dest==0&&(flags&1)){snprintf(dev,16,"%s",i);break;}}fclose(f);}
static unsigned long long counter40(const char*dev,const char*which){char p[128];unsigned long long n=0;snprintf(p,sizeof p,"/sys/class/net/%s/statistics/%s_bytes",dev,which);FILE*f=fopen(p,"r");if(f){if(fscanf(f,"%llu",&n)!=1)n=0;fclose(f);}return n;}
static int mem40(void){FILE*f=fopen("/proc/meminfo","r");if(!f)return -1;char b[128];long total=0,avail=-1;while(fgets(b,sizeof b,f)){long n;if(sscanf(b,"MemTotal: %ld",&n)==1)total=n;if(sscanf(b,"MemAvailable: %ld",&n)==1)avail=n;}fclose(f);return total>0&&avail>=0&&avail<=total?(int)(100*(total-avail)/total):-1;}
static void icon40(int id,uint16_t c){if(id<1||id>8)return;unsigned off=ICON_OFFSET40+(id-1)*1024;for(int y=0;y<64;y++)for(int x=0;x<64;x++){unsigned n=y*64+x;blend40(35+x,32+y,c,(atlas40[off+n/4]>>(2*(n%4)))&3);}}
static int cfg60(const char *key,char *out,size_t cap){FILE*f=fopen("/tmp/system.cfg","r");if(!f)return 0;char line[512];size_t k=strlen(key);int ok=0;while(fgets(line,sizeof line,f)){if(!strncmp(line,key,k)&&line[k]=='='){size_t j=0;for(char *v=line+k+1;*v&&*v!='\n'&&*v!='\r'&&j+1<cap;v++){unsigned char c=*v;out[j++]=c>=32&&c<=126?c:'?';}out[j]=0;ok=j>0;break;} }fclose(f);return ok;}
static void draw40(int mode,int tick,const char*dev,double rx,double tx,int gradient,uint16_t bg,int continuous){uint16_t blue=rgb40(56,189,248),green=rgb40(74,222,128),purple=rgb40(177,154,255),white=rgb40(239,246,255),muted=rgb40(151,172,194),amber=rgb40(250,190,80);char b[64];if(gradient){for(int y=0;y<240;y++)rect40(0,y,135,1,rgb40(8+(240-y)/24,17+(240-y)/14,31+(240-y)/9));}else{rect40(0,0,135,240,bg); /* Preserve readable text on light solid colors with dark backing panels. */ if(((bg>>11)*299+((bg>>5)&63)*293+(bg&31)*114)>14000){rect40(4,8,127,224,rgb40(8,17,31));}}rect40(0,0,135,3,blue);center40(14,"UTR ENHANCED",1,blue);rect40(10,31,115,1,muted);if(mode==9)mode=1+(tick/6)%3;
icon40(mode,mode==4?purple:mode==3||mode==8?green:blue);
if(mode==1||mode==7){center40(97,mode==1?"NETWORK":"ROUTE STATUS",1,blue);const char *label=!strcmp(dev,"ath5")?"5 GHz Wi-Fi":!strcmp(dev,"ath4")?"2.4 GHz Wi-Fi":!strcmp(dev,"eth0")?"Ethernet":!strcmp(dev,"usb0")?"USB uplink":dev;center40(112,label,2,white);center40(144,"Default route",1,muted);center40(160,strcmp(dev,"unknown")?"Available":"Unknown",2,strcmp(dev,"unknown")?green:amber);}
else if(mode==2){center40(94,"DOWNLOAD Mbps",1,muted);snprintf(b,sizeof b,"%.1f",rx);center40(108,b,3,blue);center40(144,"UPLOAD Mbps",1,muted);snprintf(b,sizeof b,"%.1f",tx);center40(158,b,3,purple);}
else if(mode==4){center40(97,"TELEPORT",1,purple);static time_t sampled=0;static int state=0;time_t now=time(NULL);if(!sampled||now<sampled||now-sampled>=4){sampled=now;state=0;FILE *q=popen("timeout 2 /usr/bin/teleport-client-cli status 2>/dev/null | jq -r 'if .success != true then 0 elif .connected == true then 1 elif .connecting == true then 2 else 3 end' 2>/dev/null","r");if(q){int n=0;if(fscanf(q,"%d",&n)==1&&n>=0&&n<=3)state=n;pclose(q);}}center40(118,state==1?"Connected":state==2?"Connecting":state==3?"Disconnected":"Unavailable",2,state==1?green:amber);char st[32],name[80];if(cfg60("teleport.status",st,sizeof st)&&!strcmp(st,"enabled")&&cfg60("teleport.site",name,sizeof name))center40(151,name,2,white);else center40(151,"Not configured",1,muted);center40(181,"Native status",1,muted);}
else if(mode==5){time_t now=time(NULL);struct tm *tm=localtime(&now);if(tm){strftime(b,sizeof b,"%H:%M",tm);center40(110,b,3,white);strftime(b,sizeof b,"%Y-%m-%d",tm);center40(153,b,1,muted);}center40(180,"Router local time",1,muted);}
else if(mode==6){center40(102,"UTR",4,blue);center40(145,"ENHANCED",2,white);center40(180,"DISPLAY STUDIO",1,purple);}
else{int m=mem40();center40(94,"MEMORY USED",1,muted);if(m<0)strcpy(b,"N/A");else snprintf(b,sizeof b,"%d%%",m);center40(109,b,3,white);rect40(12,139,111,7,muted);if(m>=0)rect40(12,139,111*m/100,7,green);double up=0;FILE*f=fopen("/proc/uptime","r");if(f){if(fscanf(f,"%lf",&up)!=1)up=0;fclose(f);}center40(159,"UPTIME",1,muted);snprintf(b,sizeof b,"%luh %02lum",(unsigned long)up/3600,((unsigned long)up/60)%60);center40(177,b,2,white);}
rect40(10,209,115,1,muted);if(continuous)snprintf(b,sizeof b,"UTR Enhanced");else snprintf(b,sizeof b,"Preview %ds",120-tick);center40(220,b,1,continuous?muted:amber);}
struct playlist40 {int count; int id[8]; int seconds[8]; int gradient; uint16_t bg;};
static int parse40(const char *body,size_t len,struct playlist40 *p){
 memset(p,0,sizeof *p); unsigned used=0; size_t i=0;
 if(len>=2&&body[0]=='B'&&body[1]==':'){if(len>=4&&body[2]=='G'&&body[3]=='\n'){p->gradient=1;i=4;}else{if(len<9||body[8]!='\n')return 0;unsigned color=0;for(i=2;i<8;i++){unsigned char c=body[i];int v=c>='0'&&c<='9'?c-'0':c>='a'&&c<='f'?c-'a'+10:c>='A'&&c<='F'?c-'A'+10:-1;if(v<0)return 0;color=(color<<4)|v;}p->bg=rgb40(color>>16,(color>>8)&255,color&255);i=9;}}
 while(i<len){if(p->count==8||body[i]<'1'||body[i]>'8')return 0;int id=body[i++]-'0';if(i>=len||body[i++]!=':')return 0;int sec=0,digits=0;while(i<len&&body[i]>='0'&&body[i]<='9'){if(++digits>2)return 0;sec=sec*10+body[i++]-'0';}if(sec<3||sec>60||i>=len||body[i++]!='\n'||(used&(1u<<id)))return 0;used|=1u<<id;p->id[p->count]=id;p->seconds[p->count++]=sec;}return p->count>0;
}
static int selected40(const struct playlist40 *p,int t){int total=0;for(int i=0;i<p->count;i++)total+=p->seconds[i];t%=total;for(int i=0;i<p->count;i++){if(t<p->seconds[i])return p->id[i];t-=p->seconds[i];}return p->id[0];}
static int launch40(int mode,const struct playlist40 *playlist){int continuous=mode==10;if(continuous)mode=9;if(mode==0){int fd=open(STOP40,O_WRONLY|O_CREAT|O_NOFOLLOW,0600);if(fd<0)return 0;close(fd);return 1;}if(!geometry40())return 0;int lock=open(LOCK40,O_RDWR|O_CREAT|O_NOFOLLOW,0600);if(lock<0)return 0;if(flock(lock,LOCK_EX|LOCK_NB)){close(lock);return 0;}int fb=open(FB40,O_RDWR);static uint16_t original[135*240];struct proc40 p=find40("lcm-display"),q=find40("ulcmd");if(fb<0||!p.pid||!q.pid||frame40(fb,original,0)){if(fb>=0)close(fb);close(lock);return 0;}unlink(STOP40);pid_t child=fork();if(child<0){close(fb);close(lock);return 0;}if(child){close(fb);close(lock);return 1;}setsid();prctl(PR_SET_NAME,"utr40-render",0,0,0);for(int i=0;i<1024;i++)if(i!=fb&&i!=lock)close(i);int pipes[2];if(pipe(pipes))_exit(1);pid_t worker=getpid();pid_t guard=fork();if(guard<0)_exit(1);if(!guard){prctl(PR_SET_NAME,"utr40-guard",0,0,0);close(pipes[1]);struct pollfd pf={.fd=pipes[0],.events=POLLIN|POLLHUP};int rc;char beat;for(;;){do{rc=poll(&pf,1,10000);}while(rc<0&&errno==EINTR);if(rc<=0){kill(worker,SIGKILL);usleep(100000);break;}if(read(pipes[0],&beat,1)!=1)break;}if(same40(p,"lcm-display")&&same40(q,"ulcmd"))frame40(fb,original,1);sig40(q,"ulcmd",SIGCONT);sig40(p,"lcm-display",SIGCONT);unlink("/tmp/utr40-owned");if(!access(STOP40,F_OK))unlink("/tmp/utr94-continuous");unlink(STOP40);close(fb);close(lock);_exit(0);}close(pipes[0]);if(continuous){int m=open("/tmp/utr94-continuous",O_WRONLY|O_CREAT|O_NOFOLLOW,0600);if(m>=0)close(m);}fcntl(fb,F_SETFD,FD_CLOEXEC);fcntl(lock,F_SETFD,FD_CLOEXEC);fcntl(pipes[1],F_SETFD,FD_CLOEXEC);if(own40(p,q)||sig40(p,"lcm-display",SIGSTOP)||sig40(q,"ulcmd",SIGSTOP))_exit(1);char dev[16],prev[16]="";unsigned long long rx0=0,tx0=0;struct timespec old={0},now;for(int t=0;continuous||t<120;t=(t+1)%86400){if(access(STOP40,F_OK)==0||!same40(p,"lcm-display")||!same40(q,"ulcmd"))break;wan40(dev);unsigned long long rx=counter40(dev,"rx"),tx=counter40(dev,"tx");clock_gettime(CLOCK_MONOTONIC,&now);double dt=(now.tv_sec-old.tv_sec)+(now.tv_nsec-old.tv_nsec)/1e9;int valid=t&&dt>0&&!strcmp(dev,prev)&&rx>=rx0&&tx>=tx0;draw40(playlist?selected40(playlist,t):mode,t,dev,valid?(rx-rx0)*8.0/dt/1e6:0,valid?(tx-tx0)*8.0/dt/1e6:0,playlist?playlist->gradient:0,playlist?playlist->bg:0,continuous);if(frame40(fb,pixels40,1))break;if(write(pipes[1],"x",1)!=1)break;rx0=rx;tx0=tx;old=now;strcpy(prev,dev);sleep(1);}close(pipes[1]);waitpid(guard,NULL,0);unlink("/tmp/utr40-owned");sig40(q,"ulcmd",SIGCONT);sig40(p,"lcm-display",SIGCONT); _exit(0);}
static int active40(void){int f=open(LOCK40,O_RDWR|O_CREAT|O_NOFOLLOW,0600);if(f<0)return 0;int active=flock(f,LOCK_EX|LOCK_NB)!=0;close(f);return active;}
static void boot94(int server){
 const char *base="/etc/persistent/utr-enhanced/v05/lcdboot94";
 if(access(base,F_OK))return;
 int once=open("/tmp/utr94-boot-once",O_WRONLY|O_CREAT|O_EXCL|O_NOFOLLOW,0600);
 if(once<0)return;
 close(once);
 pid_t child=fork();if(child!=0)return;
 close(server);prctl(PR_SET_NAME,"utr94-boot",0,0,0);
 for(int i=0;i<20;i++)sleep(1);
 for(int i=0;i<45;i++){
  if(access(base,F_OK)||!access(STOP40,F_OK)||active40())_exit(0);
  struct proc40 p=find40("lcm-display"),q=find40("ulcmd");
  if(p.pid&&q.pid&&geometry40()){
   char data[128];int fd=open("/etc/persistent/utr-enhanced/v05/playlist79",O_RDONLY|O_NOFOLLOW);
   if(fd<0)_exit(0);
   ssize_t n=read(fd,data,sizeof data);close(fd);
   struct playlist40 pl;if(n>0&&n<(ssize_t)sizeof data&&parse40(data,(size_t)n,&pl))launch40(10,&pl);
   _exit(0);
  }
  sleep(2);
 }
 _exit(0);
}

RENDER40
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
#include "renderer40.h"
#include "loop90.h"
static void out(int fd,const char *p,size_t n){while(n){ssize_t r=send(fd,p,n,MSG_NOSIGNAL);if(r<=0)return;p+=r;n-=r;}}
static void txt(int fd,const char*s){out(fd,s,strlen(s));}
static void header(int fd,int ok,const char*type){char b[512];snprintf(b,sizeof b,"HTTP/1.1 %s\r\nContent-Type: %s\r\nCache-Control: no-store\r\nX-Content-Type-Options: nosniff\r\nX-Frame-Options: DENY\r\nConnection: close\r\n\r\n",ok?"200 OK":"400 Bad Request",type);txt(fd,b);}
static const char doc90[]="HTTP/1.1 200 OK\r\nContent-Type: text/html; charset=utf-8\r\nCache-Control: no-store\r\nX-Content-Type-Options: nosniff\r\nX-Frame-Options: DENY\r\nContent-Security-Policy: default-src 'none'; script-src 'sha256-2EKbyjOUNKMmUl74t5WChz9shVKk+SOKGeYypdBwRpc='; style-src 'sha256-DfkcXP7ehzlfTMnap3p4H3Lye7aMkudKIYmGsNcd5ns=' 'unsafe-hashes' 'sha256-K79NOJvpQMmr4f/NRySultG4Pjl1HTF/R5BFl5sQ+nU=' 'sha256-SRGY3beBgR2g+ZkDQ4nEk5lCM9RUz5Kw+Exbo3riqRE=' 'sha256-aqNNdDLnnrDOnTNdkJpYlAxKVJtLt9CtFLklmInuUAE=' 'sha256-PW12ViQ5OZmv/W5qcYIR6ID+hJZ48RDzoKhwPOOHetk='; connect-src 'self'; base-uri 'none'; form-action 'none'; frame-ancestors 'none'\r\nConnection: close\r\n\r\n";
static int command(int fd,const char*cmd){FILE*f=popen(cmd,"r");if(!f)return 1;char b[1024];size_t n;while((n=fread(b,1,sizeof b,f)))out(fd,b,n);return pclose(f);}
static void serve(int fd){char req[4096]={0};int n=0;while(n<(int)sizeof(req)-1&&!strstr(req,"\r\n\r\n")){int r=recv(fd,req+n,sizeof(req)-1-n,0);if(r<=0)return;n+=r;req[n]=0;}if(!strstr(req,"\r\n\r\n"))return;
if(!loop90_ok(req)){txt(fd,"HTTP/1.1 401 Unauthorized\r\nCache-Control: no-store\r\nContent-Length: 0\r\nConnection: close\r\n\r\n");return;}
if(!strncmp(req,"GET / HTTP/",11)){txt(fd,doc90);txt(fd,page);return;}
if(!strncmp(req,"GET /screen40 HTTP/",19)){int f=open(FB40,O_RDONLY);if(f<0||!geometry40()||frame40(f,pixels40,0)){if(f>=0)close(f);header(fd,0,"text/plain");return;}close(f);char h[256];snprintf(h,sizeof h,"HTTP/1.1 200 OK\r\nContent-Type: application/octet-stream\r\nContent-Length: 64800\r\nCache-Control: no-store\r\nX-Content-Type-Options: nosniff\r\nX-UTR-Display: %s\r\nConnection: close\r\n\r\n",active40()?"custom":"stock");txt(fd,h);out(fd,(char*)pixels40,N40);return;}
if(!strncmp(req,"GET /lcm40 HTTP/",16)){header(fd,1,"application/json");command(fd,"/bin/sh /usr/etc/utr_api.sh get-lcm-config 2>/dev/null");return;}
if(!strncmp(req,"POST /action/screen40-",22)&&strstr(req,"\r\nX-UTR-Action: 1\r\n")){const char *m[]={"stock","status","traffic","system","cycle"};for(int i=0;i<5;i++){size_t n=strlen(m[i]);if(!strncmp(req+22,m[i],n)&&!strncmp(req+22+n," HTTP/",6)){int ok=launch40(i==4?9:i,NULL);header(fd,ok,"text/plain");txt(fd,ok?(i?"120-second preview requested; watch physical screen":"Stock restore requested"):"Display unavailable or preview already active");return;}}header(fd,0,"text/plain");return;}
if(!strncmp(req,"GET /status HTTP/",17)){header(fd,1,"text/plain; charset=utf-8");command(fd,"/etc/persistent/utr-enhanced/v05/status.sh");return;}
if((!strncmp(req,"POST /action/playlist40 HTTP/",strlen("POST /action/playlist40 HTTP/"))||!strncmp(req,"POST /action/connect20 HTTP/",strlen("POST /action/connect20 HTTP/"))||!strncmp(req,"POST /action/display30 HTTP/",strlen("POST /action/display30 HTTP/"))||!strncmp(req,"POST /action/profile30 HTTP/",strlen("POST /action/profile30 HTTP/"))||!strncmp(req,"POST /action/bench30 HTTP/",strlen("POST /action/bench30 HTTP/"))||!strncmp(req,"POST /action/device30 HTTP/",strlen("POST /action/device30 HTTP/")))&&strstr(req,"\r\nX-UTR-Action: 1\r\n")){
char *body=strstr(req,"\r\n\r\n")+4;char *cl=strstr(req,"\r\nContent-Length: ");if(!cl||cl>=body){header(fd,0,"text/plain");return;}char *end;long len=strtol(cl+18,&end,10);if(len<2||len>256||strncmp(end,"\r\n",2)){header(fd,0,"text/plain");return;}while(n-(body-req)<len){int r=recv(fd,req+n,sizeof(req)-1-n,0);if(r<=0)return;n+=r;}if(!strncmp(req,"POST /action/playlist40 HTTP/",strlen("POST /action/playlist40 HTTP/"))){int apply=len>2&&body[0]=='A'&&body[1]=='\n';const char *data=body+(apply?2:0);size_t size=(size_t)len-(apply?2:0);struct playlist40 p;int ok=parse40(data,size,&p);if(ok&&apply){if(active40())ok=0;else {char path[]="/etc/persistent/utr-enhanced/v05/.playlist79.XXXXXX";int f=mkstemp(path);if(f<0)ok=0;else{int saved=write(f,data,size)==(ssize_t)size;close(f);if(!saved||rename(path,"/etc/persistent/utr-enhanced/v05/playlist79"))ok=0;unlink(path);}}}if(ok)ok=launch40(apply?10:9,&p);header(fd,ok,"text/plain");txt(fd,ok?(apply?"Custom mode requested; save settings to flash to retain playlist":"120-second playlist preview requested"):"Invalid playlist or display busy; select stock first");return;}
const char *cmd="/etc/persistent/utr-enhanced/v05/connect20.sh >/dev/null 2>&1";
if(!strncmp(req,"POST /action/display30 HTTP/",strlen("POST /action/display30 HTTP/"))){if(active40()){header(fd,0,"text/plain");txt(fd,"Restore stock display first\n");return;}cmd="/etc/persistent/utr-enhanced/v05/display30.sh >/dev/null 2>&1";}
else if(!strncmp(req,"POST /action/profile30 HTTP/",strlen("POST /action/profile30 HTTP/")))cmd="/etc/persistent/utr-enhanced/v05/tools30.sh profile >/dev/null 2>&1";
else if(!strncmp(req,"POST /action/bench30 HTTP/",strlen("POST /action/bench30 HTTP/")))cmd="/etc/persistent/utr-enhanced/v05/tools30.sh benchmark >/dev/null 2>&1";
else if(!strncmp(req,"POST /action/device30 HTTP/",strlen("POST /action/device30 HTTP/")))cmd="/etc/persistent/utr-enhanced/v05/tools30.sh device >/dev/null 2>&1";
FILE *p=popen(cmd,"w");if(!p){header(fd,0,"text/plain");return;}fwrite(body,1,(size_t)len,p);int rc=pclose(p);header(fd,rc==0,"text/plain");txt(fd,rc==0?"Native operation accepted; check live status\n":"Invalid or unavailable request\n");return;}
if(!strncmp(req,"POST /action/",13)&&strstr(req,"\r\nX-UTR-Action: 1\r\n")){const char *actions[]={"hide24-0","hide24-1","hide5-0","hide5-1","gro0-0","gro0-1","gro1-0","gro1-1","vpn-retry","vpn-disconnect","save","scan-cache","vpn-kill-on","vpn-kill-off","recovery-on","recovery-off","reconnect20","active-scan20","portal-on20","portal-off20","reboot20","queue30-1000","queue30-2048","queue30-4096","power30-disabled","power30-auto","power30-forced",0};for(int i=0;actions[i];i++){size_t l=strlen(actions[i]);if(!strncmp(req+13,actions[i],l)&&!strncmp(req+13+l," HTTP/",6)){char cmd[256];snprintf(cmd,sizeof cmd,"/etc/persistent/utr-enhanced/v05/action.sh %s >/tmp/utr-action-result 2>&1",actions[i]);int rc=system(cmd);header(fd,rc==0,"text/plain; charset=utf-8");command(fd,"cat /tmp/utr-action-result");return;}}}header(fd,0,"text/plain");txt(fd,"Unsupported request\n");}
int main(int argc,char**argv){signal(SIGPIPE,SIG_IGN);if(argc>1&&!strcmp(argv[1],"--lcd-continue")){char data[128];int fd=open("/etc/persistent/utr-enhanced/v05/playlist79",O_RDONLY|O_NOFOLLOW);if(fd<0)return 1;ssize_t n=read(fd,data,sizeof data);close(fd);struct playlist40 pl;if(n<=0||n>=(ssize_t)sizeof data||!parse40(data,(size_t)n,&pl))return 1;return launch40(10,&pl)?0:1;}int s=socket(AF_INET,SOCK_STREAM,0),one=1;if(s<0)return 1;setsockopt(s,SOL_SOCKET,SO_REUSEADDR,&one,sizeof one);struct sockaddr_in a={.sin_family=AF_INET,.sin_port=htons(8080),.sin_addr.s_addr=htonl(INADDR_LOOPBACK)};if(bind(s,(void*)&a,sizeof a)||listen(s,8))return 2;boot94(s);while(1){while(waitpid(-1,NULL,WNOHANG)>0){} int f=accept(s,0,0);if(f<0)continue;struct timeval t={5,0};setsockopt(f,SOL_SOCKET,SO_RCVTIMEO,&t,sizeof t);setsockopt(f,SOL_SOCKET,SO_SNDTIMEO,&t,sizeof t);serve(f);close(f);}}
C
CC=arm-linux-gnueabihf-gcc
python3 - <<'PY'
from pathlib import Path
import json
Path('page.h').write_text('static const char page[] =\n'+'\n'.join(json.dumps(x,ensure_ascii=True).replace('?',r'\?') for x in Path('index.html').read_text().splitlines(keepends=True))+';\n')
PY
cp "$ROOT/loop90.h" .
$CC -Wall -Wextra -Werror=trigraphs -static -Os -ffunction-sections -fdata-sections -Wl,--gc-sections -s -mcpu=cortex-a7 -o utr-web backend.c
gzip -n -9 -c utr-web > utr-web.gz
if python3 -c 'import zopfli.gzip' >/dev/null 2>&1; then
    echo 'Optimizing compressed backend (Zopfli)...'
    python3 - <<'PYZIP'
from pathlib import Path
import gzip,zopfli.gzip
raw=Path('utr-web').read_bytes(); p=Path('utr-web.gz'); old=p.stat().st_size
candidate=zopfli.gzip.compress(raw,numiterations=5)
assert gzip.decompress(candidate)==raw
if len(candidate)<old:
    p.write_bytes(candidate)
    print(f'Compressed backend: {old} -> {len(candidate)} bytes')
PYZIP
fi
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
if pidof utr40-render utr40-guard >/dev/null 2>&1; then exit 1; fi
reply=$(/bin/sh /usr/etc/utr_api.sh set-lcm-config --brightness "$brightness" --screen-timeout "$screen" --theme "$theme" --motion-sensitivity "$motion" --night-mode-begins "$begins" --night-mode-ends "$ends" --raise-to-wakeup "$wake" --timezone "$zone")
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
  IFS= read -r type; IFS= read -r id
  case "$type" in wireguard|openvpn|teleport) ;; *) exit 1;; esac
  case "$id" in ''|*[!0-9]*) exit 1;; esac
  [ ${#id} -le 10 ] || exit 1
  arr="${type}_profiles"; [ "$type" != teleport ] || arr=teleport_invited_profiles
  file=/etc/persistent/vpn_profiles/profiles.json
  [ -f "$file" ] || exit 1
  op=connect
  if IFS= read -r op; then case "$op" in rename|delete) ;; *) exit 1;; esac; else op=connect; fi
  name=''
  if [ "$op" = rename ]; then IFS= read -r name; printf '%s\n' "$name" | grep -Eq '^[A-Za-z0-9][A-Za-z0-9 ._-]{0,63}$' || exit 1; fi
  end_input
  if [ "$op" = connect ]; then
    jq -e --arg a "$arr" --arg i "$id" 'any(.[$a][]; .id==$i)' "$file" >/dev/null || exit 1
    /bin/sh /usr/etc/saved_vpns.sh --connect "$type" "$id" | jq -e '.status=="success"' >/dev/null
  else
    # Same advisory lock as native writers. Never edit selected or active profiles.
    (
      flock -x 9
      case "$type" in teleport) key=teleport.site;; *) key="$type.profile_name";; esac
      chosen=$(awk -F= -v k="$key" '$1==k {sub(/^[^=]*=/, ""); print; exit}' /tmp/system.cfg)
      jq -e --arg a "$arr" --arg i "$id" --arg c "$chosen" '([.[$a][]|select(.id==$i)]|length)==1 and any(.[$a][]; .id==$i and (.active!=true) and (.selected!=true) and .name!=$c)' "$file" >/dev/null || exit 1
      tmp=$(mktemp /etc/persistent/vpn_profiles/.utr-edit.XXXXXX)
      trap 'rm -f "$tmp"' EXIT
      if [ "$op" = rename ]; then
        b64=$(printf %s "$name" | base64 | tr -d '\n')
        jq --arg a "$arr" --arg i "$id" --arg n "$name" --arg b "$b64" '.[$a] |= map(if .id==$i then .name=$n | .name_base64=$b else . end)' "$file" > "$tmp"
      else
        jq --arg a "$arr" --arg i "$id" '.[$a] |= map(select(.id!=$i))' "$file" > "$tmp"
      fi
      chmod 600 "$tmp"; mv "$tmp" "$file"
    ) 9>/var/run/vpn_list.lock
  fi;;
 device)
  IFS= read -r name
  if [ "$name" = alias ]; then
    IFS= read -r mac; IFS= read -r label; end_input
    printf '%s\n' "$mac" | grep -Eq '^([0-9a-f]{2}:){5}[0-9a-f]{2}$' || exit 1
    if [ "$label" != - ]; then printf '%s\n' "$label" | grep -Eq '^[A-Za-z0-9][A-Za-z0-9 ._-]{0,39}$' || exit 1; fi
    B=/etc/persistent/utr-enhanced/v05
    (
      flock -x 9
      tmp=$(mktemp "$B/.alias80.XXXXXX"); trap 'rm -f "$tmp"' EXIT
      if [ -f "$B/aliases80" ]; then awk -F '\t' -v m="$mac" '$1!=m' "$B/aliases80" > "$tmp"; fi
      if [ "$label" != - ]; then [ "$(wc -l < "$tmp")" -lt 32 ] || exit 1; printf '%s\t%s\n' "$mac" "$label" >> "$tmp"; fi
      chmod 600 "$tmp"; mv "$tmp" "$B/aliases80"
    ) 9>/tmp/utr80-alias.lock
    exit 0
  fi
  if [ "$name" = lcdboot94 ]; then
    IFS= read -r enabled; end_input
    B=/etc/persistent/utr-enhanced/v05
    case "$enabled" in
      1) [ -s "$B/playlist79" ] || exit 1; touch /tmp/utr94-boot-once; : > "$B/lcdboot94";;
      0) rm -f "$B/lcdboot94";;
      *) exit 1;;
    esac
    exit 0
  fi
  if [ "$name" = password ]; then
    IFS= read -r password; end_input
    printf '%s\n' "$password" | grep -Eq '^[A-Za-z0-9._-]{24,64}$' || exit 1
    B=/etc/persistent/utr-enhanced/v05
    tmp=$(mktemp "$B/.auth79.XXXXXX")
    trap 'rm -f "$tmp"' EXIT
    printf 'admin:%s' "$password" | base64 | tr -d '\n' > "$tmp"
    chmod 600 "$tmp"
    [ "$(wc -c < "$tmp")" -ge 40 ] && [ "$(wc -c < "$tmp")" -le 100 ] || exit 1
    mv "$tmp" "$B/auth-token"
    exit 0
  fi
  end_input
  printf '%s\n' "$name" | grep -Eq '^[A-Za-z0-9_. -]{1,16}$' || exit 1
  reply=$(timeout 15 /usr/etc/utr_api.sh set-device-name "$name")
  printf '%s\n' "$reply" | grep -Eq '"status"[[:space:]]*:[[:space:]]*"success"';;
 benchmark)
  IFS= read -r host
  if [ "$host" = diagnostic ]; then
    IFS= read -r pinghost; IFS= read -r dnshost; end_input
    for h in "$pinghost" "$dnshost"; do printf '%s\n' "$h" | grep -Eq '^[A-Za-z0-9][A-Za-z0-9.-]{0,99}$' || exit 1; done
    mkdir /tmp/utr50-diag-lock 2>/dev/null || exit 1
    printf 'Running router connectivity checks...\n' > /tmp/utr50-diag
    (
      trap 'rmdir /tmp/utr50-diag-lock 2>/dev/null || true' EXIT
      { date; echo '=== Default IPv4 route ==='; ip -4 route show default; printf '=== ICMP test (%s) ===\n' "$pinghost"; timeout 8 ping -c 3 -W 2 "$pinghost" || true; printf '=== DNS resolution (%s) ===\n' "$dnshost"; timeout 8 nslookup "$dnshost" || true; } > /tmp/utr50-diag.new 2>&1
      mv /tmp/utr50-diag.new /tmp/utr50-diag
    ) </dev/null >/dev/null 2>&1 &
    exit 0
  fi
  IFS= read -r streams; IFS= read -r direction; end_input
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
cp ../original/{status.sh,action.sh,health09.sh} .
python3 "$ROOT/save90.py" action.sh
python3 "$ROOT/patch-guard93.py" health09.sh
python3 - <<'PATCHSTATUS'
from pathlib import Path
p=Path('status.sh'); s=p.read_text(); old="timeout 3 /usr/etc/utr_api.sh get-lcm-config 2>/dev/null || echo '{}'"; new="/bin/sh /usr/etc/utr_api.sh get-lcm-config 2>/dev/null || echo '{}'"
assert old in s or new in s, 'Unexpected native display status integration'
s=s.replace(old,new); p.write_text(s)
PATCHSTATUS
python3 - <<'PATCH50'
from pathlib import Path
p=Path('health09.sh'); lines=p.read_text().splitlines()
for i,line in enumerate(lines):
    if 'saved-vpns --list' in line:
        lines[i] = """ /bin/sh /usr/etc/saved_vpns.sh --list 2>/dev/null | jq -c '[([.wireguard_profiles[]? | {type:"wireguard",id,name,active,selected}]),([.openvpn_profiles[]? | {type:"openvpn",id,name,active,selected}]),([.teleport_invited_profiles[]? | {type:"teleport",id,name,active,selected}])] | add | map(select((.id|type)=="string" and (.name|type)=="string"))' 2>/dev/null || echo '[]'"""
    if 'uplink-saved-networks 2>/dev/null' in line:
        lines[i]= """ /bin/sh /usr/etc/utr_api.sh uplink-saved-networks 2>/dev/null | jq -c '[..|objects|.ssid?|select(type=="string")|.[0:80]]|unique|.[0:50]' 2>/dev/null || echo '[]'"""
p.write_text('\n'.join(lines)+'\n')
p=Path('status.sh'); t=p.read_text(); t=t.replace("timeout 3 /usr/etc/utr_api.sh get-device-name", "/bin/sh /usr/etc/utr_api.sh get-device-name")
p.write_text(t)
PATCH50
sed -i '/^printf '\''@@ lan50/,$d' status.sh
cat >> status.sh <<'STATUS50'
printf '@@ lan50\n'
awk -F= '$1 ~ /^dhcpd\.[0-9]+\.(devname|start|end|lease_time|netmask|status)$/ || $1=="dhcpd.status" {print}' /tmp/system.cfg
printf '@@ vpnsite50\n'
awk -F= '$1=="teleport.site" || $1=="teleport.status" || $1=="wireguard.profile_name" || $1=="openvpn.profile_name" {print}' /tmp/system.cfg
printf '@@ diag50\n'
if [ -r /tmp/utr50-diag ]; then tail -35 /tmp/utr50-diag; fi
printf '@@ playlist79\n'
if [ -r /etc/persistent/utr-enhanced/v05/playlist79 ]; then head -9 /etc/persistent/utr-enhanced/v05/playlist79; fi
printf '@@ lcdboot94\n'
if [ -f /etc/persistent/utr-enhanced/v05/lcdboot94 ]; then echo enabled; else echo disabled; fi
printf '@@ tunnel80\n'
# Only the fixed WireGuard interface and a fixed route lookup; no client path claim.
addr=$(ip -4 addr show dev wg0 2>/dev/null | awk '$1=="inet" {print $2;exit}') || true
route=$(ip -4 route get 1.1.1.1 2>/dev/null | awk 'NR==1 {for(i=1;i<NF;i++)if($i=="dev"){print $(i+1);exit}}') || true
printf 'address=%s\nroute=%s\n' "$addr" "$route"
printf '@@ guard93\n'
/bin/sh /etc/persistent/utr-enhanced/v05/health09.sh --guard-check 2>/dev/null || true
printf '@@ alias80\n'
if [ -r /etc/persistent/utr-enhanced/v05/aliases80 ]; then head -32 /etc/persistent/utr-enhanced/v05/aliases80; fi
STATUS50
for f in status.sh action.sh health09.sh display30.sh tools30.sh; do sh -n "$f"; done
cp ../original/service.sh service.sh
cp ../original/apply.sh apply.sh
cp ../original/connect20.sh connect20.sh
python3 "$ROOT/patch-service90.py" service.sh
python3 "$ROOT/patch-keys90.py" service.sh
python3 "$ROOT/patch-keys90.py" apply.sh
python3 "$ROOT/patch-connect20.py" connect20.sh
python3 "$ROOT/patch-watchdog90.py" service.sh
python3 "$ROOT/patch-v05-firewall.py" service.sh
python3 "$ROOT/patch-lcd40.py" service.sh
cp "$ROOT/lcd-recover40.sh" lcd-recover40.sh
sh -n service.sh
sh -n apply.sh
sh -n connect20.sh
sh -n lcd-recover40.sh
# Backup and recovery only replace changed application files, never old network configuration.
cp "$ROOT/watchdog90.sh" "$REL/watchdog90.sh"
chmod 700 "$REL/watchdog90.sh"
cat > "$REL/rollback.sh" <<'ROLLBACK'
#!/usr/bin/env bash
set -Eeuo pipefail
cd "$(dirname "$0")"
S=$(mktemp -d /tmp/utr30-rollback.XXXXXX)/s
ssh -M -S "$S" -f -N utr
trap 'ssh -S "$S" -O exit utr >/dev/null 2>&1 || true; rmdir "${S%/*}" 2>/dev/null || true' EXIT
scp -O -o ControlPath="$S" original/{utr-web.gz,utr-gateway-lan,status.sh,action.sh,health09.sh,display30.sh,tools30.sh,service.sh,apply.sh,connect20.sh,auth-token} utr:/tmp/
scp -O -o ControlPath="$S" watchdog90.sh utr:/tmp/utr-watchdog90.sh
ssh -S "$S" utr 'set -e; chmod 600 /tmp/auth-token; B=/etc/persistent/utr-enhanced/v05; for f in utr-web.gz utr-gateway-lan status.sh action.sh health09.sh display30.sh tools30.sh apply.sh connect20.sh; do cp "/tmp/$f" "$B/$f.restore"; chmod 700 "$B/$f.restore"; mv "$B/$f.restore" "$B/$f"; rm -f "/tmp/$f"; done; E=/etc/persistent/utr-enhanced; cp /tmp/service.sh "$E/service.sh.restore"; chmod 755 "$E/service.sh.restore"; mv "$E/service.sh.restore" "$E/service.sh"; cp /tmp/service.sh "$B/service.sh.restore"; chmod 755 "$B/service.sh.restore"; mv "$B/service.sh.restore" "$B/service.sh"; rm -f /tmp/service.sh; cp /tmp/auth-token "$B/auth-token.restore"; chmod 600 "$B/auth-token.restore"; mv "$B/auth-token.restore" "$B/auth-token"; rm -f /tmp/auth-token "$B/auth-secret" "$B/lcd-recover40.sh"; chmod 700 /tmp/utr-watchdog90.sh; sh /tmp/utr-watchdog90.sh restart; if grep -q UTR_RC3_GUARD_BEGIN "$B/health09.sh"; then /bin/sh "$B/health09.sh" --guard-only || exit 1; fi; sleep 10; cfgmtd -f /tmp/system.cfg -w -p /etc/'
ROLLBACK
chmod 700 "$REL/rollback.sh"
rollback(){ local rc=$?; trap - ERR; echo 'Upgrade failed; attempting to restore previous installed version' >&2; s ../original/{utr-web.gz,utr-gateway-lan,status.sh,action.sh,health09.sh,display30.sh,tools30.sh,service.sh,apply.sh,connect20.sh,auth-token} utr:/tmp/ && s "$ROOT/watchdog90.sh" utr:/tmp/utr-watchdog90.sh && r 'set -e; chmod 600 /tmp/auth-token; B=/etc/persistent/utr-enhanced/v05; for f in utr-web.gz utr-gateway-lan status.sh action.sh health09.sh display30.sh tools30.sh apply.sh connect20.sh; do cp "/tmp/$f" "$B/$f.restore"; chmod 700 "$B/$f.restore"; mv "$B/$f.restore" "$B/$f"; rm -f "/tmp/$f"; done; E=/etc/persistent/utr-enhanced; cp /tmp/service.sh "$E/service.sh.restore"; chmod 755 "$E/service.sh.restore"; mv "$E/service.sh.restore" "$E/service.sh"; cp /tmp/service.sh "$B/service.sh.restore"; chmod 755 "$B/service.sh.restore"; mv "$B/service.sh.restore" "$B/service.sh"; rm -f /tmp/service.sh; cp /tmp/auth-token "$B/auth-token.restore"; chmod 600 "$B/auth-token.restore"; mv "$B/auth-token.restore" "$B/auth-token"; rm -f /tmp/auth-token "$B/auth-secret" "$B/lcd-recover40.sh"; chmod 700 /tmp/utr-watchdog90.sh; sh /tmp/utr-watchdog90.sh restart; if grep -q UTR_RC3_GUARD_BEGIN "$B/health09.sh"; then /bin/sh "$B/health09.sh" --guard-only || exit 1; fi; sleep 10; cfgmtd -f /tmp/system.cfg -w -p /etc/' || echo "Automatic rollback incomplete; run $REL/rollback.sh" >&2; exit "$rc"; }
# Measure the compressed archive this upgrade would write. The overlay stays
# in /tmp. A verifier that is not already p2$ is staged as 100 incompressible
# bytes, and a missing auth-secret as 64. Both service.sh copies are included.
# Application files are not replaced and flash is not written here.
r 'grep -Eq "^mtd10: 00100000 00010000 .cfg.$" /proc/mtd' || { echo 'PRE-DEPLOYMENT ABORT: unexpected cfg partition. No application files were replaced and flash was not written.'; exit 1; }
r 'rm -rf /tmp/utr-proj-new; mkdir -m 700 /tmp/utr-proj-new'
s "${FILES[@]}" apply.sh connect20.sh service.sh lcd-recover40.sh utr:/tmp/utr-proj-new/
s "$ROOT/../tools/project-storage.sh" utr:/tmp/utr-project-storage.sh
if ! PROJ=$(r 'sh /tmp/utr-project-storage.sh'); then
  r 'rm -rf /tmp/utr-proj-new /tmp/utr-project-storage.sh' || true
  echo 'PRE-DEPLOYMENT ABORT: could not measure the staged configuration. No application files were replaced and flash was not written.'
  exit 1
fi
r 'rm -f /tmp/utr-project-storage.sh' || true
storage_fits "$PROJ" || exit 1
# Use the existing router certificate via authenticated SSH.
# The stored verifier is not a login credential. A legacy bearer still is, until
# the new gateway rewrites it. No password, key, or token is printed or committed.
s "utr:$B/utr.crt" ./router-cert.crt
TOKEN=$(r 'cat /etc/persistent/utr-enhanced/v05/auth-token')
[[ "$TOKEN" =~ ^[A-Za-z0-9+/]{40,100}={0,2}$ || "$TOKEN" =~ ^(s1|p2)\$[0-9a-f]{32}\$[0-9a-f]{64}$ ]] || { echo 'Invalid router authorization token'; exit 1; }
BEARER=
if [[ "$TOKEN" =~ ^[A-Za-z0-9+/]{40,100}={0,2}$ ]]; then BEARER=$TOKEN
elif [[ -n ${UTR_ADMIN_PASSWORD:-} ]]; then BEARER=$(printf 'admin:%s' "$UTR_ADMIN_PASSWORD" | base64 | tr -d '\n')
else echo 'Stored password verifier is not a login credential. Set UTR_ADMIN_PASSWORD to the web admin password.'; exit 1; fi
[[ "$BEARER" =~ ^[A-Za-z0-9+/]{40,100}={0,2}$ ]] || { echo 'Login credential is not a usable bearer'; exit 1; }
printf 'header = "Authorization: Basic %s"\nheader = "X-UTR-API: 1"\n' "$BEARER" > curl-auth.conf
printf 'header = "X-UTR-Login: %s"\nheader = "X-UTR-Action: 1"\n' "$BEARER" > curl-login.conf
unset TOKEN BEARER
chmod 600 curl-auth.conf curl-login.conf
mode600 curl-auth.conf && mode600 curl-login.conf || { echo 'Temporary credential file is not mode 0600'; exit 1; }
URL=https://192.168.29.1:8443
C=(curl --silent --show-error --max-time 30 --cacert "$PWD/router-cert.crt")
# Verify the existing installation before uploading any new application files.
CODE=$("${C[@]}" -o /dev/null -w '%{http_code}' -K curl-auth.conf "$URL/")
[[ "$CODE" == 200 ]] || { echo "Existing web authentication precheck failed: HTTP $CODE"; exit 1; }
echo 'Existing web certificate and authentication verified'
# Automatic LCD handover. Keep the saved playlist unchanged and never kill the guard.
RESUME94=0
"${C[@]}" -K curl-auth.conf -D display94.headers -o /dev/null "$URL/screen40"
if grep -Eiq '^X-UTR-Display: custom' display94.headers; then
    echo 'Custom LCD detected; requesting native display restoration'
    # This build marks continuous mode. Older builds do not distinguish preview from continuous.
    if r 'test -f /tmp/utr94-continuous' || [[ ${1:-} == --resume-legacy-custom ]]; then
        if r 'test -s /etc/persistent/utr-enhanced/v05/playlist79'; then
            r 'cat /etc/persistent/utr-enhanced/v05/playlist79' > playlist94.saved
            RESUME94=1
        fi
    fi
fi
r 'touch /tmp/utr94-boot-once'
CODE=$("${C[@]}" -K curl-auth.conf -X POST -H 'X-UTR-Action: 1' -o /dev/null -w '%{http_code}' "$URL/action/screen40-stock")
[[ "$CODE" == 200 ]] || { echo 'Stock restore request failed; upgrade aborted'; exit 1; }
ready94=0
for ((j94=0;j94<30;j94++)); do
    if r 'for n in lcm-display ulcmd; do p=$(pidof "$n"); [ -n "$p" ] || exit 1; for i in $p; do grep -Eq "^State:[[:space:]]+[RSDI]" /proc/$i/status || exit 1; done; done; ! pidof utr40-render utr40-guard utr94-boot >/dev/null' &&
       "${C[@]}" -K curl-auth.conf -D display94.headers -o /dev/null "$URL/screen40" && grep -Eiq '^X-UTR-Display: stock' display94.headers; then ready94=1; break; fi
    sleep 2
done
((ready94)) || { echo 'Native LCD recovery not verified; upgrade aborted before deployment'; exit 1; }
echo 'Native display ready'
trap rollback ERR
s "${FILES[@]}" service.sh apply.sh connect20.sh lcd-recover40.sh utr:/tmp/
s "$ROOT/watchdog90.sh" utr:/tmp/utr-watchdog90.sh
r 'set -e; B=/etc/persistent/utr-enhanced/v05; gzip -t /tmp/utr-web.gz; for f in status.sh action.sh health09.sh display30.sh tools30.sh; do sh -n "/tmp/$f"; done; for f in utr-web.gz utr-gateway-lan status.sh action.sh health09.sh display30.sh tools30.sh; do cp "/tmp/$f" "$B/$f.new"; chmod 700 "$B/$f.new"; mv "$B/$f.new" "$B/$f"; rm -f "/tmp/$f"; done; sh -n /tmp/service.sh; sh -n /tmp/apply.sh; sh -n /tmp/connect20.sh; sh -n /tmp/lcd-recover40.sh; E=/etc/persistent/utr-enhanced; cp /tmp/service.sh "$E/service.sh.new"; chmod 755 "$E/service.sh.new"; mv "$E/service.sh.new" "$E/service.sh"; cp /tmp/service.sh "$B/service.sh.new"; chmod 755 "$B/service.sh.new"; mv "$B/service.sh.new" "$B/service.sh"; cp /tmp/apply.sh "$B/apply.sh.new"; chmod 700 "$B/apply.sh.new"; mv "$B/apply.sh.new" "$B/apply.sh"; cp /tmp/connect20.sh "$B/connect20.sh.new"; chmod 700 "$B/connect20.sh.new"; mv "$B/connect20.sh.new" "$B/connect20.sh"; rm -f /tmp/service.sh /tmp/apply.sh /tmp/connect20.sh; cp /tmp/lcd-recover40.sh "$B/lcd-recover40.sh.new"; chmod 700 "$B/lcd-recover40.sh.new"; mv "$B/lcd-recover40.sh.new" "$B/lcd-recover40.sh"; rm -f /tmp/lcd-recover40.sh; chmod 700 /tmp/utr-watchdog90.sh; sh /tmp/utr-watchdog90.sh restart; echo "Waiting for application services..."; i=0; while [ "$i" -lt 90 ]; do if netstat -lnt | grep -q "192.168.29.1:8443" && netstat -lnt | grep -q "127.0.0.1:8080"; then echo "Application listeners ready after $i seconds"; exit 0; fi; sleep 2; i=$((i+2)); done; echo "ERROR: Application startup timed out"; netstat -lnt; exit 1'

echo 'Applying management protection'
r '/bin/sh /etc/persistent/utr-enhanced/v05/health09.sh --guard-only'
echo 'Verifying management protection'
r '/bin/sh /etc/persistent/utr-enhanced/v05/health09.sh --guard-check'
check(){ local name=$1 expected=$2 code; shift 2; code=$("${C[@]}" -o response.txt -w '%{http_code}' "$@"); printf '%s: HTTP %s expected %s\n' "$name" "$code" "$expected"; test "$code" = "$expected"; }
check 'unauthenticated dashboard' 303 "$URL/"
check 'login page' 200 "$URL/login"
grep -q 'id="login90"' response.txt
check 'wrong password without API header' 303 -u admin:incorrect "$URL/"
check 'wrong password API status' 401 -H 'X-UTR-API: 1' -u admin:incorrect "$URL/status"
check 'rejected login' 401 -X POST -H 'X-UTR-Action: 1' -H 'X-UTR-Login: bad' "$URL/login"
check 'password login' 204 -K curl-login.conf -X POST -c cookie90 "$URL/login"
VERIFIER=$(r 'cat /etc/persistent/utr-enhanced/v05/auth-token')
[[ "$VERIFIER" =~ ^p2\$[0-9a-f]{32}\$[0-9a-f]{64}$ ]] || { echo 'Password verifier was not stored'; exit 1; }
printf 'header = "Authorization: Basic %s"\nheader = "X-UTR-API: 1"\n' "$VERIFIER" > curl-verifier.conf
printf 'header = "X-UTR-Login: %s"\nheader = "X-UTR-Action: 1"\n' "$VERIFIER" > curl-verifier-login.conf
chmod 600 curl-verifier.conf curl-verifier-login.conf
mode600 curl-verifier.conf && mode600 curl-verifier-login.conf || { echo 'Temporary credential file is not mode 0600'; exit 1; }
unset VERIFIER
check 'stored verifier on dashboard' 401 -K curl-verifier.conf "$URL/"
check 'stored verifier login' 401 -X POST -K curl-verifier-login.conf "$URL/login"
rm -f curl-verifier.conf curl-verifier-login.conf
r 'B=/etc/persistent/utr-enhanced/v05; for f in auth-token auth-secret utr.key; do m=$(stat -c %a "$B/$f"); [ "$m" = 600 ] || { echo "mode 0600 required on $f"; exit 1; }; done'
check 'session dashboard' 200 -b cookie90 "$URL/"
check 'session status' 200 -b cookie90 "$URL/status"
check 'logout' 204 -b cookie90 -X POST -H 'X-UTR-Action: 1' "$URL/logout"
check 'revoked session status' 401 -b cookie90 "$URL/status"
rm -f cookie90 curl-login.conf
check 'basic auth dashboard' 200 -K curl-auth.conf "$URL/"
grep -q '0.9 Beta 3' response.txt; grep -q 'lcdForm' response.txt
# Retry read-only status collection without weakening required sections.
status_ready=0
for ((attempt=1;attempt<=5;attempt++)); do
    if code=$("${C[@]}" -o response.txt -w '%{http_code}' -K curl-auth.conf "$URL/status") && [[ "$code" == 200 ]]; then
        missing=0
        for section in lcm30 queue30 tunnel80 alias80 guard93 lcdboot94; do
            if ! grep -qx "@@ $section" response.txt; then
                echo "Missing status section: $section" >&2; missing=1
            fi
        done
        if (( ! missing )); then status_ready=1; break; fi
    fi
    echo "Status validation retry $attempt/5" >&2
    sleep 3
done
if (( ! status_ready )); then echo 'ERROR: status validation failed' >&2; false; fi
echo 'PASS all six required status sections'
check 'unauthenticated screen' 401 "$URL/screen40"
check 'authenticated screen' 200 -K curl-auth.conf "$URL/screen40"
[ "$(wc -c < response.txt)" -eq 64800 ]
check 'authenticated lcm' 200 -K curl-auth.conf "$URL/lcm40"
python3 -c 'import json; assert isinstance(json.load(open("response.txt"))["brightness"],int)'
check 'screen cycle without action header' 404 -K curl-auth.conf -X POST "$URL/action/screen40-cycle"
check 'playlist too short' 400 -K curl-auth.conf -X POST -H 'X-UTR-Action: 1' --data-binary $'9:6\n' "$URL/action/playlist40"
check 'playlist bad row' 400 -K curl-auth.conf -X POST -H 'X-UTR-Action: 1' --data-binary $'A\n9:6\n' "$URL/action/playlist40"
check 'short device password' 400 -K curl-auth.conf -X POST -H 'X-UTR-Action: 1' --data-binary $'password\nshort\n' "$URL/action/device30"
check 'invalid alias address' 400 -K curl-auth.conf -X POST -H 'X-UTR-Action: 1' --data-binary $'alias\ninvalid\nTest\n' "$URL/action/device30"
check 'alias name rejected' 400 -K curl-auth.conf -X POST -H 'X-UTR-Action: 1' --data-binary $'alias\n02:00:00:00:00:01\nBad;Name\n' "$URL/action/device30"

check 'playlist unknown screen' 400 -K curl-auth.conf -X POST -H 'X-UTR-Action: 1' --data-binary $'B:ZZZZZZ\n1:6\n' "$URL/action/playlist40"
check 'display values rejected' 400 -K curl-auth.conf -X POST -H 'X-UTR-Action: 1' --data-binary $'invalid\ninvalid\n' "$URL/action/display30"
check 'display without action header' 404 -K curl-auth.conf -X POST "$URL/action/display30"
for endpoint in profile30 bench30 device30; do check "action $endpoint rejects junk" 400 -K curl-auth.conf -X POST -H 'X-UTR-Action: 1' --data-binary $'!\n!\n' "$URL/action/$endpoint"; done
check 'unknown action' 400 -K curl-auth.conf -X POST -H 'X-UTR-Action: 1' "$URL/action/not-allowed"
# No actual display or network mutation is performed by the tests.
r "BUDGET=$UTR_STORAGE_BUDGET; RESERVE=$UTR_STORAGE_RESERVE; "'set -e; umask 077; T=$(mktemp /tmp/utr30-size.XXXXXX); tar -czf "$T" -C /etc persistent; n=$(wc -c < "$T"); c=$(wc -c < /tmp/system.cfg); rm -f "$T"; echo "Estimated archive + config: $((n+c)) bytes"; [ $((n+c+RESERVE)) -le "$BUDGET" ] || { echo "PRE-DEPLOYMENT ABORT: flash write was not started. Archive plus config plus reserve exceeds the storage budget."; exit 1; }; cfgmtd -f /tmp/system.cfg -w -p /etc/; V=$(mktemp -d /tmp/utr30-verify.XXXXXX); trap '\''rm -rf "$V"'\'' EXIT; cfgmtd -r -f "$V/system.cfg" -p "$V/"; for f in utr-web.gz utr-gateway-lan status.sh action.sh health09.sh display30.sh tools30.sh; do a=$(sha256sum "/etc/persistent/utr-enhanced/v05/$f" | cut -d" " -f1); b=$(sha256sum "$V/persistent/utr-enhanced/v05/$f" | cut -d" " -f1); [ "$a" = "$b" ]; echo "Verified $f"; done; for f in apply.sh connect20.sh service.sh lcd-recover40.sh auth-token auth-secret; do a=$(sha256sum "/etc/persistent/utr-enhanced/v05/$f" | cut -d" " -f1); b=$(sha256sum "$V/persistent/utr-enhanced/v05/$f" | cut -d" " -f1); [ "$a" = "$b" ]; echo "Verified $f"; done; for f in auth-token auth-secret utr.key; do m=$(stat -c %a "/etc/persistent/utr-enhanced/v05/$f"); [ "$m" = 600 ] || exit 1; done; a=$(sha256sum /etc/persistent/utr-enhanced/service.sh | cut -d" " -f1); b=$(sha256sum "$V/persistent/utr-enhanced/service.sh" | cut -d" " -f1); [ "$a" = "$b" ]; echo "Verified top-level service.sh"'
trap - ERR
if ((RESUME94)); then
    echo 'Restoring saved continuous LCD playlist'
    { printf 'A\n'; cat playlist94.saved; } > playlist94.request
    if CODE=$("${C[@]}" -K curl-auth.conf -X POST -H 'X-UTR-Action: 1' --data-binary @playlist94.request -o /dev/null -w '%{http_code}' "$URL/action/playlist40") && [[ "$CODE" == 200 ]]; then
        ready94=0
        for ((j94=0;j94<15;j94++)); do
            if "${C[@]}" -K curl-auth.conf -D display94.headers -o /dev/null "$URL/screen40" && grep -Eiq '^X-UTR-Display: custom' display94.headers && r 'test -f /tmp/utr94-continuous'; then ready94=1; break; fi
            sleep 1
        done
        if ((ready94)); then echo 'PASS continuous LCD restored'; else echo 'WARNING: LCD restart unverified; requesting stock'; "${C[@]}" -K curl-auth.conf -X POST -H 'X-UTR-Action: 1' "$URL/action/screen40-stock" || true; fi
    else
        echo 'WARNING: playlist restart failed; requesting stock'; "${C[@]}" -K curl-auth.conf -X POST -H 'X-UTR-Action: 1' "$URL/action/screen40-stock" || true
    fi
fi
rm -f playlist94.saved playlist94.request display94.headers curl-auth.conf response.txt
printf '\n=== UTR Enhanced 0.9 Public Beta 3 installed ===\nURL: %s\nPrivate backup: %s/original\nRollback: %s/rollback.sh\n' "$URL" "$REL" "$REL"
echo 'Automatic LCD handover enabled; boot custom mode is experimental and off by default. Save settings to flash to retain boot preference.'
echo 'Cookie login enabled. Basic API requires X-UTR-API: 1. Firewall persistence, LCD handover and optional boot rendering in UTR Enhanced 0.9 Public Beta 3 require hardware validation.'
