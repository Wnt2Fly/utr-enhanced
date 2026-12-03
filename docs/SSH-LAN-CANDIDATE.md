# LAN SSH listen candidate

This is a candidate configuration for stock Dropbear on firmware `BZ.6.6.118`. It is not installed by this change. It was not run on a router. It does not retire `REG-WAN-SSH-BOOT`. The measurements in `docs/WAN-BOOT-SSH.md` stay as recorded. Boot exposure is not gone.

`tools/ssh-lan-candidate.sh` reads a stock argument list and writes the same list with the port-22 listen set to `-p br-lan:22`. The interface name is fixed. `192.168.29.1` is not written. The stock Dropbear binary is not replaced and is not executed. No package is added.

Host checks: `python3 tools/test-ssh-lan-candidate.py`. That run is source-level. It is not a LAN login, a WAN probe, or a reboot.

## Configuration diff

The running Dropbear argument list is not stored in this repository. The generator does not invent one. It copies the list it is given and changes only a port-22 listen. The host test uses this fixture, including a host-key path that is an input token and not a captured UTR path:

```text
--- baseline
+++ candidate
 /bin/dropbear
 -F
 -r
 /var/run/dropbear_rsa_host_key
 -p
-22
+br-lan:22
```

`-F`, `-r`, and the host-key path are unchanged. A second fixture keeps `-E`, `-s`, `-g`, `-a`, the authorized-keys path, and a separate `-p 22222`. An attached `-p22` becomes the same two-line listen, and generating again does not change it.

These listens are rewritten to the single token `br-lan:22` and are not left in the output: `22`, `:22`, `*:22`, `0.0.0.0:22`, `:::22`, `[::]:22`, and `192.168.29.1:22`. Two port-22 listens collapse to one `br-lan:22`. A list with no port-22 listen is rejected and no listen is added.

## Firewall

Binding to `br-lan` does not show that a WAN packet cannot be routed to that address. The existing drop stays in force. `web/guard93.sh` still builds `UTR_RC3` on both `iptables` and `ip6tables`: return on `lo` and `br-lan`, then `-A UTR_RC3 -p tcp -m tcp --dport 22 -j DROP`, plus 8080 and 8443. The candidate script does not insert or delete iptables rules. `tools/test-ssh-lan-candidate.py` fails if that port-22 drop disappears from `web/guard93.sh`.

That drop still runs only after minute cron starts `service.sh`. It does not close the boot window in `docs/WAN-BOOT-SSH.md`.

## `set system.ssh true` and `set system.ssh false`

Starting a temporary Dropbear and stopping it produced `set system.ssh true` and `set system.ssh false`. The original Dropbear on port 22 kept running through both messages.

This repository does not contain that behavior. No tracked file contains `set system.ssh`. The Dropbear paths this tree writes are `authorized_keys` rewrites in `web/restore-keys.sh` and `web/patch-keys90.py`. `tools/stock-config90.py` writes cron keys. `tools/native80.sh` can print `sshd.*` names from `system.cfg` and does not mention `system.ssh`. The administration page says native SSH enablement remains in UniFi. That sentence is the add-on's own copy. It is not a trace of those two messages.

What the messages and that run support:

- The text names `system.ssh` and the values `true` and `false`.
- `true` was produced when a temporary instance started, and `false` when that instance stopped.
- The original listener was still running afterward, so those messages did not stop it.

What they do not support: a write to shared system state, a write to `system.cfg`, or a change to the native management SSH control. They also do not support the claim that no such write happened. A flag can change while the original process stays up. The stock binary is not in this tree, so the finding stops at the messages and the surviving process.

## What this tree can and cannot persist

Generation is idempotent: the same input produces the same bytes, and the candidate is a fixed point.

| Event | What is guaranteed from this source | What is not |
|---|---|---|
| Repeat generation | Same argv bytes. | |
| Saving the argv file with the existing `cfgmtd -f /tmp/system.cfg -w -p /etc/` path | A file under `/etc/persistent` is what this repo's save restores. | This commit does not call `cfgmtd` and does not install the file. |
| Reboot | | Firmware init starts Dropbear before minute cron. Init does not read the candidate file. A saved file can come back and still not be the command init uses. |
| Native configuration regeneration | Regenerating the candidate from the same stock argv is stable. | Nothing here shows native init rebuilding its command from `system.cfg`. This change does not write sshd keys. If init rebuilds `-p 22` from its own template, the candidate file is not that template. |
| LAN subnet change | The listen token has no address, so the file does not track `192.168.29.1`. | A socket Dropbear already opened is not rewritten by this script. Whether the stock process rebinds when `br-lan` changes address is not in this tree. |
| Interface initialization | `check-bind` fails when `br-lan` is absent and prints no listen line. | This tree has no hook that runs when `br-lan` appears and before Dropbear. There is no wait-and-retry that falls back to `-p 22`. |

`tools/stock-config90.py` still installs one cron job, `* * * * *`, running `service.sh`. That schedule is unchanged. It is later than Dropbear.

## Rollback and lockout

The generator's `rollback` mode is not a process manager.

- It exits non-zero, with an empty stdout, unless `SSH_LAN_SESSION=open` and `SSH_STOCK_LISTENER=running`.
- On success it prints `action=remove-candidate-only`, an empty `listen=`, and an empty `exec=`. It does not print a Dropbear command, `-p 22`, or `br-lan:22`.
- If the stock listener is not running, it refuses. It will not start `-p 22` to recover a session. That would be a wildcard listener.
- It does not kill a pid. The operator keeps the LAN shell that was already open. Physical access stays the recovery path if that shell is lost.

Removing a candidate file while firmware init is still the thing that starts Dropbear does not change the running listener. Replacing init and then deleting the only remaining listen command can lock out SSH on the next boot. This script will not perform that replacement.

## Live procedure

Do not run this procedure from the candidate change itself. Do not point it at a router from the build host. Keep a LAN shell and physical access for the whole procedure. Do not factory-reset. Do not publish a release from the result. Do not mark `REG-WAN-SSH-BOOT` resolved. The stock `timeout` utility does not support `timeout 5`. Temporary processes use a background pid, `sleep`, and `kill` of that pid.

1. Record firmware `BZ.6.6.118`, the WAN interface, and both WAN addresses. Confirm a LAN shell already works. Confirm physical recovery.
2. Record the running Dropbear argv from `/proc/<pid>/cmdline` without signaling that pid. Feed those lines to `tools/ssh-lan-candidate.sh generate`. Diff the result against the recording. The only expected listen change is `-p 22` to `-p br-lan:22`. Any other change means stop.
3. `tools/ssh-lan-candidate.sh check-bind` must print `bind=br-lan`. If it fails, stop. Do not start Dropbear by hand with `-p 22`.
4. Confirm the firewall independently of the listen address. `iptables -S UTR_RC3` and `ip6tables -S UTR_RC3` return `lo` and `br-lan`, then drop TCP 22, 8080, and 8443. `iptables -S INPUT` and `ip6tables -S INPUT` show one `-j UTR_RC3` and it is the first INPUT rule. If either family does not, stop. The candidate does not repair that.
5. Temporary probe on port 22222 only. Copy the recorded argv and change only the port-22 listen value to `br-lan:22222`. Do not use port 22 for the probe. Do not signal the original pid. The stock `timeout` command is not used. On the router:

```sh
set --
while IFS= read -r arg || [ -n "$arg" ]; do
  set -- "$@" "$arg"
done < /tmp/utr-ssh-probe.argv
"$@" </dev/null >/tmp/utr-ssh-probe.log 2>&1 &
pid=$!
sleep 2
netstat -lnt | grep 22222 || true
kill "$pid" 2>/dev/null || true
wait "$pid" 2>/dev/null || true
```

   Pass for this step: `netstat` shows the current `br-lan` address on 22222, and it does not show `0.0.0.0:22222` or `:::22222`. The original port-22 pid is unchanged. A failed probe is a failed candidate. Do not retry it with `-p 22`.

6. Native SSH control, still before any port-22 replacement. Record the UniFi SSH enablement state. Start and stop one more temporary instance with the same pid, sleep, and kill pattern. Record whether `set system.ssh true` and `set system.ssh false` appear, whether the UniFi control changes, and whether the original pid is still listening. This repository does not predict that result.
7. Port 22 is not switched by this document's candidate commit. A later change that does switch it has to keep the LAN shell open, start the candidate only after step 5 passed, and leave the original pid in place until a second LAN shell reaches the new listener. If the new listener is not on `br-lan` only, stop the new pid and leave the original. Do not start a wildcard as the recovery command.
8. Regeneration: run `generate` twice on the recorded argv and require identical bytes. That is the idempotence this tree can show. It does not show native init regenerating the same command.
9. Subnet: change the LAN subnet only with a separate approved test, then repeat the 22222 probe. The candidate file should still say `br-lan:22` and should not contain the old or new address. Rebinding of an already running port-22 process is not guaranteed by this repository.
10. Reboot and interface init are not guaranteed. After a software reboot and a cold power cycle, record Dropbear's argv and the listen sockets before `/tmp/utr93-boot-order` exists. If argv is still `-p 22`, this candidate did not survive init. `ssh22=yes` with a wildcard socket means the boot window is still the one in `docs/WAN-BOOT-SSH.md`.
11. WAN reject, from a host upstream of the WAN interface, not on `br-lan` and not inside Teleport or another VPN. Probe TCP 22, 8080, and 8443 on the WAN IPv4 and IPv6 addresses through boot, as in `docs/WAN-BOOT-SSH.md`. A steady-state drop is not that probe. Zero WAN successes are required before anyone describes the boot window as retired, and this candidate does not assert that result.
12. Rollback while the original listener is still running: `SSH_LAN_SESSION=open SSH_STOCK_LISTENER=running tools/ssh-lan-candidate.sh rollback` prints `action=remove-candidate-only` and no listen command. Delete only the unused candidate file. Do not kill the original pid. If the original listener is gone, do not run a wildcard start. Use the open LAN shell or physical access.

Until step 10 and step 11 have a recorded pass, `REG-WAN-SSH-BOOT` stays open.
