# UTR Enhanced

**A local web dashboard and custom LCD experience for the UniFi Travel Router, running alongside its original firmware.**

> [!WARNING]
> **Developer preview — not a production-ready release.** Version 9.0 RC1 passed 68 integration, 97 browser, nine LCD/recovery and 54 post-reboot checks on one development router (overlapping checks). The About and attribution update requires its own validation. The stock installer and uninstaller remain experimental. Do not install on a router you depend on for travel, work or emergency connectivity. Root SSH and persistent configuration changes are required. Keep a recovery path and a private backup.

![Overall status dashboard 7.9; network identifiers redacted](docs/images/overall-status-v79.png)

*Actual 7.9 desktop capture; network identifiers redacted. Some sampled metrics had not populated yet.*

[View the mobile dashboard screenshot](docs/images/mobile-overall-status-v79.png).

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

## Version 9.0 release candidate

- Dedicated sign-in page, sign-out, random RAM-only session cookies, eight-hour absolute session expiry, and login throttling.
- Password changes invalidate existing sessions. API clients must explicitly include `X-UTR-API: 1` alongside Basic authorization.
- Administrative requests no longer reject clicks solely because telemetry is refreshing. Flash save retains a 20,000-byte reserve and verifies selected files after writing.
- Stock installation and removal are experimental. Custom LCD starts in stock mode after reboot; native network editing remains incomplete.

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
| Installer | SSH-based native ARM build and deployment, preflight checks, private backups, rollback attempt and flash readback |

Feature presence is not proof that every native operation works on every firmware. See the validation section below.

## Display Studio

The standard UTR development unit exposes an ST7789 LCD framebuffer: 135 × 240 pixels, 16-bit RGB565, 270 bytes per row (64,800 bytes per frame). Direct reading and temporary custom rendering have been demonstrated on physical hardware. The renderer uses compact graphics and antialiased font assets rather than a large runtime graphics stack.

![Display Studio 7.9, SSID redacted](docs/images/display-studio-v79.png)

![Eight real LCD captures in preview mode](docs/images/lcd-gallery-v79.png)

*Actual 7.9 screenshots; network and VPN site names redacted.*

Custom screens include network, traffic, system, VPN, clock, branding, route and memory views. Select which screens are shown, their order and the dwell time for each. Pure black is the default custom background; solid colors and gradients are optional.

### What's new in 7.9

- Save & Apply for continuous custom rendering, rather than requiring a repeated 120-second preview.
- Router-side playlist storage; use the explicit flash-save operation to retain the playlist across reboot.
- Heartbeat-based recovery watchdog and a stock-display restoration control.
- Local web administrator password rotation; existing Basic authentication remains in use.
- Separate integration test script with an optional active display test.

Custom mode is opt-in and runtime-only: reboot starts in stock mode. Native motion/timeout behavior is suspended during custom rendering. Continuous rendering beyond 120 seconds and manual stock restoration passed. Renderer crash-injection recovery passed in the development toolkit. Reboot persistence of the 8.0 application and SSH key was verified on the development router. 9.0 RC1 reboot validation also passed.

## Compatibility

| Device / environment | Status |
|---|---|
| Standard UniFi Travel Router, BZ.6.6.118 | Development hardware; earlier releases installed and flash-readback verified |
| 7.9 on the above firmware | 43 integration checks passed; further testing required |
| Other firmware versions | Not supported by current installer preflight |
| UTR-LR and other UniFi devices | Untested; do not install |
| Build host | Ubuntu 24.04 / WSL2, ARM GNU cross-compiler |

The existing upgrade installer assumes the default LAN address `192.168.29.1`, SSH alias `utr`, a matching configuration partition, and an existing compatible UTR Enhanced installation. It is **an upgrade installer**, not a fresh-stock bootstrap. Do not run the archived version scripts in sequence on a new router as a substitute for a supported installation guide.

## Prerequisite: SSH access on stock firmware

UTR Enhanced requires legitimate root-equivalent SSH access. Some UniFi mobile app versions hide or omit Device Authentication / SSH settings. An older Android app may be necessary to enable SSH. The development notes identify UniFi Android **10.33.2** as the version used; this is not a guarantee for every firmware or mobile OS. The exact app build and menu wording should be independently checked before public release.

1. On a trusted Android device, use an older signed UniFi app build if the current app does not expose SSH. Verify its provenance and signing identity; do not install an untrusted modified APK. This is an app downgrade, not a router firmware downgrade. Avoid using outdated apps for routine administration afterward.
2. Select the Travel Router in the app, open Device Authentication (wording may vary), enable SSH and choose a strong unique password.
3. Reboot if required and connect locally to the router. Confirm the router's host key and test `ssh ui@192.168.29.1`, then `id -u` (expected `0`). Configure a dedicated SSH key and the `utr` alias as described below. Never disable host-key verification or expose SSH to the WAN.
4. Return to a supported current app after setup if possible, and verify SSH still works. iOS alternatives and other app builds are not validated by this project.

## Experimental stock-device installation path (9.0 release engineering)

See [stock installation and removal](docs/STOCK-INSTALL-90.md). The new tooling can export the 9.0 application-only runtime, create per-device credentials and stage a clean-device trial before an explicit flash commit. It refuses a legacy installation and is **not validated on a separate stock router yet**. The standalone installer and removal remain unverified on stock hardware.

## Developer installation (existing compatible installation only)

Prerequisites: local wired/recovery access, already working compatible UTR Enhanced 7.9, passwordless root-equivalent SSH via `utr`, verified host key, the original Git-tracked gateway sources, and a known working backup. The repository must be available to your GitHub account. Use the reviewed release tag when one is published; do not pipe a remote script into a shell.

```bash
sudo apt update
sudo apt install git openssh-client build-essential gcc-arm-linux-gnueabihf binutils-arm-linux-gnueabihf libc6-dev-armhf-cross python3 curl gzip openssl
```

Clone the project into `~/utr-enhanced` using your authorized Git credentials. Set up an SSH alias with `HostName 192.168.29.1`, `User ui`, and a dedicated key; verify the actual router host key locally. Older firmware may require legacy RSA compatibility scoped to this alias only. Do not disable host-key verification.

```bash
cd ~/utr-enhanced/web
ssh -o BatchMode=yes utr 'id -u; cat /etc/version'
# Expected: 0 and BZ.6.6.118. Restore stock LCD in the existing dashboard first.
bash -n utr-v80-install.sh
./utr-v80-install.sh
```

If the installer fails a preflight or storage check, stop. Do not raise the capacity threshold or bypass compatibility checks. Keep the printed private backup and rollback path. Open `https://192.168.29.1:8443` after successful installation. Verify the certificate through a trusted local channel before supplying credentials; do not blindly accept a certificate warning.

## Validation and testing

The current test script assumes WSL with a writable `/mnt/d` and writes `utr-v79-test-report.txt` there. It uses SSH to obtain the existing certificate and authorization token temporarily. Do not share these temporary files or raw backups.

```bash
cd ~/utr-enhanced/web
bash -n utr-v79-test.sh
./utr-v79-test.sh
# Optional active LCD test: restore stock first and wake the screen.
./utr-v79-test.sh --display
```

The active test takes roughly 135 seconds plus request time, temporarily changes the display playlist and attempts to restore it. It does not intentionally save the test playlist to flash. Review the PASS/FAIL/SKIP counts; skips are not passes. Tests cover HTTP access, invalid payload rejection, LCD configuration schema and frame size, listener bindings and flash readback. The API suite does not prove WAN isolation, successful password changes, browser layout, network configuration, crash recovery or reboot persistence. The separate toolkit covers browser navigation and renderer crash recovery.

## Architecture and storage

Browser → LAN HTTPS gateway → loopback native HTTP backend → validated operations / stock services. The physical LCD renderer and watchdog run locally. The current implementation uses a native ARM application, stock shell tools and a gateway adapted to the router's native TLS libraries. This is not an audited security boundary. A conservative installer budget of 350,000 bytes includes a 20,000-byte reserve; the actual usable capacity of each redundant configuration slot is not established. Never treat nominal flash capacity as guaranteed free space.

## Recovery and security

- Keep the installer-generated `releases/.../original` directory offline and private. It contains sensitive configuration, credentials and potentially private keys.
- Restore stock display before upgrades. If custom mode misbehaves, use Restore stock; if necessary use the verified SSH recovery path. Do not rely on the web interface as your only recovery mechanism.
- The installer prints a local `rollback.sh` path to restore changed application files. This is not a full factory restore or a guarantee of recovery from every failure. Experimental clean-device removal is documented for installations owned by the new stock installer; legacy installations are intentionally refused. Hardware validation is outstanding.
- Never expose the dashboard or SSH to the public Internet. Listener binding and the existing firewall are not substitutes for independent WAN/IPv6 isolation testing.
- Use a unique strong web password. The current Basic-auth token is reversibly encoded, not a password hash; local credential handling and the native TLS implementation require security review.
- Do not upload raw config, VPN profiles, private keys, firmware dumps, auth tokens or unredacted diagnostic files to issues or GitHub.

## Roadmap

Not yet implemented or fully validated: first-time stock installation, clean uninstallation, full restorable backups, persistent SSH password and key management, LAN/DHCP/DNS editing, DHCP reservations, SSID/password editing, advanced radio settings, client naming, VPN importing, firewall and port-forwarding controls, QoS/SQM, timed network rollback, boot acceleration, UTR-LR support, and persistent custom display startup with native power behavior.

## Contributing and reporting issues

For now, feedback and controlled testing are more useful than broad installations. Include model, firmware, UTR Enhanced version, exact steps, expected/observed behavior and a sanitized test report. Screenshots should have SSIDs, site names, addresses, MACs and credentials removed. Report suspected security defects privately to the maintainer rather than publishing exploit details. A public security reporting channel and contribution policy should be established before wider release.

## License and affiliation

Independent community project, not affiliated with or endorsed by Ubiquiti. UniFi, Teleport and Ubiquiti are names of their respective owner. Original firmware and native binaries remain subject to their respective terms. Original project code is offered under [MIT](LICENSE); see [third-party notices](THIRD-PARTY-NOTICES.md), [security policy](SECURITY.md) and [contributing](CONTRIBUTING.md). Binary redistribution remains gated on dependency compliance and source review. Do not redistribute proprietary firmware or private configuration.

## Latest validation checkpoint

On December 2, 2026, the development UTR running BZ.6.6.118 passed 43 API/hardware checks, 81 browser/framebuffer checks and nine LCD capture/recovery checks, with zero reported failures. Counts overlap; they are not 133 independent feature tests. Browser checks covered desktop and mobile navigation, document width and JavaScript exceptions. The revised initial telemetry readiness checks passed on desktop and mobile. Some CPU, throughput and graph samples were still absent at capture time; the readiness check does not establish complete time-series availability. Valid password mutation, native network changes, reboot and WAN ingress remain untested. This is not a security audit or production release.

See [development toolkit](docs/TOOLKIT.md) for testing commands. Raw captures remain private.

## 8.0 hardware validation and 9.0 release tooling

8.0: 53 integration checks passed, 91 desktop/mobile browser checks passed, zero failures. Client label creation/removal and password rotation/restoration were tested. Physical 8.0 LCD recovery, reboot, independent WAN isolation and stock-device installation/removal remain unverified. The new release toolkit does not implement native DHCP, DNS, wireless or firewall mutations.

## 9.0 RC1 hardware validation

68 integration/control checks, 97 browser checks, nine LCD/recovery checks and 54 post-reboot checks passed on BZ.6.6.118. Counts overlap. Independent WAN ingress, first-time stock installation and removal are not yet validated. The subsequent About update is not yet hardware-tested. See [release gates](docs/PUBLIC-BETA-GATES.md).
