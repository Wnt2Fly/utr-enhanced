# Third-party notices and redistribution gates

MIT applies only to original UTR Enhanced code and documentation to which the project has rights. It does not relicense external dependencies, font artwork or proprietary firmware.

| Component | Role | License / release obligation |
|---|---|---|
| DejaVu Sans | Embedded rasterized LCD glyph coverage | Bitstream Vera terms and public-domain DejaVu changes; [included notice](../licenses/DejaVu-copyright.txt). Confirm exact source font and attribution before distribution. |
| GNU C Library | Statically linked ARM backend | LGPL and other component terms; exact toolchain version, corresponding source, notices and relinkable objects or another compliant distribution method must be established before shipping binaries. |
| GCC runtime | Potential compiler support objects | GCC Runtime Library Exception may apply; inspect actual linked objects and versions. |
| musl and OpenSSL | Existing native router runtime libraries | No native library binaries intentionally bundled. Verify gateway linkage and applicable notices; use firmware-installed libraries only. |
| Playwright and Chromium | Development-only testing | Playwright Apache-2.0; Chromium contains multiple licenses. Installed separately, not included in router runtime. |
| Ubiquiti native tools | On-device dependency | Proprietary terms may apply; do not redistribute native firmware, binaries or extracted code absent permission. |

This is a preliminary inventory, not a completed legal or source-provenance audit. No proprietary firmware is authorized for redistribution by this project.

`v0.9.0-beta.3` publishes one runtime archive. `utr-web` in that archive was cross-compiled with `arm-linux-gnueabihf-gcc` (Ubuntu 13.3.0-6ubuntu2~24.04.1) 13.3.0 and `libc6-dev-armhf-cross` 2.39-0ubuntu8cross1, then compressed with `gzip -n -9` and `zopfli` when the module produced a smaller file. The archive carries the DejaVu notice from this tree and the glibc and GCC notices that already shipped in `v0.9.0-beta.2`. Its `RELINK.md` points at that release's third-party source archive, SHA-256 `72a889cf65d03aae209cf4dff52984f70a8fbdd53b52d403d09023ae59c9d9ea`. Modified-library relinking was not exercised. The Beta 3 archive was not run on a router. A later release still follows [RELEASE-CHECKLIST.md](RELEASE-CHECKLIST.md).
