#!/usr/bin/env python3
"""Refuse a compiled runtime archive that omits license texts or source materials.

This check does not publish a release, create a tag, or upload an asset.
A source-only archive, with no utr-web or gateway binary, is not this check's
failure case. A host result is not a router result and is not release qualification.
"""
import gzip
import hashlib
import io
import struct
import sys
import tarfile
from pathlib import Path

ROOT = Path(__file__).resolve().parents[2]
THIRD_PARTY_SHA256 = "72a889cf65d03aae209cf4dff52984f70a8fbdd53b52d403d09023ae59c9d9ea"
COMPILED = {"utr-web", "utr-web.gz", "utr-gateway-lan"}
REQUIRED = (
    "LICENSE",
    "RELINK.md",
    "licenses/DejaVu-copyright.txt",
    "licenses/DejaVu-upstream-note.md",
    "licenses/LGPL-2.1",
    "licenses/GPL-2",
    "licenses/GPL-3",
    "licenses/glibc-copyright.txt",
    "licenses/libgcc-copyright.txt",
    "licenses/GLIBC-VERSION-NOTE.md",
    "licenses/musl-COPYRIGHT.txt",
    "licenses/openssl-1.1-LICENSE.txt",
    "licenses/resident-libraries.md",
    "source/application-source.tar.gz",
    "source/THIRD-PARTY-SOURCE.txt",
    "source/TOOLCHAIN.txt",
    "objects/backend.o",
)
NEEDLES = {
    "licenses/LGPL-2.1": ("GNU LESSER GENERAL PUBLIC LICENSE", "Version 2.1, February 1999"),
    "licenses/GPL-2": ("GNU GENERAL PUBLIC LICENSE", "Version 2, June 1991"),
    "licenses/GPL-3": ("GNU GENERAL PUBLIC LICENSE", "Version 3, 29 June 2007"),
    "licenses/glibc-copyright.txt": ("GNU C Library version 2.23", "GNU C library"),
    "licenses/libgcc-copyright.txt": ("GCC RUNTIME LIBRARY EXCEPTION",),
    "licenses/GLIBC-VERSION-NOTE.md": ("stale", "2.39-0ubuntu8cross1"),
    "licenses/resident-libraries.md": ("not redistributed", "was not read", "musl", "OpenSSL"),
    "licenses/musl-COPYRIGHT.txt": ("Rich Felker",),
    "licenses/openssl-1.1-LICENSE.txt": ("OpenSSL License", "SSLeay"),
    "licenses/DejaVu-upstream-note.md": ("unknown", "DejaVu-copyright.txt"),
    "RELINK.md": ("not release-qualified", "simulated", THIRD_PARTY_SHA256, "GNU"),
    "source/THIRD-PARTY-SOURCE.txt": (THIRD_PARTY_SHA256,),
    "source/TOOLCHAIN.txt": ("2.39-0ubuntu8cross1", "13.3.0"),
}
SENSITIVE = (
    "auth-token",
    "admin-password",
    "system.cfg",
    "settings",
    "ulcmd",
    "lcm-display",
)


def fail(message):
    raise SystemExit(message)


def member_name(name):
    return name.rstrip("/")


def text_of(blob):
    return blob.decode("utf-8", errors="replace")


def elf_relocatable(blob, label):
    if len(blob) < 20 or blob[:4] != b"\x7fELF":
        fail(label + " is not an ELF object")
    elf_class = blob[4]
    if elf_class == 1:
        elf_type = struct.unpack_from("<H", blob, 16)[0]
    elif elf_class == 2 and len(blob) >= 20:
        elf_type = struct.unpack_from("<H", blob, 16)[0]
    else:
        fail(label + " has an unexpected ELF class")
    if elf_type != 1:
        fail(label + " is not a relocatable object")


def application_source_has_backend(blob):
    try:
        packed = tarfile.open(fileobj=io.BytesIO(blob), mode="r:*")
    except tarfile.TarError as exc:
        fail("application source is not a tar archive: " + str(exc))
    try:
        names = [member.name for member in packed.getmembers() if member.isfile()]
    finally:
        packed.close()
    if not any(name == "backend.c" or name.endswith("/backend.c") for name in names):
        fail("application source archive has no backend.c")


def check_archive(archive):
    path = Path(archive)
    try:
        blob = path.read_bytes()
    except OSError as exc:
        fail("cannot read archive: " + str(exc))
    if len(blob) < 10 or blob[:2] != b"\x1f\x8b":
        fail("archive is not gzip")
    try:
        tar = tarfile.open(fileobj=io.BytesIO(blob), mode="r:gz")
    except (tarfile.TarError, EOFError, gzip.BadGzipFile, OSError) as exc:
        fail("archive failed closed: " + str(exc))
    files = {}
    try:
        for member in tar.getmembers():
            name = member_name(member.name)
            if name.startswith("/") or ".." in name.split("/") or "\\" in name:
                fail("unsafe archive path: " + name)
            if member.issym() or member.islnk():
                fail("archive member is a link: " + name)
            base = Path(name).name
            lower = base.lower()
            if (
                base in SENSITIVE
                or lower.endswith(".pem")
                or lower == "firmware"
                or lower.startswith("firmware.")
            ):
                fail("sensitive or firmware filename: " + name)
            if not member.isfile():
                continue
            data = tar.extractfile(member)
            if data is None:
                fail("unreadable member: " + name)
            files[name] = data.read()
    except (tarfile.TarError, EOFError, OSError) as exc:
        fail("archive failed closed: " + str(exc))
    finally:
        tar.close()

    compiled = [name for name in files if Path(name).name in COMPILED]
    if not compiled:
        print("No compiled runtime in", path.name + "; license check does not apply.")
        return
    present = set(files)
    for required in REQUIRED:
        matches = [name for name in present if name == required or name.endswith("/" + required)]
        if not matches:
            fail("compiled runtime archive is missing " + required)
        files["__" + required] = files[matches[0]]

    dejavu = files["__licenses/DejaVu-copyright.txt"]
    expected_dejavu = (ROOT / "licenses" / "DejaVu-copyright.txt").read_bytes()
    if dejavu != expected_dejavu:
        fail("DejaVu copyright file is not the whole notice from this tree")

    for required, needles in NEEDLES.items():
        body = text_of(files["__" + required])
        for needle in needles:
            if needle not in body:
                fail(required + " is missing " + needle)

    elf_relocatable(files["__objects/backend.o"], "objects/backend.o")
    application_source_has_backend(files["__source/application-source.tar.gz"])

    for name, data in files.items():
        if name.startswith("__"):
            continue
        if Path(name).name == "utr-enhanced-beta2-third-party-source.tar.gz":
            digest = hashlib.sha256(data).hexdigest()
            if digest != THIRD_PARTY_SHA256:
                fail("embedded third-party archive hash is " + digest)
    print("Redistribution archive accepted:", len(compiled), "compiled runtime member(s)")


def main(argv):
    if len(argv) != 2:
        fail("usage: check-redistribution-archive.py ARCHIVE.tar.gz")
    check_archive(argv[1])


if __name__ == "__main__":
    main(sys.argv)
