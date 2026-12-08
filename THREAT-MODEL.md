# Threat model

This is the standing model for UTR Enhanced. It is not a completed security audit, and it is not a claim that WAN isolation holds. The supported baseline is a standard UTR on firmware `BZ.6.6.118`. Other models and firmware are outside this model.

## System

The add-on runs beside stock firmware. It does not replace the kernel or the bootloader. It does write `/etc/persistent` and calls `cfgmtd`. The public install path is `install.sh` to `tools/stock90.sh`. Developer upgrades SSH in as root and patch live files. The runtime path is: browser, TLS gateway on `192.168.29.1:8443`, loopback HTTP on `127.0.0.1:8080`, root shell helpers, and a framebuffer renderer.

Startup of the management guard is minute cron (`* * * * *`) launching `service.sh`. That is the earliest hook this tree installs. Native Dropbear is started by firmware init before that cron job. Native firewall entries can already be active then. The Enhanced guard is a later pass, not that native firewall.

## Assets

- The web admin password and the on-disk `p2$` verifier in `auth-token`.
- The separate loopback `auth-secret`.
- Dropbear `authorized_keys`, the device SSH host key, and the TLS private key.
- Wireless uplink passphrases and VPN profiles.
- Persistent configuration and the private installer backup.
- LAN administration and the ability to reboot, save flash, and change the uplink.
- Availability of native LCD processes `lcm-display` and `ulcmd`.

## Trust boundaries

- WAN versus `br-lan` and `lo`. `UTR_RC3` returns `lo` and `br-lan`, then drops TCP 22, 8080, and 8443 on both IPv4 and IPv6. Forwarding, VPN, and IPv6 addressing are not part of that chain.
- The TLS gateway versus the loopback backend. The backend trusts `X-UTR-Auth`. Any local process that can read `auth-secret` skips the login page.
- The browser versus the device. The login page sends the existing Basic bearer. The stored verifier is not that bearer. Cookie `__Host-utr90` is `Secure`, `HttpOnly`, and `SameSite=Strict`.
- This repository versus a published runtime tarball. A checksum is integrity of the downloaded bytes. It is not publisher authenticity. Two host rebuilds that match are reproducibility, not CI provenance. A green CI run is not that evidence.
- The developer machine versus the router. Installer SSH is root. Host tests do not cross this boundary.

## Adversaries

- A host on the WAN, including during boot, before cron has started `service.sh`.
- A host on the LAN, without the admin password.
- A process already running on the router. It is inside the root trust zone if it can read persistent files.
- A person with a leaked backup, an old session, or a revoked password.
- A malformed or hostile client of the HTTP parsers.

A person with physical access is the recovery assumption. Physical access is not treated as a defense against a WAN attacker.

## Required considerations

### Authentication

Sessions live in RAM, expire after eight hours, and are cleared when the password changes. Basic API authentication shares the five-failure, 30-second lockout. The stored verifier and `auth-secret` are rejected as login material. A failed verifier rewrite keeps the previous file. PBKDF2-HMAC-SHA256 uses 100,000 iterations so a login can finish inside the gateway's 25-second alarm. That is below the OWASP 600,000-iteration figure. The iteration count was not timed on the Cortex-A7.

### Authorization

State-changing requests need the action header. An API `GET /` that presents the stored verifier is rejected. A browser `GET /` without `X-UTR-API` redirects to login. Loopback authorization is possession of `auth-secret`, not a per-action user.

### Privilege separation

There is one administrative uid: root. The gateway binary is linked `-nostdlib -fno-stack-protector` against the router's TLS library (`web/utr-v90-install.sh`). A memory error there is a root compromise. CI sanitizers do not run that ARM binary.

### Credential exposure

Verifiers and the loopback secret are written mode `0600` through a temporary file. The uplink passphrase is kept off the connect script's command line and is still placed in the argument list of the stock wireless tool. Backups under `~/utr-private-backups/` and `releases/.../original` contain secrets and stay off the git remote. The login CSP in `web/patch-gateway90.py` still allows `script-src 'unsafe-inline'`.

### IPv4 and IPv6

Steady-state checks and boot checks are different, and the two address families are different. On the development router, steady-state probes of TCP 22, 8080, and 8443 on WAN IPv4 and IPv6 failed to connect after the guard was up. That does not describe boot. IPv6 route verification is still outstanding. See the confirmed boot finding below.

### Startup ordering

`/etc/persistent/profile` is a login script and is not a boot hook. This tree does not install `rc.prestart`, `rc.poststart`, or an inittab change, and it does not write `sshd.*` or `iptables.*` keys. The first watchdog pass records `/tmp/utr93-boot-order` before `--guard-only`. `ssh22=yes` means port 22 was already listening. Writing that file does not close the window. A later native firewall flush is repaired on a later pass of the guard, about every five seconds once the watchdog is already running.

### Concurrent operations

The gateway comment in `web/session90.h` states single-process, serial request handling. The watchdog identifies `service.sh` and will not start a second copy while one remains. Guard and jump commands take a bounded lock. The LCD recovery path takes the renderer flock and does nothing if the renderer or the guard still holds it. A busy xtables lock is retried a bounded number of times and then fails.

### Malformed inputs

Header parsers reject a missing CRLF, a duplicate selected header, a short or non-printable loopback secret, and a second `Content-Length` in `length20`. POST bodies used by the connect path are limited to 256 bytes. The checked-in gateway reads at most 8191 bytes into a NUL-terminated buffer. The patched gateway request buffer for the loopback path is 1024 bytes.

### Resource exhaustion

Login lockout and the fixed PBKDF2 cost bound authentication work. Flash save keeps a 20,000-byte reserve inside the 400,000-byte budget in `tools/storage-budget.sh`. Older upgrade scripts keep the ceilings they shipped with. The CI fuzzer caps inputs at 8192 bytes and limits one input to 10 seconds. That is a host limit, not a device quota.

### Process crashes

Killing only `utr40-render` was observed to let `lcm-display` and `ulcmd` resume, because the guard is their restarter. Killing the renderer and the guard together left both native processes stopped until the watchdog path in `web/lcd-recover40.sh`. One later 40-second SIGKILL of both custom processes on `BZ.6.6.118` restored the native processes within four seconds. That run is not a renderer-only, reboot, or repeated-suite result. A gateway `SIGALRM` is a per-request deadline and is not supposed to kill the process. A failed WAN drop stops `utr-web` and `utr-gateway-lan`.

### Persistent storage

Auth files, the loopback secret, and `utr.key` are checked for mode `0600` on the developer upgrade readback. A partial write should leave the previous verifier. Rollback restores the backed-up application files and both `service.sh` copies. It does not restore the whole native configuration. Cron owned by the stock installer is one job. Removal must not destroy unrelated cron entries.

### Recovery

Keep a LAN path and physical access. The installer-printed `rollback.sh` is not a factory restore. Do not restore another router's backup. Official firmware updates should be done with the native LCD restored. If a trial fails, do not save or reboot until the owned-removal path is understood.

## Open finding

### REG-WAN-SSH-BOOT

`REG-WAN-SSH-BOOT` is an open historical finding. Historical WAN IPv6 SSH exposure was observed on an earlier development configuration where native IPv6 firewall configuration was missing. Cause and attribution remain undetermined. Factory-reset stock firmware did not reproduce the exposure on a monitored warm reboot. This record does not call it a stock-firmware vulnerability. No disclosure process is underway. The current Enhanced install, removal, reinstall, and flash persistence kept all native firewall entries. Native firewall protection can already be operating while the Enhanced guard is not yet running. Warm and cold boots passed with zero observed successful WAN IPv6 SSH connections. Six steady-state IPv4 and IPv6 WAN management port tests passed. Polling cannot exclude short windows. The finding was not reproduced on the current hardware-tested configuration. The published Beta 3 tarball was not installed on hardware. The LAN SSH candidate is experimental and undeployed. The current-tree statement is `docs/WAN-BOOT-SSH.md`. Older commits are unchanged.

This tree does not install `rc.prestart` or `rc.poststart`, and it does not write `sshd.*`. Those are startup facts. They are not a cause for the historical observation.

## Confirmed defects

### Simultaneous LCD renderer and guard termination

Status: one hardware run of the simultaneous SIGKILL path. Not a full regression close.

On the development router, `SIGKILL` of `utr40-render` alone let `lcm-display` and `ulcmd` resume. `SIGKILL` of `utr40-render` and `utr40-guard` together left both native processes in state `T` through 15 checks over 30 seconds. Commit `e87e1c9` adds `web/lcd-recover40.sh` and `tools/test-lcd-recover40.py`. Those host tests pass in CI.

Commit `27e4b45` records one later 40-second test on `BZ.6.6.118`. Both custom processes were SIGKILLed. The watchdog restored `lcm-display` and `ulcmd` within four seconds. Continuous rendering restarted within ten seconds with new renderer and guard pids and stayed active for the rest of that test. The changelog calls the previously confirmed defect resolved in that tested scenario. No renderer-only kill, other signal, reboot, or repeated suite was run. That result does not close `REG-WAN-SSH-BOOT`.

## Unresolved limitations

- No security audit has been completed. WAN isolation is not guaranteed.
- `REG-WAN-SSH-BOOT` is an open historical finding. Cause and attribution remain undetermined. It was not reproduced on the current hardware-tested configuration. Polling cannot exclude short windows. The LAN SSH candidate is experimental and undeployed. See `docs/WAN-BOOT-SSH.md`.
- LCD simultaneous-crash recovery has one 40-second hardware run on `BZ.6.6.118`. Renderer-only kill, other signals, reboot, and a repeated suite were not run.
- The corrected stock installer on `main` had one BZ.6.6.118 lifecycle (removal, trial, commit, flash readback, monitored reboot). `v0.9.0-beta.3` packages that installer and was not a new physical run. The published `v0.9.0-beta.2` archive is an earlier installer and was not that run. Portable upgrade and repair are not implemented.
- GitHub private vulnerability reporting still has to be enabled by the maintainer before a public launch.
- The history screen `tools/audit-beta.py` is a human review. CI does not clear images, deleted blobs, or unreachable objects.
- Third-party redistribution, including the static glibc question, stays in `docs/REDISTRIBUTION-REVIEW.md`.
- Modified-library relinking of the published runtime is unverified.
- The ARM gateway is built without a stack protector. Host ASan does not run it.
- The login page CSP in `web/patch-gateway90.py` allows inline scripts. That file does not add a second dashboard CSP header.
- The wireless helper still passes the uplink passphrase to the stock tool.
- Rebuilding `authorized_keys` keeps a runtime key that was removed from the persistent list. Revoking a key means editing both the runtime file and the persistent file.
- IPv6 route verification on the development router is outstanding.
- One development device is the hardware baseline. It does not establish compatibility with other devices.

## What this model is not

A passing host test, a 20-second fuzz run, or a steady-state WAN probe does not retire a confirmed defect. Retiring the boot window requires the upstream procedure in `docs/WAN-BOOT-SSH.md`. Retiring the LCD case requires the dual-kill rerun in `docs/SECURITY-TEST-PLAN.md`.
