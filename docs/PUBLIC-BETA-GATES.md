# Public beta release gates

- [x] RC1 integration, browser, LCD recovery and reboot checks on development hardware.
- [ ] Validate this About update and browser-driven flash save.
- [ ] Test trial, commit, reboot and removal on a separate factory-stock standard UTR.
- [ ] Independently test TCP 8443/8080 and IPv6 from the upstream network; verify the test source is genuinely WAN-side. Do not open ports for testing. A continuous reboot probe on the development router confirmed WAN IPv6 SSH before the guard, and a second reboot on the LCD-recovery build recorded at least 40 connections across at least 54.506 seconds (`docs/WAN-BOOT-SSH.md`). This gate stays open.
- [ ] Review every historical commit and image for credentials/proprietary content. Rotate exposed credentials; consider a clean reviewed public source history instead of exposing development history.
- [ ] Resolve static glibc and other third-party redistribution requirements, verify copyright ownership and source provenance.
- [ ] Enable GitHub private vulnerability reporting; review license and notices.
- [ ] Capture and redact latest screenshots; review install and recovery documentation.
- [ ] Build and verify private runtime candidate; publish only after release gates and explicit maintainer approval.

`./tools/release90.sh NEW_DIRECTORY` exports a private candidate, not an approved public binary. The GitHub repository must remain private until review. The application is UTR Enhanced 0.9 Public Beta 2, not a 1.0 release.
