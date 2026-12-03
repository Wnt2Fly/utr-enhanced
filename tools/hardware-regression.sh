#!/usr/bin/env bash
# Lists the permanent hardware regression cases and refuses to succeed.
# CI must not call this. A router run is recorded by a person, not by this exit code.
set -euo pipefail
cat << 'EOF'
Hardware regression suite — this command does not run it and does not pass.

REG-WAN-SSH-BOOT
  Open. Firmware BZ.6.6.118, WAN interface ath5, 83 successful WAN IPv6 SSH
  connections across 51.589 seconds. The window remains open. Procedure:
  docs/WAN-BOOT-SSH.md. Host file tools/test-boot-ssh93.py does not close it.

REG-LCD-DUAL-KILL
  Host-test only. Simultaneous loss of utr40-render and utr40-guard left
  lcm-display and ulcmd in state T. Commit e87e1c9 is not hardware-revalidated.
  Host file tools/test-lcd-recover40.py is not a device result.

Record a device run in the release notes. Do not treat this script as evidence.
EOF
exit 2
