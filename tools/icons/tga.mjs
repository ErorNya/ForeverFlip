// The addon's pictures as 32-bit TGA, run-length encoded (type 10), top-left origin: the same
// writer as tools/tga.py. The client reads RLE TGA and the pixels stay exact.

function same(rgba, a, b) {
    return rgba[a] === rgba[b] && rgba[a + 1] === rgba[b + 1] && rgba[a + 2] === rgba[b + 2] && rgba[a + 3] === rgba[b + 3];
}

export function tga(width, height, rgba, plain = false) {
    const out = [];
    const header = Buffer.alloc(18);
    header[2] = plain ? 2 : 10; // uncompressed (the AddOns list icon) or RLE true colour
    header.writeUInt16LE(width, 12);
    header.writeUInt16LE(height, 14);
    header[16] = 32;
    header[17] = 0x28; // origin top left, 8 alpha bits
    out.push(header);
    const bgra = (i) => [rgba[i + 2], rgba[i + 1], rgba[i], rgba[i + 3]];
    if (plain) {
        const data = Buffer.alloc(width * height * 4);
        for (let i = 0; i < width * height * 4; i += 4) data.set(bgra(i), i);
        return Buffer.concat([header, data]);
    }
    const bytes = [];
    for (let y = 0; y < height; y++) {
        // A packet never crosses a scan line.
        const row = y * width;
        let x = 0;
        while (x < width) {
            let run = 1;
            while (x + run < width && run < 128 && same(rgba, (row + x) * 4, (row + x + run) * 4)) run++;
            if (run > 1) {
                bytes.push(0x80 | (run - 1), ...bgra((row + x) * 4));
                x += run;
                continue;
            }
            const start = x;
            x++;
            while (x < width && x - start < 128) {
                if (x + 1 < width && same(rgba, (row + x) * 4, (row + x + 1) * 4)) break;
                x++;
            }
            bytes.push(x - start - 1);
            for (let i = start; i < x; i++) bytes.push(...bgra((row + i) * 4));
        }
    }
    out.push(Buffer.from(bytes));
    return Buffer.concat(out);
}
