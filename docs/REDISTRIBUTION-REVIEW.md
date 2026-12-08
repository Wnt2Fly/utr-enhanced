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

This is a preliminary inventory, not a completed legal or source-provenance audit. Do not publish compiled bundles until obligations are resolved. Record exact build dependencies and review historical source and assets. No proprietary firmware is authorized for redistribution by this project.
