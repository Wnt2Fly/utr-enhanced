#!/usr/bin/env bash
# Read-only physical framebuffer capture; output PNG uses only Python stdlib.
set -euo pipefail
umask 077
name=${1:-screen}
[[ "$name" =~ ^[a-zA-Z0-9_-]{1,48}$ ]] || { echo 'Use a simple filename'; exit 2; }
out=${2:-/mnt/d/utr-lcd-captures}
mkdir -p "$out"
tmp=$(mktemp); trap 'rm -f "$tmp"' EXIT
ssh -T -o BatchMode=yes utr 'dd if=/dev/fb0 bs=270 count=240 2>/dev/null' > "$tmp"
python3 - "$tmp" "$out/$name.png" <<'PY'
import struct,zlib,sys,pathlib
src,dst=map(pathlib.Path,sys.argv[1:]); b=src.read_bytes(); assert len(b)==64800, f'Unexpected framebuffer length: {len(b)}'
rows=[]
for y in range(240):
 r=bytearray([0]);
 for (v,) in struct.iter_unpack('<H',b[y*270:(y+1)*270]):
  r.extend((((v>>11)&31)*255//31,((v>>5)&63)*255//63,(v&31)*255//31))
 rows.append(r)
def chunk(t,d): return struct.pack('>I',len(d))+t+d+struct.pack('>I',zlib.crc32(t+d)&0xffffffff)
dst.write_bytes(b'\x89PNG\r\n\x1a\n'+chunk(b'IHDR',struct.pack('>IIBBBBB',135,240,8,2,0,0,0))+chunk(b'IDAT',zlib.compress(b''.join(rows),9))+chunk(b'IEND',b'')); print(dst)
PY
echo 'Private capture: inspect and redact network/site identifiers before publishing.'
