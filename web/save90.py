from pathlib import Path
import sys,re
p=Path(sys.argv[1]);s=p.read_text()
pat=r'^[ \t]*save\)[\s\S]*?;;[ \t]*$'
new=''' save)
   (set -eu; umask 077
    grep -Eq '^mtd10: 00100000 00010000 .cfg.$' /proc/mtd || { echo 'Unexpected flash layout; save refused'; exit 1; }
    T=$(mktemp /tmp/utr90-save.XXXXXX); V=$(mktemp -d /tmp/utr90-verify.XXXXXX)
    trap 'rm -f "$T"; rm -rf "$V"' EXIT
    tar -czf "$T" -C /etc persistent
    n=$(wc -c < "$T"); c=$(wc -c < /tmp/system.cfg)
    [ $((n+c+20000)) -le 350000 ] || { echo 'Archive exceeds conservative size limit (330000 bytes plus reserve)'; exit 1; }
    echo 'Writing settings to flash...'
    cfgmtd -f /tmp/system.cfg -w -p /etc/
    cfgmtd -r -f "$V/system.cfg" -p "$V/" >/dev/null 2>&1
    for f in auth-token auth-secret utr.crt settings utr-web.gz utr-gateway-lan action.sh aliases80 playlist79; do
      if [ -e "$B/$f" ] || [ -e "$V/persistent/utr-enhanced/v05/$f" ]; then
        cmp -s "$B/$f" "$V/persistent/utr-enhanced/v05/$f" || { echo 'Flash readback mismatch; do not reboot until reviewed'; exit 1; }
      fi
    done
    echo 'Settings saved and verified.'
   );;'''
matches=list(re.finditer(pat,s,flags=re.M))
if len(matches)!=1: raise SystemExit('Unexpected save action; no upgrade performed')
old=matches[0].group(0)
if old.strip()!=new.strip() and not ('cfgmtd -f /tmp/system.cfg -w -p /etc/' in old and 'tar -czf' in old):
    raise SystemExit('Unrecognized save implementation; no upgrade performed')
updated=s[:matches[0].start()]+new+s[matches[0].end():]
if updated!=s: p.write_text(updated)
