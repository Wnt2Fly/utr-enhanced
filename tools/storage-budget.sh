#!/usr/bin/env bash
# Shared persistent-storage ceiling for the current installer, the stock
# installer, the dashboard save, and the regression tests.
#
# On BZ.6.6.118 the cfg partition is 1048576 bytes. The device tree gives
# it reg <0x300000 0x100000>, and /proc/mtd reports mtd10 as
# 00100000 00010000 "cfg": 16 erase blocks of 65536 bytes. cfgmtd keeps an
# active image and a backup image in that partition. An erase-aligned half
# is 524288 bytes. A short image header sits inside the slot.
#
# The comparison is compressed archive + system.cfg + reserve <= budget.
# The payload ceiling is budget - reserve (380000). That stays under one
# slot even if a full erase block is treated as slack (524288 - 65536 =
# 458752). 400000 is an application cap, not a size cfgmtd printed and not
# a completed flash write of a larger image.
#
# Never pass the cfgmtd flag that skips size checking. A larger image can
# be checked against a regular file, without selecting the cfg MTD, by
# writing with -o set to that file. This tree does not run that probe.
UTR_STORAGE_BUDGET=400000
UTR_STORAGE_RESERVE=20000

storage_fits() {
  local bytes=$1 when=${2:-before application files were replaced and before flash was written}
  local with
  [[ "$bytes" =~ ^[0-9]+$ ]] || {
    echo 'PRE-DEPLOYMENT ABORT: storage measurement was not a byte count. No application files were replaced and flash was not written.' >&2
    return 1
  }
  with=$((bytes + UTR_STORAGE_RESERVE))
  printf 'Storage projection: %s bytes; with reserve: %s / %s bytes\n' "$bytes" "$with" "$UTR_STORAGE_BUDGET"
  if (( with <= UTR_STORAGE_BUDGET )); then
    return 0
  fi
  printf 'PRE-DEPLOYMENT ABORT: storage precheck failed %s.\n' "$when" >&2
  return 1
}
