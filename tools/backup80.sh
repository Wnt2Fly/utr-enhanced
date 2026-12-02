#!/usr/bin/env bash
# Private router configuration and persistent file snapshot. No write to router flash.
set -Eeuo pipefail
umask 077
OUT="$HOME/utr-private-backups/$(date -u +%Y%m%dT%H%M%SZ)-$$"
mkdir -p -m 700 "$OUT"
ssh -T -o BatchMode=yes utr 'cat /etc/version' > "$OUT/firmware.txt"
ssh -T -o BatchMode=yes utr 'cat /tmp/system.cfg' > "$OUT/system.cfg"
ssh -T -o BatchMode=yes utr 'tar -czf - -C /etc persistent' > "$OUT/persistent.tar.gz"
[[ -s "$OUT/system.cfg" && -s "$OUT/firmware.txt" ]]
gzip -t "$OUT/persistent.tar.gz"
tar -tzf "$OUT/persistent.tar.gz" > "$OUT/private-manifest.txt"
(cd "$OUT" && sha256sum firmware.txt system.cfg persistent.tar.gz > SHA256SUMS && sha256sum -c SHA256SUMS)
chmod 600 "$OUT"/*
printf 'Private snapshot verified at %s\nContains credentials and VPN secrets. Do not upload, commit or copy to shared storage. Restore is not automated.\n' "$OUT"
