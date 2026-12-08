#!/bin/sh
PATH=/usr/sbin:/usr/bin:/sbin:/bin
B=/etc/persistent/utr-enhanced/v05
printf '@@ system\n'; cat /etc/version; uptime; uname -m
printf '@@ memory\n'; grep -E '^(MemTotal|MemAvailable|MemFree):' /proc/meminfo
printf '@@ cpu\n'; head -1 /proc/stat
printf '@@ net\n'; I=$(ip route show table main | awk '/^default/ {for(i=1;i<NF;i++)if($i=="dev"){print $(i+1);exit}}'); case "$I" in eth0|ath4|ath5|usb0) printf '%s %s %s\n' "$I" "$(cat /sys/class/net/$I/statistics/rx_bytes)" "$(cat /sys/class/net/$I/statistics/tx_bytes)";; *) echo unavailable;; esac
printf '@@ settings\n'; cat "$B/settings"
printf '@@ wireless\n'; iwpriv ath0 get_hide_ssid; iwpriv ath1 get_hide_ssid
printf '@@ gro\n'; for i in eth0 eth1; do echo "$i"; ethtool -k "$i" | grep generic-receive-offload; done
printf '@@ vpn\n'; teleport-client-cli status
printf '@@ uplink\n'; ip route show table main | grep '^default'; for i in ath4 ath5; do iwconfig "$i" 2>/dev/null | grep -E 'Access Point:|Bit Rate=|Link Quality=' | sed 's/Encryption key:.*//'; done
printf '@@ clients\n'; for i in ath0 ath1; do echo "$i"; wlanconfig "$i" list sta; done

printf "@@ arp\n"; cat /proc/net/arp
printf '@@ diagnostics\n'; cat /tmp/utr09-health 2>/dev/null || echo 'Awaiting first health sample'
printf '@@ interfaces\n'
for i in eth0 eth1 ath0 ath1 ath4 ath5 usb0 wg0; do
 [ -d /sys/class/net/$i ] || continue
 printf '%s' "$i"
 for k in rx_bytes tx_bytes rx_errors tx_errors rx_dropped tx_dropped; do printf ' %s' "$(cat /sys/class/net/$i/statistics/$k 2>/dev/null)"; done
 printf '\n'
done
printf '@@ radioinfo\n'
for i in ath0 ath1 ath4 ath5; do
 echo "$i"
 iwconfig "$i" 2>/dev/null | awk '/ESSID:/{if(match($0,/ESSID:"[^"]*"/)) print substr($0,RSTART,RLENGTH)} /Frequency:|Link Quality=/{if($0 !~ /Encryption key/) print}'
done
printf '@@ boot\n'; dmesg | grep -E 'wg0: assigned|station associated at aid|wifi[01]: assigned ifindex' | head -12
printf '@@ resources\n'; echo 'Load averages:'; cat /proc/loadavg; echo 'Network backlog:'; cat /proc/sys/net/core/netdev_max_backlog; echo 'Connection tracking entries:'; cat /proc/sys/net/netfilter/nf_conntrack_count 2>/dev/null
printf '@@ healthmode\n'; cat /tmp/utr09-mode 2>/dev/null || echo 'Monitor only'
printf '@@ uptime10\n'; cat /proc/uptime
printf '@@ lease10\n'
for f in /tmp/dhcp.leases /var/lib/misc/dnsmasq.leases; do
 [ -r "$f" ] && awk 'NF>=4 {print $2,$3,$4}' "$f"
done
printf '@@ link10\n'
for i in eth0 eth1; do
 printf '%s ' "$i"; cat /sys/class/net/$i/carrier 2>/dev/null || echo unknown
 printf '%s ' "$i"; cat /sys/class/net/$i/speed 2>/dev/null || echo unknown
done
printf '@@ capacity10\n'; cat /proc/sys/net/netfilter/nf_conntrack_max 2>/dev/null
printf '@@ storage10\n'; df -k /tmp | tail -1
printf '@@ scan11\n'; cat /tmp/utr11-scan 2>/dev/null || true
printf '@@ scanstamp11\n'; cat /tmp/utr11-scanstamp 2>/dev/null || true
printf '@@ recovery11\n'
if grep -qx 'recovery=1' "$B/settings"; then echo 'Enabled (conditional)'; else echo 'Disabled'; fi
cat /tmp/utr11-recovery-event 2>/dev/null || true
printf '@@ portal20\n'
if [ -r /tmp/utr20-portal ]; then cat /tmp/utr20-portal; else echo 'Waiting for native portal status'; fi
printf '@@ ssid20\n'
for i in ath4 ath5; do iwconfig "$i" 2>/dev/null | sed -n '1s/.*ESSID:"\([^"]*\)".*/\1/p' | sed "s/^/$i /"; done
printf '@@ wanip20\n'
I=$(ip route show table main | awk '/^default/ {for(i=1;i<NF;i++)if($i=="dev"){print $(i+1);exit}}')
case "$I" in eth0|ath4|ath5|usb0) ip -4 addr show dev "$I" | awk '/inet /{print $2;exit}';; esac
printf '@@ dns20\n'; awk '/^nameserver /{print $2}' /etc/resolv.conf
printf '@@ ssh20\n'
if netstat -lnt 2>/dev/null | grep -q ':22[[:space:]]'; then echo 'Listening on port 22'; else echo 'Not listening'; fi
# 3.0 display and advanced controls. No raw configuration or keys exposed.
printf '@@ lcm30\n'
/bin/sh /usr/etc/utr_api.sh get-lcm-config 2>/dev/null || echo '{}'
printf '@@ queue30\n'; cat /proc/sys/net/core/netdev_max_backlog 2>/dev/null || true
printf '@@ bench30\n'; if [ -r /tmp/utr30-bench ]; then tail -20 /tmp/utr30-bench; fi
printf '@@ device30\n'; /bin/sh /usr/etc/utr_api.sh get-device-name 2>/dev/null || echo '{}'
printf '@@ power30\n'; if command -v jq >/dev/null; then timeout 3 /usr/etc/utr_api.sh get-low-perf-status 2>/dev/null | jq -c '{supported:(.supported==true),mode:(.mode // .configured_mode // null)}' 2>/dev/null || echo '{}'; else echo '{}'; fi
if [ -r /tmp/utr30-advanced ]; then cat /tmp/utr30-advanced; fi
printf '@@ lan50\n'
awk -F= '$1 ~ /^dhcpd\.[0-9]+\.(devname|start|end|lease_time|netmask|status)$/ || $1=="dhcpd.status" {print}' /tmp/system.cfg
printf '@@ vpnsite50\n'
awk -F= '$1=="teleport.site" || $1=="teleport.status" || $1=="wireguard.profile_name" || $1=="openvpn.profile_name" {print}' /tmp/system.cfg
printf '@@ diag50\n'
if [ -r /tmp/utr50-diag ]; then tail -35 /tmp/utr50-diag; fi
printf '@@ playlist79\n'
if [ -r /etc/persistent/utr-enhanced/v05/playlist79 ]; then head -9 /etc/persistent/utr-enhanced/v05/playlist79; fi
printf '@@ lcdboot94\n'
if [ -f /etc/persistent/utr-enhanced/v05/lcdboot94 ]; then echo enabled; else echo disabled; fi
printf '@@ tunnel80\n'
# Only the fixed WireGuard interface and a fixed route lookup; no client path claim.
addr=$(ip -4 addr show dev wg0 2>/dev/null | awk '$1=="inet" {print $2;exit}') || true
route=$(ip -4 route get 1.1.1.1 2>/dev/null | awk 'NR==1 {for(i=1;i<NF;i++)if($i=="dev"){print $(i+1);exit}}') || true
printf 'address=%s\nroute=%s\n' "$addr" "$route"
printf '@@ guard93\n'
/bin/sh /etc/persistent/utr-enhanced/v05/health09.sh --guard-check 2>/dev/null || true
printf '@@ alias80\n'
if [ -r /etc/persistent/utr-enhanced/v05/aliases80 ]; then head -32 /etc/persistent/utr-enhanced/v05/aliases80; fi
