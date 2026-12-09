# Management interface availability

Host evidence for the dashboard listener. Lockout and session handling are unchanged. The listening socket uses the same five-second receive timeout as an accepted socket, and the service loop can stop one gateway pid whose accept-loop beat has gone quiet. That part is a behavior change. It is simulated on the host. It is not a result from firmware BZ.6.6.118. Do not merge it before the checks at the end of this file are recorded. It does not edit `web/session90.h`, `tools/test-session90.py`, SSH, compiler flags, or the hash implementation. It does not modify the published Beta 3 archive and it does not publish a release.

`tools/test-avail90.py` is the lockout and plain-TCP alarm check. `tools/test-avail-beat.py` is the accept-timeout and stall-backstop check. A pass is source-level plus a simulated plain-TCP read. It is not a result from firmware BZ.6.6.118, and it does not speak TLS.

## AU-7 One lockout counter

`s90_failures` and `s90_block_until` are one pair of process globals. `s90_login` and `s90_basic` both use them. Neither function takes a client address. Five failures set a block of `now+30`. The sixth call returns the lockout code before the password is checked, and a correct password is rejected for the same window. Login and Basic share the count. A successful password before the fifth failure clears it. After the window, five new failures lock it again.

The simulated session compile shows that sequence. Time is the `now` argument, in the same units as `/proc/uptime` seconds. The test does not wait 30 wall-clock seconds, and it rewrites the PBKDF2 round count to 1000 only in a temporary copy so the suite can finish. The tracked define stays 100000. `tools/test-session90.py` remains the hash and cookie suite.

An existing `__Host-utr90` cookie is not part of that counter. `s90_lookup` does not read `s90_block_until`. The gateway patch accepts a live cookie before it calls `s90_basic`. A browser that is already signed in can keep using the dashboard while new logins and Basic guesses are locked, when the single worker is free to read the request. A browser with no cookie cannot sign in during the window. The login page text for HTTP 429 is "Too many attempts. Wait 30 seconds and try again."

That is the guessing stop. This change leaves it in place. A LAN client who can open TCP to `192.168.29.1:8443` can still spend five failures every 30 seconds and keep a signed-out administrator out. Routing and NAT are outside this check.

A fixed table of eight source slots is modeled in the test and is not compiled into the gateway. With the global five-failure cap left on, the other address is still rejected and the password is not evaluated. With that cap turned off, the other address can succeed, and eight addresses can record 40 failures before a ninth address is refused with no new slot. Replacing the global counter would raise the guess rate. Keeping it does not restore a signed-out administrator. Either wiring needs `web/session90.h` and a router run. Neither is enabled here.

## AV-1 One request at a time

`web/gateway.c` accepts one connection, handles it, and closes it. `listen` is called with a backlog of 8. The backlog queues connections. It does not add a worker. Before each `accept`, the loop calls `timeouts` on the listening socket. That is the same five-second `SO_RCVTIMEO` already used on an accepted socket. A quiet `accept` returns, `beat` records `/proc/uptime`, and the same process accepts again. A zero receive timeout is not used. The backend loop in `web/utr-v90-install.sh` is still one `accept` at a time, with a five-second send and receive timeout. This change does not add a thread pool. The 25-second request alarm is not shortened.

The host stand-in is a loopback TCP server with that same accept loop, the same empty `SIGALRM` handler, and `SO_RCVTIMEO`. A second client does not receive a response until the first read returns. The process id is unchanged. The stand-in uses `read`, not `SSL_read`.

## AV-2 Request alarm

The tracked handler is empty: `on_alarm` does not exit and does not close the socket. The installer inserts `alarm(25)` before the request and `alarm(0)` after `close`. Socket timeouts in `web/gateway.c` are five seconds. The comment in `web/session90.h` sizes 100000 PBKDF2 rounds to stay inside that alarm. The hash loop does not check the alarm. A login that is already inside PBKDF2 keeps the worker until the hash returns. This host run did not time 100000 rounds.

On this host, with a plain blocking `read` and a positive `SO_RCVTIMEO`:

- A silent peer is released at the earlier of the alarm and the socket timeout. The handler runs, the read returns, the loop closes the socket, and the next client is served by the same process.
- A peer that sends a byte at a time is not released by the per-read timeout. The alarm still ends the read that is in progress.
- With a zero receive timeout, the empty handler does not end the read. The test kills that process after two and a half seconds. The five-second timeout is what makes the alarm interrupt a restarted socket read on this host.

Those timings are a glibc stand-in with shortened numbers (alarm of two or four seconds, timeout of two or five). They are not the device's 25-second alarm and they are not OpenSSL. `SSL_accept` and `SSL_read` may retry `EINTR` or a timeout. That path was not executed. Until it is timed on the router, the dashboard stall for a real TLS client stays an open measurement.

## Watchdog

The tracked v0.5 service loop starts `utr-gateway-lan` only when `pidof` fails, then sleeps five seconds. `pidof` by itself still leaves a live pid in place, including one stuck inside a request. The loop kills the gateway when the guard command fails or when the `UTR_V05` setup does not apply. That is fail-closed for the firewall.

`web/patch-avail-beat.py` adds a second check, and only inside that successful firewall branch. The gateway writes `/tmp/utr-gateway-lan.beat` at the top of the accept loop. The file is mode `0600`, created with `O_NOFOLLOW` and `O_NONBLOCK`, and removed if the write does not finish. The service loop remembers the value in its own shell variables.

- A missing file, a symlink, a value longer than ten digits, or a value that has never changed does not kill. One write followed by a blocked `accept` stays disarmed. That is the case where the listening-socket timeout does not wake `accept`.
- After the value has changed, a later sample that is still the same value for 90 seconds, with exactly one numeric pid whose `/proc/<pid>/comm` is `utr-gateway-lan`, sends `SIGTERM` to that pid and clears the memory. The following `pidof` starts a new process. Two pids, a non-numeric pid, or any other `comm` is left alone.
- 90 seconds is longer than the 25-second request alarm plus the five-second accept timeout. A request that returns to the accept loop inside the alarm updates the beat and is not killed. The alarm itself is still 25 seconds.

`web/watchdog90.sh` restart sends `killall` to `utr-web` and `utr-gateway-lan` and then starts the service. Minute cron starts `service.sh`, and that script leaves if its pid file still belongs to a running watchdog. Cron does not call `watchdog90.sh restart` on a stuck gateway. The beat file is on `/tmp`. It is not flashed and it is not a credential.

The host test runs the `pidof` condition with stand-in commands. A missing process is started once. A present process is kept, and the stand-in `kill` is not called. No router process was observed.

## Access while a client is abusive

A new login does not succeed inside the 30-second window, and it does not succeed at the next window if five new failures are counted first. A correct password succeeds when the window is open and it is handled before those five failures, and that success clears the counter.

A cookie that was issued before the lockout still looks up during the window. The serial read still holds that request until the connection ahead of it finishes.

Forwarding was not measured. A dashboard stall in this note is not a statement about NAT or the native firewall.

## Idle session timeout is not part of this change.

Sessions expire eight hours after they are issued (`S90_TTL` is 28800). Nothing in `s90_lookup` records last use. A later change can store an idle deadline in the existing eight slots and refresh it when a cookie is accepted. That patch should say whether the eight-hour absolute life stays. It should not add a heap entry per client. It belongs in `web/session90.h`, which this change does not edit, and it needs the same class of router check as a lockout change.

## Storage

The beat file is created at runtime under `/tmp`. It is not part of the flash archive and it holds no credential. The 400000-byte budget and the 20000-byte reserve are unchanged as limits. `service.sh` is stored twice, and the gateway binary grows by the beat function. That growth was not remeasured on a router. A later gateway binary still has to pass that comparison before `cfgmtd`.

## BZ.6.6.118 checks required before a behavior change

These checks were not run. Do not fill them in from the host test.

Record `cat /etc/version`, the `utr-gateway-lan` pid, and that HTTPS is on `192.168.29.1:8443` with the `br-lan` bind. Use a standard UTR. Do not write flash. Do not change SSH, compiler flags, or the verifier.

1. From a LAN client that is not the signed-in browser, submit five bad passwords and then the correct password. Expect the lockout response and the login-page sentence. Record the clock. When the 30 seconds are up, the correct password succeeds only if five new failures have not already been counted. Repeat the five failures and show the correct password rejected again.
2. During that window, load an authenticated page from a browser that already has `__Host-utr90`, while no other client is holding the worker. Record the status. A browser with no cookie must not receive a session.
3. Open TCP to port 8443 and send nothing. Time a second LAN request until it gets a response, and record whether the gateway pid changed. The host stand-in is not this number.
4. Send bytes slowly enough that each read returns inside five seconds, and keep going past 25 seconds if the device still accepts them. Record whether the worker is released near 25 seconds and whether the pid stays the same. A connection that remains past 25 seconds is the OpenSSL retry gap. Stop the client after the measurement.
5. Kill `utr-gateway-lan` without a reboot. Record the old pid, the new pid, and the seconds until port 8443 accepts again. The tracked loop sleeps five seconds and also runs the guard, so the device interval can be longer than five seconds.
6. Hold a silent connection and do not kill the process. Across two loop periods, record that the pid stays the same. Run `watchdog90.sh restart` only when interrupting the dashboard is acceptable for that trial, and record the new pid. If it is not run, write "operator restart not run."
7. During the held connection, record one forwarded LAN probe separately from the dashboard result. Name the interface. Management availability and forwarding are two results.
8. Confirm `auth-token` and `auth-secret` are still mode `0600`. Confirm the storage projection still fits in 400000 bytes with the 20000-byte reserve. The beat file is not in the archive. `service.sh` is stored twice and the gateway binary grows by the beat function. Do not invent a new projection; compare it with the previous hardware record before `cfgmtd`.
9. With no client connected, read `/tmp/utr-gateway-lan.beat` twice, at least ten seconds apart. The integer must change, and the gateway pid must stay the same. That is the proof that `accept` wakes. If the integer does not change, the backstop stays disarmed and this check does not pass.
10. After that idle proof, hold a silent TLS connection. Record whether the pid is still the same at 30 seconds and whether a new pid appears only after the beat has stayed still. A kill before 90 seconds of an unchanged beat, or a kill while the beat is still changing, means the backstop can hit a healthy gateway. Do not merge if that happens.
11. One normal login, then the dashboard. The pid must be the same before and after. If the login itself replaces the pid, 90 seconds is too short on this CPU and the change must not merge.
12. Repeat the manual kill of `utr-gateway-lan` from check 5 after the beat file exists. Record the old pid, the new pid, and that the new process is not killed on the next loop period while its beat is changing.

A green host workflow is not these checks. This accept-timeout and stall-backstop behavior stays unmerged until they are recorded. Idle expiry stays a separate later change.
