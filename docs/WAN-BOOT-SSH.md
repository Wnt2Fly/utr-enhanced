# WAN SSH during boot

`REG-WAN-SSH-BOOT` stays open.

A possible stock-firmware WAN SSH exposure during boot is under responsible disclosure. Stock Dropbear may accept WAN SSH before any UTR Enhanced hook runs. That is not a resolved UTR Enhanced bug. This page is not a measurement log and not a reproduction guide.

UTR Enhanced does not start Dropbear and does not change its command line. The add-on's first management hook is minute cron, which starts `service.sh` after firmware init. The steady-state `UTR_RC3` guard is a separate UTR Enhanced control. A steady-state firewall check does not close `REG-WAN-SSH-BOOT`. Polling does not prove there is no arbitrarily short window.

The LAN-listen candidate in `docs/SSH-LAN-CANDIDATE.md` is not installed by this tree, was not run on a router, and does not close `REG-WAN-SSH-BOOT`.

IPv4 boot exposure is not proven closed. IPv6 is not disabled. Forwarding and VPN are unchanged by this note. No control in this tree is claimed to bind native SSH before stock Dropbear.

Do not describe this case as closed or fixed. It is not hardware-validated as a fix. Boot exposure is not gone.

## Confirmed limitation

On firmware `BZ.6.6.118`, monitoring during reboot showed native WAN IPv6 SSH accepting connections before the management guard. SSH stopped accepting once `UTR_RC3` became effective. Ports 8080 and 8443 stay down until `service.sh` starts the admin listeners, and that start is after the guard. A sampled IPv4 reboot monitor is not proof of zero IPv4 boot exposure.

A later dual-stack reboot on the same development router failed the same way. The installed build included the LCD recovery helper and the 0.9 Public Beta 2 labels. This page does not treat a post-boot firewall check as a resolution, and it is not a hardware validation of a fix. There was no pre-Dropbear control in the tree that build could have been cut from. Do not read `9dc571f` as a deployed listen-address change.

## What the installed build could contain

- Public Beta 2 labels are `1f0e798`, merged as `1de943a`, an ancestor of the LCD helper.
- `e87e1c9` (2026-12-03 02:16:06 UTC) adds `web/lcd-recover40.sh` and teaches `web/utr-v90-install.sh` to install it. That commit does not change Dropbear.
- `9dc571f` (2026-12-03 02:20:13 UTC) records the limitation and the marker `/tmp/utr93-boot-order`, written inside the minute-cron `service.sh` loop immediately before `--guard-only`. It records whether port 22 was already listening. It does not change the listen address. This record does not assume the marker was on the device.
- `27e4b45` records the LCD SIGKILL result. It does not change the installer.
- Later process commits do not start Dropbear or write a listen address.

`web/utr-v90-install.sh` copies the on-device `service.sh`, applies `web/patch-service90.py`, and installs the LCD helper when that helper is in the tree being installed. It does not execute `dropbear`. `tools/stock-config90.py` writes one cron job, `* * * * *`, running `/etc/persistent/utr-enhanced/service.sh`. `web/restore-keys.sh` rewrites `/etc/dropbear/authorized_keys` after Dropbear is already accepting connections. Installers save with `cfgmtd -f /tmp/system.cfg -w -p /etc/`. This tree does not call `cfgmtd -n`.

An image last installed from `e87e1c9` has the LCD helper and the late `UTR_RC3` apply, and it does not have the marker. An image installed again from `9dc571f` or later also has the marker. Both have the same listener: native Dropbear, started by firmware init, with the management guard still waiting on minute cron. A later reboot matched that ordering.

## Later restarts on a clean installation

A warm reboot and a cold power cycle of a clean stock installation, runtime `36fa740` and installer `a788ff7`, did not reproduce the exposure recorded above. No successful WAN IPv6 SSH connection was observed on those restarts. Polling does not prove there is no arbitrarily short window. Those restarts were not a published boot procedure. They are not a hardware validation of a fix. `REG-WAN-SSH-BOOT` stays open. The cause of an earlier report of missing native IPv6 configuration was not identified on this installation.

Steady-state WAN TCP checks on that installation, and a later physical run of the corrected installer, are not that procedure either. They do not close this case.

A final monitored reboot of that corrected installation also passed. Enhanced started automatically. Both guards reported protected. HTTP stayed on `127.0.0.1:8080` and HTTPS stayed on `192.168.29.1:8443`. No WAN IPv6 SSH exposure was observed on that restart. An independent flash readback matched the factory-reset native IPv4 and IPv6 firewall baseline, including all seven native `ip6tables.*` entries. That reboot was not a published boot procedure. It is not a hardware validation of a fix. `REG-WAN-SSH-BOOT` stays open. Polling does not prove there is no arbitrarily short window. The cause of the earlier missing native IPv6 configuration was not identified.

## Listener-level mitigation

No supported persistent mechanism in this tree, or in the captured stock notes, binds native SSH to the LAN address before Dropbear starts. None was added.

Dropbear has no listen-address file here. The only Dropbear path the installers write is `authorized_keys`.

`sshd.N.ifname` appears on unofficial property lists for UniFi access points and switches. Those lists say they are undocumented, incomplete, and able to break a device, and they do not cover the Travel Router. `tools/native80.sh` can print `sshd.*` and `iptables.*` key names from `system.cfg`. That probe output is not in the tree, and the probe does not include `ip6tables.*`. Writing `sshd.1.ifname=br-lan` without a capture from this UTR can be ignored, or it can stop LAN SSH until Dropbear binds. That is not a supported configuration for this firmware. This change does not write `sshd.*` or `iptables.*`.

`/etc/persistent/profile` is a login script. `docs/STOCK-INSTALL-90.md` states the stock installer does not change it. It does not run at boot. No installer writes `rc.prestart`, `rc.poststart`, `rc.presysinit`, or `inittab`. Those names are not a hook this firmware image is shown to call. On older AirOS, `rc.poststart` runs after services have started, so it cannot bind the listener first. Some later Ubiquiti images disable custom init scripts entirely.

Restarting Dropbear from the minute-cron loop, bound to `192.168.29.1`, would still leave the stock socket up until cron, and it can drop the LAN session used for recovery. That is the same late hook.

IPv6 is not disabled. Forwarding, VPN, and LAN SSH on `br-lan` (`192.168.29.1`) stay in place. The firewall guard remains a repair that starts after cron. A steady-state drop is not a closed boot window. The minute-cron approach is insufficient.

## What this tree can start, and when

`tools/stock-config90.py` is the persistent startup this repository installs. It writes one cron job:

- `cron.1.job.1.schedule=* * * * *`
- `cron.1.job.1.cmd=/etc/persistent/utr-enhanced/service.sh`

Cron resolution is one minute. The open interval sits on that minute boundary, plus the time the watchdog needs to insert the chain. Shortening that schedule is not available in this cron record, and a shorter poll would still start after Dropbear. This change leaves the schedule as `* * * * *`.

Inside the watchdog loop, `web/patch-service90.py` applies `health09.sh --guard-only` before the admin listeners. `web/guard93.sh` builds `UTR_RC3` on both `iptables` and `ip6tables`: return `lo` and `br-lan`, then drop TCP 22, 8080, and 8443. The jump is kept as the first `INPUT` rule. A later native flush is repaired on the next pass of that loop (about every 5 seconds once the watchdog is already running) and on the health sample. None of those passes exist until cron has started `service.sh`.

Other files in the tree are not earlier hooks. The listener-level section above is why `sshd.*` and the `rc.*` names stay unwritten. Rebuilding `/etc/dropbear/authorized_keys` does not change the listen address. Dropbear is already accepting connections before that rebuild runs.

## Stock firmware or this add-on

UTR Enhanced does not start Dropbear and does not change its command line. Before the guard runs, no UTR firewall command has run, so the accepting socket is the native one. `docs/RC4.md` already says that removing this software can restore the native firmware's previous management exposure, including IPv6 SSH. Stock init already accepts WAN IPv6 SSH. This add-on covers that port only after minute cron. That is why the guard does not close the boot window.

A boot with UTR Enhanced removed was not measured. This does not establish how long stock would leave WAN IPv6 SSH open after the first minute. It does establish that the exposure is present before any UTR control runs. No IPv4 management exposure was observed in the second run. That sample is not proof of zero IPv4 boot exposure. Ports 8080 and 8443 belong to this project and start after the guard.

LAN SSH on `br-lan` (`192.168.29.1`) and physical recovery stay in place. The chain returns `br-lan` and `lo` before the drops. Forwarding, VPN transports, and IPv6 addressing are not modified. IPv6 is not disabled.

The first watchdog pass writes `/tmp/utr93-boot-order` before `--guard-only`:

```text
before-guard ssh22=yes uptime=SECONDS
```

`ssh22=yes` means something was already listening on port 22. On the observed boot that listener is native Dropbear. The file is how a later boot shows the pre-Dropbear window is still open. Writing it does not close the window.

## Disclosure

This warrants a private security disclosure to Ubiquiti. Shipped firmware `BZ.6.6.118` accepts WAN IPv6 management SSH during boot on a travel router, and this project has no supported persistent listen-address control that native init applies first. The disclosure was not sent. Do not send it from this document. Do not publish a release from this result.

## Not a reproduction

This page does not include a WAN address, connection counts, exposure durations, monitoring timestamps, or probe steps. Do not add them. A steady-state snapshot such as `tools/wan93.ps1` does not measure boot. Polling does not prove there is no arbitrarily short window. Until a mechanism in this tree is shown to run before Dropbear, describe `REG-WAN-SSH-BOOT` as open. Do not describe this document, the boot-order file, or a steady-state firewall check as hardware validation of a fix.
