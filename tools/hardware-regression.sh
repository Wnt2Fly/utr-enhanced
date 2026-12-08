#!/usr/bin/env bash
# Lists the permanent hardware regression cases and refuses to succeed.
# CI must not call this. A router run is recorded by a person, not by this exit code.
set -euo pipefail
cat << 'EOF'
Hardware regression suite — this command does not run it and does not pass.

REG-WAN-SSH-BOOT
  Stays an open historical finding. Cause and attribution remain undetermined.
  It was not reproduced on the current hardware-tested configuration.
  Factory-reset stock firmware did not reproduce the exposure. This record
  does not call it a stock-firmware vulnerability. No disclosure process is
  underway. Polling cannot exclude short windows. Public note:
  docs/WAN-BOOT-SSH.md. Host file tools/test-boot-ssh93.py does not close the
  case.

REG-SSH-LAN-CANDIDATE
  Open. Host generator only (tools/ssh-lan-candidate.sh). Not deployed.
  Procedure: docs/SSH-LAN-CANDIDATE.md. It does not close REG-WAN-SSH-BOOT.

REG-LCD-DUAL-KILL
  One 40-second simultaneous SIGKILL on BZ.6.6.118 is recorded (27e4b45).
  lcm-display and ulcmd were restored within four seconds, and continuous
  rendering restarted within ten seconds. Renderer-only kill, other signals,
  reboot, and a repeated suite were not run. This script does not close that
  case or REG-WAN-SSH-BOOT. Host file tools/test-lcd-recover40.py is not a
  device result.

REG-DASHBOARD-CSP
  Open. The dashboard Content-Security-Policy is a host check
  (tools/test-csp-dashboard.py). A device browser has not loaded the page.
  It does not close REG-WAN-SSH-BOOT.

Record a device run in the release notes. Do not treat this script as evidence.
EOF
exit 2
