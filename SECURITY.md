# Security policy

UTR Enhanced is an unofficial root-level add-on for a standard UniFi Travel Router on firmware BZ.6.6.118. The latest prerelease, `v0.9.0-beta.4`, is source only. The latest prebuilt installer is `v0.9.0-beta.3`. There has not been an independent security audit. Hardware qualification of Beta 4 is not done. Do not expose the dashboard or SSH to the public Internet.

Licensing clearance is still required before any binary publication. The notices and the release gates are [THIRD-PARTY-NOTICES.md](THIRD-PARTY-NOTICES.md) and [docs/RELEASE-CHECKLIST.md](docs/RELEASE-CHECKLIST.md).

## Reporting

There is no published security email in this repository. Use GitHub private vulnerability reporting when the maintainer has enabled it:

https://github.com/Wnt2Fly/utr-enhanced/security/advisories/new

The repository API fields returned for secret scanning and Dependabot do not show that form as enabled. If the page says reporting is unavailable, open a GitHub issue that asks only for a private contact. Put no vulnerability detail, no credentials, no backups, and no reproduction in that issue. Do not put vulnerability details in [GitHub Discussions](https://github.com/Wnt2Fly/utr-enhanced/discussions). Discussions are for questions, install help, feature suggestions, and community feedback. Do not send packets, captures, or unredacted diagnostics.

Supported reports name the model, firmware, and whether the build is tag `v0.9.0-beta.4` (source only), tag `v0.9.0-beta.3` (prebuilt installer), the superseded tag `v0.9.0-beta.2`, or git `main`. Say whether the observation is source-level, simulated, or physical hardware.

## How to read a result

- Source-level evidence reads or patches the tracked files. `tools/test-boot-ssh93.py` is source-level evidence about how the boot case is described. It does not open a WAN connection.
- Simulated evidence runs on a developer machine: mocked firewall commands, host-compiled parsers, ASan, UBSan, and the bounded HTTP fuzzer. A simulated iptables result is not WAN isolation.
- Physical hardware evidence is a recorded run on a router. Name the firmware. A host test is not a router result.

CI on pull requests does not publish a release. A green workflow does not close a hardware case. `tools/hardware-regression.sh` exits 2 on purpose.

## Fixed in the published tags, with the limits of those tags

Tag `v0.9.0-beta.2` (commit `1de943a`) includes the `p2$` verifier, the separate loopback secret, shared login lockout, API `401` for `/`, the WAN-drop failure path that stops admin listeners when that loop is present, the `authorized_keys` rebuild, and the uplink helper that keeps the passphrase off the connect script's own command line. The release notes also record integration and browser checks on one development router. Those checks are not a security audit. Fresh stock trial, commit, and removal were not hardware-validated for that archive.

The stock installer after that tag was run on the development router. Removal, a new trial, and commit completed without a manual archive of the previous removal directory. Independent flash readback passed. Native IPv4 and IPv6 firewall configuration matched the factory-reset baseline. Seven native `ip6tables.*` entries stayed. A monitored reboot started the service from cron. Both guards reported protected. Listeners stayed on `127.0.0.1:8080` and `192.168.29.1:8443`. Browser authentication passed. WAN TCP checks for IPv4 and IPv6 on ports 22, 8080, and 8443 passed. Warm and cold boots passed with zero observed successful WAN IPv6 SSH connections. Polling cannot exclude short windows. That record does not close `REG-WAN-SSH-BOOT`.

`v0.9.0-beta.3` packages that installer. The archive itself was not run on a router. `v0.9.0-beta.2` does not contain that installer. `v0.9.0-beta.4` is the later source tree only. It attaches no binary. It is not a hardware run of that tree.

## Current known limitations

These are open. A green workflow does not close them.

- `REG-WAN-SSH-BOOT` is an open historical finding. Historical WAN IPv6 SSH exposure was observed on an earlier development configuration where native IPv6 firewall configuration was missing. Cause and attribution remain undetermined. Factory-reset stock firmware did not reproduce the exposure on a monitored warm reboot. This record does not call it a stock-firmware vulnerability. No disclosure process is underway. The current Enhanced install, removal, reinstall, and flash persistence kept all native firewall entries. Native firewall protection can already be operating while the Enhanced guard is not yet running. Warm and cold boots passed with zero observed successful WAN IPv6 SSH connections. Six steady-state IPv4 and IPv6 WAN management port tests passed. Polling cannot exclude short windows. The finding was not reproduced on the current hardware-tested configuration. The published Beta 3 tarball was not installed on hardware. The LAN SSH candidate is experimental and undeployed. See [docs/WAN-BOOT-SSH.md](docs/WAN-BOOT-SSH.md).
- The login page built by `web/patch-gateway90.py` sends `script-src 'unsafe-inline'`. That is the CSP header this patch writes. A second dashboard CSP header was not found in that file.
- The gateway is built with `-fno-stack-protector` against the router's TLS library. Host sanitizers do not run that ARM binary.
- The uplink helper still places the passphrase in the argument list of the stock wireless tool.
- `web/restore-keys.sh` keeps runtime `authorized_keys` entries that are no longer in the persistent list, when the persistent list is non-empty. Revoking a key means deleting that line from both `/etc/dropbear/authorized_keys` and `/etc/persistent/.ssh/authorized_keys`.
- Release checksums check integrity of the downloaded bytes. They are not publisher authenticity. Two host rebuilds that match are reproducibility, not CI provenance.
- PBKDF2-HMAC-SHA256 uses 100,000 iterations, not the OWASP 600,000-iteration figure, so a login can finish inside the 25-second request alarm. The count was not timed on the Cortex-A7.
- IPv6 route verification is outstanding.
- One simultaneous LCD SIGKILL run restored the native display processes within four seconds and restarted continuous rendering within ten seconds. Renderer-only kill, other signals, reboot, and a repeated suite were not run.
- The LAN SSH listen candidate is experimental and undeployed.
- Portable upgrade and repair are not implemented. The supported migration from a stock-owned install is removal, then a fresh install.
- Private vulnerability reporting still depends on the maintainer enabling it.
- Modified-library relinking of the published binaries is unverified. A later host demonstration for the current tree is described in [RELINK.md](RELINK.md). That demonstration is not the published binary, not a router result, and not release qualification. Licensing clearance is still required before any binary publication.

## Which tag is which

`v0.9.0-beta.4` is the latest prerelease and is source only. Hardware qualification of Beta 4 is not done. `v0.9.0-beta.3` is the latest prebuilt installer. `v0.9.0-beta.2` is superseded.

| Topic | Tag `v0.9.0-beta.3` | Superseded `v0.9.0-beta.2` |
|---|---|---|
| Dashboard label | 0.9 Beta 3 | 0.9 Beta 2 |
| Stock commit check | Loopback `auth-secret` on the router | Base64 `auth-token` as Basic. Can stop with `Bad token format` |
| Removal backup | Unique directory per removal | Fixed path |
| LCD recovery helper | In the runtime archive and required by the stock installer | Not in that runtime archive |
| `REG-WAN-SSH-BOOT` | Open historical finding. Cause and attribution remain undetermined. No disclosure process is underway. | Same current-tree statement |
| Hardware run of the archive | This archive was not run on a router | Not the corrected-installer lifecycle |

The standing model is [THREAT-MODEL.md](THREAT-MODEL.md). The test plan is [docs/SECURITY-TEST-PLAN.md](docs/SECURITY-TEST-PLAN.md). Release gates are [docs/RELEASE-CHECKLIST.md](docs/RELEASE-CHECKLIST.md).
