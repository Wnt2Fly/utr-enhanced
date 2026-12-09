# Release checklist

This checklist is the permanent gate for a downloadable UTR Enhanced release. Merging to `main` does not publish a GitHub release. Do not overwrite the assets of `v0.9.0-beta.2` or `v0.9.0-beta.3` from a process change. A green functional run is not approval to publish another release.

The threat model is `THREAT-MODEL.md`. The test plan is `docs/SECURITY-TEST-PLAN.md`. Agent rules are `AGENTS.md`.

## Independent review

A person who did not author the release changes reviews the diff, the tests, and the validation level of each claim. An automated run cannot be that reviewer. The review notes:

- which results are source-level, simulated, or physical hardware
- which hardware regression cases are still open
- that CI did not publish the artifact

## CI gates

These jobs in `.github/workflows/quality.yml` are real host checks. A pass means the command exited 0. It does not mean the router was tested.

| Job | What it runs | What it does not do |
|---|---|---|
| Host unit tests | `bash tools/ci/host-tests.sh` | No SSH, no flash, no WAN probe. |
| ShellCheck | `bash tools/ci/shellcheck.sh` | The four baselined warnings in `tools/ci/shellcheck-baseline.txt` are still present. Do not raise a count to hide a new one. |
| Working-tree secret scan | `python3 tools/ci/scan-secrets.py` | Not a git-history or screenshot review. |
| C analysis | `bash tools/ci/analyze-c.sh` | Not an ARM cross-compile. The freestanding gateway is not a host `-Werror` target. Three cppcheck ids on `web/session90.h` lines 92–93 are suppressed as a false positive from inlining the short token path. |
| Host sanitizers | `bash tools/ci/sanitize-host.sh` | ASan and UBSan on `tools/test-session90.py` and `tools/test-loop90.py` only. |
| HTTP parser fuzz | `bash tools/ci/fuzz-http.sh` | Twenty seconds of libFuzzer, ASan, and UBSan, on `web/session90.h`, `web/loop90.h`, and the `length20` splice. Not the TLS stack and not the generated backend router. A crash fails the job. A pass does not prove the parsers are free of bugs. |

The workflow has `contents: read` and no release publisher. `tools/ci/host-tests.sh` fails if a workflow contains a GitHub release action.

## Not CI

Do not mark these passed because the workflow is green. There is no device and no ARM execution environment in CI. `bash tools/hardware-regression.sh` exits 2 on purpose so it cannot be recorded as a pass.

| Check | Why it is not a CI result |
|---|---|
| Fresh installation, removal then fresh installation, reboot | Needs a router, flash, and a private backup. There is no in-place upgrade. |
| WAN isolation, including boot | Needs an upstream probe. `tools/wan93.ps1` is a steady-state snapshot and does not measure boot. |
| `REG-WAN-SSH-BOOT` | An open historical finding. Cause and attribution remain undetermined. No disclosure process is underway. Not reproduced on the current hardware-tested configuration. Polling cannot exclude short windows. Current-tree statement: `docs/WAN-BOOT-SSH.md`. Older commits are unchanged. |
| `REG-SSH-LAN-CANDIDATE` | Experimental and undeployed. Does not retire `REG-WAN-SSH-BOOT`. Procedure: `docs/SSH-LAN-CANDIDATE.md`. |
| `REG-LCD-DUAL-KILL` | One 40-second simultaneous SIGKILL on `BZ.6.6.118` is recorded (`27e4b45`). It is not a renderer-only, reboot, or repeated-suite result, and it does not close `REG-WAN-SSH-BOOT`. |
| Artifact reproducibility | Compare the release tree, toolchain, and checksums. CI does not build the downloadable tarball. |
| `./web/build-host.sh` | Needs `gcc-arm-linux-gnueabihf`. The gateway links the router's `libssl` with `-nostdlib` and `-fno-stack-protector`. CI cannot run or sanitize that binary. |
| `tools/audit-beta.py` | History screen. It flags images and large blobs for a person. It is not clearance, and CI does not turn it into a pass. |
| `./tools/utr-dev.sh` | Device integration and browser checks. |
| Private vulnerability reporting enabled | Maintainer setting. Required before a public launch. |
| Redistribution and modified-library relinking | `docs/REDISTRIBUTION-REVIEW.md`. Unverified. |

## Before publishing a downloadable release

All of the following are required. Leave the box open in the release notes when the run does not exist.

- [ ] Independent review, as defined above.
- [ ] CI on the release commit is green, and the ShellCheck baseline was not raised to hide a finding.
- [ ] `tools/audit-beta.py` was read by a person, including images, deleted files, and unreachable objects. Exposed credentials were rotated.
- [ ] Fresh installation on a separate stock standard UTR: `install.sh check`, `trial`, `commit`. Do not factory-reset the development router for this.
- [ ] Migration from the previous stock-owned install by removal, then fresh installation: `install.sh remove --confirm-remove`, then `check`, `trial`, and `commit`. There is no in-place upgrade. The new trial does not copy the previous settings file, password, or certificate. A developer installation is not this path.
- [ ] Reboot, then LAN HTTPS, native LCD, and both firewall families.
- [ ] Owned removal and reboot on that stock device, confirming native management exposure is understood before the device is put on an untrusted uplink.
- [ ] WAN isolation from a host that is not on `br-lan` and not inside Teleport or another VPN. IPv4 and IPv6, TCP 22, 8080, and 8443, steady state and boot. Do not open ports to test them.
- [ ] `REG-WAN-SSH-BOOT` stays open in the current tree until a later physical record says otherwise. Polling cannot exclude short windows. Do not describe the finding as closed from the current hardware-tested configuration.
- [ ] `REG-SSH-LAN-CANDIDATE` live steps in `docs/SSH-LAN-CANDIDATE.md`. A host test is not that run, and it does not retire `REG-WAN-SSH-BOOT`.
- [ ] `REG-LCD-DUAL-KILL` records the one 40-second simultaneous SIGKILL run, and any broader crash-recovery claim meets `docs/SECURITY-TEST-PLAN.md`. Do not treat that one run as a repeated suite.
- [ ] Artifact reproducibility: toolchain, source revision, checksums, and a second build or a documented reason a byte-for-byte compare could not be made. No native firmware in the archive.
- [ ] Screenshots reviewed for SSIDs, MACs, addresses, VPN names, and other private details.
- [ ] Release notes separate source-level, simulated, and physical results, and they list the unresolved limitations in `SECURITY.md`.

Publish signed or otherwise independently checkable checksums only after those gates. Distribution of a prebuilt runtime still waits on licensing and provenance clearance.

## Recorded state

This is history, not a sign-off.

UTR Enhanced 0.9 Public Beta 2 is the development baseline for `BZ.6.6.118` on one device. 59 integration and 107 browser checks passed after reboot on the development installation that preceded the published archive's stock-lifecycle work. `REG-WAN-SSH-BOOT` is an open historical finding (`docs/WAN-BOOT-SSH.md`). Historical WAN IPv6 SSH exposure was observed on an earlier development configuration where native IPv6 firewall configuration was missing. Cause and attribution remain undetermined. No disclosure process is underway. It was not reproduced on the current hardware-tested configuration. Polling cannot exclude short windows. HTTPS readiness during early boot is not established. IPv6 route verification is outstanding. The corrected stock installer on `main` later had one lifecycle run on that firmware. `v0.9.0-beta.3` packages that installer and was not a new physical run of the archive. The published `v0.9.0-beta.2` archive is an earlier installer and was not that run.

## Distribution

CLI only. See the README for SSH setup, check, trial, commit, and owned removal. The runtime is a separate, allowlisted export. Do not distribute it before licensing and provenance clearance. No compiler is required to install a prebuilt runtime. macOS compatibility is intended, not tested. Portable upgrade and repair are not implemented. The supported move from a stock-owned install is removal, then fresh installation. Never use the fresh installer on a developer installation.

## Recovery

Use local LAN access and a verified SSH host key. Keep the private backup offline. If a trial fails, do not save or reboot until reviewing the owned removal instructions. Never restore another router's configuration. Do not upgrade official firmware with custom rendering active. Restore the native LCD first.

A failed `commit` restores `system.cfg` and removes the cron marker written for that commit. A failed owned `remove` puts that installation back and restores `system.cfg`. That is the installer's own flash-write failure handling. It is not a fault-injection hook and it is not an upgrade rollback. `tools/test-stock90-commit.py` covers those two failures in simulation. It is not a router result. A power loss during `cfgmtd`, a readback mismatch after a write that already succeeded, and the dashboard Save action are not that recovery.
