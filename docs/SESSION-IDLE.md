# Idle session expiration

Browser sessions can expire after a period with no accepted cookie use. The eight-hour absolute life stays. This page is the design and the hardware list. The host suite is simulated. It is not a result from firmware BZ.6.6.118.

Do not merge this change before the checks below are recorded on a standard UTR running BZ.6.6.118. A green host workflow is not that record. This does not close `REG-WAN-SSH-BOOT`.

## Behavior

`web/session90.h` keeps eight RAM slots. Each slot stores the existing absolute deadline (`until`) and the last accepted use (`seen`). Nothing is allocated per client.

`S90_TTL` remains 28800. `s90_new` sets `until` to `now + 28800` and `seen` to `now`. A later accepted lookup updates `seen` and does not move `until`. Time is the same `now` the gateway already takes from `/proc/uptime` whole seconds. The host tests pass that value in. They do not sleep and they do not read the router's uptime.

The idle setting is the file `/etc/persistent/utr-enhanced/v05/session-idle`.

| File | Result |
|---|---|
| Missing | Idle is off. The session lasts until the eight-hour absolute deadline. This is today's behavior. |
| `0` or `0\n` | Same as missing. An admin can write this to restore today's behavior after enabling a limit. |
| Decimal `N` from 1 through 28800, optional single trailing newline, no other bytes | A cookie is rejected when `now - seen` is at least `N` seconds. The slot is cleared. Use inside the window refreshes `seen`. |
| Empty, longer than six bytes, leading zeros, a sign, a space, a value above 28800, or any other byte | Fail closed. Lookup and login refuse a browser session. `s90_failures` and `s90_block_until` are not changed. |
| Open fails with anything other than Linux `ENOENT` (2), including a directory or a file this process cannot read | Fail closed, same as a bad value. |

`ENOENT` is 2 on glibc and on musl. The reader calls `__errno_location`, which is the same libc split the gateway already uses for `open` and `read`. `web/gateway-stub.c` exports that symbol so the nostdlib link still resolves. The device is expected to satisfy it from musl `libc.so`. The host test links glibc. That is not a musl proof.

Login checks the idle file before the password. A bad file does not run PBKDF2 and does not count as a failed guess. When the file is valid, the existing password check, the 100000 PBKDF2 rounds, and the five-failure 30-second lockout are unchanged.

Basic API authentication does not read the idle file. It still requires `X-UTR-API: 1` and the password. The loopback `auth-secret` is still rejected as a browser login and as a Basic credential.

The `Set-Cookie` line is unchanged: `__Host-utr90`, `Max-Age=28800`, `Path=/`, `Secure`, `HttpOnly`, `SameSite=Strict`. The browser may keep sending the cookie after the server has rejected it for idle. The server rejects it. Logout still sends `Max-Age=0`.

A dashboard tab that keeps calling `/status` is activity. Idle is time since the last accepted cookie request, not keyboard idle. The absolute deadline still ends the session at eight hours.

This change does not create the file, does not call `cfgmtd`, and does not add a dashboard control. An operator who can write that path sets the value. Write a temporary file in the same directory and `rename` it into place. Mode `0600` is the operator practice. The reader does not check the mode, because a `struct stat` layout from the glibc cross headers is not the router's musl layout. An unreadable file fails closed. A world-writable file is a local writer, which is already root-equivalent on this device.

`now` of 0 still rejects lookup and login. That is the existing result when `/proc/uptime` cannot be read. While idle is enabled, `now` earlier than `seen` clears the slot. While idle is off, a backward `now` does not by itself end a session that is still inside the absolute life.

A password change still clears every slot, including `seen`.

## What this does not change

- `S90_ROUNDS` stays 100000. The on-disk verifier stays 100 characters.
- `auth-secret` generation, path, and rejection are unchanged.
- The lockout counter and the 30-second window are unchanged. Lookup does not read them.
- Cookie flags and `Max-Age=28800` are unchanged.
- No firewall, SSH, startup order, or flash budget change. No new archive member.
- IPv4 and IPv6 are unaffected. A result here is not a WAN result.

## Host evidence

Level: simulated. `python3 tools/test-session90.py` compiles the header on the host. The idle cases are `test_idle_expiration`.

- Positive: missing file and `0` accept a cookie at 5000 seconds and reject it at 28800. `30` accepts at 29 seconds, refreshes `seen`, accepts again 29 seconds later, and still rejects at the absolute deadline. The cookie reply contains the existing flags and `Max-Age=28800`.
- Negative: `30` rejects at 30 seconds and the slot id is cleared. A second cookie in the same header does not refresh `seen`. The loopback secret does not log in. Basic with the password still returns success while the idle file is a directory.
- Failure-mode: empty, `28801`, non-canonical text, seven bytes, mode `000`, and a directory reject login, leave `s90_failures` and `s90_block_until` at 0, and do not replace `auth-secret`. `now` of 0 rejects. A backward `now` while idle is enabled clears the slot. Writing `0` afterward allows login again, and five wrong passwords then still lock the correct password until the window passes.

`tools/test-avail90.py` checks that lookup loads the idle file and does not read the lockout globals. The availability case itself is unchanged.

Gaps the host run does not close:

- Musl on BZ.6.6.118 actually exporting `__errno_location` for this binary.
- A torn replace of the idle file. A short read that then reports end-of-file can parse a prefix. `EINTR` fails closed. The gateway handles one request at a time; another process can still write the file.
- The open follows a symlink, the same way the verifier read does.
- Polling, TLS, and the real `/proc/uptime` on the device.

## BZ.6.6.118 checks

Not run. Do not fill these in from the host test. Do not write flash. Do not change SSH or the firewall. Record `cat /etc/version`, the commit, and that HTTPS is on `192.168.29.1:8443`.

1. With no `session-idle` file, confirm `utr-gateway-lan` starts. A wrong password fails. The installer password logs in. The `Set-Cookie` line is `__Host-utr90`, `Max-Age=28800`, `Path=/`, `Secure`, `HttpOnly`, `SameSite=Strict`.
2. Leave the browser idle with no further requests for several minutes and confirm the dashboard still accepts that cookie. Then confirm a request is rejected once the cookie is eight hours old, or record "absolute eight-hour wait not run" if that wait is not taken. Do not treat a steady-state check as `REG-WAN-SSH-BOOT`.
3. Install `session-idle` by writing a temporary file and renaming it to `/etc/persistent/utr-enhanced/v05/session-idle` with mode `0600` and contents `60\n`. Do not run `cfgmtd`. Record `stat` output. Confirm a request at about 30 seconds still works, and a request with no use for 60 seconds is rejected and returns to the login page.
4. Replace the file with `0\n` the same way. Confirm a cookie that has been idle for more than 60 seconds and less than eight hours is accepted again.
5. Replace the file with an empty file. Confirm login does not issue a cookie. Confirm five empty-file attempts do not cause the "Too many attempts" page. Restore `0\n` and confirm the fifth wrong password still locks the correct password for 30 seconds.
6. Confirm Basic with `X-UTR-API: 1` and the password still succeeds, and that `auth-secret` and the stored `p2$` line do not. Confirm both files are still mode `0600`.
7. Confirm the storage projection is unchanged because this change adds no archive bytes. Do not invent a new projection.
8. Reboot is optional. A reboot clears RAM sessions either way. If it is run, record that a missing or `0` file still allows login afterward. Do not write flash as part of that reboot.
