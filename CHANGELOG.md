# Changelog

## 0.9.0-beta.2 — Version labels
- Dashboard and About say 0.9 Beta 2. The installer success banner says 0.9 Public Beta 2. The public name is UTR Enhanced 0.9 Public Beta 2, tag v0.9.0-beta.2. The leftover RC4 label is removed from those strings. On-device firewall chain names are unchanged.

## 0.9.0-beta.2 — Cookie header test
- The integration test reads the login cookie before the verifier rejection replaces those headers.

## 0.9.0-beta.2 — API dashboard rejection
- An API request for `/` that sends the stored verifier gets 401, not a login redirect. A browser request without `X-UTR-API` still redirects to the login page.

## 0.9.0-beta.2 — Security fixes (not validated on hardware)
- A failed WAN drop for SSH, 8080 and 8443 is not ignored. The admin UI is stopped if that drop fails, and the v0.5 watchdog applies it before listeners start when that loop is present.
- Loopback `127.0.0.1:8080` requires a separate `auth-secret`. A fixed header is not a credential, and unauthenticated GETs do not return actions.
- Basic API authentication uses the same 5-failure / 30-second lockout as the login form.
- `SIGALRM` no longer kills the LAN gateway or its RAM sessions.
- Dropbear `authorized_keys` is rebuilt as the native runtime keys plus the persistent list, without appending on every pass.
- The wireless uplink passphrase is passed through a root-only helper instead of the connect script's command line. Stock child processes may still receive it.
- Login secrets are stored as `p2$` plus a salt and PBKDF2-HMAC-SHA256. The browser still sends the existing Basic bearer. The stored verifier and the loopback secret are not login credentials. A failed rewrite keeps the previous verifier. An older `s1$` verifier still checks the password and is rewritten after a successful login.

## 0.9.0-beta.2 — About update (unvalidated)
- Project links on login and dashboard; Administration About card; original-code MIT license and preliminary dependency notices.
- Optional browser-driven flash-save check; release version guard.

## 9.0 RC1
- Native session login/logout, password-change revocation, corrected flash-save budget and request handling.
- 68 integration/control, 97 browser, nine LCD/recovery and 54 post-reboot checks passed on one standard UTR.

## 8.0 Preview
- Teleport state, client labels, mobile menu and controlled password tests.

## 7.9 Preview
- Continuous runtime LCD playlists, watchdog and automated tests.
