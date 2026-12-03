#!/bin/sh
# Resume native LCD processes when custom rendering has been abandoned.
# The persistent service watchdog runs this every pass. Runtime state stays
# in /tmp. This script does not change firewall or network rules.
set -eu
umask 077
LCD_PROC=${LCD_PROC:-/proc}
LCD_LOCK=${LCD_LOCK:-/tmp/utr40-display.lock}
LCD_OWN=${LCD_OWN:-/tmp/utr40-owned}
LCD_CONT=${LCD_CONT:-/tmp/utr94-continuous}
LCD_STOP=${LCD_STOP:-/tmp/utr40-display.stop}
LCD_PLAY=${LCD_PLAY:-/etc/persistent/utr-enhanced/v05/playlist79}
LCD_WEB=${LCD_WEB:-/tmp/utr-web}
LCD_KILL=${LCD_KILL:-kill}

command -v flock >/dev/null 2>&1 || exit 0
exec 9>>"$LCD_LOCK" || exit 0
# The renderer and its guard hold this same exclusive lock while either is alive.
if ! flock -n 9; then
 exec 9>&-
 exit 0
fi

lcd_num() {
 case $1 in ''|*[!0-9]*) return 1;; esac
}

lcd_read() {
 lcd_comm=; lcd_state=; lcd_start=
 statf=$LCD_PROC/$1/stat
 [ -r "$statf" ] || return 1
 line=$(cat "$statf") || return 1
 case $line in *"("*")"*) ;; *) return 1;; esac
 comm=${line#*(}
 comm=${comm%%)*}
 rest=${line##*)}
 set -- $rest
 [ "$#" -ge 20 ] || return 1
 lcd_num "${20}" || return 1
 lcd_comm=$comm
 lcd_state=$1
 lcd_start=${20}
}

lcd_alive() {
 for dir in "$LCD_PROC"/[0-9]*; do
  [ -d "$dir" ] || continue
  pid=${dir##*/}
  lcd_read "$pid" || continue
  [ "$lcd_state" = Z ] && continue
  [ "$lcd_comm" = "$1" ] && return 0
 done
 return 1
}

lcd_running() {
 want=$1
 found=0
 st=
 for dir in "$LCD_PROC"/[0-9]*; do
  [ -d "$dir" ] || continue
  pid=${dir##*/}
  lcd_read "$pid" || continue
  [ "$lcd_comm" = "$want" ] || continue
  found=$((found + 1))
  st=$lcd_state
 done
 [ "$found" -eq 1 ] || return 1
 [ "$st" = T ] && return 1
 [ "$st" = Z ] && return 1
 return 0
}

lcd_signal() {
 name=$1; pid=$2; start=$3
 lcd_read "$pid" || return 0
 [ "$lcd_comm" = "$name" ] && [ "$lcd_start" = "$start" ] && [ "$lcd_state" = T ] || return 0
 "$LCD_KILL" -CONT "$pid" || true
 lcd_read "$pid" || return 0
 if [ "$lcd_comm" = "$name" ] && [ "$lcd_start" = "$start" ] && [ "$lcd_state" = T ]; then
  pending=1
 fi
}

pending=0
relaunch=0
if [ -f "$LCD_OWN" ]; then
 valid=1
 count=0
 n1=; p1=; s1=; n2=; p2=; s2=
 while IFS= read -r line || [ -n "$line" ]; do
  [ -n "$line" ] || continue
  set -- $line
  [ "$#" -eq 3 ] || valid=0
  [ "$valid" -eq 1 ] || break
  lcd_num "$2" || valid=0
  lcd_num "$3" || valid=0
  [ "$2" -gt 1 ] 2>/dev/null || valid=0
  case $1 in lcm-display|ulcmd) ;; *) valid=0;; esac
  [ "$valid" -eq 1 ] || break
  count=$((count + 1))
  if [ "$count" -eq 1 ]; then n1=$1; p1=$2; s1=$3
  elif [ "$count" -eq 2 ]; then n2=$1; p2=$2; s2=$3
  else valid=0; break; fi
 done < "$LCD_OWN"
 pair="$n1 $n2"
 case $pair in
  'lcm-display ulcmd'|'ulcmd lcm-display') ;;
  *) valid=0;;
 esac
 if [ "$valid" -ne 1 ] || [ "$count" -ne 2 ]; then
  rm -f "$LCD_OWN"
 else
  lcd_signal "$n1" "$p1" "$s1"
  lcd_signal "$n2" "$p2" "$s2"
  [ "$pending" -eq 0 ] && rm -f "$LCD_OWN"
 fi
fi

if [ "$pending" -eq 0 ] && [ -f "$LCD_STOP" ]; then
 rm -f "$LCD_CONT" "$LCD_STOP"
elif [ "$pending" -eq 0 ] && [ -f "$LCD_CONT" ] && [ ! -s "$LCD_PLAY" ]; then
 rm -f "$LCD_CONT"
elif [ "$pending" -eq 0 ] && [ -f "$LCD_CONT" ] && [ -s "$LCD_PLAY" ]; then
 if lcd_running lcm-display && lcd_running ulcmd \
  && ! lcd_alive utr40-render && ! lcd_alive utr40-guard && ! lcd_alive utr94-boot; then
  relaunch=1
 fi
fi

exec 9>&-
if [ "$relaunch" -eq 1 ]; then
 if [ -n "${LCD_RELAUNCH:-}" ]; then
  sh -c "$LCD_RELAUNCH" || true
 elif [ -x "$LCD_WEB" ]; then
  "$LCD_WEB" --lcd-continue || true
 fi
fi
exit 0
