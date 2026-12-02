#!/usr/bin/env python3
"""Keep the uplink passphrase off argv. Source the stock helper instead."""
from pathlib import Path
import sys
bad='timeout 15 syswrapper.sh utr-api wireless-uplink-connect-64 "$ssid" "$psk" >/dev/null 2>&1'
good=r'''ssidf=$(mktemp /tmp/utr20-ssid.XXXXXX) || exit 1
 sec=$(mktemp /tmp/utr20-psk.XXXXXX) || exit 1
 run=$(mktemp /tmp/utr20-run.XXXXXX) || exit 1
 trap 'rm -f "$ssidf" "$sec" "$run"; rmdir /tmp/utr20-connect-lock' EXIT
 printf '%s' "$ssid" > "$ssidf"
 printf '%s' "$psk" > "$sec"
 chmod 600 "$ssidf" "$sec"
 cat > "$run" <<'EOF'
#!/bin/sh
ssid=$(cat "$1") || exit 1
psk=$(cat "$2") || exit 1
set -- utr-api wireless-uplink-connect-64 "$ssid" "$psk"
. /usr/bin/syswrapper.sh
EOF
 chmod 700 "$run"
 timeout 15 "$run" "$ssidf" "$sec" >/dev/null 2>&1'''
path=Path(sys.argv[1]); text=path.read_text()
if bad in text: text=text.replace(bad,good,1)
if bad in text or 'syswrapper.sh utr-api wireless-uplink-connect-64 "$ssid" "$psk"' in text:
 sys.exit('uplink passphrase is still on the command line')
path.write_text(text)
