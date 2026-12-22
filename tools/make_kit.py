"""Draws the shapes every Forever Flip surface is cut from. The game cannot cut a corner off a flat
colour, so each block (window, panel, button, field, menu entry, tooltip) is one of these, white, sliced
by the client (SetTextureSliceMargins) and tinted with SetVertexColor. The corners are the site's
Terminal cut: the top left and bottom right corners cut off at 45 degrees, the other two square.

    Codex-round.tga       a filled square with cut corners (cards, buttons)
    Codex-ring.tga        its 1 px outline
    Codex-clip-ring.tga   the outline without a stroke along the cuts
    Codex-frame.tga       the same square for windows, with 15 px cut corners
    Codex-frame-ring.tga  its 1 px outline
    Codex-square.tga      a square without cuts (chips, fields, tick boxes), and Codex-square-ring.tga
    Codex-keycap.tga      a square with small round corners (keys, pagers), and Codex-keycap-ring.tga
    Codex-glow.tga        a soft horizontal line with a bright core
    Codex-fade.tga        a horizontal fade
    Codex-stroke.tga      the line of a chart

The layers of a window and its controls:

    Codex-window-light.tga  the accent's glow from the window's top left corner (sliced 20 px)
    Codex-hatch.tga         the fine 135 degree hatch, tiled
    Codex-shadow.tga        the window's drop shadow, 0 20px 60px (sliced 48 px)
    Codex-btn.tga           a button's fill, #252525 to #1e1e1e top to bottom (sliced 8 px)
    Codex-switch.tga        a switch: its track, the track's edge and the knob
    Codex-halo.tga          the light in the corner of the overview's figures
    Codex-column.tga        the round top of a chart's column
    Codex-tooltip-rule.tga  the item tooltip's rules: a thin pale-gold line fading out at both ends

    python tools/make_kit.py      writes them to ForeverFlip/Media (32-bit RLE TGA, alpha, origin top left)

The icons, the marks, the wordmark and Logo.tga come from node tools/icons/render.mjs.
"""

import pathlib
import sys

import numpy as np

from PIL import Image, ImageDraw, ImageFilter

sys.path.insert(0, str(pathlib.Path(__file__).resolve().parent))
import tga as tga_file  # noqa: E402

ROOT = pathlib.Path(__file__).resolve().parent.parent
MEDIA = ROOT / "ForeverFlip" / "Media"
S = 8  # drawn this many times larger, then shrunk, for smooth edges
SIDE, CUT = 32, 6.15  # cards, buttons and fields: sliced 8 px in UITheme.lua
FRAME, FRAME_CUT = 64, 15  # windows: sliced 20 px


def tga(img, path):
    tga_file.save(img, path)


def white(mask):
    return Image.merge("RGBA", (*Image.new("RGB", mask.size, (255, 255, 255)).split(), mask))


def cut(side, corner, inset=0.0):
    """The cut square's outline as points, `inset` pixels in, scaled up S times."""
    a, b, c = inset * S, (side - inset) * S - 1, corner * S
    return [(a + c, a), (b, a), (b, b - c), (b - c, b), (a, b), (a, a + c)]


def shape(side, corner, width=None):
    big = Image.new("L", (side * S, side * S), 0)
    d = ImageDraw.Draw(big)
    points = cut(side, corner, 0 if width is None else width / 2)
    if width is None:
        d.polygon(points, fill=255)
    else:
        d.line(points + points[:1], fill=255, width=int(width * S), joint="curve")
    return big.resize((side, side), Image.LANCZOS)


def clip_ring(side=SIDE, corner=CUT):
    """Clip the four straight CSS borders after painting the card or button.

    A polygon clip cuts through the rectangular border without adding an
    extra diagonal stroke at the two open ends.
    """
    border = Image.new("L", (side, side), 0)
    ImageDraw.Draw(border).rectangle((0, 0, side - 1, side - 1), outline=255)
    return Image.composite(shape(side, corner), Image.new("L", border.size), border)


def glow():
    w, h = 64, 16
    big = Image.new("L", (w, h * S), 0)
    d = ImageDraw.Draw(big)
    d.rectangle([0, h * S // 2 - 3 * S, w, h * S // 2 + 3 * S], fill=110)
    halo = big.filter(ImageFilter.GaussianBlur(2.5 * S))
    ImageDraw.Draw(halo).rectangle([0, h * S // 2 - S // 2, w, h * S // 2 + S // 2], fill=255)
    return halo.resize((w, h), Image.LANCZOS)


def rgba(hexcode, alpha=1.0):
    h = hexcode.lstrip("#")
    return (int(h[0:2], 16), int(h[2:4], 16), int(h[4:6], 16), int(round(alpha * 255)))


def chart_stroke():
    """Two units of ink including the antialiased edge of the chart polyline."""
    alpha = np.array([0, 0, 175, 255, 255, 175, 0, 0], dtype="uint8")
    return white(Image.fromarray(np.repeat(alpha[:, None], 8, axis=1)))


def switch():
    """A switch's track, the track's edge and its knob, each white: 78 x 44, 78 x 44 and 28 x 28."""
    big = Image.new("L", (256 * S, 64 * S), 0)
    draw = ImageDraw.Draw(big)
    for x, width in ((2, None), (84, 2)):
        box = [x * S, 2 * S, (x + 78) * S - 1, 46 * S - 1]
        if width is None:
            draw.rounded_rectangle(box, 22 * S, fill=255)
        else:
            draw.rounded_rectangle(box, 22 * S, outline=255, width=width * S)
    draw.ellipse([166 * S, 2 * S, 194 * S - 1, 30 * S - 1], fill=255)
    return white(big.resize((256, 64), Image.LANCZOS))


def window_light():
    """The accent's glow over a window, white to be tinted: radial-gradient(ellipse at 2% 2%, X, transparent 40%).

    A CSS ellipse without a size reaches the farthest corner, so its radii are the farthest sides
    times the root of two. The picture is sliced 20 px, which keeps the cut corners at every size.
    """
    w, h = 512, 256
    width, height = 1180, 748

    def project(source, extent):
        return np.interp(np.arange(source) + .5, [0, 20, source - 20, source], [0, 20, extent - 20, extent])

    x, y = project(w, width)[None, :] / width, project(h, height)[:, None] / height
    r = np.hypot((x - .02) / .98, (y - .02) / .98) / 2 ** .5
    glow = Image.fromarray(np.rint(255 * np.clip(1 - r / .4, 0, 1)).astype("uint8"))
    mask, m = shape(FRAME, FRAME_CUT), 20
    full = Image.new("L", (w, h), 255)
    full.paste(mask.crop((0, 0, m, m)), (0, 0))
    full.paste(mask.crop((FRAME - m, FRAME - m, FRAME, FRAME)), (w - m, h - m))
    return white(Image.composite(glow, Image.new("L", (w, h), 0), full))


def square(edge=False):
    """The fill and the outline of a chip, a field and a tick box, which have no cut corner."""
    mask = Image.new("L", (SIDE, SIDE), 0)
    ImageDraw.Draw(mask).rectangle((0, 0, SIDE - 1, SIDE - 1), fill=None if edge else 255, outline=255)
    return white(mask)


def keycap(edge=False):
    """The small rounded rectangle used by shortcuts, chart tabs and pagers."""
    mask = Image.new("L", (SIDE * S, SIDE * S))
    ImageDraw.Draw(mask).rounded_rectangle(
        (0, 0, SIDE * S - 1, SIDE * S - 1), radius=4 * S,
        fill=None if edge else 255, outline=255, width=S,
    )
    return white(mask.resize((SIDE, SIDE), Image.LANCZOS))


def hatch():
    """22 cycles in 256 units gives the scaled 135-degree, 10 CSS pixel repeat."""
    y, x = np.indices((256*S, 256*S))
    # Start on the inner edge of the frame. The first UI unit projects
    # slightly further in than the reference's one-pixel CSS border.
    lines = (x + y + 1 + .36*S)*22 % (256*S) < (256*S)/10
    return white(Image.fromarray(lines.astype("uint8")*255).resize((256,256), Image.LANCZOS))


def details():
    tga(square(), MEDIA / "Codex-square.tga")
    tga(square(True), MEDIA / "Codex-square-ring.tga")
    tga(white(Image.linear_gradient("L").rotate(-90).resize((128, 2))), MEDIA / "Codex-fade.tga")
    tga(keycap(), MEDIA / "Codex-keycap.tga")
    tga(keycap(True), MEDIA / "Codex-keycap-ring.tga")
    tga(hatch(), MEDIA / "Codex-hatch.tga")


def shadow():
    side, pad = 128, 48
    big = Image.new("L", (side, side), 0)
    ImageDraw.Draw(big).rectangle([pad, pad, side - pad - 1, side - pad - 1], fill=255)
    return Image.merge("RGBA", (*Image.new("RGB", (side, side), (0, 0, 0)).split(), big.filter(ImageFilter.GaussianBlur(20))))


def fill(top, bottom):

    a, b = np.array(rgba(top)[:3], "float64"), np.array(rgba(bottom)[:3], "float64")
    t = ((np.arange(SIDE) + 0.5) / SIDE)[:, None, None]
    rgb = np.broadcast_to(a + (b - a) * t, (SIDE, SIDE, 3)).round().astype("uint8")
    img = Image.fromarray(np.ascontiguousarray(rgb)).convert("RGBA")
    img.putalpha(shape(SIDE, CUT))
    return img


def halo():
    """The light in a summary tile's corner: it fades evenly from the middle to the edge."""
    side = 64
    axis = (np.arange(side) + 0.5) / side * 2 - 1
    away = np.sqrt(axis[None, :] ** 2 + axis[:, None] ** 2)
    return white(Image.fromarray((np.clip(1 - away, 0, 1) * 255).round().astype("uint8")))


def column():
    """The top of a chart's column: 56 units wide with corners of 3.5 units, 7 units high."""
    width, height, radius = 128, 16, 8
    big = Image.new("L", (width * S, height * S * 2), 0)
    ImageDraw.Draw(big).rounded_rectangle([0, 0, width * S - 1, height * S * 2 - 1], radius * S, fill=255)
    return white(big.crop((0, 0, width * S, height * S)).resize((width, height), Image.LANCZOS))


def tooltip_rule():
    # The tooltip's rule of the 10 December build: a 1 px pale-gold line on a 64x2 strip, fading in
    # over the first and last eighth, at 65% (Codex-tooltip-rule.tga).
    img = Image.new("RGBA", (64, 2), (0, 0, 0, 0))
    for x in range(64):
        edge = min(x, 63 - x)
        a = 0 if edge == 0 else round(165 * min(1.0, edge / 8) ** 0.6)
        img.putpixel((x, 0), (217, 201, 145, a))
    return img


def main():
    tga(white(shape(SIDE, CUT)), MEDIA / "Codex-round.tga")
    tga(white(clip_ring()), MEDIA / "Codex-clip-ring.tga")
    tga(white(shape(SIDE, CUT, width=1)), MEDIA / "Codex-ring.tga")
    tga(white(shape(FRAME, FRAME_CUT)), MEDIA / "Codex-frame.tga")
    tga(white(clip_ring(FRAME, FRAME_CUT)), MEDIA / "Codex-frame-ring.tga")
    tga(white(glow()), MEDIA / "Codex-glow.tga")
    tga(chart_stroke(), MEDIA / "Codex-stroke.tga")
    tga(switch(), MEDIA / "Codex-switch.tga")
    tga(window_light(), MEDIA / "Codex-window-light.tga")
    details()
    tga(shadow(), MEDIA / "Codex-shadow.tga")
    tga(fill("#252525", "#1e1e1e"), MEDIA / "Codex-btn.tga")
    tga(halo(), MEDIA / "Codex-halo.tga")
    tga(column(), MEDIA / "Codex-column.tga")
    tga(tooltip_rule(), MEDIA / "Codex-tooltip-rule.tga")
    print("wrote the kit and the window layers to", MEDIA)


if __name__ == "__main__":
    main()
