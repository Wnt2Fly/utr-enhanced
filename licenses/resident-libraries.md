# Firmware-resident musl and OpenSSL

These libraries are not redistributed. No copy of musl or OpenSSL is in the git tree, the runtime archive, or the application object files. No router command was run to identify them.

The gateway is a position-independent executable. Its dynamic section names the interpreter `/lib/ld-musl-arm.so.1` and a `NEEDED` entry `libc.so`. It does not contain musl. The musl version on the router was not read. `licenses/musl-COPYRIGHT.txt` is the upstream musl COPYRIGHT retrieved from the musl git tree. It is the notice for that project. It is not an identification of the firmware copy, and the copyright years in that file are not a claim about the router.

The gateway calls `dlopen` on `/usr/lib/libssl.so.1.1`. That soname is the OpenSSL 1.1 line. The patch level was not read from firmware. OpenSSL 1.1 uses the OpenSSL License and the original SSLeay license. OpenSSL 3.0 and later use Apache-2.0, which is not the grant for soname `libssl.so.1.1`. `licenses/openssl-1.1-LICENSE.txt` is the dual-license text published with OpenSSL 1.1.1w. It is included so the dependency is stated. It is not a claim that the firmware file was inspected, and it is not a claim that the firmware copy is 1.1.1w.

An engineering reading is that the binary-redistribution clauses of those licenses apply to a distributor of the library. This project does not distribute musl or OpenSSL. The notices are included because the gateway loads both from firmware and because the applicable notice for a firmware-resident library is an unresolved reading. Including them does not finish that reading.

No firmware image, `ulcmd` binary, or `lcm-display` binary is part of this distribution.
