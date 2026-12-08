#!/bin/sh
PATH=/usr/sbin:/usr/bin:/sbin:/bin
B=/etc/persistent/utr-enhanced/v05
get(){ sed -n "s/^$1=//p" "$B/settings" | head -1; }
for item in 'ath0 hide24' 'ath1 hide5'; do set -- $item; v=$(get "$2"); case "$v" in 0|1) iwpriv "$1" get_hide_ssid 2>/dev/null | grep -q "get_hide_ssid:$v" || iwpriv "$1" hide_ssid "$v" >/dev/null 2>&1;; esac; done
for item in 'eth0 gro0' 'eth1 gro1'; do set -- $item; v=$(get "$2"); case "$v" in 0) s=off;; 1) s=on;; *) continue;; esac; ethtool -k "$1" | grep -q "generic-receive-offload: $s" || ethtool -K "$1" gro "$s" >/dev/null 2>&1; done
if [ -x "$B/health09.sh" ]; then
 now=$(cut -d. -f1 /proc/uptime)
 old=$(cat /tmp/utr09-last 2>/dev/null || echo 0)
 if [ "$((now-old))" -ge 60 ] || [ ! -f /tmp/utr09-last ]; then
  echo "$now" > /tmp/utr09-last
  "$B/health09.sh" >/tmp/utr09-worker.log 2>&1 </dev/null &
 fi
fi
# Replace Dropbear's runtime authorized_keys from the persistent list. Do not append.
# Keep native UniFi keys already in the runtime file, then add persistent keys once.
K=/etc/persistent/.ssh/authorized_keys
R=/etc/dropbear/authorized_keys
if [ -s "$K" ]; then
 umask 077
 mkdir -p /etc/dropbear
 tmp=$(mktemp /etc/dropbear/.authorized_keys.XXXXXX) || exit 1
 : > "$tmp"
 if [ -s "$R" ]; then
  while IFS= read -r key; do
   [ -n "$key" ] || continue
   grep -Fqx "$key" "$tmp" || printf '%s\n' "$key" >> "$tmp"
  done < "$R"
 fi
 while IFS= read -r key; do
  [ -n "$key" ] || continue
  grep -Fqx "$key" "$tmp" || printf '%s\n' "$key" >> "$tmp"
 done < "$K"
 chmod 600 "$tmp"
 mv "$tmp" /etc/dropbear/authorized_keys
fi
