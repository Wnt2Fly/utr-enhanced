#!/bin/sh
set -eu
PATH=/usr/sbin:/usr/bin:/sbin:/bin
umask 077
extra=''
end_input(){ if IFS= read -r extra || [ -n "$extra" ]; then exit 1; fi; }
case "${1:-}" in
 profile)
  IFS= read -r type; IFS= read -r id
  case "$type" in wireguard|openvpn|teleport) ;; *) exit 1;; esac
  case "$id" in ''|*[!0-9]*) exit 1;; esac
  [ ${#id} -le 10 ] || exit 1
  arr="${type}_profiles"; [ "$type" != teleport ] || arr=teleport_invited_profiles
  file=/etc/persistent/vpn_profiles/profiles.json
  [ -f "$file" ] || exit 1
  op=connect
  if IFS= read -r op; then case "$op" in rename|delete) ;; *) exit 1;; esac; else op=connect; fi
  name=''
  if [ "$op" = rename ]; then IFS= read -r name; printf '%s\n' "$name" | grep -Eq '^[A-Za-z0-9][A-Za-z0-9 ._-]{0,63}$' || exit 1; fi
  end_input
  if [ "$op" = connect ]; then
    jq -e --arg a "$arr" --arg i "$id" 'any(.[$a][]; .id==$i)' "$file" >/dev/null || exit 1
    /bin/sh /usr/etc/saved_vpns.sh --connect "$type" "$id" | jq -e '.status=="success"' >/dev/null
  else
    # Same advisory lock as native writers. Never edit selected or active profiles.
    (
      flock -x 9
      case "$type" in teleport) key=teleport.site;; *) key="$type.profile_name";; esac
      chosen=$(awk -F= -v k="$key" '$1==k {sub(/^[^=]*=/, ""); print; exit}' /tmp/system.cfg)
      jq -e --arg a "$arr" --arg i "$id" --arg c "$chosen" '([.[$a][]|select(.id==$i)]|length)==1 and any(.[$a][]; .id==$i and (.active!=true) and (.selected!=true) and .name!=$c)' "$file" >/dev/null || exit 1
      tmp=$(mktemp /etc/persistent/vpn_profiles/.utr-edit.XXXXXX)
      trap 'rm -f "$tmp"' EXIT
      if [ "$op" = rename ]; then
        b64=$(printf %s "$name" | base64 | tr -d '\n')
        jq --arg a "$arr" --arg i "$id" --arg n "$name" --arg b "$b64" '.[$a] |= map(if .id==$i then .name=$n | .name_base64=$b else . end)' "$file" > "$tmp"
      else
        jq --arg a "$arr" --arg i "$id" '.[$a] |= map(select(.id!=$i))' "$file" > "$tmp"
      fi
      chmod 600 "$tmp"; mv "$tmp" "$file"
    ) 9>/var/run/vpn_list.lock
  fi;;
 device)
  IFS= read -r name
  if [ "$name" = alias ]; then
    IFS= read -r mac; IFS= read -r label; end_input
    printf '%s\n' "$mac" | grep -Eq '^([0-9a-f]{2}:){5}[0-9a-f]{2}$' || exit 1
    if [ "$label" != - ]; then printf '%s\n' "$label" | grep -Eq '^[A-Za-z0-9][A-Za-z0-9 ._-]{0,39}$' || exit 1; fi
    B=/etc/persistent/utr-enhanced/v05
    (
      flock -x 9
      tmp=$(mktemp "$B/.alias80.XXXXXX"); trap 'rm -f "$tmp"' EXIT
      if [ -f "$B/aliases80" ]; then awk -F '\t' -v m="$mac" '$1!=m' "$B/aliases80" > "$tmp"; fi
      if [ "$label" != - ]; then [ "$(wc -l < "$tmp")" -lt 32 ] || exit 1; printf '%s\t%s\n' "$mac" "$label" >> "$tmp"; fi
      chmod 600 "$tmp"; mv "$tmp" "$B/aliases80"
    ) 9>/tmp/utr80-alias.lock
    exit 0
  fi
  if [ "$name" = lcdboot94 ]; then
    IFS= read -r enabled; end_input
    B=/etc/persistent/utr-enhanced/v05
    case "$enabled" in
      1) [ -s "$B/playlist79" ] || exit 1; touch /tmp/utr94-boot-once; : > "$B/lcdboot94";;
      0) rm -f "$B/lcdboot94";;
      *) exit 1;;
    esac
    exit 0
  fi
  if [ "$name" = password ]; then
    IFS= read -r password; end_input
    printf '%s\n' "$password" | grep -Eq '^[A-Za-z0-9._-]{24,64}$' || exit 1
    B=/etc/persistent/utr-enhanced/v05
    tmp=$(mktemp "$B/.auth79.XXXXXX")
    trap 'rm -f "$tmp"' EXIT
    printf 'admin:%s' "$password" | base64 | tr -d '\n' > "$tmp"
    chmod 600 "$tmp"
    [ "$(wc -c < "$tmp")" -ge 40 ] && [ "$(wc -c < "$tmp")" -le 100 ] || exit 1
    mv "$tmp" "$B/auth-token"
    exit 0
  fi
  end_input
  printf '%s\n' "$name" | grep -Eq '^[A-Za-z0-9_. -]{1,16}$' || exit 1
  reply=$(timeout 15 /usr/etc/utr_api.sh set-device-name "$name")
  printf '%s\n' "$reply" | grep -Eq '"status"[[:space:]]*:[[:space:]]*"success"';;
 benchmark)
  IFS= read -r host
  if [ "$host" = diagnostic ]; then
    IFS= read -r pinghost; IFS= read -r dnshost; end_input
    for h in "$pinghost" "$dnshost"; do printf '%s\n' "$h" | grep -Eq '^[A-Za-z0-9][A-Za-z0-9.-]{0,99}$' || exit 1; done
    mkdir /tmp/utr50-diag-lock 2>/dev/null || exit 1
    printf 'Running router connectivity checks...\n' > /tmp/utr50-diag
    (
      trap 'rmdir /tmp/utr50-diag-lock 2>/dev/null || true' EXIT
      { date; echo '=== Default IPv4 route ==='; ip -4 route show default; printf '=== ICMP test (%s) ===\n' "$pinghost"; timeout 8 ping -c 3 -W 2 "$pinghost" || true; printf '=== DNS resolution (%s) ===\n' "$dnshost"; timeout 8 nslookup "$dnshost" || true; } > /tmp/utr50-diag.new 2>&1
      mv /tmp/utr50-diag.new /tmp/utr50-diag
    ) </dev/null >/dev/null 2>&1 &
    exit 0
  fi
  IFS= read -r streams; IFS= read -r direction; end_input
  printf '%s\n' "$host" | awk -F. 'NF==4{ok=1;for(i=1;i<=4;i++)if($i!~/^(0|[1-9][0-9]?[0-9]?)$/ || $i>255)ok=0;if(ok&&($1==10||($1==172&&$2>=16&&$2<=31)||($1==192&&$2==168)))yes=1}END{exit !yes}' || exit 1
  case "$streams" in 1|4) ;; *) exit 1;; esac
  case "$direction" in send|receive) ;; *) exit 1;; esac
  command -v iperf3 >/dev/null; command -v timeout >/dev/null
  mkdir /tmp/utr30-bench-lock 2>/dev/null || exit 1
  printf 'Benchmark running; results appear after approximately 10 seconds.\n' > /tmp/utr30-bench
  (
   trap 'rmdir /tmp/utr30-bench-lock 2>/dev/null || true' EXIT
   if [ "$direction" = receive ]; then timeout 20 iperf3 -c "$host" -p 5201 -t 10 -P "$streams" -R -i 0 > /tmp/utr30-bench.new 2>&1 || true
   else timeout 20 iperf3 -c "$host" -p 5201 -t 10 -P "$streams" -i 0 > /tmp/utr30-bench.new 2>&1 || true; fi
   mv /tmp/utr30-bench.new /tmp/utr30-bench
  ) </dev/null >/dev/null 2>&1 &;;
 *) exit 1;;
esac
