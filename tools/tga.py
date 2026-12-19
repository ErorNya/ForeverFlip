"""The addon's pictures as 32-bit TGA, run-length encoded (type 10), top-left origin.

The client reads RLE TGA (other addons on the same client ship it), and the pixels stay exact: only
the file gets smaller. encode() writes one, read() gives back the plain BGRA rows of either kind.
Logo.tga, the AddOns list icon the TOC names, stays plain (plain=True): the list is drawn before
the addon loads, and it is the one picture whose loader the addon's own windows do not test.
"""

import struct

HEADER = struct.Struct("<BBBHHBHHHHBB")
TOP_LEFT_ALPHA8 = 0x28


def _packets(row: bytes, out: bytearray) -> None:
    # One row at a time: a packet never crosses a scan line, as the TGA format asks.
    count = len(row) // 4
    i = 0
    while i < count:
        pixel = row[4 * i:4 * i + 4]
        run = 1
        while i + run < count and run < 128 and row[4 * (i + run):4 * (i + run) + 4] == pixel:
            run += 1
        if run > 1:
            out.append(0x80 | (run - 1))
            out += pixel
            i += run
            continue
        start = i
        i += 1
        while i < count and i - start < 128:
            if i + 1 < count and row[4 * i:4 * i + 4] == row[4 * (i + 1):4 * (i + 1) + 4]:
                break
            i += 1
        out.append(i - start - 1)
        out += row[4 * start:4 * i]


def encode(width: int, height: int, bgra: bytes, plain: bool = False) -> bytes:
    """A type 10 TGA from top-down BGRA rows (type 2, uncompressed, with plain)."""
    if len(bgra) != width * height * 4:
        raise ValueError("expected %d bytes of BGRA, got %d" % (width * height * 4, len(bgra)))
    out = bytearray(HEADER.pack(0, 0, 2 if plain else 10, 0, 0, 0, 0, 0, width, height, 32, TOP_LEFT_ALPHA8))
    if plain:
        return bytes(out) + bytes(bgra)
    stride = width * 4
    for y in range(height):
        _packets(bgra[y * stride:(y + 1) * stride], out)
    return bytes(out)


def save(img, path) -> None:
    """Write a PIL image as an RLE TGA."""
    img = img.convert("RGBA")
    r, g, b, a = img.split()
    from PIL import Image

    path.write_bytes(encode(img.width, img.height, Image.merge("RGBA", (b, g, r, a)).tobytes()))


def read(data: bytes):
    """(width, height, top-down BGRA bytes) of a 32-bit TGA, plain or RLE."""
    id_length, _, kind, _, _, _, _, _, width, height, depth, flags = HEADER.unpack_from(data, 0)
    if depth != 32 or kind not in (2, 10):
        raise ValueError("not a 32-bit true colour TGA (type %d, %d bits)" % (kind, depth))
    pos = HEADER.size + id_length
    size = width * height * 4
    if kind == 2:
        pixels = bytes(data[pos:pos + size])
    else:
        out = bytearray()
        while len(out) < size:
            head = data[pos]
            pos += 1
            n = (head & 0x7F) + 1
            if head & 0x80:
                out += data[pos:pos + 4] * n
                pos += 4
            else:
                out += data[pos:pos + 4 * n]
                pos += 4 * n
        pixels = bytes(out[:size])
    if not flags & 0x20:
        stride = width * 4
        pixels = b"".join(pixels[y * stride:(y + 1) * stride] for y in reversed(range(height)))
    return width, height, pixels
