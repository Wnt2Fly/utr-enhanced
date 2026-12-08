# Agent and contributor rules

UTR Enhanced is a privileged add-on for the UniFi Travel Router. It installs a root-run HTTPS dashboard, firewall reconciliation, persistent configuration changes, and an LCD renderer beside stock firmware. Treat every change as security-sensitive software work. This file is process. It does not change the router's runtime.

## Hard rules

- Do not weaken or delete an existing test to make a change pass.
- Do not publish another GitHub release from a merge or a workflow. `v0.9.0-beta.3` is the current prerelease. Do not overwrite the tag or assets of `v0.9.0-beta.2` or `v0.9.0-beta.3`. Merging to `main` does not publish a release. No workflow in this repository may call a release publisher.
- Passing functional tests is not sufficient for a public downloadable release. A person who did not author the change must review it first. The reviewer records which evidence is source-level, simulated, or physical hardware.
- Name the validation level in the pull request. A host test is not a router result. A simulated `iptables` mock is not WAN isolation.
- `REG-WAN-SSH-BOOT` is an open historical finding. The current-tree statement is `docs/WAN-BOOT-SSH.md`. Historical WAN IPv6 SSH exposure was observed on an earlier development configuration where native IPv6 firewall configuration was missing. Cause and attribution remain undetermined. Factory-reset stock firmware did not reproduce the exposure on a monitored warm reboot. This record does not call it a stock-firmware vulnerability. No disclosure process is underway. The current Enhanced install, removal, reinstall, and flash persistence kept all native firewall entries. Warm and cold boots passed with zero observed successful WAN IPv6 SSH connections. Six steady-state IPv4 and IPv6 WAN management port tests passed. Polling cannot exclude short windows. The finding was not reproduced on the current hardware-tested configuration. The LAN SSH candidate is experimental and undeployed. Do not describe the finding as closed. Do not attribute it. Do not restore older measurement wording into current files. Git history stays as it is. A steady-state firewall check is not that finding. `tools/test-boot-ssh93.py` checks that the current tree keeps this finding an open historical finding and does not publish a reproduction. Do not weaken that test in a documentation change.
- LCD recovery commit `e87e1c9` is covered by `tools/test-lcd-recover40.py`. On `BZ.6.6.118`, one 40-second test recorded in `27e4b45` sent SIGKILL to `utr40-render` and `utr40-guard` together. The watchdog restored `lcm-display` and `ulcmd` within four seconds, and continuous rendering restarted within ten seconds and stayed active for the rest of that test. That is the only hardware run of this path. It does not cover a renderer-only kill, other signals, reboot, or a repeated suite. Do not treat that run as closing `REG-WAN-SSH-BOOT`.
- Keep a changelog entry for `REG-WAN-SSH-BOOT` and for the LCD recovery result. The WAN entry uses the current-tree statement in `docs/WAN-BOOT-SSH.md`. Do not put the older measurement wording back into current files. Do not rewrite git history.
- Do not commit credentials, native firmware, private snapshots, raw captures, or unredacted screenshots. Do not put a secret value in a log or a CI artifact.

## Every change considers

Before editing, decide how the change affects each of these. If one does not apply, say why in the pull request.

- Authentication, including session cookies, Basic API authentication, the stored verifier, and the separate loopback `auth-secret`.
- Authorization, including which process may call `127.0.0.1:8080` and which actions run as root.
- Privilege separation. The service, installer, and gateway logic run as root on the device. A local process that can read the loopback secret can call the backend.
- Credential exposure: files under `/etc/persistent`, mode `0600`, command lines, crash logs, and backups.
- IPv4 and IPv6. `UTR_RC3` is applied with both `iptables` and `ip6tables`. A result for one family is not a result for the other.
- Startup ordering. Minute cron starts `service.sh`. Native Dropbear is already listening before that. Admin listeners are supposed to start after a successful guard when the v0.5 loop is present.
- Concurrent operations: the gateway handles one request at a time, the watchdog uses a lock, iptables uses the xtables lock, and the LCD renderer uses a flock.
- Malformed inputs: truncated HTTP, duplicate headers, non-printable secrets, unexpected sizes.
- Resource exhaustion: request buffers, POST body limits, PBKDF2 cost, login lockout, and the flash-size reserve.
- Process crashes: gateway, backend, renderer, guard, and watchdog. A crash path needs a defined recovery or a documented gap.
- Persistent storage: `cfgmtd`, mode `0600`, partial writes, and readback.
- Recovery: rollback restores application files. It is not a factory restore. Stock removal applies only to an install this stock installer owns.

## Security-sensitive changes

A change is security-sensitive when it touches authentication, authorization, secrets, firewall rules, bind addresses, startup order, the loopback backend, sessions, crash recovery, or persistent storage.

That change includes all three of these, aimed at the same behavior:

- A positive test: the allowed case succeeds.
- A negative test: a missing, wrong, duplicate, or unauthorized input is rejected.
- A failure-mode test: a lock timeout, short read, crash, full disk, or refused command fails closed or follows the documented recovery path.

Host tests live in `tools/test-*.py`. Add the new test there when it can run without a router. Device-only behavior goes in `docs/SECURITY-TEST-PLAN.md` as a hardware case and is not given a passing CI job.

## Validation levels

Use these words. Do not substitute one for another.

| Level | What it is |
|---|---|
| Source-level | Reading or patching the tracked files. `tools/test-boot-ssh93.py` is source-level evidence that the boot-window limitation is still documented. |
| Simulated | A host stand-in: mocked `iptables`, a fake `/proc`, or the parsers compiled on the CI machine. |
| Physical hardware | Commands and probes run on a standard UTR, with the firmware and interface recorded. |

## Quality gates

CI is `.github/workflows/quality.yml`. It runs on pull requests and on pushes to `main`. It does not publish a release.

| Gate | Command | What a pass means |
|---|---|---|
| Host unit tests | `bash tools/ci/host-tests.sh` | The existing `tools/test-*.py` suites pass, including the LCD host tests and the boot-window documentation test. |
| ShellCheck | `bash tools/ci/shellcheck.sh` | No ShellCheck errors, and no warning count above `tools/ci/shellcheck-baseline.txt`. The baseline is not a clean result for those lines. |
| Working-tree secret scan | `python3 tools/ci/scan-secrets.py` | No high-confidence key or token pattern in tracked text, and no tracked secret filename. |
| C analysis | `bash tools/ci/analyze-c.sh` | Host `-Werror` on the listed C files and on the HTTP parser unit, plus cppcheck. See the suppressions in that script. |
| Host sanitizers | `bash tools/ci/sanitize-host.sh` | `tools/test-session90.py` and `tools/test-loop90.py` pass under ASan and UBSan. |
| HTTP parser fuzz | `bash tools/ci/fuzz-http.sh` | A 20-second libFuzzer run of the header parsers, with ASan and UBSan, does not crash. |

`bash tools/hardware-regression.sh` exits 2. Do not add it to CI. A green workflow does not close a hardware case.

These are not CI gates. Do not mark them passed from a workflow:

- `tools/audit-beta.py` history and image review.
- `./web/build-host.sh` ARM cross-compile. CI does not install `gcc-arm-linux-gnueabihf` and cannot execute or sanitize the freestanding ARM gateway.
- `./tools/utr-dev.sh`, `tools/wan93.ps1`, fresh installation, upgrade, rollback, reboot, and upstream WAN probes.
- Independent human review.

## Release

Follow `docs/RELEASE-CHECKLIST.md`. A downloadable artifact needs the hardware regression cases in `docs/SECURITY-TEST-PLAN.md`, a fresh install, upgrade, rollback, reboot, WAN isolation, and a reproducibility check. Record open cases as open. The boot SSH window stays open until the procedure in `docs/WAN-BOOT-SSH.md` says otherwise.
