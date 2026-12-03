# Security policy

Developer preview only; no production support guarantee. Test on personally owned devices with physical recovery access. Never expose HTTPS administration or SSH to the WAN.

For suspected vulnerabilities, use GitHub private vulnerability reporting (Security → Report a vulnerability), once enabled by the maintainer. If it is unavailable, request a private contact channel without disclosing vulnerability details in an issue. Do not attach credentials, VPN profiles, private backups or unredacted diagnostics. The maintainer must enable private reporting before public launch.

Supported testing baseline: standard UTR, BZ.6.6.118, UTR Enhanced 0.9 Public Beta 2. No security audit or guarantee of WAN isolation has been completed. Continuous monitoring on that firmware confirmed native WAN IPv6 SSH accepts connections before the management guard runs (`docs/WAN-BOOT-SSH.md`).
