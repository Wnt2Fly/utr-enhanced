# WAN SSH during boot

`REG-WAN-SSH-BOOT` stays open.

A possible stock-firmware WAN SSH exposure during boot is under responsible disclosure. Stock Dropbear may accept WAN SSH before any UTR Enhanced hook runs. That is not a resolved UTR Enhanced bug. This page is not a measurement log and not a reproduction guide.

UTR Enhanced does not start Dropbear and does not change its command line. The add-on's first management hook is minute cron, which starts `service.sh` after firmware init. The steady-state `UTR_RC3` guard is a separate UTR Enhanced control. A steady-state firewall check does not close `REG-WAN-SSH-BOOT`.

The LAN-listen candidate in `docs/SSH-LAN-CANDIDATE.md` is not installed by this tree, was not run on a router, and does not close `REG-WAN-SSH-BOOT`.

IPv4 boot exposure is not proven closed. IPv6 is not disabled. Forwarding and VPN are unchanged by this note. No control in this tree is claimed to bind native SSH before stock Dropbear.

Do not describe this case as closed or fixed. It is not hardware-validated as a fix. Boot exposure is not gone.
