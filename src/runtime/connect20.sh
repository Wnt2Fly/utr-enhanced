#!/bin/sh
# No user input is evaluated as shell source. Base64 values travel over TLS.
set -eu
PATH=/usr/sbin:/usr/bin:/sbin:/bin
umask 077
B=/etc/persistent/utr-enhanced/v05
IFS= read -r ssid || exit 1
IFS= read -r psk || exit 1
if IFS= read -r extra; then exit 1; fi
[ -n "$ssid" ] && [ ${#ssid} -le 44 ] && [ ${#psk} -le 88 ] || exit 1
case "$ssid$psk" in *[!A-Za-z0-9+/=]*) exit 1;; esac
# Validate canonical encoding, byte lengths and absence of control characters.
validate(){
    raw=$(printf '%s' "$1" | base64 -d 2>/dev/null | base64 | tr -d '\n') || return 1
    [ "$raw" = "$1" ] || return 1
    n=$(printf '%s' "$1" | base64 -d | wc -c)
    clean=$(printf '%s' "$1" | base64 -d | LC_ALL=C tr -d '\000-\037\177' | wc -c)
    [ "$n" -eq "$clean" ] && [ "$n" -ge "$2" ] && [ "$n" -le "$3" ]
}
validate "$ssid" 1 32 || exit 1
if [ -n "$psk" ]; then
 validate "$psk" 8 64 || exit 1
 n=$(printf '%s' "$psk" | base64 -d | wc -c)
 if [ "$n" -eq 64 ]; then printf '%s' "$psk" | base64 -d | grep -Eq '^[0-9A-Fa-f]{64}$' || exit 1; fi
fi
command -v syswrapper.sh >/dev/null || exit 1
[ -x /usr/etc/utr_api.sh ] || exit 1
mkdir /tmp/utr20-connect-lock 2>/dev/null || exit 1
trap 'rmdir /tmp/utr20-connect-lock' EXIT
# Native implementation owns mesh settings, connection monitoring and config-save flag.
# Never launch a second independent wpa_supplicant or disable AP radios.
if [ -n "$psk" ]; then
 ssidf=$(mktemp /tmp/utr20-ssid.XXXXXX) || exit 1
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
 timeout 15 "$run" "$ssidf" "$sec" >/dev/null 2>&1
else
 timeout 15 syswrapper.sh utr-api wireless-uplink-connect-64 "$ssid" >/dev/null 2>&1
fi
