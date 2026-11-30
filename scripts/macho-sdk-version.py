#!/usr/bin/env python3
"""Print `minos X sdk Y` from the LC_BUILD_VERSION of a thin 64-bit Mach-O.

xtool 1.x on Linux records the deployment target as the SDK version, and iOS runs an
app whose recorded sdk is below 26 in compatibility mode (no Liquid Glass). ship.sh
uses this to refuse such a build.

Usage: macho-sdk-version.py <binary>    exit 1 if it is not a thin 64-bit Mach-O
       macho-sdk-version.py --self-test with an LC_BUILD_VERSION command
"""
import struct
import sys

MH_MAGIC_64 = 0xFEEDFACF
LC_BUILD_VERSION = 0x32


def version(v):
    """xxxx.yy.zz nibbles → "27.0" (the patch only when non-zero)."""
    major, minor, patch = v >> 16, (v >> 8) & 0xFF, v & 0xFF
    return f"{major}.{minor}" + (f".{patch}" if patch else "")


def build_version(data):
    """(minos, sdk) strings, or None if `data` is not a thin 64-bit Mach-O with LC_BUILD_VERSION."""
    if len(data) < 32 or struct.unpack_from("<I", data)[0] != MH_MAGIC_64:
        return None
    (ncmds,) = struct.unpack_from("<I", data, 16)
    offset = 32  # sizeof(mach_header_64)
    for _ in range(ncmds):
        if offset + 8 > len(data):
            return None
        cmd, size = struct.unpack_from("<II", data, offset)
        if cmd == LC_BUILD_VERSION and offset + 24 <= len(data):
            _, _, _platform, minos, sdk, _ntools = struct.unpack_from("<6I", data, offset)
            return version(minos), version(sdk)
        if size < 8:
            return None
        offset += size
    return None


def self_test():
    other = struct.pack("<II", 0x19, 8)  # an LC_SEGMENT_64 stand-in to skip over
    build = struct.pack("<6I", LC_BUILD_VERSION, 24, 2, 27 << 16, (27 << 16) | (1 << 8), 0)
    header = struct.pack("<8I", MH_MAGIC_64, 0x0100000C, 0, 2, 2, len(other + build), 0, 0)
    assert build_version(header + other + build) == ("27.0", "27.1")
    assert build_version(header + other) is None
    assert build_version(b"\x7fELF" + bytes(60)) is None
    assert build_version(struct.pack(">I", 0xCAFEBABE) + bytes(60)) is None  # fat binary
    print("ok")


def main(argv):
    if argv == ["--self-test"]:
        self_test()
        return 0
    if len(argv) != 1:
        print(__doc__.strip(), file=sys.stderr)
        return 2
    try:
        with open(argv[0], "rb") as f:
            data = f.read()
    except OSError as e:
        print(e, file=sys.stderr)
        return 1
    result = build_version(data)
    if result is None:
        print(f"{argv[0]}: not a thin 64-bit Mach-O with LC_BUILD_VERSION", file=sys.stderr)
        return 1
    print(f"minos {result[0]} sdk {result[1]}")
    return 0


if __name__ == "__main__":
    sys.exit(main(sys.argv[1:]))
