#!/usr/bin/env python3
"""Draws Media/round16.tga, round32.tga and round64.tga: a white disc that
fills the image, only the alpha matters (the addon colours it).

Usage: python3 tests/tools/gen_round.py [Media]

Cut in four it gives the rounded corners of the options window, whole it is
a knob or a colour dot. Three sizes, so that it is never shrunk much on
screen (see Controls.lua, discFor).
"""
import math
import os
import struct
import sys

folder = sys.argv[1] if len(sys.argv) > 1 else "Media"
STEPS = [(i + 0.5) / 8 for i in range(8)]

for size in (16, 32, 64):
    half = size / 2
    pixels = bytearray()
    for row in range(size):
        for col in range(size):
            inside = sum(math.hypot(col + i - half, row + j - half) <= half for i in STEPS for j in STEPS)
            pixels += bytes((255, 255, 255, round(255 * inside / len(STEPS) ** 2)))
    # Uncompressed true colour, 32 bits (the drawing is symmetrical).
    header = struct.pack("<BBBHHBHHHHBB", 0, 0, 2, 0, 0, 0, 0, 0, size, size, 32, 0x08)
    target = os.path.join(folder, "round%d.tga" % size)
    with open(target, "wb") as out:
        out.write(header + pixels)
    print(target, len(header) + len(pixels), "bytes")
