# Security policy

Developer preview only; no production support guarantee. Test on personally owned devices with physical recovery access. Never expose HTTPS administration or SSH to the WAN.

For suspected vulnerabilities, use GitHub private vulnerability reporting (Security → Report a vulnerability), once enabled by the maintainer. If it is unavailable, request a private contact channel without disclosing vulnerability details in an issue. Do not attach credentials, VPN profiles, private backups or unredacted diagnostics. The maintainer must enable private reporting before public launch.

Supported testing baseline: standard UTR, BZ.6.6.118, UTR Enhanced 0.9 Public Beta 2. No security audit or guarantee of WAN isolation has been completed. `REG-WAN-SSH-BOOT` stays an open historical finding (`docs/WAN-BOOT-SSH.md`). Cause and attribution remain undetermined. No disclosure process is underway.

## How to read a test result

UTR Enhanced is privileged embedded networking software. A functional pass is not a security pass.

- Source-level evidence reads or patches the tracked files. `tools/test-boot-ssh93.py` is source-level evidence that `REG-WAN-SSH-BOOT` stays documented as an open historical finding.
- Simulated evidence runs on the CI host or a developer machine: mocked firewall commands, host-compiled parsers, ASan, UBSan, and the bounded HTTP fuzzer.
- Physical hardware evidence is a recorded run on a router. Name the firmware, the interface, and whether the probe was on the WAN or on `br-lan`.

Do not describe `REG-WAN-SSH-BOOT` as closed. It stays an open historical finding. Cause and attribution remain undetermined. Factory-reset stock firmware did not reproduce the exposure. This record does not call it a stock-firmware vulnerability. No disclosure process is underway. It was not reproduced on the current hardware-tested configuration. A steady-state firewall check does not close it. Polling cannot exclude short windows. LCD recovery has host tests plus one 40-second simultaneous SIGKILL run on `BZ.6.6.118` (`27e4b45`). That run restored `lcm-display` and `ulcmd` within four seconds and restarted continuous rendering within ten seconds. It does not cover a renderer-only kill, other signals, reboot, or a repeated suite, and it does not close `REG-WAN-SSH-BOOT`.

## Rules for changes

Every change is reviewed against authentication, authorization, privilege separation, credential exposure, IPv4 and IPv6, startup ordering, concurrent operations, malformed inputs, resource exhaustion, process crashes, persistent storage, and recovery. The standing model is `THREAT-MODEL.md`. Contributor and agent rules are `AGENTS.md`.

A security-sensitive change includes a positive test, a negative test, and a failure-mode test. Do not weaken an existing test. `docs/SECURITY-TEST-PLAN.md` is the plan, including the permanent hardware regression cases.

## Independent review

A public downloadable release needs a reviewer who did not author the change. Passing CI, including the host functional suites, is not that review. The reviewer checks the claimed validation level against the evidence. Merging to `main` does not publish a release, and this process does not edit GitHub release `v0.9.0-beta.2`.

## Unresolved limitations

These are open. A green workflow does not close them.

- `REG-WAN-SSH-BOOT` stays an open historical finding. Cause and attribution remain undetermined. Factory-reset stock firmware did not reproduce the exposure. This record does not call it a stock-firmware vulnerability. No disclosure process is underway. It was not reproduced on the current hardware-tested configuration. Polling cannot exclude short windows (`docs/WAN-BOOT-SSH.md`).
- Simultaneous termination of the LCD renderer and guard left `lcm-display` and `ulcmd` in state `T` until the watchdog path. One 40-second SIGKILL of both custom processes on `BZ.6.6.118` restored them within four seconds. Renderer-only kill, other signals, reboot, and a repeated suite were not run.
- The BZ.6.6.118 installation, removal, reinstallation, flash readback, and monitored reboot are recorded in `docs/WAN-BOOT-SSH.md`. Portable upgrade and repair are not hardware-validated.
- No completed security audit and no guarantee of WAN isolation.
- Private vulnerability reporting is not a substitute for the maintainer enabling it before a public launch.
- The gateway is built without a stack protector, against the router's TLS library. Host sanitizers do not run that ARM binary.
- Login and dashboard content security policy allows inline scripts (`web/patch-gateway90.py`).
- The uplink passphrase can still reach the stock wireless tool's argument list.
- `authorized_keys` rebuild keeps a runtime key that was removed from the persistent list.
- PBKDF2 uses 100,000 iterations, not the OWASP 600,000-iteration figure, so a login can finish inside the 25-second request alarm.
- IPv6 route verification is outstanding. One development router is the hardware baseline.
- History and image review (`tools/audit-beta.py`) and third-party redistribution (`docs/REDISTRIBUTION-REVIEW.md`) are human gates, not CI passes.

Release steps are `docs/RELEASE-CHECKLIST.md`.
