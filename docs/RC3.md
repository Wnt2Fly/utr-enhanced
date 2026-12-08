# UTR Enhanced 9.0 RC3

Historical developer note. Not the current install guide. Use [INSTALL.md](../INSTALL.md).



RC3 adds IPv4/IPv6 INPUT chain UTR_RC3 for TCP 22, 8080 and 8443 on non-LAN, non-loopback interfaces, including wg0. It does not modify native DNS, UDP, routing, forwarding or the default firewall policy. No VPN SSH exception is included. Native LAN rules still apply. The installed health worker checks/reapplies the chain about once per minute; this is not a boot-time firewall guarantee. Native initialization or firewall resets can create a temporary gap. Administration reports actual rule checks, not external reachability. Do not expose a development router to an untrusted uplink until validated.

Upgrade from RC2 using web/utr-v90-install.sh with stock LCD selected. The installer retains the 330000-byte application/config limit and 20000-byte reserve. The existing runtime-only manual IPv6 drops are intentionally not removed. Rollback to RC2 attempts to remove only the RC3 chain. The standalone stock installer checks for a preexisting chain and removes RC3-owned rules during removal; actual stock installation/removal still needs a separate device or controlled recovery test. Do not factory-reset your working unit.

Run tools/test-guard93.py on Office for a simulated firewall lifecycle test; tools/utr-dev.sh all checks both status fields and browser display. tools/reboot90.sh --confirm-reboot waits for automatic protection, without manually applying it. Run tools/wan93.ps1 from the upstream Windows network before and after reboot; supply current WAN IPv4 and IPv6 addresses and adapter alias. This does not prove tunnel-side reachability or UDP isolation. Native DNS is deliberately unchanged.

The browser fetch queue now waits for complete response bodies and the flash-save test explicitly starts telemetry before saving. The prior intermittent failure has not been reproduced locally; on-device regression tests remain necessary. The updated browser script replaces temporary diagnostic edits; it prints exceptions and save progress.

Keep GitHub private until stock install/removal, screenshot and licensing review, and network tests are complete. No new firmware image or compiled runtime redistribution is included.
