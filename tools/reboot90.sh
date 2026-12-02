#!/usr/bin/env bash
# Controlled reboot test for the already-installed 8.0 development unit.
set -Eeuo pipefail
umask 077
ROOT=$(cd "$(dirname "$0")/.." && pwd)
[[ ${1:-} == --confirm-reboot ]] || { echo 'Usage: reboot90.sh --confirm-reboot (requires local physical recovery access)'; exit 2; }
OUT="$HOME/utr-test-results/reboot90-$(date +%Y%m%d-%H%M%S)-$$"
mkdir -p -m 700 "$OUT"
exec > >(tee "$OUT/report.txt") 2>&1
T=$(mktemp -d); trap 'rm -rf "$T"' EXIT
r(){ ssh -T -o BatchMode=yes -o ConnectTimeout=4 -o ServerAliveInterval=4 -o ServerAliveCountMax=2 utr "$@"; }
sum_creds(){ r 'set -e; files="/etc/persistent/utr-enhanced/v05/auth-token /etc/persistent/utr-enhanced/v05/utr.crt /etc/persistent/utr-enhanced/v05/settings /etc/persistent/utr-enhanced/v05/utr-web.gz /etc/persistent/utr-enhanced/v05/utr-gateway-lan"; if [ -f /etc/persistent/utr-enhanced/v05/auth-secret ]; then files="$files /etc/persistent/utr-enhanced/v05/auth-secret"; fi; sha256sum $files'; }
B=/etc/persistent/utr-enhanced/v05
r 'test "$(id -u)" = 0 && test "$(cat /etc/version)" = BZ.6.6.118 && grep -q "@@ tunnel80" /etc/persistent/utr-enhanced/v05/status.sh' || { echo 'FAIL firmware or SSH preflight'; exit 1; }
# Check the saved credentials/settings match runtime, so reboot cannot silently revert a recent change.
r 'set -e; B=/etc/persistent/utr-enhanced/v05; V=$(mktemp -d /tmp/utr90-verify.XXXXXX); trap '\''rm -rf "$V"'\'' EXIT; cfgmtd -r -f "$V/system.cfg" -p "$V/" >/dev/null 2>&1; for f in auth-token utr.crt settings utr-web.gz utr-gateway-lan health09.sh status.sh tools30.sh action.sh display30.sh; do cmp -s "$B/$f" "$V/persistent/utr-enhanced/v05/$f" || exit 1; done; for f in aliases80 playlist79 lcdboot94 auth-secret; do if [ -e "$B/$f" ] || [ -e "$V/persistent/utr-enhanced/v05/$f" ]; then cmp -s "$B/$f" "$V/persistent/utr-enhanced/v05/$f" || exit 1; fi; done' || { echo 'FAIL runtime differs from saved flash; review and explicitly save desired settings before reboot.'; exit 1; }
echo 'PASS saved settings and credentials match runtime'
r 'B=/etc/persistent/utr-enhanced/v05; for f in auth-token utr.key; do m=$(stat -c %a "$B/$f"); [ "$m" = 600 ] || exit 1; done; if [ -f "$B/auth-secret" ]; then m=$(stat -c %a "$B/auth-secret"); [ "$m" = 600 ] || exit 1; fi' || { echo 'FAIL credential or key mode is not 0600'; exit 1; }
echo 'PASS credential and key modes are 0600'
BOOT94=0
if r 'test -f /etc/persistent/utr-enhanced/v05/lcdboot94'; then BOOT94=1; fi
# Stop custom mode safely; wait for native guard to resume the original processes.
r 'touch /tmp/utr94-boot-once; : > /tmp/utr40-display.stop'
ready=0
for ((i=0;i<30;i++)); do
 if r 'for n in lcm-display ulcmd; do p=$(pidof "$n"); [ -n "$p" ] || exit 1; for i in $p; do grep -Eq "^State:[[:space:]]+[RSDI]" /proc/$i/status || exit 1; done; done; ! pidof utr40-render utr40-guard utr94-boot >/dev/null'; then ready=1; break; fi
 sleep 2
done
((ready)) || { echo 'FAIL native LCD recovery before reboot'; exit 1; }
echo 'PASS native LCD restored before reboot'

r 'cat /proc/sys/kernel/random/boot_id' > "$T/boot"
sum_creds > "$T/checksums"
"$ROOT/tools/backup80.sh"
echo 'Requesting controlled reboot. SSH may disconnect.'
timeout 15s ssh -T -o BatchMode=yes -o ConnectTimeout=4 -o ServerAliveInterval=4 -o ServerAliveCountMax=2 utr 'reboot' || true
ready=0
for ((i=0;i<90;i++)); do
 if ((i%5==0)); then echo "Waiting for new boot (attempt $((i+1))/90)"; fi
 sleep 3
 if r 'cat /proc/sys/kernel/random/boot_id' > "$T/after" 2>/dev/null && [[ -s "$T/after" ]] && ! cmp -s "$T/boot" "$T/after"; then ready=1; break; fi
done
((ready)) || { echo 'FAIL router did not return with a different boot ID. Use local recovery; do not automatically reset.'; exit 1; }
echo 'PASS confirmed new boot and passwordless root SSH'
r 'test "$(id -u)" = 0 && test "$(cat /etc/version)" = BZ.6.6.118'
sum_creds > "$T/after-sums"
cmp -s "$T/checksums" "$T/after-sums" || { echo 'FAIL persisted app/settings changed'; exit 1; }
echo 'PASS persisted application, settings and credentials unchanged'
ready=0
for ((i=0;i<50;i++)); do
 if r 'netstat -lnt | grep -q "192.168.29.1:8443" && netstat -lnt | grep -q "127.0.0.1:8080"' >/dev/null 2>&1; then ready=1; break; fi
 sleep 3
done
((ready)) || { echo 'FAIL application listeners did not restart'; exit 1; }
echo 'PASS application listeners restarted'
if ((BOOT94)); then
 ready=0
 for ((i=0;i<60;i++)); do
  if r 'test -f /tmp/utr94-continuous && pidof utr40-render >/dev/null && pidof utr40-guard >/dev/null'; then ready=1; break; fi
  sleep 3
 done
 ((ready)) || { echo 'FAIL opt-in custom LCD startup; check native display recovery'; exit 1; }
 echo 'PASS opt-in custom LCD renderer and guard active after reboot'
else
 r 'for n in lcm-display ulcmd; do p=$(pidof "$n"); [ -n "$p" ] || exit 1; for i in $p; do grep -Eq "^State:[[:space:]]+[RSDI]" /proc/$i/status || exit 1; done; done; ! pidof utr40-render utr40-guard >/dev/null'
 echo 'PASS native stock LCD processes active'
fi
# Wait for the existing periodic health worker, without applying the rules ourselves.
ready=0
for ((i=0;i<60;i++)); do
 if ((i%5==0)); then echo "Waiting for management protection (attempt $((i+1))/60)"; fi
 if r '/bin/sh /etc/persistent/utr-enhanced/v05/health09.sh --guard-check' 2>/dev/null; then ready=1; break; fi
 sleep 3
done
((ready)) || { echo 'FAIL management protection did not return automatically'; exit 1; }
echo 'PASS IPv4 and IPv6 management protection restored after reboot'
(cd "$ROOT/web" && ./utr-v90-test.sh)
echo 'PASS reboot validation completed. Does not prove WAN isolation or native client forwarding.'
printf 'Report: %s\n' "$OUT/report.txt"
