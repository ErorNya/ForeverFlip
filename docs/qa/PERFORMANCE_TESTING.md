# Performance testing

Compare runs that return the same prices, quantities, sort order and scan coverage. A faster
Check All that leaves more rows provisional needs a separate result. Keep the fixture size, build,
client, layout, enabled addons and whether the recorder was on with each measurement.

## Repeat the offline baseline

Run in Bash from ACX with the existing Fedora toolchain. Pick a fresh output folder in the
external cache for each revision. The benchmark uses fresh Lua 5.1 clients and synthetic data.

```bash
source setup/linux/environment.sh
./acx test test_benchmark_fixtures
./acx test test_simulation
out=$(mktemp -d tmp/qa-perf.XXXXXXXX)
for scale in 0.05 0.5 1; do
    for run in 1 2 3; do
        "$FF_PYTHON" -B addon/tools/benchmark_fixtures.py --scale "$scale" \
            --output "$out/bench-$scale-$run.json" > /dev/null || break 2
    done
done
echo "$out"
```

Check all nine reports. The [runner](../../tools/benchmark_fixtures.py) times the workload and
its result checks, excluding setup and five seconds of simulated idle updates. It samples the Lua
heap between slices. The sampled maximum can miss allocations inside a slice or a rise during idle.
The forced collections after idle belong only to the offline fixture.

### Measurements on 28 December 2026

ACX working tree based on `292b2a0` with local edits, before adding the QA files.
Fedora x86-64, Ryzen 5 9600X, Python 3.12.13, Lupa 2.8, Lua 5.1. All 63 scenario runs matched
their expected output. Times are medians of three runs in milliseconds. Heap columns show the
median change from just after setup to the sampled workload peak and to the final collected heap.

| Workload at full size | CPU 5% | CPU 50% | CPU 100% | Wall 100% | Peak change KiB | Final change KiB |
|---|---:|---:|---:|---:|---:|---:|
| Repack and read 41,306 histories, two houses | 57.09 | 530.33 | 1,070.34 | 1,076.93 | +69,118 | −39,380 |
| Sort and verify 2,500 deals twice | 0.40 | 3.59 | 4.80 | 4.82 | +231 | +167 |
| Full Scan, 5,000 IDs | 13.19 | 123.68 | 259.50 | 260.42 | +21,786 | +11,914 |
| Quick Scan, 500 rows | 0.73 | 3.71 | 7.60 | 7.63 | +965 | +444 |
| Check All, 500 visible rows | 21.80 | 114.48 | 165.64 | 166.22 | +6,312 | +380 |
| FF1 and FF3 import, fixed size | 0.64 | 0.59 | 0.47 | 0.48 | +51 | +16 |
| Three-level recipe, fixed size | 0.52 | 0.48 | 0.39 | 0.39 | +49 | +25 |

Full Scan accounted for 17,500 units costing 1,014,690 copper. Quick Scan and Check All each had
1,750 units costing 100,954 copper. Check All marked 100 rows verified and 400 provisional.
History packing released memory because the final records occupy less space than the input tables.
Full Scan held an extra 11,914 KiB after collection. To test for a leak, repeat equivalent scans in
one session, close the house and wait for expiry. A single populated cache cannot establish a leak.

Three more full runs during integration matched all seven expected outputs each time.
Full Scan CPU ranged from 174 to 295 ms originally and 301 to 311 ms during integration on a shared
host. These runs overlapped other checks. To investigate, we used two frozen copies with the same
transfer code and mock, one with the earlier TOC and core and one with QA loaded but idle
(source fingerprint prefix `110b23eb7da4`). We ran the full command above with `taskset -c 4` before
the interpreter, in the order old, QA, QA, old, old, QA. All 42 scenario results still matched.
Median Full Scan CPU was 164.85 and 166.00 ms respectively, with overlapping ranges. The idle QA
build used 57.61 KiB more Lua heap at the start of Full Scan. The large timing difference did not
repeat under matched conditions. All seven interpreter step counts matched in a separate 5% comparison.

The existing budget in [test_benchmark_fixtures.py](../../tests/test_benchmark_fixtures.py) checks
steps in hundreds of Lua instructions and allocated KiB with collection paused at 5% scale.
Each must stay within `recorded × 1.15 + 20` using [benchmark_counts.json](../../tests/benchmark_counts.json).
Keep the recorded values unchanged during an investigation. Require an explanation and review to
raise a budget. A timing anomaly calls for profiling even when the count gate passes. The 100,000
auction case in `test_simulation` checks mean elapsed work per update. It can miss a single long frame.

## Exercise a large export without a recipient

This probe uses the mock's zlib and Base64 adapters. It builds synchronously so the timing includes
ordering, packing and any sections. It makes no client or network requests. Run from ACX after
sourcing the environment above.

```bash
PYTHONPATH=addon/tests "$FF_PYTHON" -B - <<'PY'
from time import process_time_ns
from test_share_packed import SHARE, client
for i in range(3):
    start = process_time_ns()
    lua = client()
    init = (process_time_ns() - start) / 1e6
    lua.execute((SHARE + 'addHistory(35000, 7); fullScan(); collectgarbage("collect")').encode())
    start = process_time_ns()
    packed = lua.eval(b'ForeverFlip.Share.build(true).text')
    encoded = (process_time_ns() - start) / 1e6
    assert packed[:4] == b"FF4|"
    start = process_time_ns()
    snap = lua.eval(b'ForeverFlip.Share.decode')(packed)
    decoded = (process_time_ns() - start) / 1e6
    share = lua.globals().ForeverFlip.Share
    plain = share.encode(snap)
    assert plain == share.encode(share.snapshot())
    print(init, len(plain), len(packed), len(snap[b'items']), encoded, decoded)
PY
```

Three runs on the baseline fixture returned 35,004 items, 4,647,133 plain bytes and 822,779 packed
bytes. Three integration runs returned identical sizes and passed the byte check. Median baseline
CPU was 984.65 ms to build and 501.87 ms to decode. During integration the medians were 1,719.29
and 883.60 ms. The same six alternating runs on CPU 4, with one export per process, gave medians
of 990.26 and 491.58 ms with the earlier core and 993.48 and 484.52 ms with QA loaded.
The mock also took 116.14 ms to start on its first baseline run and about 41 ms on
the next two because it reuses compiled Lua. Those startup times include fixture setup. Recheck
actual codec and startup costs in WoW.

## Measure recording overhead separately

The ordinary fixture calls the engine directly. Use the actual frame scripts in the mock to
exercise the monitoring path. This probe warms the frame handlers for 100 updates and times 20,000
bag events paired with updates, with the auction house closed. Each repetition starts a new process.

```bash
for mode in off on on off off on on off off on; do
    PYTHONPATH=addon/tests "$FF_PYTHON" -B - "$mode" <<'PY'
from test_addon import runtime
from time import process_time_ns
import sys
enabled = sys.argv[1] == "on"
lua = runtime(open_ah=False)
if enabled:
    lua.execute('SlashCmdList.FOREVERFLIP("qa on")')
step = lua.eval('''function(n)
    local f = ForeverFlip.frame
    local update, event = f:GetScript("OnUpdate"), f:GetScript("OnEvent")
    for i = 1, n do
        now = now + 0.05
        event(f, "BAG_UPDATE", 0)
        update(f, 0.05)
    end
    assert(not (ForeverFlip.db.errors and ForeverFlip.db.errors[1]))
end''')
step(100)
lua.execute('collectgarbage("collect")')
start = process_time_ns()
step(20000)
elapsed = (process_time_ns() - start) / 1e6
lua.execute('collectgarbage("collect")')
assert lua.eval('ForeverFlip.qaSession ~= nil') == enabled
print(sys.argv[1], round(elapsed, 2), round(lua.eval('collectgarbage("count")'), 2))
PY
done
```

On the integration build with source fingerprint `d22357299219` (prefix), five runs per mode
gave median CPU of 249.31 ms off and 278.21 ms on. Median Lua heap after collection was 8,484.95
and 8,496.47 KiB respectively. The difference was 1.45 microseconds per event/update pair and
11.52 KiB retained while recording. These figures apply only to the simulated loop above.

The final source `8e5473dad475` was measured again with the same loop and `taskset -c 4` before the interpreter.
Five runs per mode on the shared machine gave median CPU of 286.70 ms off and 330.44 ms on, or about
2.19 additional microseconds per simulated pair. Median retained heap was 8,486.89 and 8,498.41 KiB.
The ranges were 276.40–290.07 ms and 313.58–402.42 ms. Use these as offline observations only.

## In the client

Use the [live worksheet](../../tools/live_checkpoints.py) alongside the developer report.
Choose fresh names for each client, layout and revision. From ACX, with `out` set above,
create the blank worksheets, then enter the observations before running the comparisons.

```bash
"$FF_PYTHON" -B addon/tools/live_checkpoints.py new "$out/before.json"
"$FF_PYTHON" -B addon/tools/live_checkpoints.py new "$out/after.json"
```

1. Keep the same build of WoW, character alias, saved fixture, house, price packs, other addons,
   UI scale and process counter. Leave game settings and garbage collection alone. Match the QA
   mode for both revisions. Make a separate pair to estimate the monitor's own cost.
2. Record login, Sync completion, house open, Full Scan, Quick Scan, Check All, close, five and
   31 minutes after close, then reload. Use one elapsed clock across reload. Record row counts,
   completion, task durations, process MiB, total Lua MiB and per-addon KiB. Use `null` for missing
   readings and `"unloaded"` for absent addons. Use anonymized labels.
3. Use `/ff qa metrics` and `/ff trace cpu` to separate slow handlers from total frame gaps.
   Export before reload, before a new suite and before turning QA off. Compare redraw wait with
   an actual click or scroll and observe any visible hitch. Check the memory trend across idle
   checkpoints because all addons share the Lua heap. Cached per-addon values can lag.
4. Run `/ff qa run stress` in a separate session. This checks synthetic lot maths. Cancel with
   `/ff qa cancel` and verify progress stops, then run to completion. Keep the live scans separate.

```bash
"$FF_PYTHON" -B addon/tools/live_checkpoints.py report "$out/before.json"
"$FF_PYTHON" -B addon/tools/live_checkpoints.py report "$out/after.json"
"$FF_PYTHON" -B addon/tools/live_checkpoints.py compare "$out/before.json" "$out/after.json"
```

Report incomplete or unmatched runs separately. Investigate repeated growth after expiry, blocked
input, stalled jobs or a new cluster of slow frames before approving a performance change. Use
matched in-game data to set a client budget. Frame intervals above 50 ms are a diagnostic signal.
This offline baseline does not verify game frame rate, server delay or real addon memory.
