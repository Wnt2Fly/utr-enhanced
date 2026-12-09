# GNU C Library version note

`licenses/glibc-copyright.txt` is the Ubuntu `debian/copyright` file from source package glibc `2.39-0ubuntu8`. It is copied whole. Its opening banner still says "GNU C Library version 2.23" and quotes library copyright years through 2015. That banner is stale. It is not the version that was linked.

The linked cross package is `libc6-armhf-cross` `2.39-0ubuntu8cross1`. On a host that has that package installed, `dpkg-query` reports `Source: cross-toolchain-base (68ubuntu5)` and `Built-Using` includes `glibc (= 2.39-0ubuntu8)`. The orig tarball, the `.dsc` version, and that Built-Using field are 2.39. A recipient who treats the banner line as the linked version will be wrong.

Do not replace `glibc-copyright.txt` with a rewritten notice. A rewritten file would no longer be the package's own `debian/copyright`.

This note is not release qualification. A host reading of package metadata is not a router result.
