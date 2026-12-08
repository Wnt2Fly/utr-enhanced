# UTR Enhanced 0.9 Public Beta 2 installation and removal tooling

**Experimental; the application runtime is UTR Enhanced 0.9 Public Beta 2 (0.9.0-beta.2).** Do not use on the existing development router, except for export and reboot testing. No second stock router has been tested. Firmware BZ.6.6.118, standard UTR, default 192.168.29.1/24 LAN only. The trial is not a security sandbox: native firmware or the dashboard can write flash. Do not operate settings during a trial. Have physical recovery access, verified SSH host key and a known factory recovery procedure. No public redistribution until source/asset license and security review.

## On the existing development device

```bash
python3 tools/test-release90.py
./tools/release90.sh
./tools/reboot90.sh --confirm-reboot
```

The export defaults to `~/utr-release-artifacts/utr-90-runtime`; it refuses to overwrite. Only explicitly allowlisted application scripts and ARM executables are fetched, no settings, passwords, certificates, VPN secrets or native firmware. The manifest is integrity checking, not a signature. Review the exported scripts and embedded assets before sharing. Reboot checks refuse runtime/saved differences in the app and supported settings. The reboot requires physical access, no active custom LCD and no concurrent changes. It creates a private backup first. The existing tests are rerun after boot. It does not test WAN isolation or forwarding.

## On a second, stock device (not yet hardware-tested)

Point SSH alias `utr` at the second router; verify its identity and host key separately. Confirm passwordless root SSH, preferably persisted by a native supported method. Do not connect both routers with identical LAN addresses at once. The exported runtime directory may be copied to that machine after review. Install prerequisites: Bash, Python 3, openssh-client, OpenSSL, curl, gzip, coreutils. Do not use a third-party runtime bundle.

```bash
./tools/stock90.sh check
./tools/stock90.sh trial ~/utr-release-artifacts/utr-90-runtime --confirm-stock
```

`verify_web` requires the dashboard page to contain `0.9 Beta 2`. A runtime exported while the device still served `9.0 release candidate RC4` fails that check after the service has started. Build the bundle from this tree before the trial. The check is not optional.

Certificate-verified HTTPS must answer unauthenticated `GET /` with 303. `auth-token` is not sent as a Basic password. After the gateway starts, that file is a `p2$` verifier, and the verifier is not a login credential. The installer reads `auth-secret` on the router and requests `http://127.0.0.1:8080/` with `X-UTR-Auth`. That secret is not copied to the computer running the installer and is not sent to `192.168.29.1`. The browser login remains username `admin` and the `admin-password` file in the private backup.

The trial creates a new application directory, fresh random password and self-signed IP SAN certificate, takes a private snapshot, retains current driver hide/GRO values, disables optional recovery by default and starts the application without an intentional flash write. Use the printed private backup path to find `admin-password` and `utr.crt`. Verify TLS with the supplied certificate; do not ignore certificate warnings. A trial failure can leave staged files; inspect and remove the owned trial before retrying. No network configuration changes should be made while trialing.

After smoke testing, either remove it or explicitly commit:

```bash
./tools/stock90.sh commit --confirm-flash
```

The commit runs `verify_web` again, so a `p2$` `auth-token` does not have to be a Basic password. A previous removal directory does not block commit. The `a788ff7` installer still required `/tmp/utr90-removed` to be absent, so that physical commit on firmware `BZ.6.6.118` needed the stale RC4 directory archived by hand. On the corrected installer, same firmware, removal of the committed Beta 2 installation exited 0 and left `/tmp/utr90-removed.GHCPIe`. Stock preflight, a fresh trial with no reboot, and commit with that backup still present all exited 0. The flash write and the installer's readback passed, and the backup remained. No directory was archived by hand. All seven native `ip6tables.*` entries stayed. The native IPv4 and IPv6 firewall configuration matched the sorted factory-reset baseline. Both guards reported protected. Cron startup was the expected record. The storage projection was 323231 bytes, and 343231 bytes with the reserve, inside the 400000-byte budget. An independent final flash readback passed, and native IPv4 and IPv6 firewall configuration was identical to the factory-reset baseline. A final monitored reboot of that installation passed. Enhanced started automatically. Both guards reported protected. HTTP stayed on `127.0.0.1:8080` and HTTPS stayed on `192.168.29.1:8443`. No WAN IPv6 SSH exposure was observed on that restart. That observation is not the procedure in `docs/WAN-BOOT-SSH.md`. Polling does not prove there is no arbitrarily short window. The earlier missing native IPv6 configuration was not reproduced, and its cause is still unexplained. That run is not the host simulation, and it does not resolve `REG-WAN-SSH-BOOT`. Commit only accepts a configuration with no existing cron jobs; it installs the previously observed cron startup record, verifies that the live config has not changed since snapshot and performs flash readback, including `auth-token` and `auth-secret`. A refused flash write restores `system.cfg` from this attempt's snapshot and removes the cron marker written for the attempt. It does not change `/etc/persistent/profile`. That file is a login script, not a boot hook. The cron record starts `service.sh` once a minute, after native Dropbear. `REG-WAN-SSH-BOOT` stays open. A possible stock-firmware WAN SSH exposure during boot is under responsible disclosure and is not a resolved UTR Enhanced bug (`docs/WAN-BOOT-SSH.md`). The installed build had no pre-Dropbear control. Startup after reboot must still be verified. The window remains open. The runtime bundle must include `v05/lcd-recover40.sh`. The trial copies it and the commit readback compares it. The current budget is 400,000 bytes with a 20,000-byte reserve, from `tools/storage-budget.sh`. Never bypass it, and never pass `cfgmtd` the flag that skips its size check.

## Remove a stock90-owned installation

Restore stock display first, verify local SSH recovery, then run:

```bash
./tools/stock90.sh remove --confirm-remove
```

Removal refuses legacy installations, changed owned cron entries, or extra jobs in the owned slot. It stops the app, removes its dedicated firewall chain, removes the owned startup records and checks flash readback. Each removal moves the installation into a new `/tmp/utr90-removed.*` directory and leaves older backups in place. A failed flash write moves that same directory back and starts the service again. A missing precondition prints the reason and exits non-zero. Removed files remain on the router until reboot. Explicit user changes to native networking, credentials, VPN configuration or runtime driver settings are not reverted. Reboot and verify stock connectivity separately. A failure after the service is stopped may require manual recovery; retain private backups and do not factory reset automatically. Do not treat this beta as a supported uninstaller yet.

## Outstanding release gates

- Test on a separate stock UTR, trial discard, commit, reboot, remove, and second reboot.
- Independent upstream WAN/IPv6 isolation. `REG-WAN-SSH-BOOT` stays open and is under responsible disclosure (`docs/WAN-BOOT-SSH.md`). That page is not a probe procedure. Physical LCD behavior and native forwarding tests remain outstanding.
- Audit source, Git history, embedded assets, and license/third-party rights.
- Native DHCP/DNS, wireless, SSH and firewall editing remain out of scope until native apply/rollback semantics are verified. The existing native80 report is required for further work.
