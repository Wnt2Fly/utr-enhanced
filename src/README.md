# Compile inputs

These files are the gateway, the backend, and the shell scripts produced by the current host build.

`shipped/` is what the compiler reads:

- `gateway.c` is the gateway after the current installer rewrites. That text includes `web/session90.h` and `web/login90.html`.
- `gateway-stub.c` is the freestanding stub linked with that gateway.
- `backend.c`, `renderer40.h`, and `font40.h` are the loopback backend and the LCD renderer.
- `index.html` is the dashboard page. `page.h` is that page as a C string.

`web/loop90.h` is copied next to `backend.c` when the build runs. It is not copied into this directory. `web/session90.h` stays the session implementation the generator reads. This tree does not edit it.

`runtime/` is the shell `web/replay-runtime.py` writes. `settings.expected` is the replayed default file. The repository ignores a file named `settings`, so this copy uses another name. `web/lcd-recover40.sh` stays where it is and is not part of this replay.

`font40.h` keeps the DejaVu comment from the installer. Project and font terms are in `LICENSE`, `THIRD-PARTY-NOTICES.md`, and `licenses/DejaVu-copyright.txt`.

`web/build-host.sh` compiles `shipped/` with the compiler lines from `web/utr-v90-install.sh`. It still replays the shell scripts. `tools/test-shipped-source.py` requires these tracked files to match that generator. When `arm-linux-gnueabihf-gcc` is installed, the test also requires the rebuilt `utr-web`, `utr-web.gz`, and `utr-gateway-lan` to match. Historical installers under `web/` stay in place.
