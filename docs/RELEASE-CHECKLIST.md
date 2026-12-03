# UTR Enhanced 0.9 Public Beta 2 release checklist

UTR Enhanced 0.9 Public Beta 2 is the validated development baseline for BZ.6.6.118 on one device. 59 integration and 107 browser checks passed after reboot. Maintainer reports additional functional and WAN tests passed. Continuous WAN monitoring confirmed native IPv6 SSH before the guard (`docs/WAN-BOOT-SSH.md`). Do not advertise that boot exposure as closed. HTTPS readiness during early boot is not established.

## Distribution

CLI only. See the existing CLI README for SSH setup, check, trial, commit and owned removal. The runtime is a separate, allowlisted export; do not distribute it before licensing/provenance clearance. No compiler or Ubuntu is required for installing a prebuilt runtime. macOS compatibility is intended, not tested. Portable upgrade/repair is not implemented. Never use the fresh installer on a developer installation.

## Gates before making the repository public

- Review tracked changes, staged files and every historical object, including images and unreachable objects. Audit output is a screening aid, not clearance. Rotate any exposed credentials. Keep repository private until resolved.
- Confirm exact ARM toolchain, linked libraries and source provenance. See REDISTRIBUTION-REVIEW.md. Preserve build sources, generated sources, link inputs and notices outside public repository until reviewed. Do not redistribute native firmware.
- Test a separate stock router: check, trial, commit, reboot, verified HTTPS, both firewall families, all six external ports, display recovery, and remove/reboot. Confirm native functions and flash readback. Never factory-reset the working development device merely for testing.
- Test portable upgrades with owned-install migration and rollback before advertising them. Document experimental LCD boot policy and startup security limitations.
- Review screenshots for SSIDs, MACs, IPs, VPN names and other private details. Use only approved redacted captures.
- Publish signed or independently authenticated checksums and release notes after the above gates pass.

## Recovery

Use local LAN access and a verified SSH host key. Keep the private backup offline. If a trial fails, do not save or reboot until reviewing the owned removal instructions. Never restore another router's configuration. Do not upgrade official firmware with custom rendering active; restore native LCD first.
