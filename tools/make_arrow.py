#!/usr/bin/env python3
"""Writes arrow.tga: a white arrow pointing up on a transparent 32x32 background.

Uncompressed 32-bit TGA, bottom-left origin (descriptor 0x08), so the first
pixel row in the file is the bottom of the image. Run from the repo root.
"""
import struct

SIZE = 32


def inside(x, y):
    """y counts down from the top of the image. Tip at y=3, tail at y=28."""
    cx = 15.5
    if 3 <= y < 15:  # head: a triangle widening downwards
        return abs(x - cx) <= (y - 3) * 0.75 + 0.5
    if 15 <= y <= 28:  # shaft
        return abs(x - cx) <= 3
    return False


def build():
    rows = []  # top to bottom
    for y in range(SIZE):
        rows.append([(255, 255, 255, 255) if inside(x + 0.0, y) else (0, 0, 0, 0) for x in range(SIZE)])
    header = struct.pack('<BBBHHBHHHHBB', 0, 0, 2, 0, 0, 0, 0, 0, SIZE, SIZE, 32, 0x08)
    data = b''
    for row in reversed(rows):  # bottom-left origin
        for r, g, b, a in row:
            data += bytes((b, g, r, a))
    return header + data


def dump(path):
    raw = open(path, 'rb').read()
    width, height, bits, desc = struct.unpack('<HH', raw[12:16]) + (raw[16], raw[17])
    assert (width, height, bits, raw[2]) == (SIZE, SIZE, 32, 2)
    top_down = bool(desc & 0x20)
    pixels = raw[18:]
    lines = []
    for i in range(height):
        row = pixels[i * width * 4:(i + 1) * width * 4]
        lines.append(''.join('#' if row[x * 4 + 3] else '.' for x in range(width)))
    return lines if top_down else lines[::-1]  # as the game draws it, top first


if __name__ == '__main__':
    open('arrow.tga', 'wb').write(build())
    shown = dump('arrow.tga')
    print('\n'.join(shown))
    assert shown[3].count('#') < shown[14].count('#'), 'the tip must be at the top'
