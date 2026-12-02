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
B=/etc/persistent/utr-enhanced/v05
r 'test "$(id -u)" = 0 && test "$(cat /etc/version)" = BZ.6.6.118 && grep -q "@@ tunnel80" /etc/persistent/utr-enhanced/v05/status.sh && ! pidof utr40-render utr40-guard >/dev/null'
# Check the saved credentials/settings match runtime, so reboot cannot silently revert a recent change.
r 'set -e; B=/etc/persistent/utr-enhanced/v05; V=$(mktemp -d /tmp/utr90-verify.XXXXXX); trap '\''rm -rf "$V"'\'' EXIT; cfgmtd -r -f "$V/system.cfg" -p "$V/" >/dev/null 2>&1; for f in auth-token utr.crt settings utr-web.gz utr-gateway-lan; do cmp -s "$B/$f" "$V/persistent/utr-enhanced/v05/$f" || exit 1; done; for f in aliases80 playlist79; do if [ -e "$B/$f" ] || [ -e "$V/persistent/utr-enhanced/v05/$f" ]; then cmp -s "$B/$f" "$V/persistent/utr-enhanced/v05/$f" || exit 1; fi; done' || { echo 'FAIL runtime differs from saved flash; review and explicitly save desired settings before reboot.'; exit 1; }
echo 'PASS saved settings and credentials match runtime'
r 'cat /proc/sys/kernel/random/boot_id' > "$T/boot"
r 'sha256sum /etc/persistent/utr-enhanced/v05/auth-token /etc/persistent/utr-enhanced/v05/utr.crt /etc/persistent/utr-enhanced/v05/settings /etc/persistent/utr-enhanced/v05/utr-web.gz /etc/persistent/utr-enhanced/v05/utr-gateway-lan' > "$T/checksums"
"$ROOT/tools/backup80.sh"
echo 'Requesting controlled reboot. SSH may disconnect.'
r 'reboot' || true
ready=0
for ((i=0;i<90;i++)); do
 sleep 3
 if r 'cat /proc/sys/kernel/random/boot_id' > "$T/after" 2>/dev/null && [[ -s "$T/after" ]] && ! cmp -s "$T/boot" "$T/after"; then ready=1; break; fi
done
((ready)) || { echo 'FAIL router did not return with a different boot ID. Use local recovery; do not automatically reset.'; exit 1; }
echo 'PASS confirmed new boot and passwordless root SSH'
r 'test "$(id -u)" = 0 && test "$(cat /etc/version)" = BZ.6.6.118'
r 'sha256sum /etc/persistent/utr-enhanced/v05/auth-token /etc/persistent/utr-enhanced/v05/utr.crt /etc/persistent/utr-enhanced/v05/settings /etc/persistent/utr-enhanced/v05/utr-web.gz /etc/persistent/utr-enhanced/v05/utr-gateway-lan' > "$T/after-sums"
cmp -s "$T/checksums" "$T/after-sums" || { echo 'FAIL persisted app/settings changed'; exit 1; }
echo 'PASS persisted application, settings and credentials unchanged'
ready=0
for ((i=0;i<50;i++)); do
 if r 'netstat -lnt | grep -q "192.168.29.1:8443" && netstat -lnt | grep -q "127.0.0.1:8080"' >/dev/null 2>&1; then ready=1; break; fi
 sleep 3
done
((ready)) || { echo 'FAIL application listeners did not restart'; exit 1; }
echo 'PASS application listeners restarted'
r 'for n in lcm-display ulcmd; do p=$(pidof "$n"); [ -n "$p" ] || exit 1; for i in $p; do grep -Eq "^State:[[:space:]]+[RSDI]" /proc/$i/status || exit 1; done; done; ! pidof utr40-render utr40-guard >/dev/null'
echo 'PASS native stock LCD processes active'
(cd "$ROOT/web" && ./utr-v90-test.sh)
echo 'PASS reboot validation completed. Does not prove WAN isolation or native client forwarding.'
printf 'Report: %s\n' "$OUT/report.txt"
