# UTR Enhanced

[![Download Latest Beta](https://img.shields.io/static/v1?label=Download%20Latest%20Beta&message=v0.9.0-beta.3&color=2ea44f&style=for-the-badge)](https://github.com/Wnt2Fly/utr-enhanced/releases/tag/v0.9.0-beta.3)

[Download Latest Beta](https://github.com/Wnt2Fly/utr-enhanced/releases/tag/v0.9.0-beta.3)

<a href="https://buymeacoffee.com/wnt2fly"><img src="https://cdn.buymeacoffee.com/buttons/v2/default-orange.png" alt="Buy me a coffee" height="40" width="auto"></a>

UTR Enhanced is an unofficial local HTTPS dashboard and LCD renderer for the UniFi Travel Router. It runs beside stock firmware. It does not replace the kernel or the bootloader, and it does write persistent configuration.

The published prerelease is **UTR Enhanced 0.9 Public Beta 3** (`0.9.0-beta.3`, tag [v0.9.0-beta.3](https://github.com/Wnt2Fly/utr-enhanced/releases/tag/v0.9.0-beta.3)). The dashboard label in that published archive is **0.9 Beta 3**. The installer banner in that archive is 0.9 Public Beta 3. Sources in this tree display **0.9 Beta 4** and name the GNU C Library in the About section. That label is not a published release, and rebuilding from these sources does not replace the published archive. This is a spare-router beta, not a Ubiquiti product. [v0.9.0-beta.2](https://github.com/Wnt2Fly/utr-enhanced/releases/tag/v0.9.0-beta.2) is superseded. Do not use it for a new install.

[Install](INSTALL.md) · [Build from source](BUILD.md) · [Security](SECURITY.md) · [Changelog](CHANGELOG.md)

> [!WARNING]
> Use a router you can recover. Installation needs root-equivalent SSH and writes flash when you commit. `REG-WAN-SSH-BOOT` is an open historical finding. It was not reproduced on the current hardware-tested configuration. Polling cannot exclude short windows. See [docs/WAN-BOOT-SSH.md](docs/WAN-BOOT-SSH.md).

## What it does

- Local status, wireless, travel, VPN, and diagnostic pages over HTTPS on the LAN.
- Display Studio for the front-panel LCD, including a playlist of custom screens. Continuous custom display is off unless you turn it on.
- Login sessions, a separate loopback credential, and IPv4 and IPv6 management firewall rules beside the stock rules.
- A stock trial that can be committed to flash or removed. There is no portable upgrade or repair command in this beta.

It is not OpenWrt, a firmware image, a UniFi controller, or a VPN service. Native Teleport, WireGuard, and OpenVPN stay responsible for VPN connectivity.

![Overall status dashboard 7.9; network identifiers redacted](docs/images/overall-status-v79.png)

*7.9 desktop capture. Network identifiers are redacted. Some sampled metrics had not populated yet.*

<details>
<summary>Mobile dashboard</summary>

<img src="docs/images/mobile-overall-status-v79.png" width="360" alt="Mobile overall status dashboard">

</details>

## Display Studio

![Display Studio 7.9, SSID redacted](docs/images/display-studio-v79.png)

![Eight real LCD captures in preview mode](docs/images/lcd-gallery-v79.png)

*7.9 screenshots. Network and VPN site names are redacted.*

| Network | Traffic | System | VPN |
|---|---|---|---|
| ![Network](docs/images/lcd-network-v79.png) | ![Traffic](docs/images/lcd-traffic-v79.png) | ![System](docs/images/lcd-system-v79.png) | ![VPN](docs/images/lcd-vpn-v79.png) |
| **Clock** | **Branding** | **Route** | **Memory** |
| ![Clock](docs/images/lcd-clock-v79.png) | ![Branding](docs/images/lcd-branding-v79.png) | ![Route](docs/images/lcd-route-v79.png) | ![Memory](docs/images/lcd-memory-v79.png) |

<details>
<summary>Earlier development screenshots (v4)</summary>

![Overall status v4](docs/images/overall-status-v4.png)

![Display Studio v4](docs/images/display-studio-v4.png)

<img src="docs/images/lcd-branding-v4.png" width="135" alt="LCD branding v4">

</details>

![Administration 7.9](docs/images/administration-v79.png)

Day-to-day use of the pages is [docs/USAGE.md](docs/USAGE.md). Supported hardware and hosts are [docs/COMPATIBILITY.md](docs/COMPATIBILITY.md).

## If I uninstall, is the router exactly as it was?

No. Uninstall removes UTR Enhanced. It does not return every router setting to the moment before installation.

From the directory where you ran the installer, on your computer:

```bash
./install.sh remove --confirm-remove
```

Success ends with:

```text
PASS listeners removed. Native configuration changes explicitly made during usage are not reverted. Reboot to reset runtime driver settings.
```

A trial that was never saved to flash also prints `Trial removed; flash readback checked.`

Uninstall removes the Enhanced files, its service, the startup job this installer added, the dashboard listeners, and its firewall rules. It does not replace stock Ubiquiti firmware, and it does not put that firmware back, because the firmware was never replaced.

Settings you changed while Enhanced was in use stay. That includes Save settings to flash and changes made in the UniFi app. Reboot clears temporary driver settings that were not saved. It does not restore the earlier configuration.

Trial saved a private copy on your computer, under `~/utr-private-backups/`. The directory is mode `0700`. The files are mode `0600`: `system.cfg` and `persistent.tar.gz` from the moment trial started, plus the generated `admin-password` and `utr.crt`. `auth-secret` and `utr.key` are not in that folder. Delete old backup directories yourself. The installer does not prune them. It never copies that folder back onto the router. There is no verified restore command that makes the router match it.

Factory reset is the router's own reset, not this command. It removes the router's existing configuration. Use it only when that is what you want.

The checks after uninstall are in [INSTALL.md](INSTALL.md#will-uninstall-put-the-router-back-exactly).

## Install

The current install guide is [INSTALL.md](INSTALL.md). It covers SSH, the published archive, checksums, trial, the generated admin password, certificate checks, commit, reboot, and removal.

Download [utr-enhanced-beta3.tar.gz](https://github.com/Wnt2Fly/utr-enhanced/releases/download/v0.9.0-beta.3/utr-enhanced-beta3.tar.gz) and [SHA256SUMS](https://github.com/Wnt2Fly/utr-enhanced/releases/download/v0.9.0-beta.3/SHA256SUMS) from the v0.9.0-beta.3 release. Verify the checksum before you extract. The commands are in the guide. The checksum for `utr-enhanced-beta3.tar.gz` is `dabd2190601b918cbdec38bbd706e73fb9c506e765766f03336058f89e488f72`. That checksum is integrity of the download. It is not publisher authenticity. Two host rebuilds that match are reproducibility, not CI provenance.

That archive is the published installer. It was not run on a router. Hardware results in the changelog are for the corrected installer already on `main` before this archive was packed. Do not follow older notes in place of the guide. [docs/STOCK-INSTALL-90.md](docs/STOCK-INSTALL-90.md) only points here.

To compile and package a runtime yourself, use [BUILD.md](BUILD.md). That path uses this git tree, not the published binaries.

## Security and risk

The service runs as root. Commit writes the router's persistent configuration. Rollback of a developer upgrade restores application files. It is not a factory restore. Owned removal is only for an install this stock installer created.

`REG-WAN-SSH-BOOT` is an open historical finding. Historical WAN IPv6 SSH exposure was observed on an earlier development configuration where native IPv6 firewall configuration was missing. Cause and attribution remain undetermined. No disclosure process is underway. It was not reproduced on the current hardware-tested configuration. Native firewall protection can already be operating while the Enhanced guard is not yet running. Warm and cold boots passed with zero observed successful WAN IPv6 SSH connections. Six steady-state IPv4 and IPv6 WAN management port tests passed. Polling cannot exclude short windows. The LAN SSH candidate is experimental and undeployed. The published Beta 3 tarball was not installed on hardware. Reporting and the rest of the current limitations are in [SECURITY.md](SECURITY.md).

## Project links

Questions, install help, and compatibility notes go to [GitHub Discussions](https://github.com/Wnt2Fly/utr-enhanced/discussions), including [Q&A](https://github.com/Wnt2Fly/utr-enhanced/discussions/categories/q-a). Feature suggestions go to [Ideas](https://github.com/Wnt2Fly/utr-enhanced/discussions/categories/ideas). Actionable bugs go to [GitHub Issues](https://github.com/Wnt2Fly/utr-enhanced/issues). Vulnerability reports follow [SECURITY.md](SECURITY.md). Pull requests follow [CONTRIBUTING.md](CONTRIBUTING.md). Do not attach credentials, VPN profiles, private backups, or unredacted screenshots.

Independent project. UniFi and Ubiquiti are names of their owner. Original project code is [MIT](LICENSE). Notices are in [THIRD-PARTY-NOTICES.md](THIRD-PARTY-NOTICES.md). The short product warning is [DISCLAIMER.md](DISCLAIMER.md).

<a href="https://buymeacoffee.com/wnt2fly">Buy Me a Coffee</a>
