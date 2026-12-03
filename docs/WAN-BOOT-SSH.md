# WAN SSH during boot

Continuous external TCP monitoring during reboot of the development router confirmed native WAN IPv6 SSH before the management guard. This page records that measurement, why this tree cannot close it, and how to test a future change. It is not a hardware validation of a fix. Boot exposure is not gone.

## Confirmed measurement

Firmware `BZ.6.6.118`. WAN interface `ath5`. WAN IPv6 `fd1a:9826:66d0:bfe2:8eed:e1ff:fe6e:4666`.

| Observation | Value |
|---|---|
| First successful WAN SSH | 21:08:10.531 |
| Last successful WAN SSH | 21:09:02.120 |
| Successful WAN SSH connections | 83 |
| Exposure window | 51.589 seconds |
| Successful connections to 8080 or 8443 | none |

SSH stopped accepting once `UTR_RC3` became effective. Ports 8080 and 8443 stay down until `service.sh` starts the admin listeners, and that start is after the guard. An earlier sampled IPv4 reboot monitor recorded 723 probes and zero successful connections. That sample is not proof of zero IPv4 boot exposure.

## What this tree can start, and when

`tools/stock-config90.py` is the persistent startup this repository installs. It writes one cron job:

- `cron.1.job.1.schedule=* * * * *`
- `cron.1.job.1.cmd=/etc/persistent/utr-enhanced/service.sh`

Cron resolution is one minute. The last successful WAN SSH at 21:09:02.120 is the minute boundary after the first success at 21:08:10.531, plus the time the watchdog needs to insert the chain. Shortening that schedule is not available in this cron record, and a shorter poll would still start after Dropbear. This change leaves the schedule as `* * * * *`.

Inside the watchdog loop, `web/patch-service90.py` applies `health09.sh --guard-only` before the admin listeners. `web/guard93.sh` builds `UTR_RC3` on both `iptables` and `ip6tables`: return `lo` and `br-lan`, then drop TCP 22, 8080, and 8443. The jump is kept as the first `INPUT` rule. A later native flush is repaired on the next pass of that loop (about every 5 seconds once the watchdog is already running) and on the health sample. None of those passes exist until cron has started `service.sh`.

Other files in the tree are not earlier hooks:

- `/etc/persistent/profile` is a login script. `docs/STOCK-INSTALL-90.md` states the stock installer does not change it. It does not run at boot.
- No installer writes `rc.prestart`, `rc.poststart`, `rc.presysinit`, or `inittab`. Those names are not a hook this firmware image is shown to call.
- `tools/native80.sh` can print `sshd.*` and `iptables.*` key names from `system.cfg`. The probe output is not in the tree, and the probe does not include `ip6tables.*`. Unofficial UniFi property lists mention `sshd.N.ifname`, which some devices turn into `dropbear -p ifname:port`. That list is not a capture from this UTR, and a wrong interface stops SSH until Dropbear can bind. This change does not write `sshd.*` or `iptables.*`.
- Rebuilding `/etc/dropbear/authorized_keys` does not change the listen address. Dropbear is already accepting connections before that rebuild runs.

LAN SSH on `br-lan` (`192.168.29.1`) and physical recovery stay in place. The chain returns `br-lan` and `lo` before the drops. Forwarding, VPN transports, and IPv6 addressing are not modified. IPv6 is not disabled.

The first watchdog pass writes `/tmp/utr93-boot-order` before `--guard-only`:

```text
before-guard ssh22=yes uptime=SECONDS
```

`ssh22=yes` means something was already listening on port 22. On the measured boot that listener is native Dropbear. The file is how a later boot shows the pre-Dropbear window is still open. Writing it does not close the window.

## Hardware validation procedure

Run this from a host that is upstream of the WAN interface, not on `br-lan` and not inside Teleport or another VPN. Keep a LAN path to `192.168.29.1` and physical access to the router. Do not disable IPv6. Do not change forwarding or VPN for the sake of the probe. Do not publish a GitHub release from the result.

1. Record the current WAN IPv4, WAN IPv6, and the upstream adapter that will source the probes. Confirm the router firmware is `BZ.6.6.118` and the WAN interface name (`ath5` on the measured boot, or `eth0` / `usb0` if that is the uplink).
2. Start continuous TCP connection attempts to ports 22, 8080, and 8443 on both WAN addresses. Begin before the reboot and keep going until at least 120 seconds after the WAN address answers and `/tmp/utr93-boot-order` exists. Log every success with a timestamp. A steady-state snapshot such as `tools/wan93.ps1` after the router is already up does not measure this window.
3. Reboot the router from the LAN or the local controls. Leave the upstream probes running.
4. From the LAN, after the watchdog is up, check all of the following:
   - `ssh ui@192.168.29.1` still reaches a shell.
   - `ip -6 route` still shows the uplink's IPv6 default route when the WAN has IPv6.
   - `iptables -S INPUT` and `ip6tables -S INPUT` show one `-j UTR_RC3` and it is the first `INPUT` rule.
   - `iptables -S UTR_RC3` and `ip6tables -S UTR_RC3` return `lo` and `br-lan`, then drop TCP 22, 8080, and 8443.
   - `iptables -S FORWARD` and `ip6tables -S FORWARD` are the native rules, not a chain this test replaced.
   - `/tmp/utr93-boot-order` contains `before-guard ssh22=yes` or `before-guard ssh22=no`.
5. Read the upstream log:
   - A claim that WAN IPv6 SSH is closed for the whole boot requires zero successful TCP connections to port 22 on the WAN IPv6 address, including the interval before `/tmp/utr93-boot-order` is created.
   - Zero successes on 8080 and 8443 only show that those listeners start after the guard. They say nothing about native Dropbear.
   - `ssh22=yes` means port 22 was already open when the guard first ran. That boot did not close the pre-Dropbear window.
   - Probe IPv4 the same continuous way. The earlier 723-probe sample is not a substitute.
   - Repeat across a cold power cycle and a software reboot. One pass is one measurement.

Until a mechanism in this tree is shown to run before Dropbear, and a probe meeting step 5 records zero WAN SSH successes, describe the boot window as open. Do not describe this document, or the boot-order file, as hardware validation of a fix.
