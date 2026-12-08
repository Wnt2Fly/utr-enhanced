# REG-WAN-SSH-BOOT

Status: open historical finding. This page is the current-tree statement. Older commits are unchanged. This page is not a reproduction guide and not a measurement log.

Historical WAN IPv6 SSH exposure was observed on an earlier development configuration where native IPv6 firewall configuration was missing. Cause and attribution remain undetermined. Factory-reset stock firmware did not reproduce the exposure on a monitored warm reboot. Factory-reset stock had all seven native IPv6 firewall entries. This record does not call it a stock-firmware vulnerability. No disclosure process is underway.

The current Enhanced install, removal, reinstall, and flash persistence kept all native firewall entries. Independent flash readback matched. Warm and cold boots passed with zero observed successful WAN IPv6 SSH connections. The final monitored reboot passed. Six steady-state IPv4 and IPv6 WAN management port tests passed. Polling cannot exclude short windows, including an arbitrarily short one. The finding stays open and was not reproduced on the current hardware-tested configuration. The published Beta 3 tarball was not installed on hardware.

The LAN SSH candidate is experimental and undeployed. It does not close this finding.

## Native firewall and the Enhanced guard

These are different layers. Native IPv6 firewall protection can already be operating before Enhanced starts. On the hardware record below, that native IPv6 WAN firewall was active before Enhanced started. The Enhanced guard is the later `UTR_RC3` pass. It starts when minute cron runs `service.sh`. Native Dropbear listened while the Enhanced guard was not running.

On firmware `BZ.6.6.118`, the runtime built from `36fa740` is the hardware record for the current installation. Browser authentication passed. Warm and cold boots had zero observed successful WAN IPv6 SSH connections. The finding was not reproduced on that hardware-tested configuration.

## What this tree installs

The first management hook is minute cron, `* * * * *`, launching `/etc/persistent/utr-enhanced/service.sh`. Native Dropbear is started by firmware init before that job. `/etc/persistent/profile` is a login script and is not a boot hook. This tree does not install `rc.prestart` or `rc.poststart`. It does not write `sshd.*`. It does not call `cfgmtd -n`. It does not disable IPv6.

The first watchdog pass records `/tmp/utr93-boot-order` before the guard. `ssh22=yes` means port 22 was already listening. Writing that file does not close the finding.

`UTR_RC3` returns `lo` and `br-lan`, then drops TCP 22, 8080, and 8443 on other interfaces for both `iptables` and `ip6tables`. That chain is not a boot-time listen change. Forwarding and VPN are unchanged.

## What this page does not claim

A steady-state firewall check is not a continuous boot measurement. Polling cannot exclude short windows. `tools/test-boot-ssh93.py` checks the boot-order record and that this page stays an open historical finding without a public reproduction. This documentation change does not edit that test. A pass is not a WAN connection.

The LAN listen candidate in [SSH-LAN-CANDIDATE.md](SSH-LAN-CANDIDATE.md) is experimental and undeployed.
