"""Lists the visible buttons, edit boxes and labels of a window page that overlap or leave the window.

    python tools/render/overlaps.py classic:shop [OUT.png] [--slack=0.12]

The same simulated client as render.py. With OUT.png the page is drawn with every button (red) and
edit box (blue) outlined, which the game's own templates (the Classic window's controls) otherwise
lack. Text is measured with the renderer's font, a little narrower than the game's Friz Quadrata, so
each label is widened by `slack` (a share of its width) before comparing.
"""

import sys

from PIL import ImageDraw

import render

KINDS = {"Button", "EditBox", "CheckButton", "FontString"}


def _shown(lua):
    return lua.eval("function(w) return not w.IsVisible or w:IsVisible() end")


def boxes(lua, root, slack):
    """(kind, label, (x0, y0, x1, y1)) of every visible control and label under `root`."""
    lay = render.Layout(lua)
    shown = _shown(lua)
    out, seen = [], set()

    def walk(w):
        k = lay.ident(w)
        if k in seen or not shown(w):
            return
        seen.add(k)
        kind = render.get(w, "kind")
        if kind in KINDS and render.lupa.lua_type(render.get(w, "points")) == "table":
            x0, y0, x1, y1 = lay.rect(w)
            y0, y1 = min(y0, y1), max(y0, y1)
            label = str(render.get(w, "text") or "")
            if kind == "FontString":
                if not label:
                    return
                width = lay.text_width(w) * (1 + slack)
                justify = render.get(w, "justifyH") or "LEFT"
                if x1 - x0 < 1:
                    x1 = x0 + width
                elif width < x1 - x0:
                    if justify == "RIGHT":
                        x0 = x1 - width
                    elif justify == "CENTER":
                        x0, x1 = (x0 + x1 - width) / 2, (x0 + x1 + width) / 2
                    else:
                        x1 = x0 + width
            if x1 > x0 and y1 > y0:
                out.append((kind, label[:28], (x0, y0, x1, y1)))
        for key in ("children", "regions"):
            kids = render.get(w, key)
            if render.lupa.lua_type(kids) == "table":
                for c in kids.values():
                    walk(c)

    walk(root)
    return out


def check(lua, slack=0.12):
    """What overlaps or leaves ForeverFlip.UI.frame, one line each."""
    root = lua.eval("ForeverFlip.UI.frame")
    fx0, fy0, fx1, fy1 = render.Layout(lua).rect(root)
    fy0, fy1 = min(fy0, fy1), max(fy0, fy1)
    items = boxes(lua, root, slack)
    found = []
    for i, (ka, la, a) in enumerate(items):
        if a[0] < fx0 - 0.5 or a[2] > fx1 + 0.5 or a[1] < fy0 - 0.5 or a[3] > fy1 + 0.5:
            found.append(f"outside the window: {ka} '{la}' {tuple(round(v) for v in a)}")
        for kb, lb, b in items[i + 1:]:
            if ka == kb == "FontString":
                continue
            ix = min(a[2], b[2]) - max(a[0], b[0])
            iy = min(a[3], b[3]) - max(a[1], b[1])
            if ix <= 1 or iy <= 1:
                continue
            # A control's own caption is no overlap: the same text, or a label that lies within it.
            if "FontString" in (ka, kb):
                label, box = (a, b) if ka == "FontString" else (b, a)
                inside = label[0] >= box[0] - 0.5 and label[2] <= box[2] + 0.5 \
                    and label[1] >= box[1] - 0.5 and label[3] <= box[3] + 0.5
                if la == lb or inside:
                    continue
            found.append(f"overlap {round(ix)}x{round(iy)}: {ka} '{la}' and {kb} '{lb}'")
    return found


def lowest(lua, frame):
    """The lowest edge of anything shown under `frame` (layout y grows downwards)."""
    lay = render.Layout(lua)
    shown = _shown(lua)
    low = float("-inf")

    def walk(w):
        nonlocal low
        for key in ("children", "regions"):
            kids = render.get(w, key)
            if render.lupa.lua_type(kids) != "table":
                continue
            for c in kids.values():
                if not shown(c):
                    continue
                if render.lupa.lua_type(render.get(c, "points")) == "table":
                    low = max(low, *lay.rect(c)[1::2])
                walk(c)

    walk(frame)
    return low


def main(what, out=None, slack=0.12):
    lua = render.load(classic=what.startswith("classic"))
    render.build(lua, what)
    found = check(lua, slack)
    for line in found:
        print(line)
    print(len(found), "problems")
    if out:
        p = render.Painter(lua, (1100, 800), 1.0)
        for c in (render.get(lua.globals().UIParent, "children") or {}).values():
            p.draw_frame(c)
        draw = ImageDraw.Draw(p.img)
        for kind, _, (x0, y0, x1, y1) in boxes(lua, lua.eval("ForeverFlip.UI.frame"), slack):
            if kind != "FontString":
                draw.rectangle((x0, y0, x1, y1), outline=(255, 80, 80) if kind == "Button" else (80, 200, 255))
        p.img.convert("RGB").save(out)
        print("wrote", out)


if __name__ == "__main__":
    args = [a for a in sys.argv[1:] if not a.startswith("--")]
    slack = next((float(a.split("=", 1)[1]) for a in sys.argv[1:] if a.startswith("--slack=")), 0.12)
    main(args[0], args[1] if len(args) > 1 else None, slack)
