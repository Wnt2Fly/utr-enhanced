#!/usr/bin/env bash
# Add license texts, application source, and object files beside a runtime tree.
# Does not publish a release, create a tag, upload an asset, or replace the
# published beta.2 third-party archive.
set -euo pipefail
umask 022

if [ "$#" -ne 1 ]; then
  echo "usage: tools/stage-redistribution.sh DEST" >&2
  exit 2
fi

ROOT=$(cd "$(dirname "$0")/.." && pwd)
DEST=$1
CC_BIN=${CC:-arm-linux-gnueabihf-gcc}
HASH=72a889cf65d03aae209cf4dff52984f70a8fbdd53b52d403d09023ae59c9d9ea
URL=https://github.com/Wnt2Fly/utr-enhanced/releases/download/v0.9.0-beta.2/utr-enhanced-beta2-third-party-source.tar.gz

command -v "$CC_BIN" >/dev/null
command -v git >/dev/null
command -v dpkg-query >/dev/null
mkdir -p "$DEST"
DEST=$(cd "$DEST" && pwd)

test "$(dpkg-query -W -f '${Version}' libc6-armhf-cross)" = "2.39-0ubuntu8cross1"
test "$(dpkg-query -W -f '${Version}' libc6-dev-armhf-cross)" = "2.39-0ubuntu8cross1"
test "$(dpkg-query -W -f '${Version}' libgcc-13-dev-armhf-cross)" = "13.3.0-6ubuntu2~24.04.1cross1"
test "$(dpkg-query -W -f '${Version}' linux-libc-dev-armhf-cross)" = "6.8.0-25.25cross1"
test "$(dpkg-query -W -f '${Version}' binutils-arm-linux-gnueabihf)" = "2.42-4ubuntu2.11"

mkdir -p "$DEST/licenses" "$DEST/source" "$DEST/objects"
install -m 0644 "$ROOT/LICENSE" "$DEST/LICENSE"
install -m 0644 "$ROOT/RELINK.md" "$DEST/RELINK.md"
install -m 0644 "$ROOT/THIRD-PARTY-NOTICES.md" "$DEST/THIRD-PARTY-NOTICES.md"

while IFS= read -r name; do
  install -m 0644 "$ROOT/licenses/$name" "$DEST/licenses/$name"
done <<'NOTICES'
DejaVu-copyright.txt
DejaVu-upstream-note.md
LGPL-2.1
GPL-2
GPL-3
glibc-copyright.txt
libgcc-copyright.txt
GLIBC-VERSION-NOTE.md
musl-COPYRIGHT.txt
openssl-1.1-LICENSE.txt
FIRMWARE-LIBRARIES.md
NOTICES

git -C "$ROOT" archive --format=tar.gz --prefix=utr-enhanced-source/ \
  -o "$DEST/source/application-source.tar.gz" HEAD

cat > "$DEST/source/THIRD-PARTY-SOURCE.txt" <<EOF
url: $URL
sha256: $HASH
This file points at the published beta.2 third-party archive. It is not a copy of that archive and it does not replace it.
EOF

compiler_line=$("$CC_BIN" --version | head -n 1)
{
  printf 'compiler: %s\n' "$compiler_line"
  dpkg-query -W -f '${Package} ${Version}\n' \
    gcc-13-arm-linux-gnueabihf \
    libc6-armhf-cross \
    libc6-dev-armhf-cross \
    libgcc-13-dev-armhf-cross \
    linux-libc-dev-armhf-cross \
    binutils-arm-linux-gnueabihf
  printf '%s\n' 'Host toolchain identity for the cross link. Not a router measurement. Not release qualification.'
} > "$DEST/source/TOOLCHAIN.txt"
case "$compiler_line" in
  *13.3.0-6ubuntu2~24.04.1*) ;;
  *) echo "compiler is not Ubuntu 13.3.0-6ubuntu2~24.04.1" >&2; exit 1 ;;
esac

work=$(mktemp -d)
trap 'rm -rf "$work"' EXIT
cp "$ROOT/src/shipped/backend.c" "$ROOT/src/shipped/page.h" \
  "$ROOT/src/shipped/renderer40.h" "$ROOT/src/shipped/font40.h" \
  "$ROOT/web/loop90.h" \
  "$ROOT/src/shipped/gateway.c" "$ROOT/src/shipped/gateway-stub.c" \
  "$work/"
(
  cd "$work"
  "$CC_BIN" -Wall -Wextra -Werror=trigraphs -Os -ffunction-sections -fdata-sections -mcpu=cortex-a7 \
    -c -o "$DEST/objects/backend.o" backend.c
  "$CC_BIN" -Werror=trigraphs -Os -mcpu=cortex-a7 -mfloat-abi=softfp -fno-stack-protector -fno-builtin -fPIE \
    -c -o "$DEST/objects/gateway.o" gateway.c
  "$CC_BIN" -Werror=trigraphs -Os -mcpu=cortex-a7 -mfloat-abi=softfp -fno-stack-protector -fno-builtin -fPIC \
    -c -o "$DEST/objects/gateway-stub.o" gateway-stub.c
)

test -s "$DEST/objects/backend.o"
test -s "$DEST/source/application-source.tar.gz"
echo "Staged notices, source, and objects in $DEST"
