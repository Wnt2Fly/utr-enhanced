# Public beta release gates

Historical checklist. Not the current install guide. Use [INSTALL.md](../INSTALL.md). Current release gates are [RELEASE-CHECKLIST.md](RELEASE-CHECKLIST.md).



- [x] RC1 integration, browser, LCD recovery and reboot checks on development hardware.
- [ ] Validate this About update and browser-driven flash save.
- [ ] Test trial, commit, reboot and removal on a separate factory-stock standard UTR.
- [ ] Independently test TCP 8443/8080 and IPv6 from the upstream network. Do not open ports for testing. `REG-WAN-SSH-BOOT` stays open (`docs/WAN-BOOT-SSH.md`). Polling cannot exclude arbitrarily short windows.
- [ ] Review every historical commit and image for credentials/proprietary content. Rotate exposed credentials; consider a clean reviewed public source history instead of exposing development history.
- [ ] Resolve static glibc and other third-party redistribution requirements, verify copyright ownership and source provenance.
- [ ] Enable GitHub private vulnerability reporting; review license and notices.
- [ ] Capture and redact latest screenshots; review install and recovery documentation.
- [ ] Build and verify private runtime candidate; publish only after release gates and explicit maintainer approval.

`./tools/release90.sh NEW_DIRECTORY` exports a private candidate, not an approved public binary. The GitHub repository must remain private until review. The application is UTR Enhanced 0.9 Public Beta 2, not a 1.0 release.
