#!/bin/sh

PATH=/usr/bin:/bin:/usr/sbin:/sbin
BASE=/etc/persistent/utr-enhanced
PIDFILE=/var/run/utr-enhanced.pid

if [ -f "$PIDFILE" ]; then
    OLD_PID=$(cat "$PIDFILE")
    if kill -0 "$OLD_PID" 2>/dev/null; then
        exit 0
    fi
fi

echo $$ > "$PIDFILE"
trap 'rm -f "$PIDFILE"; exit 0' TERM INT

# Restore Ethernet optimizations
ethtool -K eth0 gro on >/dev/null 2>&1
ethtool -K eth1 gro on >/dev/null 2>&1

while true; do

    # Enforce hidden wireless networks
    for iface in ath0 ath1; do
        STATE=$(iwpriv "$iface" get_hide_ssid 2>/dev/null)
        case "$STATE" in
            *get_hide_ssid:0*)
                iwpriv "$iface" hide_ssid 1 >/dev/null 2>&1
                ;;
        esac
    done

    # Restore native web server if necessary
    if ! pidof utr-web >/dev/null 2>&1; then
        if [ -s "$BASE/utr-web.gz" ]; then
            if gzip -dc "$BASE/utr-web.gz" > /tmp/utr-web.new; then
                chmod 755 /tmp/utr-web.new
                mv /tmp/utr-web.new /tmp/utr-web
                /tmp/utr-web >/tmp/utr-web.log 2>&1 </dev/null &
            fi
        fi
    fi

    sleep 5
done
