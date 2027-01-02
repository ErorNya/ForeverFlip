"""Which game calls, events and widget methods the two clients have, for the tests.

    python tools/client_api.py --forever <Blizzard UI source> --retail <Blizzard UI source>

Each folder is a copy of https://github.com/Gethe/wow-ui-source (branches `forever` and `live`) with
Interface/ and version.txt inside. The result is written to tests/client_api.json and
tests/widget_methods.lua. Run it after a client update and when a test asks for a name the files do
not have: it keeps only names the addon or the mock mentions, so a new call needs a new run.
"""

import argparse
import json
import pathlib
import re

ROOT = pathlib.Path(__file__).resolve().parent.parent
NAMES = ROOT / "tests" / "client_api.json"
WIDGETS = ROOT / "tests" / "widget_methods.lua"
DOCS = "Interface/AddOns/Blizzard_APIDocumentationGenerated"

# The documentation files a widget's methods are spread over.
OBJECT = ["SimpleFrameScriptObject", "SimpleObject"]
REGION = OBJECT + ["SimpleScriptRegion", "SimpleScriptRegionResizing", "SimpleAnimatableObject"]
DRAWN = REGION + ["SimpleRegion"]
FRAME = REGION + ["SimpleFrame"]
KINDS = {
    "Frame": FRAME,
    "Button": FRAME + ["SimpleButton"],
    "CheckButton": FRAME + ["SimpleButton", "SimpleCheckbox"],
    "EditBox": FRAME + ["SimpleEditBox", "SimpleFont"],
    "ScrollFrame": FRAME + ["SimpleScrollFrame"],
    "Slider": FRAME + ["SimpleSlider"],
    "StatusBar": FRAME + ["SimpleStatusBar"],
    "GameTooltip": FRAME + ["FrameAPITooltip"],
    "FontString": DRAWN + ["SimpleFontString", "SimpleFont"],
    "Texture": DRAWN + ["SimpleTextureBase", "SimpleTexture"],
    "Line": DRAWN + ["SimpleTextureBase", "SimpleLine"],
    "AnimationGroup": OBJECT + ["SimpleAnimGroup"],
    "Animation": OBJECT + ["SimpleAnim", "SimpleAnimAlpha", "SimpleAnimScale", "SimpleAnimRotation"],
}
# Most tooltip methods come from Blizzard's Lua or are not documented: these are the ones its own
# interface calls.
TOOLTIP = re.compile(r"\b(?:Game|Item|Shopping)?[Tt]ooltip:([A-Z]\w+)\(")
TOOLTIP_DATA = "Interface/AddOns/Blizzard_SharedXMLGame/Tooltip/TooltipDataHandler.lua"


def sources() -> str:
    files = sorted((ROOT / "ForeverFlip").rglob("*.lua"))
    return "\n".join(p.read_text(encoding="utf-8") for p in files)


def used(text: str) -> dict:
    """What the addon's Lua names: C_ functions, events and widget methods."""
    calls = set(re.findall(r"\b(C_\w+\.[A-Z]\w+)", text))
    # documented(C_Item, "GetItemInfo", ...) and has(C_Item, "A", "B")
    for space, rest in re.findall(r'\b(?:documented|has)\((C_\w+),\s*((?:"\w+"(?:,\s*)?)+)', text):
        calls.update(f"{space}.{name}" for name in re.findall(r'"(\w+)"', rest))
    # Modules/AH.lua keeps the auction house in a local.
    calls.update(f"C_AuctionHouse.{name}" for name in re.findall(r"\bAH\.([A-Z]\w+)", text))
    return {
        "calls": calls,
        "events": set(re.findall(r'"([A-Z][A-Z0-9]*(?:_[A-Z0-9]+)+)"', text)),
        "methods": set(re.findall(r":([A-Z]\w+)\(", text)),
    }


def documented(folder: pathlib.Path) -> dict:
    calls, events, methods = set(), set(), {}
    for path in (folder / DOCS).glob("*.lua"):
        text = path.read_text(encoding="utf-8")
        space = re.search(r'^\tNamespace = "(\w+)"', text, re.M)
        names = re.findall(r'^\t\t\tName = "(\w+)",\n\t\t\tType = "Function"', text, re.M)
        if space:
            calls.update(f"{space[1]}.{name}" for name in names)
        events.update(re.findall(r'^\t\t\tLiteralName = "(\w+)"', text, re.M))
        methods[path.name.replace("APIDocumentation.lua", "").replace("Documentation.lua", "")] = names
    return {"calls": calls, "events": events, "methods": methods}


def mocked() -> set:
    text = "\n".join(p.read_text(encoding="utf-8") for p in (ROOT / "tests").glob("*.lua"))
    found = set()
    for space, body in re.findall(r"^(C_\w+) = \{\n(.*?)^\}", text, re.M | re.S):
        found.update(f"{space}.{name}" for name in re.findall(r"^    (\w+) =", body, re.M))
    return found


def main() -> None:
    parser = argparse.ArgumentParser(description=__doc__, formatter_class=argparse.RawDescriptionHelpFormatter)
    parser.add_argument("--forever", type=pathlib.Path, required=True)
    parser.add_argument("--retail", type=pathlib.Path, required=True)
    args = parser.parse_args()
    wanted = used(sources())
    wanted["calls"] |= mocked()
    result, kinds = {}, {kind: set() for kind in KINDS}
    for client in ("forever", "retail"):
        folder = getattr(args, client)
        has = documented(folder)
        result[client] = {
            "build": (folder / "version.txt").read_text(encoding="utf-8").strip(),
            "calls": sorted(wanted["calls"] & has["calls"]),
            "events": sorted(wanted["events"] & has["events"]),
        }
        for kind, parts in KINDS.items():
            for part in parts:
                if part not in has["methods"]:
                    raise SystemExit(f"client_api.py: {client} has no {part} documentation")
                kinds[kind].update(has["methods"][part])
        for path in (folder / "Interface").rglob("*.lua"):
            kinds["GameTooltip"].update(TOOLTIP.findall(path.read_text(encoding="utf-8", errors="replace")))
        kinds["GameTooltip"].update(re.findall(r"^\t\t(Set\w+) = \"Get", (folder / TOOLTIP_DATA).read_text(encoding="utf-8"), re.M))
    NAMES.write_text(json.dumps(result, indent=1) + "\n", encoding="utf-8", newline="\n")
    lines = ["-- Written by tools/client_api.py: the methods each widget type has in WoW Forever or Retail.",
             "widgetMethods = {}"]
    for kind, names in kinds.items():
        lines.append(f'widgetMethods["{kind}"] = " {" ".join(sorted(names))} "')
    WIDGETS.write_text("\n".join(lines) + "\n", encoding="utf-8", newline="\n")
    for client in result:
        print(client, result[client]["build"], len(result[client]["calls"]), "calls",
              len(result[client]["events"]), "events")


if __name__ == "__main__":
    main()
