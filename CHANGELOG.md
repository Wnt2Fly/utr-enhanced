# Changelog

User-facing notes. The latest prerelease is `v0.9.0-beta.4`, source only. The latest prebuilt installer is `v0.9.0-beta.3`. Merging to `main` does not publish a release.

## 0.9.0-beta.4

Tag `v0.9.0-beta.4`. Source only. No compiled runtime archive, no installer, and no gateway or `utr-web` binary. GitHub's automatic source archives are that git tree. They are not an installable runtime. `v0.9.0-beta.2` and `v0.9.0-beta.3` are unchanged.

Hardware qualification of Beta 4 is not done. Licensing clearance is still required before any binary publication. The supported migration from a stock-owned install is removal, then a fresh install. There is no in-place upgrade.

The Added, Changed, Fixed, and Security notes under Unreleased, and the release-engineering, LCD, operator, and availability sections, are the changes in that source tree relative to published Beta 3. They are not a new physical run, and they do not close `REG-WAN-SSH-BOOT`. The Documentation note under Unreleased is later wording on `main`. The tag itself still described `v0.9.0-beta.3` as the published prerelease.

## 0.9.0-beta.3

Tag `v0.9.0-beta.3`. GitHub release: UTR Enhanced 0.9 Public Beta 3. This remains the latest prebuilt installer. The dashboard, About card, and login footer say 0.9 Beta 3. The stock installer banner says 0.9 Public Beta 3.

This prerelease packages the corrected stock installer, the loopback `auth-secret` commit check, `lcd-recover40.sh`, unique removal directories, the 400,000-byte storage budget, and the documentation in that tag. It supersedes `v0.9.0-beta.2`. The Beta 3 archive was not run on a router. The hardware record below is the earlier corrected-installer run on BZ.6.6.118, not a new physical run of this archive.

## Unreleased

### Documentation

No runtime change and no new release. The README, install guide, build guide, security policy, and this changelog name `v0.9.0-beta.4` as the latest source-only prerelease and `v0.9.0-beta.3` as the latest prebuilt installer. Tag `v0.9.0-beta.4` does not contain that wording.

### Added

- The gateway and backend compile inputs are tracked in `src/shipped/`. The shell scripts from the host replay are tracked in `src/runtime/`. `web/build-host.sh` compiles those C and header inputs with the existing installer compiler lines. `tools/test-shipped-source.py` checks the tracked files against a fresh generator run and, when the ARM cross compiler is installed, checks that the rebuilt binaries match. Historical installers remain. This is a host cross-compile check, not a router result.
- Host quality gates for unit tests, ShellCheck, a secret scan, C analysis, sanitizers, and a short HTTP parser fuzz run. A green run is not a router result and does not publish a release.
- A LAN-only Dropbear listen candidate. It is experimental, undeployed, and not hardware-validated. It does not close `REG-WAN-SSH-BOOT`.
- `tools/pr23-lan-auth.sh` is a workstation script for the remaining PR 23 LAN authentication checks. Running it is not authorized by adding the file. A host run of `tools/test-pr23-lan-auth.py` is not a router result, and it does not close `REG-WAN-SSH-BOOT`.
- `tools/pr26-pie-gateway.sh` and `tools/pr27-bind-now.sh` are workstation scripts for the separate PIE and immediate-binding gateway swaps. They share `tools/hw-gateway-swap.sh`. Running them is not authorized by adding the files. A host run of `tools/test-hw-gateway-swap.py` is not a router result, and it does not close `REG-WAN-SSH-BOOT`.

### Changed

- The dashboard title, sidebar, About card, and login footer in this tree display 0.9 Beta 4. The About card names the GNU C Library and the GNU Lesser General Public License, version 2.1 or later. The About card still says that label is not a published release. Tag `v0.9.0-beta.4` later published this source tree only. It does not change the `v0.9.0-beta.3` archive, which still displays 0.9 Beta 3. The About text is compiled into `utr-web`, so a rebuild has a different hash from the validated backend. A host rebuild is simulated. It is not release qualification and it does not close `REG-WAN-SSH-BOOT`.
- `service.sh` and `apply.sh` reconcile authorized_keys only when the union of the persistent and runtime lines changes. A matching union leaves the runtime file in place. That reconciler passed on BZ.6.6.118. A native writer that does not take the lock can still change the runtime file between the compare and the replace. This does not close `REG-WAN-SSH-BOOT`.
- The gateway link is `-fno-stack-protector -fno-builtin -fPIE -pie -Wl,-z,now` with the musl interpreter. `-Wl,-z,lazy` is absent, and stack protection stays off. `tools/test-gateway-link90.py` checks that source line. These flags are the ones in commit `20314caa`, built as candidate run `48192459319` and run on the router as the combined candidate. It does not close `REG-WAN-SSH-BOOT`.
- The application storage budget used by the current stock installer, the developer installer, and the dashboard save is 400,000 bytes, with a 20,000-byte reserve in the comparison. Older upgrade scripts keep the limits they shipped with.
- Stock removal keeps each removed tree in its own directory. A failed flash write restores that attempt. Preconditions that used to exit without a sentence now print a reason.

### Fixed

- Stock commit no longer sends the on-disk `p2$` verifier as an HTTPS Basic password. It checks the dashboard on the router through the loopback secret. The browser password remains the private backup's `admin-password` file.
- The legacy `UTR_V05` chain setup retries a busy xtables lock. `tools/test-v05-firewall.py` is a host simulation. It is not hardware-validated.
- HMAC and PBKDF2 reject a message or salt longer than their fixed buffers and return a zero digest instead of writing past those buffers. A login password is still at most 100 bytes and the stored salt is still 16 bytes. The bounds gateway passed LAN authentication on BZ.6.6.118. The oversize branches were checked on the host. This does not close `REG-WAN-SSH-BOOT`.

### Security

`REG-WAN-SSH-BOOT` is an open historical finding. Historical WAN IPv6 SSH exposure was observed on an earlier development configuration where native IPv6 firewall configuration was missing. Cause and attribution remain undetermined. Factory-reset stock firmware did not reproduce the exposure on a monitored warm reboot. This record does not call it a stock-firmware vulnerability. No disclosure process is underway. The current Enhanced install, removal, reinstall, and flash persistence kept all native firewall entries. Warm and cold boots passed with zero observed successful WAN IPv6 SSH connections. Six steady-state IPv4 and IPv6 WAN management port tests passed. Polling cannot exclude short windows. The finding was not reproduced on the current hardware-tested configuration. The LAN SSH candidate is experimental and undeployed. The current-tree statement is [docs/WAN-BOOT-SSH.md](docs/WAN-BOOT-SSH.md). Older commits are unchanged.

On firmware BZ.6.6.118, one corrected-installer lifecycle was hardware-validated as fixed on this run for the removal-backup defect: removal, a fresh trial, and commit with the earlier backup still present, without archiving a directory by hand. An independent flash readback passed. Native IPv4 and IPv6 firewall configuration matched the factory-reset baseline. All seven native `ip6tables.*` entries stayed. A monitored reboot started Enhanced automatically. Both guards reported protected. HTTP stayed on `127.0.0.1:8080` and HTTPS stayed on `192.168.29.1:8443`. Browser authentication passed. Those results are the hardware record above. They do not close `REG-WAN-SSH-BOOT`.

`v0.9.0-beta.2` remains published and is superseded. Its commit path can still stop with `Bad token format`. That archive was not the hardware run above. The Beta 3 archive was not a new run of that record.

## Unreleased — Release engineering

Development and release rules are in `AGENTS.md`, `THREAT-MODEL.md`, `SECURITY.md`, `docs/RELEASE-CHECKLIST.md`, and `docs/SECURITY-TEST-PLAN.md`. GitHub Actions runs host quality gates only. Merging to `main` does not publish a release.

## Unreleased — Independent LCD recovery

One 40-second test on firmware BZ.6.6.118 used SIGKILL of `utr40-render` and `utr40-guard` together. The watchdog restored `lcm-display` and `ulcmd` within four seconds. Continuous custom rendering restarted within ten seconds and stayed active for the rest of that test. That is the only hardware run of this simultaneous-crash path. It does not cover a renderer-only kill, other signals, reboot, or a repeated suite. Host coverage is `tools/test-lcd-recover40.py`.

## Unreleased — Operator documentation

Documentation only. No runtime change and no new release.

- Workstation backups are a mode `0700` directory of mode `0600` files: `system.cfg`, pre-install `persistent.tar.gz`, `admin-password`, and `utr.crt`. `auth-secret` and `utr.key` are not in that folder. The operator deletes old directories. Nothing prunes them.
- Revoking an SSH key means editing both Dropbear key files. `/tmp/utr90-removed.XXXXXX` stays until the operator deletes it or `/tmp` is cleared.
- A signed-in admin can still change uplinks, Wi-Fi, network settings, the VPN kill switch, flash, and supported LCD actions.
- A checksum is integrity. Two host rebuilds that match are reproducibility. Neither is publisher authenticity or CI provenance. The Beta 3 archive includes `RELINK.md` and does not include a separate source tarball.
- Native firewall protection can already be operating while the Enhanced guard is not yet running. `REG-WAN-SSH-BOOT` stays an open historical finding. The published Beta 3 tarball was not installed on hardware.

## Unreleased — Management interface availability

Host tests and a written design. No gateway, lockout, or session behavior change. No new release.

- `tools/test-avail90.py` records the shared five-failure lockout, a plain-TCP stand-in for the request alarm, and the watchdog's `pidof` restart rule. The alarm stand-in is not TLS and not a router measurement.
- The design and the BZ.6.6.118 checks that are still required are in [docs/AUTH-AVAILABILITY.md](docs/AUTH-AVAILABILITY.md). Those checks were not run.
- Idle session timeout is not part of this change.

## 0.9.0-beta.2

Tag `v0.9.0-beta.2`, commit `1de943a`. GitHub release: UTR Enhanced 0.9 Public Beta 2. The dashboard, About card, and login footer say 0.9 Beta 2.

### Added

- On-disk login secret is a `p2$` verifier: salt and PBKDF2-HMAC-SHA256 at 100,000 iterations. The browser still sends the existing Basic bearer. The stored verifier is not that bearer.
- A separate loopback `auth-secret`. Loopback calls use it. The stored verifier is rejected as a login credential.
- Session cookie `__Host-utr90` (`Secure`, `HttpOnly`, `SameSite=Strict`, eight-hour absolute expiry). Password changes clear sessions. A revoked password offered to the API or to a new browser login gets 401.
- Basic API authentication shares the five-failure, 30-second lockout and requires `X-UTR-API: 1`. An API request for `/` gets 401. A browser request without that header still redirects to the login page.

### Changed

- Dropbear `authorized_keys` is rebuilt from the persistent list and the current runtime list when the persistent list is non-empty. An empty persistent file does not erase the runtime file. A runtime key removed from the persistent list is kept.
- The uplink passphrase is kept off the connect script command line. The helper still places it in the argument list of the stock wireless tool.
- The gateway build still disables stack protection and still uses the router's TLS libraries. The 100,000 PBKDF2 iterations were not timed on the Cortex-A7.

### Fixed

- The integration test reads the login cookie before a verifier rejection replaces those headers.
- A failed WAN drop for SSH, 8080, and 8443 stops the admin listeners when that loop is present. The v0.5 watchdog applies the drop before those listeners start.
- `SIGALRM` is a per-request deadline and does not kill the LAN gateway.

### Security

These source changes are in the published tag. They are not a statement that every limitation is closed. Fresh stock trial, commit, and removal were not hardware-validated for the archive this tag published. The development installation's integration and browser checks are not a security audit. IPv6 route verification is outstanding. The current statement of `REG-WAN-SSH-BOOT` is in the Unreleased section.

## 0.9.0-beta.1

Tag `v0.9.0-beta.1` is the earlier published prerelease. Its tree's changelog records the 9.0 RC login work, an 8.0 preview, and a 7.9 preview, plus integration, browser, LCD, and post-reboot checks on one standard UTR. Those notes are the tag. They are not repeated here as new results.
