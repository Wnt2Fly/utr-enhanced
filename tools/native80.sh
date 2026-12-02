#!/usr/bin/env bash
# Read-only, sanitized discovery of native config mechanisms. No raw configuration values.
set -Eeuo pipefail
umask 077
OUT=/mnt/d/utr-v80-native-probe.txt
ssh -T -o BatchMode=yes utr 'sh -s' > "$OUT" <<'REMOTE'
set -eu
printf "=== Firmware ===\n"; cat /etc/version
printf "=== Native config key names only ===\n"
awk -F= '$1 ~ /^(dhcpd|dhcpc|dnsmasq|resolv|dns|netconf|wireless|radio|sshd|iptables|route|qos)\./ && $1 ~ /^[A-Za-z0-9_.-]+$/ {print $1}' /tmp/system.cfg | sort -u
printf "=== LAN dnsmasq directive names only ===\n"
for f in /tmp/dnsmasq.conf.d/* /etc/dnsmasq.conf; do
 [ -f "$f" ] || continue
 awk -F= '/^[[:space:]]*#/ {next} {gsub(/^[[:space:]]+|[[:space:]]+$/, "", $1); if($1 ~ /^[A-Za-z0-9_-]+$/) print $1}' "$f"
done | sort -u
printf "=== Available native executables ===\n"
for c in ip tc iwpriv iwconfig dnsmasq wg jq flock timeout syswrapper.sh cfgmtd dropbear passwd; do command -v "$c" || true; done
printf "=== Relevant native files ===\n"
for f in /etc/init.d/dnsmasq /usr/etc/client_alias_note.sh /usr/etc/saved_vpns.sh /usr/etc/utr_api.sh /usr/bin/teleport-client-cli; do [ ! -f "$f" ] || ls -l "$f"; done
printf "=== Native DHCP init implementation references (line numbers only) ===\n"
if [ -f /etc/init.d/dnsmasq ]; then for word in dhcpd dhcp-range dhcp-host dhcp-option resolv-file server=; do printf '%s: ' "$word"; grep -nF "$word" /etc/init.d/dnsmasq | cut -d: -f1 | tr '\n' ' ' || true; printf '\n'; done; fi
REMOTE
printf 'Sanitized discovery report: %s\nReview before sharing.\n' "$OUT"
