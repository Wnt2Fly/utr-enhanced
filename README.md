# UTR-Enhanced

<a href="https://buymeacoffee.com/wnt2fly"><img src="https://cdn.buymeacoffee.com/buttons/v2/default-orange.png" alt="Buy me a coffee" height="40" width="auto"></a>

## About

UTR-Enhanced is an unofficial local HTTPS dashboard and LCD renderer for the UniFi Travel Router. It runs beside stock firmware BZ.6.6.118.

**A local web dashboard and custom LCD experience for the UniFi Travel Router, running alongside its original firmware.**

[UTR Enhanced 0.9 Public Beta 2](https://github.com/Wnt2Fly/utr-enhanced/releases/tag/v0.9.0-beta.2) · [Installation](#requirements) · [Display Studio](#display-studio) · [Recovery and security](#recovery-and-security)

> [!WARNING]
> **Experimental public beta — spare hardware only.** On firmware BZ.6.6.118, completed UTR Enhanced 0.9 Public Beta 2 suites recorded 404 successful assertions, with no outstanding failures in those runs. The runs cover read-only, LCD, controls and password rotation, browser, post-reboot, credential, flash-readback, and firewall checks, and they repeat baseline assertions. They do not mean every vulnerability is fixed. Fresh stock installation and removal are not hardware-validated. The user-facing 0.9 Public Beta 2 labels (pull request 8, merge `1de943a`) have not undergone that complete hardware regression cycle. Root SSH and persistent configuration changes are required. Do not install on a router you depend on for travel, work or emergency connectivity. Keep a private backup and independent recovery access.

![Overall status dashboard 7.9; network identifiers redacted](docs/images/overall-status-v79.png)

*Actual 7.9 desktop capture; network identifiers redacted. Some sampled metrics had not populated yet.*

<details>
<summary>Mobile dashboard</summary>

<img src="docs/images/mobile-overall-status-v79.png" width="360" alt="Mobile overall status dashboard">

</details>

## Why this exists

The UniFi Travel Router is a compact way to take your network and VPN connectivity with you. UTR Enhanced began as an experiment to bring more local visibility and control to that hardware without giving up the native UniFi experience. The goal is an offline-capable, browser-based interface inspired by the convenience of traditional router administration pages, plus a customizable physical LCD.

## What it is — and what it is not

UTR Enhanced is an independent, unofficial software add-on. It runs on the device alongside Ubiquiti's existing firmware and uses its native services where practical. It installs a small native application and HTTPS gateway, supporting scripts and persistent configuration. It does **not** flash a replacement kernel or bootloader. It does write to the router's persistent configuration storage, so it is not a risk-free or read-only modification.

- Not OpenWrt, DD-WRT, a firmware image, a UniFi controller, or a replacement for the UniFi mobile app.
- Not a Ubiquiti product, endorsement, or supported extension. Compatibility with future firmware is not guaranteed.
- Not a VPN service. Existing native Teleport, WireGuard and OpenVPN facilities remain responsible for VPN connectivity.
- Not an attempt to bypass captive portal payment, device limits, access policies or provider terms.
- Not a finished general-purpose router management platform. Some pages expose diagnostics rather than editable configuration.
- No external cloud service is required by the local dashboard itself. Native services may still require Internet access.

- Dedicated login and logout, random RAM-only session cookies (`__Host-utr90`, eight-hour absolute expiry, `Secure`, `HttpOnly`, `SameSite=Strict`), and a shared five-failure / 30-second lockout for the login form and Basic API authentication. Password changes invalidate existing sessions. A revoked password offered to the API or to a new browser login gets 401. Basic API access requires `X-UTR-API: 1`. An API request for `/`, including one that sends the stored verifier, gets 401. A browser request without that header still redirects to the login page. Loopback calls use a separate `auth-secret`.
- Management firewall reconciliation for IPv4 and IPv6, including duplicate `UTR_RC3` and legacy `UTR_V05` jump cleanup. The service applies the WAN drop for SSH, 8080, and 8443 before the admin UI listens when that loop is present, and a failed drop stops those listeners. On BZ.6.6.118, the six tested steady-state WAN management connections failed to connect, and firewall rules stayed deduplicated after reboot. IPv6 route verification is still outstanding. That steady-state result does not cover boot. Continuous monitoring recorded 83 successful WAN IPv6 SSH connections on `ath5` across 51.589 seconds before the guard. A second dual-stack reboot, on the build with the LCD recovery helper, recorded at least 40 WAN IPv6 SSH connections across at least 54.506 seconds. That build had no pre-Dropbear control. See `docs/WAN-BOOT-SSH.md`. That window is still open.
- Automatic native LCD handover in the developer upgrade installer; optional experimental custom LCD startup after reboot, off by default.
- Compressed ARM backend, explicit flash save with a 20,000-byte reserve inside a 400,000-byte budget, and selected-file readback verification. The latest measured persistent storage on the development router was 324,014 bytes (compressed archive 311,077 plus `system.cfg` 12,937). With the reserve that is 344,014 of 400,000.
- Precompiled CLI trial/commit/removal tooling for stock devices; no compiler required for installation. Portable upgrades and repair are not included.

## Features

| Area | Available in the development lineage |
|---|---|
| Overall status | Uplink, VPN, wireless clients, traffic, firmware, uptime, CPU and memory |
| Monitoring | CPU, RAM and bandwidth history; interface counters; radio and routing diagnostics |
| Wireless | Hidden SSID controls; client list; cached scan and native connection controls |
| Travel | Uplink connection, captive portal detection controls and browser-session usage estimates |
| VPN | Native profile discovery, selection and restricted inactive-profile management; Teleport status and recovery controls |
| Diagnostics | Ping, DNS and interface information; router-originated iperf3 tests against a private server |
| Display Studio | Real framebuffer mirror; custom screen rotation, ordering, duration and solid color/gradient backgrounds; native display settings |
| Administration | Local HTTPS authentication, maintenance controls, diagnostic exports and flash save |
| Installer | SSH-based precompiled runtime trial and commit; developer upgrades, preflight checks, private backups and flash readback |

Feature presence is not proof that every native operation works on every firmware. See the validation section below.

## Display Studio

The standard UTR development unit exposes an ST7789 LCD framebuffer: 135 × 240 pixels, 16-bit RGB565, 270 bytes per row (64,800 bytes per frame). Direct reading and temporary custom rendering have been demonstrated on physical hardware. The renderer uses compact graphics and antialiased font assets rather than a large runtime graphics stack.

![Display Studio 7.9, SSID redacted](docs/images/display-studio-v79.png)

![Eight real LCD captures in preview mode](docs/images/lcd-gallery-v79.png)

*Actual 7.9 screenshots; network and VPN site names redacted.*

Custom screens include network, traffic, system, VPN, clock, branding, route and memory views. Select which screens are shown, their order and the dwell time for each. Pure black is the default custom background; solid colors and gradients are optional.

### Individual LCD screens

| Network | Traffic | System | VPN |
|---|---|---|---|
| ![Network](docs/images/lcd-network-v79.png) | ![Traffic](docs/images/lcd-traffic-v79.png) | ![System](docs/images/lcd-system-v79.png) | ![VPN](docs/images/lcd-vpn-v79.png) |
| **Clock** | **Branding** | **Route** | **Memory** |
| ![Clock](docs/images/lcd-clock-v79.png) | ![Branding](docs/images/lcd-branding-v79.png) | ![Route](docs/images/lcd-route-v79.png) | ![Memory](docs/images/lcd-memory-v79.png) |

Continuous rendering is opt-in. Save & Apply starts the playlist; explicit flash save retains settings. Stock mode is the default on reboot unless the experimental boot option is enabled and saved. Native motion/timeout behavior is suspended during custom rendering. The heartbeat guard resumes the native display if the renderer fails. If the renderer and guard are both gone, the service watchdog resumes only the native processes it recorded by pid and start time, then restarts a continuous playlist. On firmware BZ.6.6.118, one 40-second test forcibly terminated both custom processes with SIGKILL. The independent watchdog restored both suspended native LCD processes within four seconds. Continuous custom rendering restarted within ten seconds with new renderer and guard PIDs and remained active for the rest of that test. That is the only hardware run of this simultaneous-crash path. The WAN IPv6 boot SSH window remains open (`docs/WAN-BOOT-SSH.md`).

## Administration

![Administration 7.9](docs/images/administration-v79.png)

<details>
<summary>Earlier development screenshots (v4)</summary>

![Overall status v4](docs/images/overall-status-v4.png)

![Display Studio v4](docs/images/display-studio-v4.png)

<img src="docs/images/lcd-branding-v4.png" width="135" alt="LCD branding v4">

</details>

## Compatibility

| Device / environment | Status |
|---|---|
| Standard UniFi Travel Router, BZ.6.6.118 | Tested development hardware; fresh-stock path unverified |
| Other firmware, UTR-LR and other UniFi devices | Unsupported; do not install |
| Linux / macOS | Intended CLI hosts; macOS untested |
| Ubuntu 24.04 / WSL2 | Developer build and testing environment |

## Prerequisite: SSH access on stock firmware

UTR Enhanced requires legitimate root-equivalent SSH access. Some UniFi mobile app versions hide or omit Device Authentication / SSH settings. An older Android app may be necessary to enable SSH. The development notes identify UniFi Android **10.33.2** as the version used; this is not a guarantee for every firmware or mobile OS. The exact app build and menu wording should be independently checked before public release.

1. On a trusted Android device, use an older signed UniFi app build if the current app does not expose SSH. Verify its provenance and signing identity; do not install an untrusted modified APK. This is an app downgrade, not a router firmware downgrade. Avoid using outdated apps for routine administration afterward.
2. Select the Travel Router in the app, open Device Authentication (wording may vary), enable SSH and choose a strong unique password.
3. Reboot if required and connect locally to the router. Confirm the router's host key and test `ssh ui@192.168.29.1`, then `id -u` (expected `0`). Configure a dedicated SSH key and the `utr` alias as described below. Never disable host-key verification or expose SSH to the WAN.
4. Return to a supported current app after setup if possible, and verify SSH still works. iOS alternatives and other app builds are not validated by this project.

## Requirements

A directly connected LAN computer, Bash, Python 3, OpenSSH with legacy SCP support (`scp -O`), curl, gzip, cmp, and OpenSSL 1.1.1+ or compatible with `req -addext`. Linux and macOS are intended targets; macOS has not been tested. No ARM compiler, Zopfli, Playwright, WSL or graphical installer is needed to install an exported runtime.

Enable SSH using the router's supported configuration method. Configure an SSH key and an SSH alias, for example in `~/.ssh/config`:

```sshconfig
Host utr
    HostName 192.168.29.1
    User ui
```

Verify the router host key independently before trusting it. If the installed SSH server requires older algorithms, use narrowly scoped options for this alias only after checking the host key. Verify `ssh -o BatchMode=yes utr id -u` returns `0`. Use `export UTR_TARGET=other-alias` if necessary. Password prompting is intentionally not supported by this beta.

## Download and verify the public beta

Download the [runtime archive](https://github.com/Wnt2Fly/utr-enhanced/releases/download/v0.9.0-beta.2/utr-enhanced-beta2.tar.gz) and [SHA256SUMS](https://github.com/Wnt2Fly/utr-enhanced/releases/download/v0.9.0-beta.2/SHA256SUMS) from the [v0.9.0-beta.2 release page](https://github.com/Wnt2Fly/utr-enhanced/releases/tag/v0.9.0-beta.2). Final reproducible builds, signing, and packaging for this beta are still outstanding, so that release is not published by this documentation update. In the download directory:

```bash
# Linux (verify the runtime entry only)
grep '  utr-enhanced-beta2.tar.gz$' SHA256SUMS | sha256sum -c -
# macOS alternative
# grep '  utr-enhanced-beta2.tar.gz$' SHA256SUMS | shasum -a 256 -c -
```

After a successful checksum check:

```bash
tar -xzf utr-enhanced-beta2.tar.gz
cd utr-enhanced-beta2
```

When that archive is published, it is the precompiled UTR Enhanced 0.9 Public Beta 2 runtime. See `RELINK.md` and `licenses/` inside it for source and licensing information.

## On a separate stock test router

```bash
./install.sh check
./install.sh trial runtime --confirm-stock
```

Trial creates a private backup and newly generated admin password under `~/utr-private-backups/`, starts the service, and checks the management guard and certificate-verified HTTPS. It does not prompt for a password: it prints `Trial running; password and private backup:` and that directory, and the password is the file `admin-password` there. Open https://192.168.29.1:8443 and use username `admin` with that file. The certificate is self-signed; verify it against the backed-up certificate before trusting it. Never publish backups or passwords.

Do not click Save settings to flash, reboot, or perform native settings changes during trial. Native operations can persist the trial unexpectedly. If trial fails, inspect the error and use the owned removal command below if applicable; automatic rollback is not guaranteed. After checking operation, explicitly persist the installation:

```bash
./install.sh commit --confirm-flash
```

This writes flash and checks readback. It refuses existing cron configurations rather than overwriting them. A previous removal backup does not block commit. Each removal keeps its own directory under `/tmp`, and a failed flash write restores the directory created for that attempt. On firmware BZ.6.6.118 the corrected installer removed a committed installation, started a fresh trial with no reboot, and committed while that backup was still present. An independent flash readback matched the factory-reset native firewall baseline. A monitored reboot started Enhanced automatically, both guards reported protected, and the listeners stayed on `127.0.0.1:8080` and `192.168.29.1:8443`. No WAN IPv6 SSH exposure was observed on that restart. That observation does not resolve `REG-WAN-SSH-BOOT`. Polling does not prove there is no arbitrarily short window. Commit does not send `auth-token` as a Basic password. After the service starts, that file is a `p2$` verifier. Verification reads `auth-secret` on the router and uses it only for `127.0.0.1:8080`. The browser password remains `admin-password` in the private backup. Reboot and verify HTTPS, LCD, and IPv4/IPv6 firewall rules. On the development router, steady-state WAN management connections failed to connect and the reconciled rules stayed deduplicated after reboot. Continuous monitoring confirmed a 51.589-second WAN IPv6 SSH window before the guard, and a second reboot on the LCD-recovery build recorded at least 54.506 seconds and at least 40 connections. `docs/WAN-BOOT-SSH.md` is the measurement and the retest procedure. This tree does not close that window. No listener-level mitigation is included. Do not enable experimental boot LCD mode for the initial test.

## Remove

```bash
./install.sh remove --confirm-remove
```

Only installations created by this stock installer are eligible. This does not uninstall older developer installs. It preserves unrelated cron entries or refuses conflicts. It does not automatically restore the entire native configuration or revert settings you changed while using the app. If removal fails, preserve the private backup and inspect before retrying. Do not restore another router's backup.


## Limitations

Fresh trial, commit, and removal on a stock router have not been validated on physical hardware. Developer upgrades on the BZ.6.6.118 unit did: Beta 1 to Beta 2 migration, Beta 2 to Beta 2 upgrade, automatic rollback of a failed installation, and reboot recovery. The stock trial path still does not guarantee automatic rollback. There is no portable upgrade or repair command in this beta. Existing development installs should continue using their existing upgrade tooling. The stock script uses the shared 400,000-byte budget, including a 20,000-byte reserve. The latest measured persistent storage on the development router was 324,014 bytes (compressed archive 311,077 plus `system.cfg` 12,937). With the reserve that is 344,014 of 400,000. Initial stock installation and removal still need separate hardware testing; use only on a spare router. The full assertion list is in the changelog.

## Developer installation and validation

Existing compatible developer installations use the Git-tracked developer upgrade tooling, not the public stock installer. `web/utr-v90-install.sh` does not prompt for a password. When the stored token is already an `s1$` or `p2$` verifier, set `UTR_ADMIN_PASSWORD` to the existing web admin password, or it exits with `Stored password verifier is not a login credential. Set UTR_ADMIN_PASSWORD to the web admin password.` It signs in as `admin` at https://192.168.29.1:8443. A legacy base64 bearer is used as-is. See [development toolkit](docs/TOOLKIT.md), [developer upgrade notes](docs/RC4.md) and [stock installation notes](docs/STOCK-INSTALL-90.md). Do not run archived installers sequentially on stock hardware. Developer builds require the ARM GNU cross-compiler and development dependencies. Verify host keys and maintain a private recovery backup.

### Cross-compile utr-web and utr-gateway-lan

From a clean checkout, this builds the two ARM binaries from tracked sources:

```bash
sudo apt-get install gcc-arm-linux-gnueabihf
./web/build-host.sh
```

`gcc-arm-linux-gnueabihf` provides `arm-linux-gnueabihf-gcc`. `web/build-host.sh` runs the local compile section of `web/utr-v90-install.sh` and stops before that installer copies anything from a router. The gateway compile uses `-mcpu=cortex-a7 -mfloat-abi=softfp -fno-stack-protector -fno-builtin -fno-pie -no-pie -nostdlib -Wl,-e,_start -Wl,--dynamic-linker=/lib/ld-musl-arm.so.1`. The backend compile uses `-Wall -Wextra -Werror=trigraphs -static -Os -ffunction-sections -fdata-sections -Wl,--gc-sections -s -mcpu=cortex-a7`. Python 3 and gzip are required. When the `zopfli` Python module imports, the script recompresses `utr-web.gz` with the same five-iteration step as the installer.

Outputs:

- `build/host/utr-web`
- `build/host/utr-web.gz`
- `build/host/utr-gateway-lan`
- `build/host/status.sh`, `action.sh`, `health09.sh`, `service.sh`
- `build/host/apply.sh`, `connect20.sh`, `scan20.sh`, `scan11.sh`, `recovery11.sh`, `display30.sh`, `tools30.sh`, and `settings`

`web/gateway.c` includes `auth.h`, and `auth.h` is gitignored. The host build applies the installer's rewrite instead, so the gateway reads `/etc/persistent/utr-enhanced/v05/auth-token` at runtime. No `auth.h` is required.

`web/replay-runtime.py` applies the checked-in installers from v0.5 through v9.0 in order and stops before every SSH step. That includes `web/save90.py`, `web/patch-guard93.py`, `web/patch-service90.py`, `web/patch-keys90.py`, and `web/patch-connect20.py`. `display30.sh` and `tools30.sh` are the v9.0 heredocs in `web/utr-v90-install.sh`. The router still holds its own `auth-token`, certificate, and `system.cfg`; those files are created on the device and have no installer source.

On the development router running BZ.6.6.118, completed suites passed with no outstanding failures in those runs: read-only integration 62/62, active LCD integration 70/70, active controls and password rotation 80/80, automated browser regression 107/107, post-reboot integration 62/62, independent backend authentication 4/4, credential permissions 3/3, flash readback 13/13, and firewall deduplication 3/3. That is 404 successful assertions, including repeated baseline assertions. These checks overlap, are not a security audit, and do not establish compatibility with other devices. The same router showed a successful Beta 1 to Beta 2 migration, Beta 2 to Beta 2 upgrades, automatic rollback during a failed installation, reboot recovery, firewall rules that stayed deduplicated after reboot, and an authentication lockout that expired without restarting the gateway. All six tested steady-state WAN IPv4/IPv6 management connections failed to connect. IPv6 route verification remains outstanding. Sampled IPv4 reboot monitoring recorded 723 connection attempts and zero successful connections; that sample does not prove the IPv4 boot window is closed. Continuous WAN IPv6 monitoring on `ath5` recorded 83 successful SSH connections across 51.589 seconds before the guard, and a second reboot recorded at least 40 connections across at least 54.506 seconds (`docs/WAN-BOOT-SSH.md`). The installed build had no pre-Dropbear control. That window is still open. Fresh trial, commit, and removal, modified-library relinking, and final release packaging remain outstanding. The user-facing 0.9 Public Beta 2 labels in pull request 8, merge `1de943a`, have not undergone this complete hardware regression cycle.

## Architecture and storage

Browser → LAN HTTPS gateway → loopback native HTTP backend → validated operations / stock services. The physical LCD renderer and watchdog run locally. The current implementation uses a native ARM application, stock shell tools, and a gateway adapted to the router's native TLS libraries. The gateway runs with the service's root privileges and does not provide full privilege separation. This is not an audited security boundary. The installer budget is 400,000 bytes, including a 20,000-byte reserve (`tools/storage-budget.sh`). The latest measured persistent storage on the development router was 324,014 bytes (compressed archive 311,077 plus `system.cfg` 12,937). With the reserve that is 344,014 of 400,000. The cfg partition is 1,048,576 bytes with 65,536-byte erase blocks. `cfgmtd` keeps an active image and a backup image, so an erase-aligned half is 524,288 bytes per image. The 380,000-byte payload ceiling stays under that half even after one erase block of slack. 400,000 is still an application cap. It was not proven by a flash write of a larger image. Never treat nominal flash capacity as guaranteed free space.

## Recovery and security

- Keep the installer-generated `releases/.../original` directory offline and private. It contains sensitive configuration, credentials and potentially private keys.
- The UTR Enhanced 0.9 Public Beta 2 developer upgrade installer performs native LCD handover automatically; restore stock before official firmware upgrades. If custom mode misbehaves, use Restore stock; if necessary use the verified SSH recovery path. Do not rely on the web interface as your only recovery mechanism.
- The installer prints a local `rollback.sh` path to restore changed application files. This is not a full factory restore or a guarantee of recovery from every failure. Experimental clean-device removal is documented for installations owned by the new stock installer; legacy installations are intentionally refused. Fresh-stock removal hardware validation is outstanding.
- Never expose the dashboard or SSH to the public Internet. On the development router, all six tested steady-state WAN IPv4 and IPv6 management connections failed to connect. IPv6 route verification is still outstanding. A sampled IPv4 reboot monitor recorded 723 connection attempts and zero successful connections. That sample does not prove the IPv4 boot window is closed. Continuous WAN IPv6 monitoring recorded a 51.589-second SSH window before the guard, and a second reboot recorded at least 54.506 seconds (`docs/WAN-BOOT-SSH.md`). That window is still open.
- Use a unique strong web password. The on-disk login secret is a PBKDF2-HMAC-SHA256 verifier (`p2$`, 100,000 iterations). The browser still sends the existing Basic bearer. The stored verifier and the loopback `auth-secret` are not login credentials. An API request for `/` that sends the verifier gets 401. A browser request without `X-UTR-API` still redirects to the login page. A failed rewrite leaves the previous verifier unchanged. The iteration count is sized for the gateway's 25-second request alarm and was not timed on the Cortex-A7. The gateway still uses the router's native TLS libraries, and its build still disables stack protection.
- Do not upload raw config, VPN profiles, private keys, firmware dumps, auth tokens or unredacted diagnostic files to issues or GitHub.

## Roadmap

Not yet implemented or fully validated: fresh stock installation and removal, portable upgrades and repair, full restorable backups, persistent SSH password and key management, LAN/DHCP/DNS editing, DHCP reservations, SSID/password editing, advanced radio settings, VPN importing, firewall and port-forwarding controls, QoS/SQM, timed network rollback, boot acceleration, UTR-LR support, and experimental persistent custom display startup with native power behavior. Client naming is available in UTR Enhanced 0.9 Public Beta 2.

## Contributing and reporting issues

For now, feedback and controlled testing are more useful than broad installations. Include model, firmware, UTR Enhanced version, exact steps, expected/observed behavior and a sanitized test report. Screenshots should have SSIDs, site names, addresses, MACs and credentials removed. Report suspected security defects privately to the maintainer rather than publishing exploit details. A public security reporting channel and contribution policy should be established before wider release.

## License and affiliation

Independent community project, not affiliated with or endorsed by Ubiquiti. UniFi, Teleport and Ubiquiti are names of their respective owner. Original firmware and native binaries remain subject to their respective terms. Original project code is offered under [MIT](LICENSE); see [third-party notices](THIRD-PARTY-NOTICES.md), [security policy](SECURITY.md) and [contributing](CONTRIBUTING.md). Do not redistribute proprietary firmware or private configuration.

The documented tag is [v0.9.0-beta.2](https://github.com/Wnt2Fly/utr-enhanced/releases/tag/v0.9.0-beta.2). Final reproducible Beta 2 release builds, signing, and packaging are still outstanding, and this documentation change does not publish that release. The published Public Beta 1 release reproduced both application executables byte-for-byte with the recorded toolchain. See `RELINK.md` in a runtime archive for build and relinking guidance. Modified-library relinking remains unverified. `web/build-host.sh` cross-compiles the ARM dashboard binaries from the tracked sources.
