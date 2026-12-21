#!/usr/bin/env python3
"""Draws Media/halo.tga: the soft glow used around icons and bars.

Usage: python3 tests/tools/gen_halo.py [Media/halo.tga]

White, 64 x 64, only the alpha matters (the addon colours it). It is the glow
around a small rounded square in the middle, meant to be cut in nine: the four
quarters are the corners, the lines through the middle are stretched along the
sides. From the outside in, each quarter holds SPREAD pixels of glow, then
INNER pixels that lie over the edge of the framed icon.
Widgets.lua (HALO_INNER) relies on INNER / SPREAD.
"""
import math
import struct
import sys

SIZE, SPREAD, INNER = 64, 25.6, 6.4
target = sys.argv[1] if len(sys.argv) > 1 else "Media/halo.tga"


def alpha(x, y):
    # Distance to the framed square, whose corners are rounded by INNER:
    # around the middle it is a disc of that radius.
    d = math.hypot(x - SIZE / 2, y - SIZE / 2) - INNER
    if d >= SPREAD:
        return 0.0
    if d >= 0:
        t = 1 - d / SPREAD
        return 0.92 * t * t * (3 - 2 * t) * (0.35 + 0.65 * t)
    return 0.92 * max(0.0, 1 + d / (INNER * 0.8)) ** 1.5


pixels = bytearray()
for row in range(SIZE):
    for col in range(SIZE):
        a = sum(alpha(col + i, row + j) for i in (0.25, 0.75) for j in (0.25, 0.75)) / 4
        pixels += bytes((255, 255, 255, round(a * 255)))
# Uncompressed true colour, 32 bits, first row at the bottom (the drawing is
# symmetrical), like the other textures of the addon.
header = struct.pack("<BBBHHBHHHHBB", 0, 0, 2, 0, 0, 0, 0, 0, SIZE, SIZE, 32, 0x08)
with open(target, "wb") as out:
    out.write(header + pixels)
print(target, len(header) + len(pixels), "bytes")
