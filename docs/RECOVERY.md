# Recovery

Owned removal and a failed stock trial are in [INSTALL.md](../INSTALL.md). This page is what those commands do not do.

- Removal applies only when `stock90-owner` is `utr-stock-candidate-1`. A developer install is refused.
- Removal does not factory-reset the router and does not restore another device's backup.
- Settings changed while the dashboard or the UniFi app was in use are not reverted.
- Removal moves the Enhanced tree to a new `/tmp/utr90-removed.XXXXXX` directory, mode `0700`. That directory holds the removed tree and is what a failed flash write puts back. It stays after success until you delete it or `/tmp` is cleared. The superseded Beta 2 archive used a fixed `/tmp/utr90-removed` path. Removal does not delete `/etc/dropbear/authorized_keys` or `/etc/persistent/.ssh/authorized_keys`.
- The private backup under `~/utr-private-backups/` is the copy on your computer. The directory is mode `0700` and the files are mode `0600`. Delete old directories yourself. The installer does not prune them. Do not publish that folder.
- A failed flash write on the git-tree installer restores that attempt's `system.cfg` snapshot and, on removal, moves the same directory back and starts the service again. The published archive's failure path is the one in its own `tools/stock90.sh`.
- Developer upgrade rollback restores application files from the installer's backup. It is not a factory restore. `web/utr-v90-install.sh` prints a local `rollback.sh` path when it prepares one.
- Restore the native LCD before an official firmware update. Custom rendering is the wrong mode for that update.
- If SSH to `192.168.29.1` is gone, this repository has no further remote recovery step. Use the recovery procedure for the firmware you are running, and keep physical access.

`REG-WAN-SSH-BOOT` stays open. Removing UTR Enhanced does not close it. The current-tree statement is [WAN-BOOT-SSH.md](WAN-BOOT-SSH.md).
