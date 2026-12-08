#!/bin/sh
PATH=/usr/sbin:/usr/bin:/sbin:/bin
B=/etc/persistent/utr-enhanced/v05
umask 077
# Called by existing 60-second health sampler. No retries without explicit opt-in.
if ! grep -qx 'recovery=1' "$B/settings"; then rm -f /tmp/utr11-fails /tmp/utr11-seen; exit 0; fi
command -v timeout >/dev/null || exit 0
J=$(timeout 5 teleport-client-cli status 2>/dev/null) || exit 0
has(){ printf '%s' "$J" | grep -Eq "$1"; }
has '"success"[[:space:]]*:[[:space:]]*true' || exit 0
if has '"connected"[[:space:]]*:[[:space:]]*true'; then
 touch /tmp/utr11-seen; rm -f /tmp/utr11-fails; exit 0
fi
# Unknown state, captive portal, disabled killswitch, or connection in progress: no retry.
if [ ! -f /tmp/utr11-seen ] || ! has '"connected"[[:space:]]*:[[:space:]]*false' || ! has '"connecting"[[:space:]]*:[[:space:]]*false' || ! has '"internet_state"[[:space:]]*:[[:space:]]*"open"' || ! has '"killswitch_enabled"[[:space:]]*:[[:space:]]*true'; then
 rm -f /tmp/utr11-fails; exit 0
fi
n=$(cat /tmp/utr11-fails 2>/dev/null || echo 0); case "$n" in ''|*[!0-9]*) n=0;; esac
n=$((n+1)); echo "$n" > /tmp/utr11-fails
[ "$n" -ge 3 ] || exit 0
now=$(cut -d. -f1 /proc/uptime); old=$(cat /tmp/utr11-retry 2>/dev/null || echo 0)
case "$old" in ''|*[!0-9]*) old=0;; esac
[ "$old" = 0 ] || [ $((now-old)) -ge 300 ] || exit 0
# Recheck opt-in immediately before acting; serialized against manual controls.
mkdir /tmp/utr11-vpn-lock 2>/dev/null || exit 0
trap 'rmdir /tmp/utr11-vpn-lock' EXIT
grep -qx 'recovery=1' "$B/settings" || exit 0
# Refresh state under the lock to avoid retrying an already restored tunnel.
J=$(timeout 5 teleport-client-cli status 2>/dev/null) || exit 0
has '"connected"[[:space:]]*:[[:space:]]*false' && has '"connecting"[[:space:]]*:[[:space:]]*false' && has '"killswitch_enabled"[[:space:]]*:[[:space:]]*true' && has '"internet_state"[[:space:]]*:[[:space:]]*"open"' || exit 0
echo "$now" > /tmp/utr11-retry; rm -f /tmp/utr11-fails
if timeout 8 teleport-client-cli retry >/dev/null 2>&1; then
 echo "Automatic retry requested at $(date)" > /tmp/utr11-recovery-event
else echo "Automatic retry command failed at $(date)" > /tmp/utr11-recovery-event; fi
