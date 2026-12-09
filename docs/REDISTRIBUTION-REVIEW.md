# Third-party notices and redistribution gates

MIT applies only to original UTR Enhanced code and documentation to which the project has rights. It does not relicense external dependencies, font artwork or proprietary firmware.

| Component | Role | License / release obligation |
|---|---|---|
| DejaVu Sans | Embedded rasterized LCD glyph coverage | Bitstream Vera terms and public-domain DejaVu changes; [included notice](../licenses/DejaVu-copyright.txt), copied whole. The exact font file and version remain unknown. [../licenses/DejaVu-upstream-note.md](../licenses/DejaVu-upstream-note.md) records the upstream sentences tied to the ASCII bitmaps. |
| GNU C Library | Statically linked ARM backend | LGPL-2.1-or-later plus [../licenses/glibc-copyright.txt](../licenses/glibc-copyright.txt) from glibc `2.39-0ubuntu8`. The linked package is `libc6-armhf-cross` `2.39-0ubuntu8cross1`. The 2.23 banner in that file is stale. See [../RELINK.md](../RELINK.md). |
| GCC runtime | Objects linked into `utr-web` | GPL-3.0 with the GCC Runtime Library Exception 3.1, in [../licenses/libgcc-copyright.txt](../licenses/libgcc-copyright.txt). The exception does not cover glibc. |
| musl and OpenSSL | Existing native router runtime libraries | Not redistributed. Versions were not read. Upstream notices are in [../licenses/resident-libraries.md](../licenses/resident-libraries.md). Use firmware-installed libraries only. |
| Playwright and Chromium | Development-only testing | Playwright Apache-2.0; Chromium contains multiple licenses. Installed separately, not included in router runtime. |
| Ubiquiti native tools | On-device dependency | Proprietary terms may apply; do not redistribute native firmware, binaries or extracted code absent permission. |

This is a preliminary inventory, not a completed legal or source-provenance audit. No proprietary firmware is authorized for redistribution by this project.

`v0.9.0-beta.3` publishes one runtime archive. `utr-web` in that archive was cross-compiled with `arm-linux-gnueabihf-gcc` (Ubuntu 13.3.0-6ubuntu2~24.04.1) 13.3.0 and `libc6-dev-armhf-cross` 2.39-0ubuntu8cross1, then compressed with `gzip -n -9` and `zopfli` when the module produced a smaller file. The archive carries the DejaVu notice from this tree and the glibc and GCC notices that already shipped in `v0.9.0-beta.2`. Its `RELINK.md` points at that release's third-party source archive, SHA-256 `72a889cf65d03aae209cf4dff52984f70a8fbdd53b52d403d09023ae59c9d9ea`. Modified-library relinking was not exercised for that published archive. The Beta 3 archive was not run on a router. This tree's [../RELINK.md](../RELINK.md) is a separate notice for a later build. It does not edit the published archive. A later release still follows [RELEASE-CHECKLIST.md](RELEASE-CHECKLIST.md).
