#!/usr/bin/env python3
"""Private heuristic Git history screen. Prints identifiers, never matched secrets."""
import subprocess, re, sys

def git(*args): return subprocess.check_output(['git',*args])
patterns={
 'private key':rb'-----BEGIN (?:[A-Z0-9 ]+ )?PRIVATE KEY-----',
 'GitHub token':rb'(?:gh[pousr]_[A-Za-z0-9]{30,}|github_pat_[A-Za-z0-9_]{40,})',
 'cloud key':rb'AKIA[A-Z0-9]{16}',
 'possible hardcoded auth':rb'(?im)^\s*(?:password|auth_token|privatekey|psk)\s*[:=]\s*["\x27]?[A-Za-z0-9+/_.-]{20,}',
 'encoded admin credential':rb'YWRtaW46[A-Za-z0-9+/]{24,}',
}
rows=git('rev-list','--objects','--all').decode(errors='replace').splitlines()
seen=set(); hits=0; binaries=0
for row in rows:
 oid,_,name=row.partition(' ')
 if not name or oid in seen: continue
 seen.add(oid)
 if git('cat-file','-t',oid).strip()!=b'blob':continue
 size=int(git('cat-file','-s',oid))
 if re.search(r'(?i)(?:^|/)(?:auth-token|admin-password|system\.cfg|[^/]+\.key|[^/]+\.pem|profiles\.json|persistent\.tar\.gz)$',name):
  print('REVIEW sensitive filename',oid,name);hits+=1
 if size>5_000_000:
  print('REVIEW large blob',oid,name);binaries+=1;continue
 data=git('cat-file','blob',oid)
 if b'\0' in data[:8192]:
  print('REVIEW binary/image',oid,name);binaries+=1;continue
 for label,pattern in patterns.items():
  if re.search(pattern,data):print('REVIEW',label,oid,name);hits+=1
print(f'History screen: {hits} candidate matches; {binaries} binary/large objects require manual inspection. False positives and missed secrets are possible.')
print('Not clearance to publish. Review images, deleted files, code provenance and unreachable objects separately.')
sys.exit(1 if hits or binaries else 0)
