#!/usr/bin/env python3
"""Reject a U-Boot image that cannot boot an Orange Pi 5 Plus."""

import struct
import sys
from pathlib import Path

FDT_MAGIC = b"\xd0\x0d\xfe\xed"
# U-Boot starts at sector 64 and must end before the boot partition.
MAX_SIZE = (32768 - 64) * 512
MODEL = b"orangepi-5-plus"


def fail(message: str) -> None:
    print(f"U-Boot image rejected: {message}", file=sys.stderr)
    raise SystemExit(2)


def main() -> None:
    path = Path(sys.argv[1])
    data = path.read_bytes()
    if not data:
        fail("empty file")
    if len(data) > MAX_SIZE:
        fail(f"{len(data)} bytes exceed the {MAX_SIZE}-byte U-Boot area")

    offset = data.find(FDT_MAGIC)
    if offset < 0:
        fail("no device tree found")
    if MODEL not in data:
        fail(f"no {MODEL.decode()} board tree embedded")

    # Every embedded tree must be a complete, self-describing FDT.
    trees = 0
    while offset >= 0:
        if offset + 8 > len(data):
            fail(f"truncated device tree header at offset {offset}")
        (total,) = struct.unpack_from(">I", data, offset + 4)
        if total < 40 or offset + total > len(data):
            fail(f"truncated device tree at offset {offset}")
        trees += 1
        offset = data.find(FDT_MAGIC, offset + total)
    if trees < 2:
        fail(f"expected SPL and U-Boot trees, found {trees}")

    print(f"U-Boot image ok: {len(data)} bytes, {trees} device trees")


if __name__ == "__main__":
    main()
