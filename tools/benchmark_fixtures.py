"""Run equal-data benchmarks against the Lua 5.1 auction house mock.

Run python tools/benchmark_fixtures.py --output PATH outside the checkout.
The timing covers the workload and its result checks in a fresh client. It excludes
fixture setup and five seconds of simulated idle time. Heap peaks are sampled at
slice boundaries. Frames are simulated updates or synchronous work slices.
"""

import argparse
import json
import math
import sys
import time
from pathlib import Path


SOURCE = Path(__file__).with_suffix(".lua")
COUNTS = SOURCE.parents[1] / "tests" / "benchmark_counts.json"
sys.path.insert(0, str(SOURCE.parents[1] / "tests"))

from test_addon import runtime


FIXTURE_SIZES = {
    "histories": 41_306,
    "deals": 2_500,
    "scan_ids": 5_000,
    "quick_rows": 500,
    "visible_check_all_rows": 500,
    "houses": 2,
    "sync_versions": 2,
    "craft_levels": 3,
}
SCENARIOS = ("histories", "deals", "scan", "quick", "check_all", "sync", "crafting")


def scaled_sizes(scale):
    if not math.isfinite(scale) or not 0 < scale <= 1:
        raise ValueError("scale must be greater than zero and at most one")
    sizes = dict(FIXTURE_SIZES)
    for key in ("histories", "deals", "scan_ids", "quick_rows", "visible_check_all_rows"):
        sizes[key] = max(2, round(sizes[key] * scale))
    return sizes


def _run_scenario(name, sizes):
    lua = runtime(open_ah=name in ("deals", "scan", "quick", "check_all"))
    prepare = lua.execute(SOURCE.read_text(encoding="utf-8"))
    before, run, idle, metrics = prepare(name, lua.table_from(sizes))
    expected = dict(before)
    start, cpu = time.perf_counter_ns(), time.process_time_ns()
    actual = dict(run())
    cpu_ms = (time.process_time_ns() - cpu) / 1e6
    elapsed_ms = (time.perf_counter_ns() - start) / 1e6
    if not expected or actual != expected:
        raise AssertionError(f"{name} expected {expected}, got {actual}")
    idle()
    readings = dict(metrics)
    if not readings["logical_frames"] or not readings["semantic_assertions"]:
        raise AssertionError(f"{name} did not measure any slices or check any results")
    return {
        "name": name,
        "wall_ms": round(elapsed_ms, 3),
        "cpu_ms": round(cpu_ms, 3),
        "semantic_before": expected,
        "semantic_after": actual,
        "semantic_equal": actual == expected,
        **readings,
    }


# Counts the interpreter's steps by the hundred, in the workload's coroutines too, with the garbage
# collector stopped, so the memory is everything the workload asked for.
COUNTER = """
    local steps = 0
    local function tick() steps = steps + 1 end
    local create = coroutine.create
    coroutine.create = function(fn)
        local co = create(fn)
        debug.sethook(co, tick, "", 100)
        return co
    end
    collectgarbage("collect")
    collectgarbage("stop")
    local kb = collectgarbage("count")
    debug.sethook(tick, "", 100)
    return function()
        debug.sethook()
        return steps, collectgarbage("count") - kb
    end
"""


def count_work(scale=.05, selected=None):
    """Steps (hundreds of Lua instructions) and kilobytes each workload takes: the same on every run
    and computer, unlike its time."""
    sizes, counts = scaled_sizes(scale), {}
    for name in selected or SCENARIOS:
        lua = runtime(open_ah=name in ("deals", "scan", "quick", "check_all"))
        prepare = lua.execute(SOURCE.read_text(encoding="utf-8"))
        run = prepare(name, lua.table_from(sizes))[1]
        read = lua.execute(COUNTER)
        run()
        steps, kb = read()
        counts[name] = {"steps": steps, "kb": round(kb)}
    return counts


def run_benchmark(scale=1.0, selected=None):
    sizes = scaled_sizes(scale)
    scenarios = selected or SCENARIOS
    for name in scenarios:
        if name not in SCENARIOS:
            raise ValueError(f"unknown scenario {name}")
    return {
        "schema": 1,
        "fixture_sizes": sizes,
        "scale": scale,
        "lua_runtime": "Lupa Lua 5.1 WoW mock",
        "idle_seconds": 5,
        "timing": "Process CPU can round to zero for a short run. Wall time excludes setup and idle updates.",
        "live_checkpoint_required": True,
        "results": [_run_scenario(name, sizes) for name in scenarios],
    }


def main(argv=None):
    parser = argparse.ArgumentParser(description=__doc__)
    parser.add_argument("--scale", type=float, default=1.0, help="use a fraction of the full workload")
    parser.add_argument("--scenario", action="append", choices=SCENARIOS)
    parser.add_argument("--output", type=Path, help="write the JSON report to this file")
    parser.add_argument("--counts", action="store_true",
                        help="write tests/benchmark_counts.json, after a change that is meant to cost more")
    args = parser.parse_args(argv)
    try:
        if args.counts:
            COUNTS.write_text(json.dumps(count_work(), indent=1) + "\n", encoding="utf-8", newline="\n")
            return
        report = run_benchmark(args.scale, args.scenario)
        encoded = json.dumps(report, indent=2, sort_keys=True)
        if args.output:
            args.output.parent.mkdir(parents=True, exist_ok=True)
            args.output.write_text(encoded + "\n", encoding="utf-8")
        print(encoded)
    except (ValueError, OSError) as exc:
        parser.error(str(exc))


if __name__ == "__main__":
    main()
