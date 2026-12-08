# Developer notes

Stock installation for a router owner is [INSTALL.md](../INSTALL.md). Compiling is [BUILD.md](../BUILD.md). This page is the development toolkit and the older upgrade notes.

## Toolkit

`tools/utr-dev.sh setup` prepares the development host. `tools/utr-dev.sh all` runs API tests and a read-only Chromium pass. Reports stay outside git and are private.

Some developer scripts write under `/mnt/d`. That path is not in the published archive, and `install.sh` does not use it. A later change may point `tools/utr-dev.sh` at the checkout.

`tools/utr-dev.sh gallery` and `tools/utr-dev.sh crash` are opt-in tests for the development unit. `tools/utr-dev.sh display` runs the existing timed display test. None of these publish a release.

`tools/reboot90.sh --confirm-reboot` is the development-unit reboot helper. It is not the stock install path. It sends `reboot` over SSH after its own checks.

`web/utr-v90-install.sh` is the developer upgrade installer. When the stored token is already `s1$` or `p2$`, set `UTR_ADMIN_PASSWORD` to the existing web admin password or it exits with `Stored password verifier is not a login credential. Set UTR_ADMIN_PASSWORD to the web admin password.` It signs in as `admin` at `https://192.168.29.1:8443`. Do not run archived installers in sequence on stock hardware.

## Historical notes

These files describe earlier candidates. They are not the current install guide.

- [8.0-PREVIEW.md](8.0-PREVIEW.md)
- [RC3.md](RC3.md)
- [RC4.md](RC4.md)
- [PUBLIC-BETA-GATES.md](PUBLIC-BETA-GATES.md)
- [launch/ANNOUNCEMENT.md](launch/ANNOUNCEMENT.md) and [launch/LAUNCH-CHECKLIST.md](launch/LAUNCH-CHECKLIST.md)

The LAN SSH candidate is experimental and undeployed: [SSH-LAN-CANDIDATE.md](SSH-LAN-CANDIDATE.md). `REG-WAN-SSH-BOOT` stays open. The current-tree statement is [WAN-BOOT-SSH.md](WAN-BOOT-SSH.md).

## Quality gates

CI is `.github/workflows/quality.yml`. The commands are listed in [RELEASE-CHECKLIST.md](RELEASE-CHECKLIST.md). `bash tools/hardware-regression.sh` exits 2 and is not a CI job.
