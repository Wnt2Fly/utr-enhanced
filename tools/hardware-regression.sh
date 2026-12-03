#!/usr/bin/env bash
# Lists the permanent hardware regression cases and refuses to succeed.
# CI must not call this. A router run is recorded by a person, not by this exit code.
set -euo pipefail
cat << 'EOF'
Hardware regression suite — this command does not run it and does not pass.

REG-WAN-SSH-BOOT
  Open. Firmware BZ.6.6.118, WAN interface ath5. First probe: 83 successful
  WAN IPv6 SSH connections across 51.589 seconds. Second probe, on the build
  with the LCD recovery helper: at least 40 connections across at least
  54.506 seconds. That build had no pre-Dropbear control. The window remains
  open. Procedure: docs/WAN-BOOT-SSH.md. Host file tools/test-boot-ssh93.py
  does not close it.

REG-SSH-LAN-CANDIDATE
  Open. Host generator only (tools/ssh-lan-candidate.sh). Not deployed.
  Procedure: docs/SSH-LAN-CANDIDATE.md. It does not close REG-WAN-SSH-BOOT.

REG-LCD-DUAL-KILL
  One 40-second simultaneous SIGKILL on BZ.6.6.118 is recorded (27e4b45).
  lcm-display and ulcmd were restored within four seconds, and continuous
  rendering restarted within ten seconds. Renderer-only kill, other signals,
  reboot, and a repeated suite were not run. This script does not close that
  case or the WAN SSH window. Host file tools/test-lcd-recover40.py is not a
  device result.

Record a device run in the release notes. Do not treat this script as evidence.
EOF
exit 2
