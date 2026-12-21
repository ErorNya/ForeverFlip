"""Check the Gold Capped lists against local sources. Line bounds do not verify claims."""

import argparse
from collections import Counter
from pathlib import Path
import re


WORKSPACE = Path(__file__).resolve().parents[2]
WORKLIST = "goldcapped-to-foreverflip-complete-optimization-worklist.txt"
RISK = "goldcapped-worklist-risk-classification.txt"
EXPECTED = {f"{group}{i:02}" for group, n in zip("ABCDEF", (28, 15, 27, 20, 15, 12)) for i in range(1, n + 1)}
REFERENCE = re.compile(
    r"(?P<gc>GC |Gold Capped |GC/GoldCapped/)?"
    r"(?P<name>(?:[A-Za-z]:)?[\w./-]+\.(?:lua|py|md|txt|xml|toc|json)\b|Classic/\*|"
    r"(?:addon/ForeverFlip|GC/GoldCapped)\b(?!/))"
    r"(?:(?::\s*| lines? )(?P<lines>\d+(?:-\d*)?(?: [A-Z]\.\w+)?"
    r"(?:,\s*\d+(?:-\d*)?(?: [A-Z]\.\w+)?)*))?"
)


def references(text):
    """Unqualified names belong to Forever Flip unless continuing a GC file list."""
    text = re.sub(r"[A-Za-z]:/Users/[^/]+/Desktop/GC/GoldCapped", "GC/GoldCapped", text.replace("\\", "/"))
    previous, external = 0, False
    for match in REFERENCE.finditer(text):
        separator = text[previous:match.start()].strip()
        external = match["name"] == "GC/GoldCapped" or bool(match["gc"]) or (external and separator in {",", "and"})
        previous = match.end()
        spans = re.findall(r"(\d+)(?:-(\d*))?", match["lines"] or "")
        line = text.count("\n", 0, match.start()) + 1
        yield line, external, match["name"], [(int(a), int(b or a)) for a, b in spans]


def check(root, gc, verbose=False):
    counts = Counter()
    sizes = {}
    for filename in (WORKLIST, RISK):
        path = root / "docs/audits" / filename
        if not path.is_file():
            print(f"ERROR missing {path}")
            counts["errors"] += 1
            continue
        text = path.read_text(encoding="utf-8-sig")
        if filename == WORKLIST:
            ids = Counter(re.findall(r"^([A-Z]\d+)\s*\|", text, re.M))
            for item in sorted(EXPECTED | ids.keys()):
                if ids[item] != 1 or item not in EXPECTED:
                    print(f"ERROR {item} occurs {ids[item]} times, expected {int(item in EXPECTED)}")
                    counts["errors"] += 1
            counts["distinct IDs"] = len(ids)
        notes = text.splitlines()
        for line, external, name, spans in references(text):
            source = gc if external else root / "addon/ForeverFlip"
            target = source / name
            choices = []
            if name == "GC/GoldCapped":
                target = gc
            elif not external and name.startswith(("addon/", "docs/", "site/", "sync/", "studio/")):
                target = root / name
            elif not external and name.startswith("tests/"):
                target = root / "addon" / name
            elif name == "Classic/*":
                target = source / "Classic"
            elif "/" not in name:
                choices = list(source.rglob(name))
                if len(choices) == 1:
                    target = choices[0]
            where = f"{filename}:{line} {'GC ' if external else ''}{name}"
            if not target.resolve().is_relative_to((gc if external else root).resolve()):
                problem = "outside source tree"
            elif external and not gc.is_dir():
                counts["external unavailable"] += 1
                continue
            elif name in {"Classic/*", "addon/ForeverFlip", "GC/GoldCapped"}:
                problem = "" if any(target.rglob("*.lua")) else "no Lua sources"
            elif len(choices) > 1:
                problem = "ambiguous name"
            elif not target.is_file():
                if "the file does not exist" in notes[line - 1] or "(historical)" in notes[line - 1]:
                    print(f"HISTORICAL missing {where}")
                    counts["historical missing"] += 1
                    continue
                problem = "missing file"
            else:
                problem = ""
                if spans and target not in sizes:
                    with target.open("rb") as stream:
                        sizes[target] = sum(1 for _ in stream)
                for start, end in spans:
                    if not 1 <= start <= end <= sizes[target]:
                        problem = f"invalid range {start}-{end} in {sizes[target]} lines"
                        break
            if problem:
                print(f"ERROR {where} {problem}")
                counts["errors"] += 1
            else:
                counts["paths"] += 1
                counts["line references"] += len(spans)
                if verbose:
                    print(f"OK {where} -> {target} {spans or ''}")
    if counts["external unavailable"]:
        print(f"UNVERIFIED Gold Capped sources unavailable at {gc}")
    print(", ".join(f"{n} {key}" for key, n in counts.items()))
    print("Checks file names and line bounds only. Historical claims require review.")
    return counts


def main(argv=None):
    parser = argparse.ArgumentParser(description=__doc__)
    parser.add_argument("--root", type=Path, default=WORKSPACE, help="Forever Flip workspace")
    parser.add_argument("--gc", type=Path, default=Path.home() / "Desktop/GC/GoldCapped")
    parser.add_argument("--verbose", action="store_true")
    args = parser.parse_args(argv)
    result = check(args.root, args.gc, args.verbose)
    return 1 if result["errors"] else 2 if result["external unavailable"] else 0


if __name__ == "__main__":
    raise SystemExit(main())
