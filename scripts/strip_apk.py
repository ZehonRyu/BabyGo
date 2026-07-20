"""Strip DWARF from libflutter.so inside an APK by truncating to PT_LOAD segments.
China Flutter mirrors often ship ~150MB unstripped engines; after strip ~11MB.
"""
import os
import sys
import struct
import shutil
import zipfile
import tempfile
from pathlib import Path


def strip_elf_to_load(path: Path) -> None:
    data = bytearray(path.read_bytes())
    if data[:4] != b"\x7fELF":
        return
    if data[4] != 2:  # ELF64 only
        return
    e_phoff = struct.unpack_from("<Q", data, 32)[0]
    e_phentsize = struct.unpack_from("<H", data, 54)[0]
    e_phnum = struct.unpack_from("<H", data, 56)[0]
    PT_LOAD = 1
    max_off = 0
    for i in range(e_phnum):
        off = e_phoff + i * e_phentsize
        p_type = struct.unpack_from("<I", data, off)[0]
        p_offset = struct.unpack_from("<Q", data, off + 8)[0]
        p_filesz = struct.unpack_from("<Q", data, off + 32)[0]
        if p_type == PT_LOAD:
            max_off = max(max_off, p_offset + p_filesz)
    if max_off <= 0 or max_off >= len(data):
        return
    max_off = (max_off + 15) & ~15
    struct.pack_into("<Q", data, 40, 0)  # e_shoff
    struct.pack_into("<H", data, 60, 0)  # e_shnum
    struct.pack_into("<H", data, 62, 0)  # e_shstrndx
    before = len(data)
    path.write_bytes(data[:max_off])
    print(f"  stripped {path.parent.name}: {before/1024/1024:.1f}MB -> {max_off/1024/1024:.1f}MB")


def main():
    if len(sys.argv) < 2:
        print("Usage: strip_apk.py <apk>")
        sys.exit(1)
    apk = Path(sys.argv[1])
    if not apk.exists():
        print("APK not found:", apk)
        sys.exit(1)

    work = Path(tempfile.mkdtemp(prefix="babygo-strip-"))
    try:
        extract = work / "out"
        extract.mkdir()
        with zipfile.ZipFile(apk, "r") as zin:
            zin.extractall(extract)

        sos = list(extract.glob("lib/**/libflutter.so"))
        if not sos:
            print("No libflutter.so found")
            sys.exit(0)
        for so in sos:
            strip_elf_to_load(so)

        out_apk = work / "app-release.apk"
        with zipfile.ZipFile(out_apk, "w") as zout:
            for path in extract.rglob("*"):
                if path.is_dir():
                    continue
                arc = path.relative_to(extract).as_posix()
                compress = zipfile.ZIP_STORED if arc.startswith("lib/") else zipfile.ZIP_DEFLATED
                zout.write(path, arcname=arc, compress_type=compress)

        shutil.copy2(out_apk, apk)
        print(f"APK rewritten: {apk} ({apk.stat().st_size/1024/1024:.1f} MB)")
    finally:
        shutil.rmtree(work, ignore_errors=True)


if __name__ == "__main__":
    main()
