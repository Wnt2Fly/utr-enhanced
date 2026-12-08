# Compatibility

| Device or host | Status |
|---|---|
| Standard UniFi Travel Router, firmware BZ.6.6.118, LAN `192.168.29.1/24` | The only supported device. One development router is the hardware baseline. |
| Other firmware, UTR-LR, other UniFi products | Not supported. The stock installer checks `/etc/version` for `BZ.6.6.118` and stops otherwise. |
| Debian or Ubuntu, including Ubuntu on WSL2 | The package names in [INSTALL.md](../INSTALL.md) match those families. Ubuntu 24.04 / WSL2 is the named developer environment. The stock installer was not re-run from Windows for this documentation. |
| Other Linux | The installer needs `bash`, `ssh`, `scp -O`, `python3`, `curl`, `openssl`, `gzip`, and `cmp`. Package names were not checked. |
| macOS | Intended by the published README. Not tested. Not a hardware-validated installer host. |

The published archive and git `main` do not install the same `tools/stock90.sh`. See [INSTALL.md](../INSTALL.md).

Open product limits are in [SECURITY.md](../SECURITY.md). `REG-WAN-SSH-BOOT` stays open on the supported firmware and was not reproduced on the current hardware-tested configuration.
