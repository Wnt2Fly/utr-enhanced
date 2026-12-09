#!/usr/bin/env python3
"""A compiled runtime archive without license texts or source materials is refused.

Source-level and simulated. This test builds tiny archives in a temporary
directory. It does not compile the router binaries and does not publish.
"""
import hashlib
import importlib.util
import io
import struct
import tarfile
import tempfile
from pathlib import Path

ROOT = Path(__file__).resolve().parents[1]
CHECKER = ROOT / "tools" / "ci" / "check-redistribution-archive.py"


def load_checker():
    spec = importlib.util.spec_from_file_location("check_redist", CHECKER)
    module = importlib.util.module_from_spec(spec)
    spec.loader.exec_module(module)
    return module


def require(cond, message):
    if not cond:
        raise SystemExit(message)


def elf_rel():
    blob = bytearray(52)
    blob[0:4] = b"\x7fELF"
    blob[4] = 1
    blob[5] = 1
    blob[6] = 1
    struct.pack_into("<HHI", blob, 16, 1, 40, 1)
    return bytes(blob)


def source_tar():
    raw = io.BytesIO()
    with tarfile.open(fileobj=raw, mode="w:gz") as tar:
        data = b"int main(void){return 0;}\n"
        info = tarfile.TarInfo("utr-enhanced-source/src/shipped/backend.c")
        info.size = len(data)
        tar.addfile(info, io.BytesIO(data))
    return raw.getvalue()


def add(tar, name, data):
    info = tarfile.TarInfo(name)
    info.size = len(data)
    tar.addfile(info, io.BytesIO(data))


def pack(members):
    raw = io.BytesIO()
    with tarfile.open(fileobj=raw, mode="w:gz") as tar:
        for name, data in members.items():
            add(tar, name, data)
    return raw.getvalue()


def compliant_members():
    licenses = ROOT / "licenses"
    relink = (ROOT / "RELINK.md").read_bytes()
    require(b"not release-qualified" in relink, "RELINK.md lost the qualification limit")
    require(b"simulated" in relink, "RELINK.md lost the simulated marker")
    members = {
        "utr-enhanced-candidate/runtime/v05/utr-web.gz": b"\x1f\x8bnot-a-real-gzip-member",
        "utr-enhanced-candidate/LICENSE": (ROOT / "LICENSE").read_bytes(),
        "utr-enhanced-candidate/RELINK.md": relink,
        "utr-enhanced-candidate/source/application-source.tar.gz": source_tar(),
        "utr-enhanced-candidate/source/THIRD-PARTY-SOURCE.txt": (
            "sha256: " + load_checker().THIRD_PARTY_SHA256 + "\n"
        ).encode(),
        "utr-enhanced-candidate/source/TOOLCHAIN.txt": b"13.3.0\n2.39-0ubuntu8cross1\n",
        "utr-enhanced-candidate/objects/backend.o": elf_rel(),
    }
    names = (
        "DejaVu-copyright.txt",
        "DejaVu-upstream-note.md",
        "LGPL-2.1",
        "GPL-2",
        "GPL-3",
        "glibc-copyright.txt",
        "libgcc-copyright.txt",
        "GLIBC-VERSION-NOTE.md",
        "musl-COPYRIGHT.txt",
        "openssl-1.1-LICENSE.txt",
        "FIRMWARE-LIBRARIES.md",
    )
    for name in names:
        members["utr-enhanced-candidate/licenses/" + name] = (licenses / name).read_bytes()
    return members


def run(module, blob):
    with tempfile.TemporaryDirectory() as tmp:
        path = Path(tmp) / "archive.tar.gz"
        path.write_bytes(blob)
        try:
            module.main(["check-redistribution-archive.py", str(path)])
        except SystemExit as exc:
            return exc.code if exc.code is not None else 0
    return 0


def main():
    module = load_checker()
    good = compliant_members()
    # The positive fixture's utr-web.gz is not real gzip. The checker only
    # decompresses nothing by default; it classifies the member by name.
    require(run(module, pack(good)) == 0, "complete archive was refused")

    missing = dict(good)
    del missing["utr-enhanced-candidate/licenses/LGPL-2.1"]
    require(run(module, pack(missing)) != 0, "missing LGPL was accepted")

    no_source = dict(good)
    del no_source["utr-enhanced-candidate/source/application-source.tar.gz"]
    require(run(module, pack(no_source)) != 0, "missing application source was accepted")

    no_object = dict(good)
    del no_object["utr-enhanced-candidate/objects/backend.o"]
    require(run(module, pack(no_object)) != 0, "missing object file was accepted")

    bad_hash = dict(good)
    bad_hash["utr-enhanced-candidate/source/THIRD-PARTY-SOURCE.txt"] = b"sha256: 0\n"
    bad_hash["utr-enhanced-candidate/RELINK.md"] = b"not release-qualified simulated GNU\n"
    require(run(module, pack(bad_hash)) != 0, "wrong third-party hash was accepted")

    binary_only = {
        "utr-enhanced-candidate/runtime/v05/utr-web.gz": b"runtime",
        "utr-enhanced-candidate/LICENSE": b"MIT",
    }
    require(run(module, pack(binary_only)) != 0, "binary without notices was accepted")

    short = dict(good)
    short["utr-enhanced-candidate/licenses/DejaVu-copyright.txt"] = b"Bitstream Vera only\n"
    require(run(module, pack(short)) != 0, "shortened DejaVu notice was accepted")

    not_elf = dict(good)
    not_elf["utr-enhanced-candidate/objects/backend.o"] = b"this is not an object file"
    require(run(module, pack(not_elf)) != 0, "non-ELF object was accepted")

    bad_source = dict(good)
    bad_source["utr-enhanced-candidate/source/application-source.tar.gz"] = b"not a tar"
    require(run(module, pack(bad_source)) != 0, "corrupt application source was accepted")

    require(run(module, b"not-gzip") != 0, "truncated archive was accepted")
    require(run(module, b"\x1f\x8b\x08\x00truncated") != 0, "short gzip was accepted")

    source_only = {
        "utr-enhanced-candidate/LICENSE": (ROOT / "LICENSE").read_bytes(),
        "utr-enhanced-candidate/licenses/DejaVu-copyright.txt": (
            ROOT / "licenses" / "DejaVu-copyright.txt"
        ).read_bytes(),
    }
    require(run(module, pack(source_only)) == 0, "source-only archive was refused")

    firmware = dict(good)
    firmware["utr-enhanced-candidate/firmware.bin"] = b"nope"
    require(run(module, pack(firmware)) != 0, "firmware filename was accepted")

    digest = hashlib.sha256((ROOT / "licenses" / "LGPL-2.1").read_bytes()).hexdigest()
    require(
        digest == "dc626520dcd53a22f727af3ee42c770e56c97a64fe3adb063799d8ab032fe551",
        "LGPL-2.1 bytes drifted from the published notice",
    )
    print("PASS redistribution archive check refuses a runtime packed without notices and source")


if __name__ == "__main__":
    main()
