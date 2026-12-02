#!/bin/sh

PATH=/usr/bin:/bin:/usr/sbin:/sbin
PIDFILE=/var/run/utr-enhanced.pid

if [ -f "$PIDFILE" ]; then
    OLD_PID=$(cat "$PIDFILE")
    if kill -0 "$OLD_PID" 2>/dev/null; then
        exit 0
    fi
fi

echo $$ > "$PIDFILE"
trap 'rm -f "$PIDFILE"; exit 0' TERM INT

while true; do
    for iface in ath0 ath1; do
        STATE=$(iwpriv "$iface" get_hide_ssid 2>/dev/null)
        case "$STATE" in
            *get_hide_ssid:0*)
                iwpriv "$iface" hide_ssid 1 >/dev/null 2>&1
                ;;
        esac
    done
    sleep 5
done
