"""Record live observations in a JSON worksheet outside the checkout.

    python tools/live_checkpoints.py new RUN.json
    python tools/live_checkpoints.py report RUN.json
    python tools/live_checkpoints.py compare BEFORE.json AFTER.json

Fill in the worksheet by hand. Use the same elapsed clock from login through reload.
Use stable labels for the character, saved data, price packs, other addons with versions
and each scan's input set. Put the Forever Flip revision in version. Leave unavailable
values null. For an addon known to be unloaded, enter "unloaded" instead of a number.
"""

import argparse
import json
import math
from pathlib import Path


STEPS = ("login", "sync", "open", "full", "quick", "check_all", "close", "idle_5m", "idle_31m", "reload")
SCANS = ("full", "quick", "check_all")
CONTEXT = ("client", "build", "language", "layout", "scale", "character", "house",
           "other_addons", "saved_data", "price_packs", "process_counter")
ADDONS = ("ForeverFlip", "ForeverFlip_Official", "ForeverFlip_Shared", "GoldCapped", "GoldCappedData")
MEMORY = ("process_mib", "lua_mib", *(name + "_kib" for name in ADDONS))


def worksheet():
    rows = []
    for step in STEPS:
        row = dict.fromkeys(("elapsed_s", *MEMORY))
        if step in SCANS:
            row.update(workload=None, rows=None, complete=None, duration_s=None)
        rows.append({"step": step, **row, "notes": ""})
    return {**dict.fromkeys(("version", *CONTEXT)), "checkpoints": rows}


def number(value):
    return type(value) in (float, int) and math.isfinite(value) and value >= 0


def label(value):
    return isinstance(value, str) and bool(value.strip())


def validate(run):
    if not isinstance(run, dict):
        raise ValueError("Expected a JSON worksheet.")
    for key in ("version", *CONTEXT):
        value = run.get(key)
        if key == "scale":
            if not number(value) or value == 0:
                raise ValueError("Use a positive number for scale.")
        elif not label(value):
            raise ValueError(f"Fill in {key}.")
    rows = run.get("checkpoints")
    if not isinstance(rows, list) or len(rows) != len(STEPS):
        raise ValueError("Keep one row for each of the ten checkpoints.")
    last = 0
    for step, row in zip(STEPS, rows):
        if not isinstance(row, dict) or row.get("step") != step:
            raise ValueError(f"Expected {step} in checkpoint order.")
        elapsed = row.get("elapsed_s")
        if not number(elapsed) or elapsed < last:
            raise ValueError(f"{step} needs elapsed_s from login, at least {last}.")
        last = elapsed
        if step == "close":
            closed = elapsed
        if step in ("idle_5m", "idle_31m") and elapsed - closed < (300 if step == "idle_5m" else 1860):
            raise ValueError(f"{step} was measured too soon after close.")
        for key in MEMORY:
            value = row.get(key)
            if value is not None and not number(value) and not (key.endswith("_kib") and value == "unloaded"):
                raise ValueError(f"Invalid {step} reading for {key}.")
        if step in SCANS:
            if type(row.get("rows")) is not int or row["rows"] < 0 or not label(row.get("workload")):
                raise ValueError(f"Record {step} workload and integer row count.")
            if type(row.get("complete")) is not bool:
                raise ValueError(f"Set {step} complete to true or false.")
            if row.get("duration_s") is not None and not number(row["duration_s"]):
                raise ValueError(f"Invalid {step} duration_s.")
    return rows


def report(run, after=None):
    rows = validate(run)
    comparison = after is not None
    other = validate(after) if comparison else rows
    title = f"{run['client']} {run['build']} / {run['layout']} / {run['version']}"
    if comparison:
        for key in CONTEXT:
            if run[key] != after[key]:
                raise ValueError(f"Cannot compare runs with different {key}.")
        title += f" -> {after['version']} (after minus before)"
    lines = [title, "NA means unavailable. Unloaded addons have no reading.",
             "\t".join(("step", "elapsed_s", "workload", "rows", "duration_s", *MEMORY, "notes"))]
    for a, b in zip(rows, other):
        step = a["step"]
        if comparison and step in SCANS:
            if not (a["complete"] and b["complete"]) or any(a[k] != b[k] for k in ("workload", "rows")):
                raise ValueError(f"{step} needs complete scans with matching workload and row count.")

        def display(key):
            old, new = a.get(key), b.get(key)
            if old is None or new is None:
                return "NA"
            if "unloaded" in (old, new):
                if old != new:
                    raise ValueError(f"{step} has different loaded addons for {key}.")
                return "unloaded"
            return f"{new-old:+.2f}" if comparison else str(old)

        count = str(a["rows"]) + ("" if a["complete"] else " incomplete") if step in SCANS else "-"
        duration = display("duration_s") if step in SCANS else "-"
        elapsed = str(a["elapsed_s"]) + (f" -> {b['elapsed_s']}" if comparison else "")
        notes = " / ".join(str(r["notes"]) for r in ((a, b) if comparison else (a,)) if r.get("notes"))
        lines.append("\t".join((step, elapsed, a.get("workload", "-"), count, duration, *map(display, MEMORY), notes)))
    return "\n".join(lines)


def main(argv=None):
    parser = argparse.ArgumentParser(description=__doc__, formatter_class=argparse.RawDescriptionHelpFormatter)
    parser.add_argument("action", choices=("new", "report", "compare"))
    parser.add_argument("path", type=Path)
    parser.add_argument("after", type=Path, nargs="?")
    args = parser.parse_args(argv)
    if (args.action == "compare") != bool(args.after):
        parser.error("Use two files for compare and one file for new or report.")
    try:
        if args.action == "new":
            with args.path.open("x", encoding="utf-8") as out:
                json.dump(worksheet(), out, indent=2)
                out.write("\n")
        else:
            runs = [json.loads(p.read_text(encoding="utf-8-sig")) for p in (args.path, args.after) if p]
            if any(not isinstance(run, dict) for run in runs):
                raise ValueError("Expected a JSON worksheet in each file.")
            print(report(*runs))
    except (ValueError, OSError, OverflowError) as error:
        parser.error(str(error))


if __name__ == "__main__":
    main()
