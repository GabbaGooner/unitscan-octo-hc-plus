#!/usr/bin/env python3
"""Writes disc.tga: a dark, slightly see-through disc on a transparent 32x32 background,
with a soft edge. It fills the gold ring of the target info button (1.12 has no
round background texture of its own; LibDBIcon ships one for the same reason).

Uncompressed 32-bit TGA, bottom-left origin (descriptor 0x08). Run from the repo root.
"""
import math
import struct

SIZE = 32
RADIUS = 15.5
ALPHA = 0.85


def coverage(x, y):
    """Share of the pixel inside the disc, from its center's distance to the edge."""
    distance = math.hypot(x + 0.5 - SIZE / 2, y + 0.5 - SIZE / 2)
    return max(0.0, min(1.0, RADIUS - distance + 0.5))


def build():
    header = struct.pack('<BBBHHBHHHHBB', 0, 0, 2, 0, 0, 0, 0, 0, SIZE, SIZE, 32, 0x08)
    data = b''
    for y in reversed(range(SIZE)):  # bottom-left origin
        for x in range(SIZE):
            data += bytes((0, 0, 0, round(255 * ALPHA * coverage(x, y))))
    return header + data


if __name__ == '__main__':
    open('disc.tga', 'wb').write(build())
    raw = open('disc.tga', 'rb').read()
    assert len(raw) == 18 + SIZE * SIZE * 4
    corner, middle = raw[18 + 3], raw[18 + (16 * SIZE + 16) * 4 + 3]
    assert corner == 0 and middle == round(255 * ALPHA), (corner, middle)
    print('disc.tga written')
