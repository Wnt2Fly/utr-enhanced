from pathlib import Path
import tempfile,subprocess,os
ROOT=Path(__file__).resolve().parents[1]
with tempfile.TemporaryDirectory() as d:
 p=Path(d)/'health09.sh'; p.write_text('#!/bin/sh\nPATH=/usr/sbin:/usr/bin:/sbin:/bin\necho original\n')
 cmd=['python3',str(ROOT/'web/patch-guard93.py'),str(p)]
 subprocess.run(cmd,check=True); first=p.read_bytes(); subprocess.run(cmd,check=True); assert first==p.read_bytes(); subprocess.run(['sh','-n',str(p)],check=True)
 # Simulate the exact iptables CLI used by the guard without touching host networking.
 mock=Path(d)/'iptables'; mock.write_text('''#!/usr/bin/python3
import json,sys,os
from pathlib import Path
p=Path(os.environ['MOCKDIR'])/(Path(sys.argv[0]).name+'.json')
s=json.loads(p.read_text()) if p.exists() else {'INPUT': ['-i eth0 -j ACCEPT']}
a=sys.argv[1:]; op,c=a[:2]; rule=' '.join(a[2:]); rule=rule.replace('-p tcp --dport','-p tcp -m tcp --dport')
if op=='-S':
 if c not in s:sys.exit(1)
 print('-P INPUT ACCEPT' if c=='INPUT' else '-N '+c)
 for r in s[c]:print('-A '+c+' '+r)
 sys.exit(0)
if op=='-N':
 if c in s:sys.exit(1)
 s[c]=[]
elif c not in s:sys.exit(1)
elif op=='-A':s[c].append(rule)
elif op=='-I':s[c].insert(0,' '.join(a[3:]))
elif op=='-C':sys.exit(0 if rule in s[c] else 1)
elif op=='-D':s[c].remove(rule)
elif op=='-F':s[c]=[]
elif op=='-X':del s[c]
else:sys.exit(2)
p.write_text(json.dumps(s))
''');mock.chmod(0o755);(Path(d)/'ip6tables').symlink_to(mock);(Path(d)/'empty').mkdir()
 # Source only the guard, with a controlled mock PATH, not the production PATH.
 script=ROOT/'web/guard93.sh'; env=dict(os.environ,PATH=d+':'+os.environ['PATH'],MOCKDIR=d)
 def run(mode,expected=0):
  r=subprocess.run(['sh',str(script),mode],env=env,capture_output=True,text=True); assert r.returncode==expected,(mode,r.stdout,r.stderr);print('PASS',mode,flush=True)
 run('--guard-check',1);run('--guard-only');run('--guard-check');run('--guard-only')
 import json
 for n in ['iptables','ip6tables']:
  f=Path(d)/(n+'.json'); state=json.loads(f.read_text()); state['INPUT'].append('-j UTR_RC3'); f.write_text(json.dumps(state))
 run('--guard-check',1);run('--guard-only');run('--guard-check')
 for n in ['iptables','ip6tables']:
  f=Path(d)/(n+'.json'); state=json.loads(f.read_text()); assert state['INPUT']==['-j UTR_RC3','-i eth0 -j ACCEPT']
  state['INPUT'].reverse(); f.write_text(json.dumps(state))
 run('--guard-check',1);run('--guard-only');run('--guard-check');run('--guard-remove');run('--guard-check',1)
 import json
 for n in ['iptables','ip6tables']:
  state=json.loads((Path(d)/(n+'.json')).read_text());assert state=={'INPUT':['-i eth0 -j ACCEPT']}
 print('PASS unrelated INPUT rules preserved; idempotent patch and shell syntax')
 text=(ROOT/'web/guard93.sh').read_text()
 assert 'guard93 apply >/tmp/utr93-guard.log 2>&1 || true' not in text
 assert 'killall utr-web utr-gateway-lan' in text
 bare=subprocess.run(['/bin/sh',str(script)],env=dict(os.environ,PATH=str(Path(d)/'empty')),capture_output=True,text=True)
 assert bare.returncode!=0,(bare.returncode,bare.stdout,bare.stderr)
 print('PASS failed guard apply stops the admin UI and returns failure')
