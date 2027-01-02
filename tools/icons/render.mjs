// Draws the line icons of Forever Flip from the supplied sketch (terminal.json) and
// from the Lucide SVGs in svg/ (ISC, see svg/LICENSE-lucide.txt) into one sheet, so the whole UI reads
// one icon file. The three full-colour coins in money/ come from the Forever Flip web sketch.
//
//     cd tools/icons && npm install && node render.mjs
//
// Each cell contains prefiltered variants for several physical sizes. The game
// tints the white masks and cuts a single variant with SetTexCoord. Writes
// ForeverFlip/Media/Codex-icons.tga (32-bit,
// alpha, origin top left), ForeverFlip/UI/UIIcons.lua (which cell holds which icon) and
// tools/mockup/png/icon-<name>.png (each icon alone, to look at).
import { Resvg } from "@resvg/resvg-js";
import { readFileSync, readdirSync, writeFileSync } from "node:fs";
import { dirname, join } from "node:path";
import { fileURLToPath } from "node:url";
import { tga } from "./tga.mjs";

const HERE = dirname(fileURLToPath(import.meta.url));
const ROOT = join(HERE, "..", "..");
const MEDIA = join(ROOT, "ForeverFlip", "Media");
const PNG = join(ROOT, "tools", "mockup", "png");
const CELL = 64;
const PAD = 4;
const GRID = 8;
const atlasOnly = process.argv.includes("--atlas-only");
// The last seven cells hold a second set of 18 px masks. Keep a transparent
// gutter around each, and keep the three colour coin slots empty here.
const small = { x: 66, y: 450, columns: 21, stride: 21, size: 18 };
// Pack the most common physical control sizes in each 64 px cell. The
// previous 18 px row fits below the grid. All slots include clear gutters.
const sizes = [[12,29,46], [14,46,46], [16,44,26], [18], [20,42,2], [22,2,40], [36,2,2]];
const price = [[9,35,53], [10,23,53], [11,52,34], [12,38,34], [13,23,38], [14,48,49],
    [15,60], [16,57], [18], [20,1,39], [24,35,4], [32,1,4]];
const samples = 8;
// marks.json fills a second sheet: the main one has no free cell. Each 64 px cell holds the same
// shape at six sizes, listed as size, x, y.
const markSizes = [[12, 19, 51], [14, 19, 36], [16, 1, 36], [20, 36, 28], [24, 36, 1], [32, 1, 1]];
const MARK_SHEET = 512;
const MARK_ROW = MARK_SHEET / CELL;
// The wordmark at several widths under the marks: width, x, y. Both words are white, the
// game tints them.
const wordmarks = [[120, 300, 492], [152, 316, 470], [180, 316, 438], [228, 1, 470], [304, 1, 438], [436, 1, 392]];
const WORDMARK_TOP = 390;


// The Terminal sketch supplies these paths. Keep existing cell numbers stable
// when replacing the generic versions and append only the newly added symbols.
// Render the addon's full-colour mark separately. The one-colour sheet is tinted at runtime.
if (!atlasOnly) {
    for (const [source, size, outputs] of [
        ["emblem", 128, ["Logo"]],
    ]) {
        const svg = readFileSync(join(HERE, source + ".svg"), "utf8");
        const image = new Resvg(svg, {fitTo: {mode: "width", value: size}}).render();
        // Logo.tga is the AddOns list icon: it stays uncompressed (tools/tga.py).
        const data = tga(image.width, image.height, image.pixels, source === "emblem");
        for (const name of outputs) writeFileSync(join(MEDIA, name + ".tga"), data);
    }
    // The same coin under snow for 25 December to 4 January (Modules/Season.lua). The cap is a file of
    // its own, so a change of the emblem reaches both pictures.
    const cap = readFileSync(join(HERE, "snowcap.svg"), "utf8").replace(/^<svg[^>]*>|<\/svg>\s*$/g, "");
    const winter = readFileSync(join(HERE, "emblem.svg"), "utf8").replace(/<\/svg>\s*$/, cap + "</svg>");
    const image = new Resvg(winter, {fitTo: {mode: "width", value: 128}}).render();
    writeFileSync(join(MEDIA, "Logo-winter.tga"), tga(image.width, image.height, image.pixels));
    const flake = new Resvg(readFileSync(join(HERE, "snowflake.svg"), "utf8"), {fitTo: {mode: "width", value: 64}}).render();
    writeFileSync(join(MEDIA, "Snowflake.tga"), tga(flake.width, flake.height, flake.pixels));
    // The arrow of the run panel turns, so it has a file of its own: on a sheet a turned corner would
    // show the icon beside it.
    const arrow = new Resvg(readFileSync(join(HERE, "arrow.svg"), "utf8"), {fitTo: {mode: "width", value: 64}}).render();
    writeFileSync(join(MEDIA, "Codex-arrow.tga"), tga(arrow.width, arrow.height, arrow.pixels));
    // The marks of the Map page (UI/UIFarmMap.lua). The game multiplies a picture by a colour, so white takes the
    // colour of ore, herbs or merchants and the dark rim stays dark on every map.
    const places = new Resvg(readFileSync(join(HERE, "mapmarks.svg"), "utf8"), {fitTo: {mode: "width", value: 128}}).render();
    writeFileSync(join(MEDIA, "Codex-mapmarks.tga"), tga(places.width, places.height, places.pixels));
}
if (process.argv.includes("--brand-only")) process.exit(0);

const marks = JSON.parse(readFileSync(join(HERE, "marks.json"), "utf8"));
const markNames = Object.keys(marks);
if (Math.ceil(markNames.length / MARK_ROW) * CELL > WORDMARK_TOP) throw new Error("Codex-marks.tga is full");
{
    const sheet = new Uint8Array(MARK_SHEET * MARK_SHEET * 4);
    markNames.forEach((name, i) => {
        const mark = marks[name];
        for (const [size, x, y] of markSizes) {
            // The sketch draws these with a stroke of 1.8 of 24. The small sizes get a little more, as
            // the game has no subpixel text rendering beside them.
            const stroke = size <= 16 ? 2.05 : 1.85;
            const shape = mark.fill
                ? `<path fill="white" fill-rule="evenodd" d="${mark.fill}"/>`
                : `<path fill="none" stroke="white" stroke-width="${stroke}" stroke-linecap="round" stroke-linejoin="round" d="${mark}"/>`;
            const svg = `<svg xmlns="http://www.w3.org/2000/svg" viewBox="0 0 24 24">${shape}</svg>`;
            const image = new Resvg(svg, { fitTo: { mode: "width", value: size } }).render();
            const left = (i % MARK_ROW) * CELL + x, top = Math.floor(i / MARK_ROW) * CELL + y;
            for (let row = 0; row < size; row++) {
                for (let column = 0; column < size; column++) {
                    const to = ((top + row) * MARK_SHEET + left + column) * 4;
                    sheet[to] = sheet[to + 1] = sheet[to + 2] = 255;
                    sheet[to + 3] = image.pixels[(row * size + column) * 4 + 3];
                }
            }
        }
    });
    const word = readFileSync(join(HERE, "wordmark.svg"), "utf8")
        .replace("currentColor", "#fff").replace("var(--spot, #965105)", "#fff");
    for (const [width, x, y] of wordmarks) {
        const image = new Resvg(word, { fitTo: { mode: "width", value: width } }).render();
        for (let row = 0; row < image.height; row++) {
            for (let column = 0; column < width; column++) {
                sheet[((y + row) * MARK_SHEET + x + column) * 4 + 3] = image.pixels[(row * width + column) * 4 + 3];
            }
        }
    }
    for (let at = 0; at < sheet.length; at += 4) sheet[at] = sheet[at + 1] = sheet[at + 2] = 255;
    writeFileSync(join(MEDIA, "Codex-marks.tga"), tga(MARK_SHEET, MARK_SHEET, sheet));
}
const terminal = JSON.parse(readFileSync(join(HERE, "terminal.json"), "utf8"));
const names = readdirSync(join(HERE, "svg"))
    .filter((f) => f.endsWith(".svg"))
    .map((f) => f.replace(/\.svg$/, ""))
    .sort();
// Append these after the line icons to keep existing cell numbers stable.
const coins = ["coin-gold", "coin-silver", "coin-copper"];
names.push(...coins, ...Object.keys(terminal).filter(name => !names.includes(name)));
if (names.length > 57) throw new Error("The compact masks reserve cells 57-63");
const side = CELL * GRID;
const sheet = new Uint8Array(side * side * 4);
const occupied = new Uint8Array(side * side);

function rect(n, [size, x, y]) {
    if (y === undefined) {
        const index = x === undefined ? n : x + n - names.indexOf(coins[0]);
        return [small.x + index % small.columns * small.stride, small.y + Math.floor(index / small.columns) * small.stride];
    }
    return [(n % GRID) * CELL + x, Math.floor(n / GRID) * CELL + y];
}

function compactMask(name, size) {
    const m = size / 2;
    const inset = size >= 16 ? 2 : 1;
    const lo = inset + .5;
    const hi = size - lo;
    const width = hi - lo;
    const line = size <= 14 ? 1.18 : 1.36;
    const box = (x, y, w, h, r = 1) => `<rect x="${x}" y="${y}" width="${w}" height="${h}" rx="${r}"/>`;
    const path = d => `<path d="${d}"/>`;
    const dot = (x, y, r = 1) => `<circle cx="${x}" cy="${y}" r="${r}" fill="white" stroke="none"/>`;
    let body;
    switch (name) {
        case "layout-grid": {
            const edge = m - 1.5 - lo;
            body = [lo, m + 1.5].map(x => [lo, m + 1.5].map(y => box(x, y, edge, edge, .8)).join("")).join("");
            break;
        }
        case "split":
            body = box(lo, lo + 1, width, width - 2, 1.3) + path(`M${m + 1.5} ${lo + 1}V${hi - 1}`);
            break;
        case "wallet":
            body = box(lo, lo + 1, width, width - 2, 1.4) +
                path(`M${lo} ${lo + 4}H${hi} M${hi - 3} ${m + 1.5}h1.4`);
            break;
        case "list":
            body = [lo + 1, m + .5, hi].map(y => dot(lo + .5, y, 1.08) + path(`M${lo + 4} ${y}H${hi}`)).join("");
            break;
        case "chart-no-axes-column-increasing": {
            const step = Math.floor((width - 1) / 3);
            const first = Math.round(m - 1.5 * step - .5) + .5;
            body = path(`M${lo} ${hi}H${hi}` + [.32, .72, .5, 1].map((h, i) =>
                ` M${first + i * step} ${hi}v-${Math.round(width * h)}`).join(""));
            break;
        }
        case "house":
            body = path(`M${lo} ${m - .5}L${m} ${lo}L${hi} ${m - .5} M${lo + 1} ${m - 1}V${hi}H${hi - 1}V${m - 1}
                M${m - 1.5} ${hi}V${m + .5}h3V${hi}`);
            break;
        case "tag":
            body = path(`M${lo} ${lo}H${m - .5}L${hi} ${m + .5}L${m + .5} ${hi}L${lo} ${m - .5}Z`) +
                dot(lo + 2.5, lo + 2.5, size >= 16 ? 1.15 : .93);
            break;
        case "shopping-cart":
            body = path(`M${lo - 1} ${lo}h2l2 ${width - 3}H${hi - 2}L${hi} ${lo + 2}H${lo + 1.6}`) +
                dot(lo + 3.5, hi - .5) + dot(hi - 2.5, hi - .5);
            break;
        case "coins": {
            const rx = Math.round(width * .29);
            const ry = size === 18 ? 2 : 1.5;
            const depth = size === 12 ? 2 : 3;
            const x1 = lo + rx, x2 = hi - rx, y1 = lo + ry, y2 = hi - ry - depth;
            const face = (x, y) => `<ellipse cx="${x}" cy="${y}" rx="${rx}" ry="${ry}"/>`;
            body = face(x1, y1) + face(x2, y2) +
                path(`M${lo} ${y1}v${depth}q0 ${ry} ${x2 - rx - lo - 1} ${ry}
                M${x1 + rx} ${y1}V${y2 - ry - 1}
                M${hi} ${y2}v${depth}a${rx} ${ry} 0 0 1 -${2 * rx} 0v-${depth}`);
            break;
        }
        case "gavel": {
            const x = m + 1, y = lo + 1;
            const head = Math.round(width * .4), end = Math.round(width * .28);
            body = path(`M${x} ${y}l${head} ${head} -${end} ${end} -${head} -${head}Z
                M${x - end - .6} ${y + end - .6}l${head + 1.2} ${head + 1.2}
                M${x - .6} ${y - .6}l${head + 1.2} ${head + 1.2}`) +
                `<path stroke-width="${line + .65}" d="M${x - end + head / 2} ${y + end + head / 2}L${lo} ${hi}"/>`;
            break;
        }
        case "lightbulb": {
            const r = m - lo - 1;
            body = path(`M${m - 2} ${hi - 3}C${m - 2} ${m + 1} ${m - r} ${m + 1} ${m - r} ${m - 1}
                a${r} ${r} 0 0 1 ${r * 2} 0 C${m + r} ${m + 1} ${m + 2} ${m + 1} ${m + 2} ${hi - 3}Z
                M${m - 1.5} ${hi - 1}h3`);
            break;
        }
        case "target": {
            const r = m - inset;
            body = [r - .5, r - 2.75].map(rad => `<circle cx="${m}" cy="${m}" r="${rad}"/>`).join("") + dot(m, m, .95);
            break;
        }
        default:
            return;
    }
    return `<svg xmlns="http://www.w3.org/2000/svg" viewBox="0 0 ${size} ${size}" fill="none" stroke="white" stroke-linecap="round" stroke-linejoin="round" stroke-width="${line}">${body}</svg>`;
}

function raster(svg, n, slot, color) {
    const [size] = slot;
    const [left, top] = rect(n, slot);
    const width = size * samples;
    if (left < 1 || top < 1 || left + size >= side || top + size >= side) throw new Error("Missing atlas gutter");
    if (color) {
        svg = svg.replace('stroke-width="1.2"', `stroke-width="${Math.max(1.2, 30 / size)}"`);
    } else {
        // Optical weight for thin strokes. Do not thicken every detail in a
        // small outline. The dotted slot and filled symbols have their own ink.
        // An odd-width horizontal stroke belongs on a pixel centre.
        if (names[n] === "minus" && size <= 16) svg = svg.replace("M5 12h14", "M5 " + (12 + 12 / size) + "h14");
        const weight = size <= 14 ? 2.25 : size <= 18 ? 2.05 : 1.9;
        svg = svg.replace(/stroke-width="(?:1\.7|2)"/, 'stroke-width="' + weight + '"');
        if (size <= 18) svg = compactMask(names[n], size) || svg;
    }
    const pixels = new Resvg(svg, {fitTo: {mode: "width", value: width}}).render().pixels;
    // Resvg outputs premultiplied RGBA. Average coverage before unpremultiplying
    // once for WoW's straight-alpha sampler. White masks stay white at zero alpha.
    for (let y = -1; y <= size; y++) {
        for (let x = -1; x <= size; x++) {
            const to = ((top + y) * side + left + x) * 4;
            if (occupied[to / 4]) throw new Error("Overlapping slots for " + names[n]);
            occupied[to / 4] = 1;
            if (!color) sheet.fill(255, to, to + 3);
            if (x < 0 || y < 0 || x >= size || y >= size) continue;
            let a = 0, r = 0, g = 0, b = 0;
            for (let j = 0; j < samples; j++) {
                const start = ((y * samples + j) * width + x * samples) * 4;
                for (let k = start; k < start + samples * 4; k += 4) {
                    a += pixels[k + 3];
                    if (color) {
                        r += pixels[k];
                        g += pixels[k + 1];
                        b += pixels[k + 2];
                    }
                }
            }
            if (color && a) {
                sheet[to] = Math.min(255, Math.round(255 * r / a));
                sheet[to + 1] = Math.min(255, Math.round(255 * g / a));
                sheet[to + 2] = Math.min(255, Math.round(255 * b / a));
            }
            const coverage = a / (samples * samples * 255);
            const focused = coverage + .72 * coverage * (1 - coverage) * (2 * coverage - 1);
            const alpha = color ? Math.max(0, Math.min(1, (coverage - .5) * 1.45 + .5)) :
                size <= 18 ? focused : coverage;
            sheet[to + 3] = Math.round(alpha * 255);
        }
    }
    if (color) {
        // Bleed the edge colour one texel into transparent space, otherwise
        // fractional UI scaling multiplies a dark fringe into the coin.
        for (let y = 0; y < size; y++) {
            for (let x = 0; x < size; x++) {
                const at = ((top + y) * side + left + x) * 4;
                if (sheet[at + 3]) continue;
                let best = at;
                for (const delta of [4, -4, side * 4, -side * 4]) {
                    if (sheet[at + delta + 3] > sheet[best + 3]) best = at + delta;
                }
                sheet.copyWithin(at, best, best + 3);
            }
        }
    }
}

const index = [];
names.forEach((name, n) => {
    const source = terminal[name]
        ? `<svg xmlns="http://www.w3.org/2000/svg" viewBox="0 0 24 24" fill="none" stroke="currentColor" stroke-linecap="round" stroke-linejoin="round" stroke-width="${["split","expert","search","crosshair","check"].includes(name) ? 2 : 1.7}">${terminal[name]}</svg>`
        : readFileSync(join(HERE, coins.includes(name) ? "money" : "svg", `${name}.svg`), "utf8");
    const svg = source.replaceAll("currentColor", "#ffffff");
    const color = coins.includes(name);
    for (const slot of color ? price : sizes) raster(svg, n, slot, color);
    if (!atlasOnly) {
        const image = new Resvg(svg, {fitTo: {mode: "width", value: CELL - 2 * PAD}}).render();
        writeFileSync(join(PNG, `icon-${name}.png`), image.asPng());
    }
    index.push(`    ["${name}"] = ${n},`);
});
writeFileSync(join(MEDIA, "Codex-icons.tga"), tga(side, side, sheet));
writeFileSync(
    join(ROOT, "ForeverFlip", "UI", "UIIcons.lua"),
    [
        "-- Written by tools/icons/render.mjs: the cell of each line icon in Media/Codex-icons.tga, counted",
        `-- from 0, left to right and top to bottom, ${GRID} cells of ${CELL} px a row.`,
        "ForeverFlip.UI.ICONS = {",
        ...index,
        "}",
        "",
        // Keep all crop coordinates derived from the same layout as the pixels.
        "-- Pick the nearest prefiltered mask for the physical width of a control.",
        "local masks = {",
        ...sizes.filter(([size]) => size !== small.size).map(([size,x,y]) => '    ['+size+'] = { '+x+', '+y+' },'),
        "}",
        "local coins = {",
        ...price.map(slot => {
            const [size] = slot;
            const [x,y] = rect(names.indexOf(coins[0]), slot);
            return `    { ${size}, ${x}, ${y}, ${slot[2] === undefined ? small.stride : CELL} },`;
        }),
        "}",
        "",
        "function ForeverFlip.UI.iconPixels(n, width)",
        "    local x, y = n % 8 * 64, math.floor(n / 8) * 64",
        "    if n >= " + names.indexOf(coins[0]) + " and n <= " + names.indexOf(coins.at(-1)) + " then",
        "        local slot = coins[#coins]",
        "        -- The next cell up: a coin drawn a little smaller than its cell stays sharp, one stretched",
        "        -- to a fraction of a pixel more than its cell blurred in the tables at 80% and 117% scale.",
        "        local pixels = math.ceil(width - 0.05)",
        "        for _, candidate in ipairs(coins) do",
        "            if candidate[1] >= pixels then",
        "                slot = candidate",
        "                break",
        "            end",
        "        end",
        "        local size = slot[1]",
        "        return slot[2] + (n - " + names.indexOf(coins[0]) + ") * slot[4], slot[3], size",
        "    end",
        "    local size = width > 25 and 36 or math.max(12, math.min(22, math.floor(width / 2 + 0.5) * 2))",
        "    if size == 18 then",
        `        return ${small.x} + n % ${small.columns} * ${small.stride}, ${small.y} + math.floor(n / ${small.columns}) * ${small.stride}, ${small.size}`,
        "    end",
        "    local slot = masks[size]",
        "    return x + slot[1], y + slot[2], size",
        "end",
        "",
        "-- The cell of each mark in Media/Codex-marks.tga, eight cells a row, and its sizes in a cell.",
        "ForeverFlip.UI.MARKS = {",
        ...markNames.map((name, i) => `    ["${name}"] = ${i},`),
        "}",
        "local markSizes = {",
        ...markSizes.map(([size, x, y]) => `    { ${size}, ${x}, ${y} },`),
        "}",
        "",
        "function ForeverFlip.UI.markPixels(n, width)",
        "    local slot = markSizes[#markSizes]",
        "    for _, candidate in ipairs(markSizes) do",
        "        if candidate[1] >= width - 1 then",
        "            slot = candidate",
        "            break",
        "        end",
        "    end",
        "    return n % 8 * 64 + slot[2], math.floor(n / 8) * 64 + slot[3], slot[1]",
        "end",
        "",
        "-- The wordmark on the same sheet: width, x and y of each size.",
        "ForeverFlip.UI.WORDMARKS = {",
        ...wordmarks.map(([width, x, y]) => `    { ${width}, ${x}, ${y} },`),
        "}",
        "",
    ].join("\n"),
);
console.log(`wrote ${names.length} icons`);
