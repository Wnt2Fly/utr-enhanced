# Changelog

## Unreleased — Stock removal backups

### Physical hardware, firmware BZ.6.6.118

These observations are from the development router. They are not results from `tools/test-stock90-commit.py`.

The runtime was built from `36fa740`. The installer was `a788ff7`. A Beta 2 trial passed certificate-verified HTTPS, loopback authentication after the `p2$` migration, both listeners, the IPv4 and IPv6 guards, and all seven native `ip6tables.*` entries. Native IPv4 and IPv6 firewall configuration matched the sorted factory-reset baseline. Removing an earlier RC4 trial left `/tmp/utr90-removed`. The next commit exited with no message because that installer required the path to be absent. The directory was archived by hand, and `install.sh commit --confirm-flash` then exited 0. An independent `cfgmtd` readback matched that same factory-reset baseline for the native IPv4 and IPv6 firewall entries.

A warm reboot and a later cold power cycle of that committed installation both kept all seven native `ip6tables.*` entries. `cfgmtd` readback again matched the factory-reset native firewall baseline. Enhanced started from cron with no manual step. The IPv4 and IPv6 guards both reported protected. The `UTR_RC3` jump was first in the IPv6 INPUT chain. Native IPv6 WAN DROP rules remained. The Enhanced IPv6 guard dropped TCP 22, 8080, and 8443 off `lo` and `br-lan`. HTTP stayed on `127.0.0.1:8080`. HTTPS stayed on `192.168.29.1:8443`. No successful WAN IPv6 SSH connection was observed on either restart. Browser authentication passed. WAN TCP checks for IPv4 and IPv6 on ports 22, 8080, and 8443 also passed. Those checks are not the boot procedure in `docs/WAN-BOOT-SSH.md`. Polling does not prove there is no arbitrarily short window. The previously recorded config loss and boot exposure were not reproduced on this clean installation. The cause of the earlier missing native IPv6 configuration was not identified. This does not resolve `REG-WAN-SSH-BOOT`.

### Corrected installer, physical hardware, firmware BZ.6.6.118

This run used the removal-backup installer. It is not a result from `tools/test-stock90-commit.py`.

Removal of the committed Beta 2 installation exited 0. The backup directory was `/tmp/utr90-removed.GHCPIe`. Stock preflight then exited 0. A fresh trial, with no reboot between removal and trial, exited 0. Commit with that backup still present exited 0. The flash write and the installer's readback passed. The backup was still present afterward. No directory was archived by hand. All seven native `ip6tables.*` entries were preserved. The diff of the native IPv4 and IPv6 firewall configuration against the sorted factory-reset baseline was empty. Both guards reported protected. Cron startup was the expected record. The storage projection was 323231 bytes, and 343231 bytes with the reserve, inside the 400000-byte budget.

The removal-backup lifecycle defect is hardware-validated as fixed on this run. An independent final flash readback passed. Native IPv4 and IPv6 firewall configuration was identical to the factory-reset baseline, and all seven native `ip6tables.*` entries were preserved. A final monitored reboot of this installation passed. Enhanced started automatically. Both guards reported protected. HTTP stayed on `127.0.0.1:8080` and HTTPS stayed on `192.168.29.1:8443`. No WAN IPv6 SSH exposure was observed on that restart. That observation is not the procedure in `docs/WAN-BOOT-SSH.md`. Polling does not prove there is no arbitrarily short window. The earlier missing native IPv6 configuration was not reproduced, and its cause is still unexplained. This does not resolve `REG-WAN-SSH-BOOT`.

### Installer change

`tools/stock90.sh` stored a removed installation at the fixed path `/tmp/utr90-removed`. Trial and check ignored that path. Commit and a later removal required it to be absent, and the remote test exited with no message. Each removal now creates `/tmp/utr90-removed.XXXXXX` with `mktemp -d` and moves the installation to `$backup/utr-enhanced`. Older backups, including a directory left at the old fixed path, stay where they are. Rollback moves that same directory back and restores `system.cfg` from the snapshot taken for that attempt. A refused flash write during commit restores `system.cfg` and removes the cron marker written for that attempt. Preconditions that used to fail silently now print a reason and exit non-zero. `verify_web` deletes its loopback secret file when the request finishes, and deletes the dashboard page when authentication fails.

`tools/test-stock90-commit.py` simulates trial, removal, trial, removal, trial, a refused flash write, commit, flash readback, reboot, a refused removal, removal, and another trial and removal. It requires every native `iptables.*` and `ip6tables.*` line to stay unchanged. It does not open a socket and it was not run on a router.

## Unreleased — Stock commit after the password-verifier migration

A Beta 2 trial on the development router, firmware BZ.6.6.118, at `36fa740` started the service. Authenticated HTTPS, both listeners, both firewall guards, and all seven native `ip6tables.*` entries passed. `install.sh commit --confirm-flash` then stopped with `Bad token format`. The original `auth-token` was 72 characters of Base64. After application startup and authentication it was exactly 100 characters and no longer Base64. That is the `p2$` verifier written by `web/session90.h`. No flash commit ran, no `stock90-cron` marker was written, and the native IPv6 entries stayed in place. This note does not repeat that trial on the router.

`tools/stock90.sh` `verify_web` was still sending `auth-token` as an HTTPS Basic credential. A `p2$` line is not a login credential, and the gateway rejects it. Commit verification now keeps the certificate-verified HTTPS check (unauthenticated `GET /` must return 303) and the `0.9 Beta 2` page check. The page is read on the router from `http://127.0.0.1:8080/` with `X-UTR-Auth`. The `auth-secret` file stays on the router. It is not copied to the installer, not put in the runtime package, and not sent to `192.168.29.1`. Flash readback also compares `auth-secret`. The browser password is still the private backup's `admin-password` file.

`tools/browser.py`, `tools/lcd-gallery.py`, `web/utr-v90-install.sh`, and `web/utr-v90-test.sh` already build the HTTPS bearer from `UTR_ADMIN_PASSWORD` when the stored token is `s1$` or `p2$`, and they require the stored verifier to be rejected. Older `web/utr-vNN-install.sh` scripts still match the gateway they install, which treated the file as the bearer. They were not changed.

`tools/test-stock90-commit.py` is a host simulation of trial, the verifier migration, a refused flash write, commit, flash readback, and reboot. It does not open a network connection and it was not run on a router. It is not a hardware result for flash, reboot, WAN isolation, or the stock installer.

## Unreleased — Stock trial version check

A stock trial on the development router, firmware BZ.6.6.118, started the service. The bundle was the earlier RC4 dashboard runtime plus `lcd-recover40.sh`. `verify_web` in `tools/stock90.sh` still requires the authenticated dashboard to contain `0.9 Beta 2`. The page served by that runtime still contained `9.0 release candidate RC4`, so the installer reported failure after the service was up. `verify_web` is unchanged. This change does not remove that check.

The tracked dashboard title, the sidebar `Local administration · 0.9 Beta 2`, the About card, and the login footer already say `0.9 Beta 2`. That is the string the installer checks. The next trial has to use a runtime built from this tree. An exported RC4 `utr-web.gz` does not pass the check. This change does not deploy to a router and does not publish a release.

Recorded on that trial before the version check failed:

- Certificate-verified HTTPS returned 303 when unauthenticated.
- Authenticated HTTPS returned 200.
- Both firewall guards exited 0.
- Native IPv4 and IPv6 configuration entries were unchanged.
- All seven native `ip6tables.*` entries were still present.
- Native and Enhanced firewall rules were both present.

The earlier report of missing native IPv6 configuration was not reproduced. This note does not say that report is fixed. The next checkpoint is configuration persistence to flash and reboot. That checkpoint has not been run.

`REG-WAN-SSH-BOOT` stays open. The LAN SSH listen candidate stays a candidate.

### xtables lock during service startup

Service startup can log `Another app is currently holding the xtables lock`. The calls that still leave iptables stderr on the service log are the legacy `UTR_V05` chain setup in `web/utr-v05-install.sh` lines 207–209: `iptables -L UTR_V05`, `iptables -I UTR_V05`, and `iptables -A UTR_V05`. `-N` and `-C` on those same lines hide stderr, so a busy lock is treated as a missing chain or a missing rule. `web/patch-v05-firewall.py` previously wrapped only the INPUT jump.

Those commands run after `health09.sh --guard-only` in the same pass. `web/utr-v09-install.sh` lines 90–95 can start `health09.sh` in the background from `apply.sh`, and `tools/stock90.sh` line 95 runs `--guard-only` again while the service is up. Those paths hold the xtables lock. The chain commands do not.

`v05_chain` sends the same three rules through `v05_ipt`. A lock message is retried up to five times and is not written to the service log. If the lock is still busy, the function returns without inserting. The rules stay: create `UTR_V05` when it is absent, one `br-lan` accept for `192.168.29.0/24`, one final drop, then the existing single INPUT jump. `tools/test-v05-firewall.py` is a host simulation. It is not a hardware validation of this warning.

## Unreleased — LAN SSH listen candidate

`tools/ssh-lan-candidate.sh` rewrites a stock Dropbear port-22 listen from `-p 22` to `-p br-lan:22` and copies every other argument. It does not execute Dropbear, does not replace the stock binary, and does not write sshd keys or `system.ssh`. `tools/test-ssh-lan-candidate.py` is a host check. It is not a router result.

The WAN IPv6 SSH boot window recorded below remains open. This candidate is not hardware-validated as a fix. Boot exposure is not gone. `docs/SSH-LAN-CANDIDATE.md` is the procedure and the limit of what this tree can persist. `docs/WAN-BOOT-SSH.md` is unchanged.

## Unreleased — Configuration storage budget

The developer upgrade that installs `lcd-recover40.sh` aborted before deployment. The installer projected 335,040 bytes by adding uncompressed file sizes to the live archive, then 355,040 with the 20,000-byte reserve, against a 350,000-byte cap. The router stayed on the previous build. The simultaneous LCD recovery recorded below is a separate result and is unchanged.

Measured on the development router, firmware BZ.6.6.118, before that upgrade was deployed:

- Compressed persistent archive: 311,077 bytes
- `/tmp/system.cfg`: 12,937 bytes
- Combined: 324,014 bytes

With the reserve that is 344,014 bytes. An earlier Beta 2 note below records 324,001 bytes. 324,014 is the later measurement (311,077 + 12,937).

The 350,000-byte figure was an engineering cap. The installer stopped before `cfgmtd`, so it is not a flash rejection and it is not the size of the cfg partition.

The BZ.6.6.118 device tree places `cfg` at `0x300000` for `0x100000` bytes (1,048,576) on the SPI NOR. `/proc/mtd` reports that partition as `mtd10` with 65,536-byte erase blocks, 16 blocks in all. `cfgmtd` keeps an active image and a backup image. Splitting the partition on erase-block boundaries gives each image 524,288 bytes. The image header is inside the slot. 524,288 is that geometry, not a size `cfgmtd` printed. This change does not claim a flash write of a larger image. The flag that skips `cfgmtd` size checking is not used. A larger image can be checked against a regular file with `-o` set to that file, without selecting the `cfg` MTD. That probe was not run from this change.

The application budget is now 400,000 bytes and the reserve stays 20,000. The check is compressed archive + `system.cfg` + reserve <= 400,000, so the payload ceiling is 380,000. That stays under one slot even if a full erase block is header and alignment slack (524,288 − 65,536 = 458,752). The same constants are in `tools/storage-budget.sh`. The developer installer, the dashboard save, the stock installer, and the regression tests read them. Older upgrade scripts keep the limits they shipped with.

The precheck now copies `/etc/persistent` under `/tmp`, overlays the replacement files, measures `tar -czf` of that tree, and adds the live `system.cfg` size. It no longer adds uncompressed script sizes. A verifier that is not already `p2$` is staged as 100 incompressible bytes. A missing `auth-secret` is staged as 64 incompressible bytes. Both `service.sh` copies stay. The second copy is there on purpose, and the compressed archive is what counts. No security control, recovery script, user setting, or native firmware file is removed to make the old cap. `lcd-recover40.sh` is required on the fresh-install bundle and on export, and the upgrade still installs it. A failed precheck prints `PRE-DEPLOYMENT ABORT` and does not replace application files or start `cfgmtd`. The same ceiling is checked again immediately before the flash write; a failure there does not start `cfgmtd`.

This budget change is not a hardware retest of installation. The next installer run prints the staged compressed size. That run has not been done. The rejected uncompressed projection, 355,040 bytes with the reserve, is an upper bound on that staged size and is under 400,000. The LCD recovery result below stands on its own.

## Unreleased — Release engineering

Development and release rules are in `AGENTS.md`, `THREAT-MODEL.md`, `SECURITY.md`, `docs/RELEASE-CHECKLIST.md`, and `docs/SECURITY-TEST-PLAN.md`. GitHub Actions runs host quality gates only. Merging to `main` does not publish a release. The WAN IPv6 SSH boot window recorded below remains open.

## Unreleased — WAN SSH boot window, second measurement

The WAN IPv6 SSH boot window is still open. This is a second physical failure on the same development router. It is not a closure of the window. A post-boot firewall check is not a resolution, and this entry is not hardware-validated as a fix.

Firmware BZ.6.6.118. WAN interface `ath5`. WAN IPv6 `fd1a:9826:66d0:bfe2:8eed:e1ff:fe6e:4666`. The installed build included the LCD recovery helper and the 0.9 Public Beta 2 version labels. Dual-stack WAN reboot monitoring failed.

- First successful WAN IPv6 SSH: 21:33:47.458
- Latest successful WAN IPv6 SSH: 21:34:41.964
- at least 40 successful TCP connections
- Exposure at least 54.506 seconds
- No observed IPv4 management exposure in this run
- No WAN connections to 8080 or 8443
- Same behavior as the earlier measurement on this interface and address (83 connections, 51.589 seconds)

### Installed build

There was no pre-Dropbear control in any tree this install could have contained. `e87e1c9` adds the LCD helper and does not change Dropbear. `9dc571f` documents the first measurement and writes `/tmp/utr93-boot-order` inside the minute-cron service loop, immediately before `UTR_RC3`. That file is a marker for a listener that is already up. It was not assumed to be deployed. `27e4b45` is the LCD hardware note and does not change the installer. If the device was last written by the `e87e1c9` installer, it has the helper and the late guard, without the marker. If the installer was run again after `9dc571f`, it has the marker as well. Neither image binds SSH to the LAN address before firmware init starts Dropbear.

### No listener-level mitigation

No supported persistent configuration in this repository, or in the captured stock notes, restricts native Dropbear to the LAN address before it starts. The installers do not execute Dropbear. They do not write `sshd.*` or `iptables.*`. They do not install `rc.prestart`, `rc.poststart`, or an inittab change. Unofficial access-point property lists mention `sshd.N.ifname`; that list is not a capture from this UTR, and a wrong interface can stop LAN SSH. `rc.poststart` on older AirOS runs after services. This change does not disable IPv6 and does not call `cfgmtd -n`. Minute-cron firewall repair stays late, and that approach is insufficient.

### Stock firmware

UTR Enhanced does not start Dropbear and does not change its command line. No UTR firewall command runs during the measured window, so the accepting socket is the native one. `docs/RC4.md` already says removal can restore the native firmware's previous management exposure, including IPv6 SSH. Stock init already has this exposure. This add-on fails to cover it until cron. A boot with this software removed was not measured, so the stock duration after the first minute is not known. The absence of observed IPv4 exposure in this run is not proof that IPv4 is closed.

### Disclosure

This warrants a private security disclosure to Ubiquiti. The disclosure was not sent. Do not publish a release from this result. Detail is in `docs/WAN-BOOT-SSH.md`.

## Unreleased — WAN SSH during boot

Continuous external TCP monitoring during a reboot of the development router, firmware BZ.6.6.118, WAN interface `ath5`, WAN IPv6 `fd1a:9826:66d0:bfe2:8eed:e1ff:fe6e:4666`:

- First successful WAN SSH: 21:08:10.531
- Last successful WAN SSH: 21:09:02.120
- 83 successful WAN SSH connections
- Exposure window: 51.589 seconds
- No successful connections to 8080 or 8443
- SSH exposure stopped once the management firewall guard became effective

An earlier sampled IPv4 reboot monitor recorded 723 probes and zero successful connections. That sample is not proof of zero IPv4 boot exposure.

### Limitation

The tree has no startup hook that runs before native Dropbear. The persistent hook this project installs is minute cron (`* * * * *`) launching `service.sh`. That process applies `UTR_RC3` before the admin listeners and again on later passes. Dropbear is already accepting WAN IPv6 SSH by then. The measured window matches that minute boundary. `/etc/persistent/profile` is a login file and is not a boot hook. This tree does not install `rc.prestart`, `rc.poststart`, or an inittab change. `sshd.*` and `iptables.*` key names can be probed, but no captured UTR `system.cfg` shows a listen or firewall entry that native init applies before Dropbear, so this change does not write those keys.

`UTR_RC3` still returns `lo` and `br-lan`, drops TCP 22, 8080, and 8443 on every other interface for both IPv4 and IPv6, and is put back at the front of `INPUT` when a later pass finds it missing or displaced. Forwarding, VPN, and IPv6 addressing are unchanged. That repair starts only after cron has launched the watchdog. The cron schedule is unchanged.

The first watchdog pass now records `/tmp/utr93-boot-order` before it applies the chain. `ssh22=yes` means port 22 was already listening. That record is how a later boot shows the pre-Dropbear window is still open. It is not a closure of the window.

This limitation is not hardware-validated as a fix. Boot exposure is not gone. The procedure is `docs/WAN-BOOT-SSH.md`.

## Unreleased — Independent LCD recovery

Hardware testing of 0.9 Public Beta 2 confirmed a defect in custom LCD crash recovery. The Public Beta 2 hardware results later in this file are unchanged. One later run on the same development router, firmware BZ.6.6.118, is recorded below. It is a single 40-second simultaneous SIGKILL of both custom processes. It does not cover a renderer-only kill, other signals, reboot, or a repeated suite. The WAN IPv6 boot SSH window remains open (`docs/WAN-BOOT-SSH.md`).

### Confirmed defect

On the development router, firmware BZ.6.6.118:

- SIGKILL of `utr40-render` only: `lcm-display` and `ulcmd` resumed within two seconds and stayed healthy. Continuous custom rendering restarted about 22 seconds later.
- SIGKILL of `utr40-render` and `utr40-guard` together: both custom processes died. `lcm-display` and `ulcmd` stayed stopped through 15 checks over 30 seconds. Nothing else resumed them.

The guard is a child of the renderer session. It is the only process that was resuming the native display. Killing both leaves the renderer lock free and the native processes stopped.

### Fix

- The renderer writes `/tmp/utr40-owned` before it stops `lcm-display` and `ulcmd`. Each line is the process name, pid, and `/proc` start time.
- The persistent service watchdog calls `lcd-recover40.sh` on every pass. That script is supervised independently of the renderer and the guard.
- Recovery takes the existing renderer flock (`/tmp/utr40-display.lock`) with a non-blocking exclusive lock. If the renderer or the guard still holds it, recovery does nothing.
- A free lock with a matching ownership record means custom rendering was abandoned. Recovery sends SIGCONT only to a stopped process whose name and start time still match. A reused pid, a different command name, or a process this software did not stop is left alone.
- A stock request (`/tmp/utr40-display.stop`) still resumes those processes and does not restart the playlist. The continuous marker is removed only for that stock path, so a renderer-only crash can still restore the saved playlist.
- After the native processes are running again, a remaining `/tmp/utr94-continuous` marker and a non-empty saved playlist start one `--lcd-continue` pass. No reboot and no flash write are required.
- The ownership record and the continuous marker stay in `/tmp`. The persistent addition is one copy of `lcd-recover40.sh` plus a short call in both `service.sh` copies. Firewall and network rules are not modified.

### Hardware result on BZ.6.6.118

One 40-second test on the development router, firmware BZ.6.6.118. Both custom processes (`utr40-render` and `utr40-guard`) were forcibly terminated with SIGKILL.

- The independent watchdog restored both suspended native LCD processes (`lcm-display` and `ulcmd`) within four seconds.
- Continuous custom rendering restarted automatically within ten seconds, with new renderer and guard PIDs, and remained active for the rest of the 40-second test.
- The previously confirmed simultaneous-crash recovery defect is resolved in this tested scenario.

No other crash-recovery scenario was run. This result does not close the WAN IPv6 boot SSH window.

## 0.9.0-beta.2 — Security, Reliability and Hardware Validation

UTR Enhanced 0.9 Public Beta 2 is the work merged after Public Beta 1 (`v0.9.0-beta.1`) through pull request 8 (`1de943a`). It covers credential storage, authentication, firewall handling, SSH key reconciliation, wireless passphrase handling, the HTTPS gateway deadline, watchdog lifecycle, installer recovery, regression tests, and version labels. It does not mean every vulnerability is resolved. Source changes below are what those commits implement. The hardware section is separate and records completed runs on one development router with firmware BZ.6.6.118.

### Credential storage

- The on-disk login secret is a `p2$` verifier: a 16-byte salt and PBKDF2-HMAC-SHA256 at 100,000 iterations. The stored line is 100 characters. The iteration count is fixed so a login can finish inside the gateway's 25-second request alarm. OWASP's 600,000-iteration figure is not the count this build uses.
- The browser still sends the existing Basic bearer, `base64("admin:" + password)`. The stored verifier is not that bearer.
- A legacy reversible bearer is rewritten to `p2$` on the next successful read. An older `s1$` line, salt plus SHA-256 of salt concatenated with the bearer, still checks the password and is rewritten to `p2$` after that login. A tagged line that is not a valid `s1$` or `p2$` verifier fails closed.
- A failed rewrite leaves the previous verifier in place, written through a temporary file at mode 0600 and renamed into place.
- `auth-secret` is a separate 64-character random loopback secret. The stored verifier and that secret are rejected as HTTPS Basic credentials and as `X-UTR-Login` values.
- When the stored token is already `s1$` or `p2$`, the installer and the test tools require `UTR_ADMIN_PASSWORD`. A legacy base64 bearer is still accepted for the first upgrade.

### Authentication, sessions, and throttling

- Changing the web password clears RAM sessions and reloads the verifier. A later login with the previous password fails. Offering a revoked password to the API, or using it to start a new browser session, returns 401. Restoring the previous verifier over SSH makes that password work again and rejects the temporary one the same way.
- The session cookie remains `__Host-utr90`, with `Max-Age=28800`, `Path=/`, `Secure`, `HttpOnly`, and `SameSite=Strict`. Login, logout, and state-changing requests still require the action header. Those cookie attributes and the action-header check were already present before this release. Beta 2 tests them against the new verifier.
- Basic API authentication shares the login form's five-failure, 30-second lockout. A lockout returns 429 with `Retry-After: 30`. A request without `X-UTR-API: 1` does not count as a failure. The same counter covers the login form and Basic API attempts.
- An API request for `/`, including one that presents the stored verifier, returns 401. A browser `GET /` without `X-UTR-API` still redirects to `/login` with 303. A wrong password on `/status` stays 401.

### Loopback authentication

- `127.0.0.1:8080` requires the `auth-secret` file in `X-UTR-Auth`. Comparison is constant-time. The header match is case-insensitive, duplicate `X-UTR-Auth` headers are rejected, and a short or non-printable secret is rejected.
- `X-UTR-Action: 1` remains a POST flag. It is not a loopback credential. An unauthenticated GET returns an empty 401 and does not return actions.
- The LAN gateway presents that secret on loopback requests and sends the real POST `Content-Length`. The gateway request buffer for that path is 1024 bytes.

### Firewall

- A failed WAN drop for TCP 22, 8080, and 8443 is a failure. The no-argument health path stops `utr-web` and `utr-gateway-lan` and exits non-zero. The previous `|| true` on that apply is gone.
- The v0.5 service loop runs `--guard-only` before those listeners start when `health09.sh` contains the guard. If that drop fails, the loop stops the listeners and retries. If the on-device service script has no v0.5 listener anchor, the early insert warns and continues.
- The same `UTR_RC3` chain is applied with `iptables` and `ip6tables`: return on `lo` and `br-lan`, then drop TCP 22, 8080, and 8443. Duplicate `-A INPUT -j UTR_RC3` jumps are removed and a single jump is kept at the front of INPUT. Unrelated INPUT rules are left in place.
- `iptables -C INPUT -p tcp --dport 8443 -j UTR_V05` does not see the saved rule, which includes `-m tcp`, so each pass was inserting another copy. The service now deletes only that exact jump and leaves one copy immediately after `-A INPUT -j UTR_RC3`, or first when that jump is absent. A later pass that already has the single jump does nothing else to INPUT.
- Guard and jump commands take a bounded lock. The guard lock retries a busy `flock` and returns failure if it cannot get the lock. An iptables command is retried only when stderr contains `xtables lock`. Any other iptables error returns immediately.
- These rules live in the running filter tables and are reconciled by the service. This release does not add a separate on-flash firewall ruleset.

### SSH authorized keys

- Dropbear's runtime `authorized_keys` is rewritten, when the persistent list is non-empty, as the unique union of the current runtime keys and `/etc/persistent/.ssh/authorized_keys`. Native runtime keys are kept. Duplicates are not appended on later passes. An empty persistent file does not erase the runtime file.
- A key that remains in the runtime file is still kept after it is removed from the persistent list. The rebuild is that union, not a deletion of native keys.

### Wireless passphrase handling

- The uplink SSID and passphrase are written to mode 0600 temporary files. A mode 0700 helper reads those files and sources `/usr/bin/syswrapper.sh`. The connect script's command line carries the file paths. There is no fallback that puts the passphrase back on that command line.
- The helper still places the passphrase in the argument list it hands to the stock wireless tool. Stock child processes may still receive it.

### HTTPS gateway timeout

- `SIGALRM` is caught when the gateway starts and again on each accept. `alarm(25)` is a per-request deadline. It no longer terminates the LAN gateway or the RAM sessions that process holds.

### Watchdog lifecycle

- Install and rollback restart through `web/watchdog90.sh`. A watchdog is identified from process command lines, not from the PID file. The command must be `service.sh` itself. Long installer shells and `sh -n` / `sh -c` are not signaled. The helper ignores its own process and its parent.
- Each match receives `TERM` and is rechecked for up to 20 seconds. A stale or unrelated PID is never signaled. The PID file is removed only after no watchdog remains. If any watchdog is still alive, startup does not run, so rollback cannot leave a second instance.
- Listeners are stopped only after the old watchdog is gone. Startup then requires exactly one watchdog.
- The deployed `service.sh` holds a lifetime `flock` when `flock` exists, so a stale PID file cannot start another copy. Without `flock`, it scans `/proc` the same way.
- Rollback does not run `--guard-remove`. If the restored health script still contains `UTR_RC3`, it is applied again with `--guard-only`.

### Installer backups, rollback, storage, and readback

- The developer upgrade backs up the top-level `service.sh`, `apply.sh`, `connect20.sh`, the v0.5 `service.sh` copy, `auth-token`, and `utr.key`, along with the persistent archive and `system.cfg`. Credential and key backups must be mode 0600 or the upgrade stops. A missing v0.5 `service.sh` is recorded as an empty file.
- On failure, automatic rollback restores the replaced application files, restores `auth-token` at mode 0600, removes `auth-secret`, restores both `service.sh` copies, and restarts through the single watchdog helper. If that rollback command itself fails, the installer prints the local `rollback.sh` path.
- The storage projection counts the seven replaced application files, `apply.sh`, `connect20.sh`, and both persistent `service.sh` copies. A verifier that is not already `p2$` is projected at 100 bytes. A missing `auth-secret` is projected at 64 bytes. The save still requires the estimated archive plus config plus the 20,000-byte reserve to fit in 350,000 bytes.
- Flash readback compares SHA-256 for those application files, `apply.sh`, `connect20.sh`, both `service.sh` copies, `auth-token`, and `auth-secret`, and checks mode 0600 on `auth-token`, `auth-secret`, and `utr.key`.

### Installer diagnostics

- Each installer HTTPS check prints its name and both status codes, in the form `name: HTTP <actual> expected <expected>`. The check does not print the request or the credential.
- The integration test records the same `HTTP <actual> expected <expected>` line when a status does not match, and it does not print credentials, headers, or the request.

### Regression tests

New host suites:

- `tools/test-session90.py` checks SHA-256 and PBKDF2-HMAC-SHA256 vectors, including the one-iteration and 4,096-iteration password/salt vectors, the `p2$` rewrite, mode 0600 on the verifier and secret, rejection of the stored verifier and the loopback secret, the API-versus-browser dashboard rule, `s1$` migration, fail-closed handling of malformed tagged lines, the shared lockout, and rejection of a replaced password. Login iterations inside this suite are lowered to 1,000. The shipped header stays at 100,000.
- `tools/test-loop90.py` checks that loopback calls need `auth-secret`, that `X-UTR-Action` alone is rejected, and that a wrong, duplicate, or short secret is rejected.
- `tools/test-keys90.py` checks the authorized-key rebuild and that the uplink passphrase stays off the connect script command line.
- `tools/test-cred90.py` checks the storage projection, rollback of `auth-token`, removal of `auth-secret`, mode 0600, descriptive HTTP checks, and the cookie-header order below.
- `tools/test-v05-firewall.py` runs three watchdog restarts against eleven duplicate `UTR_V05` jumps and checks that one exact jump remains.
- `tools/test-watchdog90.py` covers duplicate watchdogs, delayed termination, stale PID files, the lifetime flock, and refusal to start a second instance.

Updated suites:

- `tools/test-guard93.py` checks that a failed guard apply stops the admin UI, that a missing `flock` does not enter the retry sleep, and that an `xtables lock` error is retried.
- `web/utr-v90-test.sh` reads the login `Set-Cookie` header before the stored-verifier rejection replaces response headers. It expects 401 when the stored verifier, the previous password, or a temporary password is offered to the API or to a new browser login. It checks mode 0600 on the credential files. An unauthenticated browser `GET /` still expects 303.

### Test tool compatibility

- `tools/browser.py` and `tools/lcd-gallery.py` build the login bearer from `UTR_ADMIN_PASSWORD` when the stored token is `s1$` or `p2$`, and they require a 401 when that stored verifier is presented to the API. A legacy base64 bearer is used unchanged.
- `tools/reboot90.sh` includes `auth-secret` in the checksum and flash comparison when the file exists, and it requires mode 0600 on the credential files before reboot.
- `web/build-host.sh` cross-compiles `utr-web` and `utr-gateway-lan` from the tracked sources with `arm-linux-gnueabihf-gcc` and stops before any router copy. `web/replay-runtime.py` applies the checked-in installers from v0.5 through v9.0 and stops before every SSH step.

### Version labels

- Dashboard, About, and the login footer say `0.9 Beta 2`. The installer success banner says `0.9 Public Beta 2`. The public name is UTR Enhanced 0.9 Public Beta 2. The changelog version is `0.9.0-beta.2`. The documented tag is `v0.9.0-beta.2`. Leftover RC4 text is removed from those user-facing strings.
- On-device firewall chain names stay `UTR_V05` and `UTR_RC3`. Paths under `/etc/persistent/utr-enhanced` are unchanged.
- The user-facing label change is pull request 8, merge `1de943a`. That change has not undergone the complete hardware regression cycle. The completed runs below do not cover a full rerun of those labeled binaries.

### Hardware validation on BZ.6.6.118

These are completed runs on the development router. Counts include repeated baseline assertions. They overlap. They are not a security audit, and they do not establish compatibility with other devices or other firmware.

- Read-only integration: 62/62 passed.
- Active LCD integration: 70/70 passed.
- Active controls and password rotation: 80/80 passed.
- Automated browser regression: 107/107 passed.
- Post-reboot integration: 62/62 passed.
- Independent backend authentication: 4/4 passed.
- Credential permissions: 3/3 passed.
- Flash readback: 13/13 passed.
- Firewall deduplication: 3/3 passed.

Total: 404 successful assertions across these completed test runs, including repeated baseline assertions. Zero outstanding failures in these completed suites.

Also observed on that router:

- Successful Beta 1 to Beta 2 migration.
- Successful Beta 2 to Beta 2 upgrades.
- Successful automatic rollback during failed installations.
- Successful reboot and application recovery.
- Firewall rules remain deduplicated after reboot.
- All six tested steady-state WAN IPv4/IPv6 management connections failed to connect. IPv6 route verification remains outstanding.
- Sampled IPv4 reboot monitoring recorded 723 connection attempts with zero successful connections. That sample is not proof that the boot window accepts zero connections.
- Authentication lockout expired normally without restarting the gateway.
- Latest persistent storage: 324,001 bytes, leaving 5,999 bytes beyond the 20,000-byte safety reserve.

### Known limitations and outstanding validation

- The HTTPS gateway runs with the router's root service privileges. This release does not add full privilege separation.
- The gateway build still disables stack protection and still uses the router's native TLS libraries. The 100,000 PBKDF2 iterations were not timed on the Cortex-A7.
- The wireless helper can still expose the uplink passphrase to native child processes.
- Native firmware initialization can still open a gap before the service applies the firewall. The sampled reboot monitor above does not close that question. The early drop runs only when the v0.5 listener loop and the guard marker are present.
- Dedicated slow-connection, rate-limiter, and broader crash-recovery tests are still outstanding. The integration script still skips native network changes, WAN ingress, and crash injection. One later 40-second simultaneous SIGKILL of both custom processes is recorded under Unreleased — Independent LCD recovery and is not part of these Beta 2 suites.
- Fresh stock installation, trial, commit, and removal have not been validated on hardware.
- Final reproducible release builds, signing, and packaging for this beta are outstanding. Pull request 8 did not publish a GitHub release.
- The user-facing 0.9 Public Beta 2 labels from pull request 8, merge `1de943a`, have not undergone the complete hardware regression cycle.

## 9.0 RC — About update (unvalidated)
- Project links on login and dashboard; Administration About card; original-code MIT license and preliminary dependency notices.
- Optional browser-driven flash-save check; release version guard.

## 9.0 RC1
- Native session login/logout, password-change revocation, corrected flash-save budget and request handling.
- 68 integration/control, 97 browser, nine LCD/recovery and 54 post-reboot checks passed on one standard UTR.

## 8.0 Preview
- Teleport state, client labels, mobile menu and controlled password tests.

## 7.9 Preview
- Continuous runtime LCD playlists, watchdog and automated tests.
