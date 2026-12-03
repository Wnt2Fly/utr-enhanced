#!/bin/sh
# Stop and start the UTR service watchdog as exactly one process.
# A pid file is not identity. Firewall rules are left in place.
set -eu
WD_PROC=${WD_PROC:-/proc}
WD_PID=${WD_PID:-/var/run/utr-enhanced.pid}
WD_TIMEOUT=${WD_TIMEOUT:-20}
WD_SERVICE=${WD_SERVICE:-/etc/persistent/utr-enhanced/service.sh}

wd_kill() { ${WD_KILL:-kill} "$@"; }
wd_sleep() { ${WD_SLEEP:-sleep} "$@"; }
wd_killall() { ${WD_KILLALL:-killall} "$@"; }

# A watchdog is a short-lived argv whose command is service.sh itself.
# The installer's own shell mentions that path inside a long -c script and is not one.
wd_is() {
 pid=$1
 [ "$pid" = "$$" ] && return 1
 [ "$pid" = "${PPID:-}" ] && return 1
 cmdf=$WD_PROC/$pid/cmdline
 [ -r "$cmdf" ] || return 1
 raw=$(tr '\0' ' ' < "$cmdf" 2>/dev/null || true)
 [ "${#raw}" -le 180 ] || return 1
 case "$raw" in
  *"-n "*|*"-c "*|*"-lc "*) return 1;;
 esac
 case "$raw" in
  *"/etc/persistent/utr-enhanced/service.sh"*|*"/etc/persistent/utr-enhanced/v05/service.sh"*) return 0;;
 esac
 return 1
}

wd_list() {
 for dir in "$WD_PROC"/[0-9]*; do
  [ -d "$dir" ] || continue
  pid=${dir##*/}
  if wd_is "$pid"; then printf '%s\n' "$pid"; fi
 done
}

wd_count() {
 wd_list | wc -l | tr -d '[:space:]'
}

wd_stop() {
 i=0
 while [ "$i" -lt "$WD_TIMEOUT" ]; do
  pids=$(wd_list || true)
  if [ -z "$pids" ]; then rm -f "$WD_PID"; return 0; fi
  for pid in $pids; do
   wd_is "$pid" || continue
   wd_kill -TERM "$pid" 2>/dev/null || true
  done
  wd_sleep 1
  i=$((i+1))
 done
 pids=$(wd_list || true)
 if [ -z "$pids" ]; then rm -f "$WD_PID"; return 0; fi
 echo 'Watchdog did not stop' >&2
 return 1
}

wd_start() {
 if [ "$(wd_count)" != 0 ]; then
  echo 'Refusing to start a second watchdog' >&2
  return 1
 fi
 rm -f "$WD_PID"
 if [ -n "${WD_START:-}" ]; then
  sh -c "$WD_START"
 else
  nohup "$WD_SERVICE" >/tmp/utr-enhanced.log 2>&1 </dev/null &
 fi
 i=0
 while [ "$i" -lt "$WD_TIMEOUT" ]; do
  c=$(wd_count)
  if [ "$c" = 1 ]; then return 0; fi
  wd_sleep 1
  i=$((i+1))
  c=$(wd_count)
  if [ "$c" = 1 ]; then return 0; fi
  if [ "$c" -gt 1 ]; then
   echo 'More than one watchdog' >&2
   return 1
  fi
 done
 echo 'Watchdog did not start' >&2
 return 1
}

wd_restart() {
 wd_stop
 wd_killall utr-web utr-gateway-lan 2>/dev/null || true
 wd_start
}

case "${1:-}" in
 stop) wd_stop;;
 start) wd_start;;
 restart) wd_restart;;
 *) echo 'Usage: watchdog90.sh stop|start|restart' >&2; exit 2;;
esac
