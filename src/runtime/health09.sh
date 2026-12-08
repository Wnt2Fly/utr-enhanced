#!/bin/sh
PATH=/usr/sbin:/usr/bin:/sbin:/bin
# UTR_RC3_GUARD_BEGIN
# Embedded in health09.sh. service.sh calls --guard-only from its listener loop after minute cron starts that loop.
# Native Dropbear is started by firmware init before either call. This block does not run first. See docs/WAN-BOOT-SSH.md.
# A later native firewall flush is repaired only on a later pass of this block.
# No native policy, forwarding rule, DNS listener, or VPN transport is modified. IPv6 is not disabled.
guard93_rules() {
 printf '%s\n' '-N UTR_RC3' '-A UTR_RC3 -i lo -j RETURN' '-A UTR_RC3 -i br-lan -j RETURN' '-A UTR_RC3 -p tcp -m tcp --dport 22 -j DROP' '-A UTR_RC3 -p tcp -m tcp --dport 8080 -j DROP' '-A UTR_RC3 -p tcp -m tcp --dport 8443 -j DROP'
}
guard93_one() {
 g=$1; mode=$2
 command -v "$g" >/dev/null || return 1
 actual=$(guard93_cmd "$g" -S UTR_RC3 2>/dev/null) || actual=''
 if [ "$mode" = remove ]; then
  [ -n "$actual" ] || return 0
  [ "$actual" = "$(guard93_rules)" ] || return 1
  while guard93_cmd "$g" -C INPUT -j UTR_RC3 2>/dev/null; do guard93_cmd "$g" -D INPUT -j UTR_RC3 || return 1; done
  guard93_cmd "$g" -F UTR_RC3 && guard93_cmd "$g" -X UTR_RC3; return
 fi
 if [ -z "$actual" ]; then
  [ "$mode" = apply ] || return 1
  guard93_cmd "$g" -N UTR_RC3 || return 1
  if ! { guard93_cmd "$g" -A UTR_RC3 -i lo -j RETURN && guard93_cmd "$g" -A UTR_RC3 -i br-lan -j RETURN && guard93_cmd "$g" -A UTR_RC3 -p tcp --dport 22 -j DROP && guard93_cmd "$g" -A UTR_RC3 -p tcp --dport 8080 -j DROP && guard93_cmd "$g" -A UTR_RC3 -p tcp --dport 8443 -j DROP; }; then
   guard93_cmd "$g" -F UTR_RC3; guard93_cmd "$g" -X UTR_RC3; return 1
  fi
 fi
 [ "$(guard93_cmd "$g" -S UTR_RC3 2>/dev/null)" = "$(guard93_rules)" ] || return 1
 # Remove only exact owned jumps; never delete by numeric rule position.
 input=$(guard93_cmd "$g" -S INPUT) || return 1
 count=$(printf '%s\n' "$input" | awk '$0=="-A INPUT -j UTR_RC3" {n++} END {print n+0}')
 if [ "$mode" = apply ]; then
  while [ "$count" -gt 1 ]; do
   guard93_cmd "$g" -D INPUT -j UTR_RC3 || return 1
   count=$((count-1))
  done
  first=$(guard93_cmd "$g" -S INPUT | awk '/^-A INPUT / {print;exit}')
  if [ "$first" != '-A INPUT -j UTR_RC3' ]; then
   if guard93_cmd "$g" -C INPUT -j UTR_RC3 2>/dev/null; then guard93_cmd "$g" -D INPUT -j UTR_RC3 || return 1; fi
   guard93_cmd "$g" -I INPUT 1 -j UTR_RC3 || return 1
  fi
 fi
 guard93_cmd "$g" -S INPUT | awk '/^-A INPUT / {n++; if ($0=="-A INPUT -j UTR_RC3") {c++; if(n==1) first=1}} END {exit !(first && c==1)}'
}
# Retry only the xtables lock. Other iptables errors stay immediate.
guard93_cmd() {
 bin=$1; shift
 i=0
 while [ "$i" -lt 5 ]; do
  err=$(mktemp /tmp/utr93-xt.XXXXXX) || return 1
  "$bin" "$@" 2>"$err"
  rc=$?
  if [ "$rc" -eq 0 ]; then rm -f "$err"; return 0; fi
  if ! grep -q 'xtables lock' "$err"; then rm -f "$err"; return "$rc"; fi
  rm -f "$err"
  i=$((i+1))
  [ "$i" -lt 5 ] || return 1
  sleep 1
 done
 return 1
}
guard93() (
 exec 9>/tmp/utr93-guard.lock || exit 1
 command -v flock >/dev/null 2>&1 || exit 1
 i=0
 while [ "$i" -lt 10 ]; do
  flock -n -x 9 && break
  i=$((i+1))
  [ "$i" -lt 10 ] || exit 1
  sleep 1
 done
 rc=0
 for g93 in iptables ip6tables; do
  if guard93_one "$g93" "$1"; then echo "$g93=protected"; else echo "$g93=unverified"; rc=1; fi
 done
 exit "$rc"
)
case "${1:-}" in
 --guard-check) guard93 check; exit $?;;
 --guard-only) guard93 apply; exit $?;;
 --guard-remove) guard93 remove; exit $?;;
esac
# A failed drop is not success. Stop the admin listeners instead of leaving them up.
if ! guard93 apply >/tmp/utr93-guard.log 2>&1; then
 killall utr-web utr-gateway-lan 2>/dev/null || true
 exit 1
fi
# UTR_RC3_GUARD_END
# Fixed targets only. No user-controlled shell arguments.
mkdir /tmp/utr09-lock 2>/dev/null || exit 0
trap 'rmdir /tmp/utr09-lock' EXIT
{
 date
 echo 'Internet ICMP (1.1.1.1):'
 if command -v timeout >/dev/null; then timeout 8 ping -c 2 -W 2 1.1.1.1 2>&1 | tail -4; else echo "Bounded ping unavailable"; fi
 echo 'DNS (example.com):'
 if command -v timeout >/dev/null && command -v nslookup >/dev/null; then
  timeout 5 nslookup example.com 2>&1 | tail -8
 else echo 'Bounded DNS probe unavailable'; fi

} > /tmp/utr09-health.new
mv /tmp/utr09-health.new /tmp/utr09-health
printf 'Monitor only; native Teleport recovery retained\n' > /tmp/utr09-mode
/etc/persistent/utr-enhanced/v05/recovery11.sh
# Native status is sampled asynchronously, not on every browser poll.
if command -v timeout >/dev/null; then
 if timeout 5 /usr/etc/utr_api.sh get-portal-status >/tmp/utr20-portal.new 2>/dev/null; then
  mv /tmp/utr20-portal.new /tmp/utr20-portal
 else rm -f /tmp/utr20-portal.new; fi
fi
# Collect low-frequency diagnostics alongside the established health sampler.
(
 umask 077
 printf '@@ fb30\n'
 for x in /sys/class/graphics/fb*; do [ -d "$x" ] || continue; printf '%s ' "${x##*/}"; cat "$x/name" "$x/virtual_size" "$x/bits_per_pixel" 2>/dev/null | tr '\n' ' '; echo; done
 printf '@@ profiles30\n'
 /bin/sh /usr/etc/saved_vpns.sh --list 2>/dev/null | jq -c '[([.wireguard_profiles[]? | {type:"wireguard",id,name,active,selected}]),([.openvpn_profiles[]? | {type:"openvpn",id,name,active,selected}]),([.teleport_invited_profiles[]? | {type:"teleport",id,name,active,selected}])] | add | map(select((.id|type)=="string" and (.name|type)=="string"))' 2>/dev/null || echo '[]'
 printf '@@ savedwifi30\n'
 /bin/sh /usr/etc/utr_api.sh uplink-saved-networks 2>/dev/null | jq -c '[..|objects|.ssid?|select(type=="string")|.[0:80]]|unique|.[0:50]' 2>/dev/null || echo '[]'
 printf '@@ caps30\n'
 for t in ip iptables ip6tables tc iperf3 ethtool iwpriv wlanconfig dnsmasq wg openvpn; do if command -v "$t" >/dev/null 2>&1; then echo "$t Available"; else echo "$t Not-detected"; fi; done
 printf '@@ routes30\n'; ip -4 route show table all 2>/dev/null | head -80
 printf '@@ rules30\n'; ip rule show 2>/dev/null | head -40
 printf '@@ ipv630\n'; ip -6 route show 2>/dev/null | head -40
 printf '@@ firewall30\n'; iptables -L INPUT -n -v 2>/dev/null | head -50
 printf '@@ qdisc30\n'; if command -v tc >/dev/null 2>&1; then tc qdisc show 2>/dev/null | head -50; fi
 printf '@@ leases30\n'; for f in /tmp/dhcp.leases /var/lib/misc/dnsmasq.leases; do if [ -r "$f" ]; then awk 'NF>=4{print $3,$2,$4}' "$f" | head -100; break; fi; done
 printf '@@ radio30\n'; for i in ath0 ath1; do echo "$i"; for op in get_chwidth get_hide_ssid get_nss get_shortgi get_bintval get_dtim get_ldpc get_ampdu get_amsdu; do iwpriv "$i" "$op" 2>/dev/null || true; done; done
) > /tmp/utr30-advanced.new
mv /tmp/utr30-advanced.new /tmp/utr30-advanced
