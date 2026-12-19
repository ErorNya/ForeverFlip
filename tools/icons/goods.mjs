// Category artwork for items whose client texture is still loading.
// The paths in goods.json come from the Forever Flip sketch's GLYPH collection.
// From tools/icons, run npm ci and then node goods.mjs [output-directory].
import { Resvg } from "@resvg/resvg-js";
import { mkdirSync, readFileSync, writeFileSync } from "node:fs";
import { dirname, join } from "node:path";
import { fileURLToPath } from "node:url";
import { tga } from "./tga.mjs";

const here = dirname(fileURLToPath(import.meta.url));
const output = process.argv[2] ?? join(here, "../../ForeverFlip/Media");
const goods = JSON.parse(readFileSync(join(here, "goods.json"), "utf8"));
const size = 64;

// CSS radial-gradient(circle at 35% 30%, ...) extends to the farthest corner.
const radius = 36 * Math.hypot(0.65, 0.70);
function draw({ svg, background, tint = "#d8c8a8" }) {
    const source = `<svg xmlns="http://www.w3.org/2000/svg" width="${size}" height="${size}" viewBox="0 0 36 36">
        <defs>
            <radialGradient id="bg" gradientUnits="userSpaceOnUse" cx="12.6" cy="10.8" r="${radius}">
                <stop offset="0" stop-color="${background}"/>
                <stop offset="1" stop-color="#121218"/>
            </radialGradient>
        </defs>
        <rect width="36" height="36" fill="url(#bg)"/>
        ${svg.replaceAll("currentColor", tint)}
    </svg>`;
    return new Resvg(source).render().pixels;
}


mkdirSync(output, { recursive: true });
for (const [name, glyph] of Object.entries(goods)) {
    writeFileSync(join(output, `Codex-goods-${name}.tga`), tga(size, size, draw(glyph)));
}
