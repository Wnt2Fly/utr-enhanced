#!/bin/sh
set -eu
PATH=/usr/sbin:/usr/bin:/sbin:/bin
umask 077
IFS= read -r brightness; IFS= read -r screen; IFS= read -r theme; IFS= read -r motion
IFS= read -r begins; IFS= read -r ends; IFS= read -r wake; IFS= read -r zone
extra=''; if IFS= read -r extra || [ -n "$extra" ]; then exit 1; fi
num(){ case "$1" in ''|*[!0-9]*) return 1;; esac; [ ${#1} -le 3 ] && [ "$1" -ge "$2" ] && [ "$1" -le "$3" ]; }
num "$brightness" 1 100; num "$screen" 20 300; num "$motion" 1 5
case "$theme" in blue|aqua|green|pink|yellow|orange|purple) ;; *) exit 1;; esac
case "$wake" in true|false) ;; *) exit 1;; esac
for t in "$begins" "$ends"; do printf '%s\n' "$t" | grep -Eq '^([01][0-9]|2[0-3]):[0-5][0-9]$' || exit 1; done
[ ${#zone} -le 64 ]; case "$zone" in auto) ;; ''|*[!A-Za-z0-9_+/-]*|/*|*//*|*/|*..*) exit 1;; *) printf '%s\n' "$zone" | grep -Eq '^[A-Za-z_]+(/[A-Za-z0-9_+-]+)+$' || exit 1;; esac
# Native API applies configuration, not arbitrary shell commands.
[ -x /usr/etc/utr_api.sh ]
if pidof utr40-render utr40-guard >/dev/null 2>&1; then exit 1; fi
reply=$(/bin/sh /usr/etc/utr_api.sh set-lcm-config --brightness "$brightness" --screen-timeout "$screen" --theme "$theme" --motion-sensitivity "$motion" --night-mode-begins "$begins" --night-mode-ends "$ends" --raise-to-wakeup "$wake" --timezone "$zone")
printf '%s\n' "$reply" | grep -Eq '"status"[[:space:]]*:[[:space:]]*"success"'
