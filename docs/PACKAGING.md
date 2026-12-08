# Packaging

Two packages exist. They are not interchangeable.

## Published runtime

Tag `v0.9.0-beta.2` publishes `utr-enhanced-beta2.tar.gz`. After extract, the install root contains `install.sh`, `tools/stock90.sh`, `tools/stock-config90.py`, `tools/runtime-manifest.py`, `runtime/`, `licenses/`, and `RELINK.md`. `runtime/SHA256SUMS` lists `service.sh` and the `v05` files shipped in that archive. It does not list `lcd-recover40.sh`.

Outer checksums are in the release `SHA256SUMS`. Install steps are [INSTALL.md](../INSTALL.md).

The published stock installer compares a manifest it computes with `tools/runtime-manifest.py` to `runtime/SHA256SUMS`. The storage line it prints uses a 350,000-byte ceiling.

## Git-tree runtime

[BUILD.md](../BUILD.md) is how to compile and assemble a directory for `install.sh` on this git tree. That installer requires `v05/lcd-recover40.sh` and sources `tools/storage-budget.sh`. The budget constants there are 400,000 bytes and a 20,000-byte reserve. A recorded projection on the development router during the corrected-installer run was 323,231 bytes, 343,231 with the reserve, inside that budget. That number is a measurement from that run, not a quota you should target.

## Export from a development router

`tools/release90.sh` copies an allowlisted set of application files from an already installed development router. The default output is `~/utr-release-artifacts/utr-90-runtime`, and it refuses to overwrite. It does not export settings, passwords, certificates, or native firmware. It checks that `status.sh` contains `@@ tunnel80` and that firmware is BZ.6.6.118. It is a private export, not the published release, and it needs the SSH alias `utr`.

Do not publish a new GitHub release from either path. Merging to `main` does not publish a release. The existing release `v0.9.0-beta.2` stays as published.
