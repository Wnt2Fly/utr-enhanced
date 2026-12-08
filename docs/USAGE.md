# Using the dashboard

The dashboard is the local site at `https://192.168.29.1:8443/` after a successful trial or commit. The certificate is the self-signed file `utr.crt` from the private backup. Compare it the way [INSTALL.md](../INSTALL.md) describes before you log in.

The username is `admin`. The password is the `admin-password` file created by the trial. The on-disk verifier is not that password.

## Pages

The development lineage includes overall status, monitoring, wireless, travel, VPN, diagnostics, Display Studio, and administration. Feature presence is not a promise that every native operation works on every firmware. Screenshots in the [README](../README.md) are from the 7.9 development UI, with identifiers redacted.

Display Studio can mirror the panel and rotate custom screens. Continuous custom rendering is opt-in. Stock display is the default on reboot unless the experimental boot option is enabled and saved. Native motion and timeout behavior are suspended while custom rendering runs.

Do not use Save settings to flash during a trial. Commit and removal are installer commands, not dashboard buttons. See [INSTALL.md](../INSTALL.md).

## What a signed-in admin can do

Until the session ends, the signed-in browser can change the uplink, Wi-Fi, network settings, the VPN kill switch, flash, and the supported LCD actions. Those controls stay. A website you did not open on this router does not receive the session cookie.

## What stays in UniFi

Native Teleport, WireGuard, and OpenVPN remain the VPN path. SSH enablement remains a UniFi device setting. This dashboard does not replace the UniFi app.

Limitations that are still open, including the boot SSH case, are in [SECURITY.md](../SECURITY.md). Recovery limits are in [RECOVERY.md](RECOVERY.md).
