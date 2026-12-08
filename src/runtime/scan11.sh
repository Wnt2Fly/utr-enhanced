#!/bin/sh
PATH=/usr/sbin:/usr/bin:/sbin:/bin
umask 077
mkdir /tmp/utr11-scan-lock 2>/dev/null || exit 0
trap 'rmdir /tmp/utr11-scan-lock' EXIT
if ! command -v timeout >/dev/null || ! command -v iwlist >/dev/null; then echo 'Cached scan utility unavailable' > /tmp/utr11-scanstamp; exit 0; fi
{
 for i in ath4 ath5; do
  echo "$i"
  timeout 4 iwlist "$i" scanning last 2>/dev/null | grep -E 'Cell [0-9]+ - Address:|ESSID:|Frequency:|Quality=|Encryption key:(on|off)|IE:.*(WPA|802.11i)|Authentication Suites' | head -400
 done
} > /tmp/utr11-scan.new
mv /tmp/utr11-scan.new /tmp/utr11-scan
echo "Cache collected $(date); original scan time unknown" > /tmp/utr11-scanstamp
