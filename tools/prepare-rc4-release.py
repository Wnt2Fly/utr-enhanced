#!/usr/bin/env python3
"""Patch developer validation only; no SSH, flash writes or Git mutations."""
from pathlib import Path
import subprocess
root=Path(__file__).resolve().parent.parent
p=root/'web/utr-v90-test.sh'; s=p.read_text()
old="result 'certificate and authenticated dashboard' auth 200 \"$URL/\""
new='''# A failed HTTPS prerequisite must not generate dozens of dependent failures.
ready=0
for ((attempt=1;attempt<=12;attempt++)); do
  if auth 200 "$URL/"; then ready=1; break; fi
  log "Waiting for certificate-verified authenticated HTTPS ($attempt/12)"
  sleep 3
done
if (( ! ready )); then
  log 'FAIL HTTPS prerequisite; dependent checks not run. Inspect connection errors above.'
  exit 1
fi
log 'PASS certificate and authenticated dashboard'; PASS=$((PASS+1))'''
assert s.count(old)==1, 'Unexpected integration test version'
s=s.replace(old,new)
q=root/'web/utr-v90-install.sh'; t=q.read_text()
a=t.index('check 200 -K curl-auth.conf "$URL/status"',t.index('check(){'))
b=t.index('check 401 "$URL/screen40"',a)
assert 'alias80' in t[a:b] and len(t[a:b])<1600
replacement='''# Retry read-only status collection without weakening required sections.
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
'''
t=t[:a]+replacement+t[b:]
for path,data in [(p,s),(q,t)]:
    subprocess.run(['bash','-n'],input=data,text=True,check=True)
for path,data in [(p,s),(q,t)]: path.write_text(data)
print('Updated RC4 developer validation; no router changes.')
