#!/usr/bin/env bash
# Export only application files, never native firmware or personal settings.
set -Eeuo pipefail
umask 077
OUT=${1:-$HOME/utr-release-artifacts/utr-90-runtime}
[[ ! -e "$OUT" ]] || { echo 'Output exists; select a new directory'; exit 1; }
mkdir -p -m 700 "$OUT/v05"
B=/etc/persistent/utr-enhanced
files=(utr-web.gz utr-gateway-lan status.sh action.sh apply.sh health09.sh scan11.sh recovery11.sh connect20.sh scan20.sh display30.sh tools30.sh)
ssh -T -o BatchMode=yes utr 'test "$(id -u)" = 0 && test "$(cat /etc/version)" = BZ.6.6.118 && grep -q "@@ tunnel80" /etc/persistent/utr-enhanced/v05/status.sh'
for f in "${files[@]}"; do scp -q -O "utr:$B/v05/$f" "$OUT/v05/$f"; done
ssh -T -o BatchMode=yes utr "test -f $B/v05/lcd-recover40.sh" || { echo 'LCD recovery helper is not on the router'; exit 1; }
scp -q -O "utr:$B/v05/lcd-recover40.sh" "$OUT/v05/lcd-recover40.sh"
scp -q -O "utr:$B/service.sh" "$OUT/service.sh"
# Do not export the device-specific v05/service.sh, settings, profiles, keys or certificate.
gzip -t "$OUT/v05/utr-web.gz"
python3 - "$OUT" <<'PYVERSION'
import gzip,sys,pathlib
b=gzip.decompress((pathlib.Path(sys.argv[1])/'v05/utr-web.gz').read_bytes())
assert b'0.9 Beta 4' in b and b'about91' in b, 'Expected 0.9 Beta 4 with About section'
PYVERSION
for f in "$OUT/service.sh" "$OUT/v05/"*.sh; do sh -n "$f"; done
python3 - "$OUT" <<'PY'
import pathlib,gzip,sys,struct
p=pathlib.Path(sys.argv[1]);
for b in (gzip.decompress((p/'v05/utr-web.gz').read_bytes()),(p/'v05/utr-gateway-lan').read_bytes()):
 assert b[:6]==b'\x7fELF\x01\x01' and struct.unpack_from('<H',b,18)[0]==40, 'Not ARM ELF'
PY
(cd "$OUT" && sha256sum service.sh v05/* > SHA256SUMS && sha256sum -c SHA256SUMS)
echo 'Exported application-only runtime. Review source and redistribution rights before publishing.'
printf 'Private review directory: %s\n' "$OUT"
