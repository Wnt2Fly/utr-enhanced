#!/bin/sh
PATH=/usr/sbin:/usr/bin:/sbin:/bin
umask 077
mkdir /tmp/utr20-active-scan-lock 2>/dev/null || exit 0
trap 'rmdir /tmp/utr20-active-scan-lock' EXIT
command -v iwlist >/dev/null && command -v timeout >/dev/null || exit 1
{
 for i in ath4 ath5; do
  echo "$i"
  timeout 10 iwlist "$i" scanning 2>/dev/null | grep -E 'Cell [0-9]+ - Address:|ESSID:|Frequency:|Quality=|Encryption key:(on|off)|IE:.*(WPA|802.11i)|Authentication Suites' | head -400
 done
} >/tmp/utr20-scan.new
# Keep useful previous cache if both active scans fail.
if grep -q 'Cell ' /tmp/utr20-scan.new; then
 mv /tmp/utr20-scan.new /tmp/utr11-scan
 echo "Active scan collected $(date)" >/tmp/utr11-scanstamp
else
 rm -f /tmp/utr20-scan.new
 echo "Active scan returned no results at $(date); previous cache retained" >/tmp/utr11-scanstamp
fi
