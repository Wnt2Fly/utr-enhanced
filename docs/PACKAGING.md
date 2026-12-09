# Packaging

The current published archive and the superseded Beta 2 archive are not interchangeable. A host build is a third directory. Do not mix them.

## Published runtime

Tag `v0.9.0-beta.3` publishes `utr-enhanced-beta3.tar.gz`. After extract, the install root contains `install.sh`, `tools/stock90.sh`, `tools/stock-config90.py`, `tools/runtime-manifest.py`, `tools/storage-budget.sh`, `runtime/` (including `v05/lcd-recover40.sh`), `licenses/`, `LICENSE`, `RELINK.md`, and a short `README.md`. `runtime/SHA256SUMS` lists `service.sh` and the `v05` files shipped in that archive, including `lcd-recover40.sh`. This release includes `RELINK.md`. It does not include a separate source tarball. The release checksum is integrity of those bytes. It is not publisher authenticity. Two host rebuilds that match are reproducibility, not CI provenance.

Outer checksums are in the release `SHA256SUMS`. Install steps are [INSTALL.md](../INSTALL.md). The archive was not run on a router.

The stock installer compares a manifest it computes with `tools/runtime-manifest.py` to `runtime/SHA256SUMS`. The storage line uses a 400,000-byte budget and a 20,000-byte reserve.

Tag `v0.9.0-beta.2` still publishes `utr-enhanced-beta2.tar.gz`. That older archive has no `lcd-recover40.sh`, no `tools/storage-budget.sh`, and a 350,000-byte storage line. It also contains `RELINK.md`. Leave its assets in place. Do not use it for a new install.

## Git-tree runtime

[BUILD.md](../BUILD.md) is how to compile and assemble a directory for `install.sh` on this git tree. That installer requires `v05/lcd-recover40.sh` and sources `tools/storage-budget.sh`. The budget constants there are 400,000 bytes and a 20,000-byte reserve. A recorded projection on the development router during the corrected-installer run was 323,231 bytes, 343,231 with the reserve, inside that budget. That number is a measurement from that run, not a quota you should target.

## Export from a development router

`tools/release90.sh` copies an allowlisted set of application files from an already installed development router. The default output is `~/utr-release-artifacts/utr-90-runtime`, and it refuses to overwrite. It does not export settings, passwords, certificates, or native firmware. It checks that `status.sh` contains `@@ tunnel80` and that firmware is BZ.6.6.118. It is a private export, not the published release, and it needs the SSH alias `utr`.

Merging to `main` does not publish a release. Do not overwrite the assets of `v0.9.0-beta.2` or `v0.9.0-beta.3`. `tools/release90.sh` is not how the Beta 3 archive is built.

## Unpublished redistribution kit

`tools/stage-redistribution.sh DEST` copies license texts, `RELINK.md`, a `git archive` of `HEAD`, and application object files into `DEST`. The glibc and GCC sources stay the published beta.2 third-party archive, named by URL and SHA-256 in `source/THIRD-PARTY-SOURCE.txt`. The script does not upload that archive and does not replace it. `tools/ci/check-redistribution-archive.py` refuses a gzip archive that contains `utr-web`, `utr-web.gz`, or `utr-gateway-lan` without those materials. The candidate workflow runs that check. It does not publish a release.

A host rebuild after the About-text change is a different binary from the validated runtime. It is not release-qualified. See [../RELINK.md](../RELINK.md).
