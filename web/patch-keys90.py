#!/usr/bin/env python3
"""Rebuild SSH authorized_keys instead of appending. Idempotent."""
from pathlib import Path
import sys
root=Path(__file__).resolve().parent
new=(root/'restore-keys.sh').read_text()
if not new.endswith('\n'): new+='\n'
olds=[
r'''# Restore persistent developer public keys to Dropbear's runtime location.
K=/etc/persistent/.ssh/authorized_keys
if [ -s "$K" ]; then
 mkdir -p /etc/dropbear
 umask 077
 touch /etc/dropbear/authorized_keys
 while IFS= read -r key; do
  [ -n "$key" ] || continue
  grep -Fqx "$key" /etc/dropbear/authorized_keys || printf '%s\n' "$key" >> /etc/dropbear/authorized_keys
 done < "$K"
 chmod 600 /etc/dropbear/authorized_keys
fi
''',
r'''# Retry key restoration after native initialization; never replace unrelated keys.
K=/etc/persistent/.ssh/authorized_keys
if [ -s "$K" ]; then
 umask 077
 mkdir -p /etc/dropbear
 touch /etc/dropbear/authorized_keys
 while IFS= read -r key; do
  [ -n "$key" ] || continue
  grep -Fqx "$key" /etc/dropbear/authorized_keys || printf '%s\n' "$key" >> /etc/dropbear/authorized_keys
 done < "$K"
 chmod 600 /etc/dropbear/authorized_keys
fi
''']
args=sys.argv[1:]
mode=''
if args and args[0] in ('--prepend-if-missing','--append-if-missing'):
 mode=args.pop(0)
path=Path(args[0]); text=path.read_text()
for old in olds:
 if old in text: text=text.replace(old,new)
if '>> /etc/dropbear/authorized_keys' in text:
 sys.exit('authorized_keys is still appended')
if 'mv "$tmp" /etc/dropbear/authorized_keys' not in text:
 if mode=='--prepend-if-missing':
  if not text.startswith('#!/bin/sh\n'): sys.exit('service.sh has no shell header')
  text=text.replace('#!/bin/sh\n','#!/bin/sh\n'+new,1)
 elif mode=='--append-if-missing':
  if text and not text.endswith('\n'): text+='\n'
  text+=new
path.write_text(text)
