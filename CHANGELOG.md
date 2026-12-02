# Changelog

## 9.0 RC — Security fixes (not validated on hardware)
- A failed WAN drop for SSH, 8080 and 8443 is not ignored. The admin UI is stopped if that drop fails, and the v0.5 watchdog applies it before listeners start when that loop is present.
- Loopback `127.0.0.1:8080` requires the auth-token secret. A fixed header is not a credential, and unauthenticated GETs do not return actions.
- Basic API authentication uses the same 5-failure / 30-second lockout as the login form.
- `SIGALRM` no longer kills the LAN gateway or its RAM sessions.
- Dropbear `authorized_keys` is rebuilt from the persistent key list instead of growing on every pass.
- The wireless uplink passphrase is passed through a root-only helper instead of the connect script's command line. Stock child processes may still receive it.
- Login secrets are stored as `s1$` plus a salt and SHA-256. The browser still sends the existing Basic bearer. The stored line remains a bearer, and a failed rewrite keeps the previous token.

## 9.0 RC — About update (unvalidated)
- Project links on login and dashboard; Administration About card; original-code MIT license and preliminary dependency notices.
- Optional browser-driven flash-save check; release version guard.

## 9.0 RC1
- Native session login/logout, password-change revocation, corrected flash-save budget and request handling.
- 68 integration/control, 97 browser, nine LCD/recovery and 54 post-reboot checks passed on one standard UTR.

## 8.0 Preview
- Teleport state, client labels, mobile menu and controlled password tests.

## 7.9 Preview
- Continuous runtime LCD playlists, watchdog and automated tests.
