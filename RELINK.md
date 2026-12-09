# Relinking and third-party notices

This is the prominent notice for a build of this tree. It is not a certification. It is not release-qualified. The host commands below are simulated. They are not physical hardware, and they do not replace the published `v0.9.0-beta.2` or `v0.9.0-beta.3` archives.

`utr-web` is statically linked with the GNU C Library and with GCC runtime objects from the armhf cross toolchain. The library in that executable is free software under the GNU Lesser General Public License, version 2.1 or, at your option, any later version, together with the other notices in `licenses/glibc-copyright.txt`. A copy of the LGPL-2.1 text is `licenses/LGPL-2.1`. The GCC objects this link actually uses are under GPL-3.0 with the GCC Runtime Library Exception 3.1, as stated in `licenses/libgcc-copyright.txt` and `licenses/GPL-3`.

You may modify this program for your own use and reverse engineer it to debug such modifications.

The gateway is not linked with GNU libc. It loads firmware musl and dlopens firmware OpenSSL. Those libraries are not redistributed. See `licenses/resident-libraries.md`.

## Stale glibc banner

`licenses/glibc-copyright.txt` is the Ubuntu `debian/copyright` from glibc `2.39-0ubuntu8`, copied whole. Its first line still says version 2.23. That banner is stale. The linked package is `libc6-armhf-cross` `2.39-0ubuntu8cross1`. See `licenses/GLIBC-VERSION-NOTE.md`. Do not replace the copyright file.

## Compiler lines

The backend link, unchanged except for the text compiled into the binary, is:

```text
arm-linux-gnueabihf-gcc -Wall -Wextra -Werror=trigraphs -static -Os -ffunction-sections -fdata-sections -Wl,--gc-sections -s -mcpu=cortex-a7 -o utr-web backend.c
```

The gateway link is:

```text
arm-linux-gnueabihf-gcc -Werror=trigraphs -Os -s -mcpu=cortex-a7 -mfloat-abi=softfp -fno-stack-protector -fno-builtin -fPIE -pie -Wl,-z,now -nostdlib -Wl,-e,_start -Wl,--dynamic-linker=/lib/ld-musl-arm.so.1 -o utr-gateway-lan gateway.c gateway-stub.so
```

## Toolchain pins for this tree's host build

- `arm-linux-gnueabihf-gcc` (Ubuntu 13.3.0-6ubuntu2~24.04.1) 13.3.0
- `libc6-armhf-cross` and `libc6-dev-armhf-cross` `2.39-0ubuntu8cross1`
- `libgcc-13-dev-armhf-cross` `13.3.0-6ubuntu2~24.04.1cross1`
- `linux-libc-dev-armhf-cross` `6.8.0-25.25cross1`
- `binutils-arm-linux-gnueabihf` `2.42-4ubuntu2.11`
- Python `zopfli` `0.4.3` when it is installed; otherwise `gzip -n -9`

The installed `libc6-armhf-cross` `2.39-0ubuntu8cross1` package reports `Source: cross-toolchain-base (68ubuntu5)` and `Built-Using: binutils (= 2.42-4ubuntu2), linux (= 6.8.0-25.25), gcc-13 (= 13.2.0-23ubuntu4), glibc (= 2.39-0ubuntu8)`. The Built-Using gcc is the compiler that built that cross libc. It is not the 13.3.0 compiler that compiles this application. What that relationship does and does not prove is in the packaging section below.

## Corresponding source

The glibc, GCC, and cross-toolchain sources are the already published beta.2 archive. This tree does not replace it.

https://github.com/Wnt2Fly/utr-enhanced/releases/download/v0.9.0-beta.2/utr-enhanced-beta2-third-party-source.tar.gz

SHA-256: `72a889cf65d03aae209cf4dff52984f70a8fbdd53b52d403d09023ae59c9d9ea`

Application source for a build is `git archive` of the commit that produced it, packed as `source/application-source.tar.gz`. Application object files are `objects/backend.o`, `objects/gateway.o`, and `objects/gateway-stub.o`. `backend.o` is the work that uses the library, before `libc.a` is linked. `tools/stage-redistribution.sh` stages those files. It does not upload anything.

## Dashboard source delta

The About text and the displayed label are compiled into `utr-web` through `page.h`, which the installer generates from the dashboard HTML. Changing them changes the backend hash. The login footer is compiled into `utr-gateway-lan`. That label change is one character, so the login page length stays 3042 bytes and the `Content-Length` stays 3042. The gateway hash still changes.

Before:

```text
<title>UTR Enhanced 0.9 Beta 3</title>
Local administration · 0.9 Beta 3
<h3>About UTR Enhanced</h3><p>0.9 Beta 3</p><p>Independent local administration and LCD customization for UniFi Travel Router.</p><p>Copyright © 2026 Todd McCartney · Original project code: MIT license. Third-party components retain their own terms.</p>
login footer: UTR Enhanced 0.9 Beta 3
```

After:

```text
<title>UTR Enhanced 0.9 Beta 4</title>
Local administration · 0.9 Beta 4
<h3>About UTR Enhanced</h3><p>0.9 Beta 4</p><p>Independent local administration and LCD customization for UniFi Travel Router. This 0.9 Beta 4 label is not a published release.</p><p>Copyright © 2026 Todd McCartney. Original project code: MIT license. This program contains the GNU C Library. The library is free software under the GNU Lesser General Public License, version 2.1 or (at your option) any later version. A copy is distributed with the program as LGPL-2.1. The license is published at https://www.gnu.org/licenses/old-licenses/lgpl-2.1.html. You may modify this program for your own use and reverse engineer it to debug such modifications. Other third-party components retain their own terms.</p>
login footer: UTR Enhanced 0.9 Beta 4
```

The label `0.9 Beta 4` is not a published release.

## Hashes

These validated bytes stay historical evidence. This tree does not rebuild them, and a notice-only packing of them would still be those binaries:

| File | SHA-256 |
|---|---|
| `utr-web` | `b77449510b76bff18fa07c44f41e359993f66e850e5c67a82433dd799804faab` |
| `utr-web.gz` | `a30ac551409e8c3a20066eaa2c53e5aef164acbc5858813dae3924ac8aa7fd57` |
| `utr-gateway-lan` | `0e18a2a115360b7e669e0b6482ea622eddf8d025b98e2bfab5c0464560ce397d` |

Host rebuild of this tree after the About text and version-label change, on Ubuntu 24.04, with the pins above and `zopfli` 0.4.3. Simulated. Not physical hardware. Not release-qualified. Not the validated runtime.

| File | SHA-256 |
|---|---|
| `utr-web` | `bbf4a04a5a69644a1a2911564069bf985afcbdb55cf08e6ee362cf90827e3525` |
| `utr-web.gz` | `df86d2aac6e3bf13cac54f8daac31b4ad15f244050739a785346a453ce96ecf5` |
| `utr-gateway-lan` | `728db0dcc5f6336dbdd1426a90ec2160556e03fd8174c759a47d0e4d53f71faa` |

A second host build that matches these hashes would be reproducibility on that host. It would still not be release qualification.

`src/shipped/backend.c` is unchanged. The backend bytes change because `src/shipped/page.h` changed. That header is the captured dashboard HTML from `web/utr-v90-install.sh`, also stored as `src/shipped/index.html`. The gateway bytes change because `web/login90.html` changed one character, `Beta 3` to `Beta 4`, and that footer is captured into `src/shipped/gateway.c`. `Content-Length` stays 3042. `src/runtime/service.sh` and `src/runtime/apply.sh` are unchanged.

Compared with the physically validated runtime, on the simulated host rebuild above:

| File | Validated SHA-256 | This rebuild | Result |
|---|---|---|---|
| `service.sh` | `bf44b073ca226f3f95f16c506011f365424b404bb966f92885275b7a44ddbb62` | same | match |
| `apply.sh` | `304c020dcb06b664fbad76fadb36d49f597160d64195935d2bb1c4ace01b0bae` | same | match |
| `utr-gateway-lan` | `0e18a2a115360b7e669e0b6482ea622eddf8d025b98e2bfab5c0464560ce397d` | `728db0dcc5f6336dbdd1426a90ec2160556e03fd8174c759a47d0e4d53f71faa` | differs |

The gateway difference is that label character. It was not rewritten to recover the validated hash. The validated gateway, `service.sh`, and `apply.sh` hashes stay historical evidence.

## Modified-library demonstration

The demonstration starts from the third-party archive above. `dpkg-source -x` unpacked glibc `2.39-0ubuntu8` and applied that source package's Debian patch series. The `.dsc` signature is verified below. The unpack did not apply `cross-toolchain-base`'s `glibc-updates.diff`. This is a modified rebuild of the glibc source package, not a rebuild of `cross-toolchain-base`, and not a byte copy of the installed `libc6-armhf-cross` objects.

`__libc_start_main` in `csu/libc-start.c` was changed so that it writes `UTR-GLIBC-MODIFIED` to stderr before calling `main`. That function is called from `crt1.o` in this static backend. The host compiler was passed `-D_DISTRO_EVADE_TIME_BITS` because Ubuntu's armhf GCC 13.3 otherwise defines `_TIME_BITS` and `_FILE_OFFSET_BITS`, which this glibc build does not accept. Configure used `--host=arm-linux-gnueabihf` and the installed armhf headers. The relink used the backend command line with `-B` pointed at the built `crt1.o`, `crti.o`, `crtn.o`, and `libc.a`, plus a map file.

That host run finished. The map names the built `libc.a(libc-start.o)`, `crt1.o`, `crti.o`, and `crtn.o`. It does not name `/usr/arm-linux-gnueabihf/lib/libc.a` or the system `crt1.o`. `qemu-arm-static` ran the executable until a three-second timeout (exit 124) after stderr contained `UTR-GLIBC-MODIFIED`. The process had entered the backend and was still running when the timeout stopped it. The notice rebuild does not contain that marker.

The demonstration binary is not in git. It is not the validated runtime and it is not the notice rebuild above. SHA-256 `9f4800fe4a2ac55ccb512554a4e4297f69065797b6320e3a0141f753cee4337b`, 517492 bytes, static ARM ELF, stripped. Simulated. Not physical hardware. Not release-qualified.

## Source packaging relationship

Proved on the host that installed `libc6-armhf-cross` `2.39-0ubuntu8cross1`:

- `dpkg-query` reports `Source: cross-toolchain-base (68ubuntu5)` for both `libc6-armhf-cross` and `libc6-dev-armhf-cross`.
- The same package's `Built-Using` field names `glibc (= 2.39-0ubuntu8)`.
- `/usr/share/doc/libc6-armhf-cross/copyright` is byte-identical to `licenses/glibc-copyright.txt` and to the notice inside the third-party archive.
- `cross-toolchain-base` `68ubuntu5` is a native source package. Its `debian/rules` set `DEB_VER_GLIBC` from `/usr/src/glibc/debian/changelog` and set the binary version to that string plus `cross` plus a counter from `debian/new_cross_version.sh`. The installed version `2.39-0ubuntu8cross1` is that form.
- Those rules unpack the glibc orig tarball, apply `debian/patches/glibc/ubuntu`, and, when the glibc version is less than or equal to `2.39-0ubuntu8`, also apply `debian/patches/glibc-updates.diff`. Both patch sets are inside `cross-toolchain-base_68ubuntu5.tar.xz` in the third-party archive. The Build-Depends line is `glibc-source (>= 2.39-0ubuntu7~)`, which accepts `2.39-0ubuntu8` and does not by itself pin that exact revision.
- The `68ubuntu5` changelog entry does not itself name glibc `2.39-0ubuntu8`. The previous entry, `68ubuntu4`, says it built using glibc `2.39-0ubuntu7`. The installed binary's version and `Built-Using` field are the evidence that the build which produced this `cross1` package read glibc `2.39-0ubuntu8`.
- The third-party archive contains `glibc_2.39-0ubuntu8.dsc`, `glibc_2.39.orig.tar.xz`, `glibc_2.39.orig.tar.xz.asc`, and `glibc_2.39-0ubuntu8.debian.tar.xz`. Their SHA-256 values match the `Checksums-Sha256` list in that `.dsc`. `cross-toolchain-base_68ubuntu5.dsc` in the same archive says version `68ubuntu5`.
- `gpgv` with only `/usr/share/keyrings/ubuntu-archive-keyring.gpg` from `ubuntu-keyring` `2023.11.28.1` reports no public key for this `.dsc`. That keyring holds the archive Release keys. It does not hold this uploader key, and that failure is not a successful verification. The signature does verify against the key published by `hkps://keyserver.ubuntu.com` and by Launchpad `~vorlon`: primary fingerprint `A7400F5A48FB42B8CEE8638B5759F35001AA4A64`, signing subkey `AC483F68DE728F43F2202FCA568D30F321B2133D`, issuer `steve.langasek@ubuntu.com`, signature time 2024-03-30 07:42:29 UTC. `gpgv` reported a good signature from Steve Langasek.

Not proved:

- This work did not rebuild `cross-toolchain-base`, so it did not show that the installed `libc.a` bytes are the output of `68ubuntu5` plus glibc `2.39-0ubuntu8` plus `glibc-updates.diff`. The demonstration `libc.a` is 18959000 bytes and 1997 members. The installed `/usr/arm-linux-gnueabihf/lib/libc.a` is 3459620 bytes and 2005 members. Those archives are not the same file.
- The Built-Using compiler `gcc-13 (= 13.2.0-23ubuntu4)` is not the application compiler `13.3.0-6ubuntu2~24.04.1`.
- The Built-Using binutils `2.42-4ubuntu2` is not the application linker package `2.42-4ubuntu2.11`.

## Fonts

The DejaVu file name and version remain unknown. A comparison with the installed DejaVu Sans 2.37 file did not identify these bitmaps. `licenses/DejaVu-copyright.txt` is included whole. `licenses/DejaVu-upstream-note.md` records that comparison, the upstream sentences that apply to the ASCII bitmaps, and that the Arev notice was not tied to them.
