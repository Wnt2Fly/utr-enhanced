# Third-party notices and redistribution gates

MIT applies only to original UTR Enhanced code and documentation to which the project has rights. It does not relicense external dependencies, font artwork, or proprietary firmware.

| Component | Role | License / release obligation |
|---|---|---|
| DejaVu Sans | Embedded rasterized LCD glyph coverage | Bitstream Vera terms and public-domain DejaVu changes. The whole notice is [licenses/DejaVu-copyright.txt](licenses/DejaVu-copyright.txt). The exact font file and version are unknown. [licenses/DejaVu-upstream-note.md](licenses/DejaVu-upstream-note.md) records the upstream sentences that apply to the ASCII bitmaps. |
| GNU C Library | Statically linked into `utr-web` | LGPL-2.1-or-later for the library, plus the other notices in [licenses/glibc-copyright.txt](licenses/glibc-copyright.txt) from glibc `2.39-0ubuntu8`. The linked cross package is `libc6-armhf-cross` `2.39-0ubuntu8cross1`. The copyright file's 2.23 banner is stale. See [licenses/GLIBC-VERSION-NOTE.md](licenses/GLIBC-VERSION-NOTE.md) and [RELINK.md](RELINK.md). |
| GCC runtime | Objects actually linked into `utr-web` | GPL-3.0 with the GCC Runtime Library Exception 3.1, in [licenses/libgcc-copyright.txt](licenses/libgcc-copyright.txt) and [licenses/GPL-3](licenses/GPL-3). The exception does not cover glibc. |
| musl and OpenSSL | Firmware-resident libraries loaded by the gateway | Not redistributed. Versions were not read from the router. Upstream notices are included conservatively in [licenses/resident-libraries.md](licenses/resident-libraries.md). |
| Playwright and Chromium | Development-only testing | Playwright Apache-2.0; Chromium contains multiple licenses. Installed separately, not included in router runtime. |
| Ubiquiti native tools | On-device dependency | Proprietary terms may apply. Do not redistribute native firmware, binaries, or extracted code absent permission. |

This is not a completed legal opinion, and it is not release qualification. Do not publish a downloadable bundle from this tree until [docs/RELEASE-CHECKLIST.md](docs/RELEASE-CHECKLIST.md) is met, including the items that are outside this licensing question. No proprietary firmware is authorized for redistribution by this project.

Corresponding glibc and GCC source is the published beta.2 archive `utr-enhanced-beta2-third-party-source.tar.gz`, SHA-256 `72a889cf65d03aae209cf4dff52984f70a8fbdd53b52d403d09023ae59c9d9ea`. This tree does not replace that file. `tools/stage-redistribution.sh` puts the license texts, a git archive of the commit, and the application object files beside a runtime tree. `tools/ci/check-redistribution-archive.py` refuses a compiled runtime archive that omits them. That check does not publish a release.

The dashboard About text in this tree names the GNU C Library and LGPL-2.1-or-later, and the displayed label is `0.9 Beta 4`. That label is not a published release. The published `v0.9.0-beta.3` archive is unchanged.
