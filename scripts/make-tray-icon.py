#!/usr/bin/env python3
"""Write a square PNG icon for the Linux and Windows tray app."""

import struct
import zlib
from pathlib import Path


def png(path: Path, size: int) -> None:
    raw = bytearray()
    for y in range(size):
        raw.append(0)
        for x in range(size):
            raw.extend(pixel(x, y, size))

    def chunk(tag: bytes, data: bytes) -> bytes:
        return struct.pack(">I", len(data)) + tag + data + struct.pack(">I", zlib.crc32(tag + data) & 0xFFFFFFFF)

    ihdr = struct.pack(">IIBBBBB", size, size, 8, 6, 0, 0, 0)
    path.parent.mkdir(parents=True, exist_ok=True)
    path.write_bytes(b"\x89PNG\r\n\x1a\n" + chunk(b"IHDR", ihdr) + chunk(b"IDAT", zlib.compress(bytes(raw), 9)) + chunk(b"IEND", b""))


def pixel(x: int, y: int, size: int) -> bytes:
    nx = (x + 0.5) / size
    ny = (y + 0.5) / size
    ink = (28, 25, 21, 255)
    paper = (246, 241, 232, 255)
    gold = (201, 133, 42, 255)
    if rounded(nx, ny, 0.08, 0.08, 0.92, 0.92, 0.16):
        if 0.30 < nx < 0.70 and 0.10 < ny < 0.24:
            return gold
        if rounded(nx, ny, 0.22, 0.28, 0.78, 0.84, 0.06):
            return paper
        return ink
    return (0, 0, 0, 0)


def rounded(nx: float, ny: float, left: float, top: float, right: float, bottom: float, radius: float) -> bool:
    cx = min(max(nx, left + radius), right - radius)
    cy = min(max(ny, top + radius), bottom - radius)
    return (nx - cx) ** 2 + (ny - cy) ** 2 <= radius ** 2


if __name__ == "__main__":
    png(Path(__file__).resolve().parents[1] / "cross-platform" / "app-icon.png", 1024)
