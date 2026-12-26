"""Development only: replay Forever Flip's buying strategies on saved full scans.

    python tools/backtest.py [--save FILE ...] [--scope SCOPE] [--cut 0.05] [--hours 24] [--deposit 0]

Reads the raw full scans (ForeverFlipRaw) of one or more saved files, oldest first, and for each
scan asks: what would a strategy have bought here, and did the market take it back afterwards?

  resale   buy the cheapest lots while selling one step under the next lot left (never above the
           usual price) pays the minimum return; sold when later scans show at least that many
           units gone at or under that price
  reset    buy every lot under the usual price to relist at it (Market reset); sold the same way

"Sold" is a range. The high figure counts every unit gone, purchases and cancels alike. The low one
counts only units gone from a price that still has others left: an auction is cancelled whole, so a
price that emptied may have been a cancel. --deposit is the share of the sale price lost on units
left unsold.

With enough scans the last third is held out: the minimum return that did best on the first scans is
shown on the ones it was not chosen on, with the number of settings tried. The best of several
settings looks better than it is on the scans that chose it.

The usual price of an item in a scan is the 30th percentile of its units by price, as the addon's
own. The ranking of the settings is what to read, not the gold. Nothing is written; run it with
the game closed or on a copy.
"""

from __future__ import annotations

import argparse
import collections
import pathlib
import sys

sys.path.insert(0, str(pathlib.Path(__file__).resolve().parent))
import devflow  # noqa: E402
import savedata  # noqa: E402

ROIS = (0.1, 0.2, 0.35, 0.5)
HELD_OUT = 6  # scans before the last third says anything


def parse_rows(text: str) -> dict[str, list[tuple[float, int]]]:
    """{key: [(unit price, units)]} of the other sellers' lots with a buyout, cheapest first."""
    lots = collections.defaultdict(list)
    for line in text.split("\n"):
        p = line.split(",", 8)
        if len(p) < 8 or not p[0].isdigit():
            continue
        count, buyout = int(p[1] or 0), int(p[2] or 0)
        if count <= 0 or buyout <= 0 or p[6] == "1":
            continue
        kind = p[7]
        if kind == "g":
            continue  # gear versions are told apart by name only; plain items are enough here
        key = ("c:" if kind == "c" else "i:") + p[0]
        lots[key].append((buyout / count, count))
    for rows in lots.values():
        rows.sort()
    return dict(lots)


def usual(rows: list[tuple[float, int]]) -> float | None:
    total = sum(n for _, n in rows)
    seen = 0
    for price, n in rows:
        seen += n
        if seen >= total * 0.3:
            return price
    return None


def resale(rows, roi: float, cut: float):
    """Units, cost and the price to sell at, or None."""
    ref = usual(rows)
    if not ref:
        return None
    units = cost = 0
    exit_ = None
    for i, (price, n) in enumerate(rows):
        nxt = rows[i + 1][0] if i + 1 < len(rows) else ref
        sell = min(ref, nxt) * 0.99
        if sell * (1 - cut) < price * (1 + roi):
            break
        units, cost, exit_ = units + n, cost + price * n, sell
    return (units, cost, exit_) if units else None


def reset(rows, roi: float, cut: float):
    ref = usual(rows)
    if not ref:
        return None
    sell = ref * 0.99
    units = cost = 0
    for price, n in rows:
        if sell * (1 - cut) < price * (1 + roi):
            break
        units, cost = units + n, cost + price * n
    return (units, cost, sell) if units else None


def gone_at(before: list[tuple[float, int]], after: list[tuple[float, int]], price: float) -> int:
    """Units gone between two scans that a buyer took over ours: those listed at or under `price`,
    or, with none there, at the cheapest price above it (a buyer of those would have taken ours,
    which were cheaper, first)."""
    above = [p for p, _ in before if p >= price]
    limit = max(price, min(above)) if above else price
    a = sum(n for p, n in before if p <= limit)
    b = sum(n for p, n in after if p <= limit)
    return max(0, a - b)


def surely_gone(before: list[tuple[float, int]], after: list[tuple[float, int]], price: float) -> int:
    """The part of gone_at that cannot be a cancel: units gone from a price others are still listed at."""
    above = [p for p, _ in before if p >= price]
    limit = max(price, min(above)) if above else price
    old, new = collections.Counter(), collections.Counter()
    for side, rows in ((old, before), (new, after)):
        for p, n in rows:
            if p <= limit:
                side[p] += n
    return sum(n - new[p] for p, n in old.items() if 0 < new[p] < n)


def replay(scans: list[tuple[int, dict]], strategy, roi: float, cut: float, hours: float,
           deposit: float = 0.0) -> dict:
    """Totals of one strategy and minimum return over the scans: deals, cost, profit if all sold, the
    least and the most profit of the units the following scans saw go, and the cost of the units left."""
    out = {"deals": 0, "cost": 0.0, "planned": 0.0, "low": 0.0, "sold": 0.0, "left": 0.0}
    for i, (at, lots) in enumerate(scans):
        for key, rows in lots.items():
            buy = strategy(rows, roi, cut)
            if not buy:
                continue
            units, cost, sell = buy
            each = cost / units
            out["deals"] += 1
            out["cost"] += cost
            out["planned"] += (sell * (1 - cut) - each) * units
            # The lots bought are gone from the market: later scans are compared without them.
            taken, left, unsure = units, units, units
            for j in range(i + 1, len(scans)):
                if scans[j][0] - at > hours * 3600:
                    break
                prev = scans[j - 1][1].get(key, [])
                if j - 1 == i:
                    prev = remove_units(prev, taken)
                now = scans[j][1].get(key, [])
                confirmed = surely_gone(prev, now, sell)
                # New units at one price hide those gone at another, in the net count only.
                left -= min(left, max(confirmed, gone_at(prev, now, sell)))
                unsure -= min(unsure, confirmed)
                if unsure == 0:
                    break
            gain, lost = sell * (1 - cut) - each, sell * deposit
            out["sold"] += gain * (units - left) - lost * left
            out["low"] += gain * (units - unsure) - lost * unsure
            out["left"] += each * left
    return out


def remove_units(rows, units):
    out, need = [], units
    for price, n in rows:
        take = min(n, need)
        need -= take
        if n - take:
            out.append((price, n - take))
    return out


def read_scans(saves: list[pathlib.Path], scope: str | None) -> tuple[str, list[tuple[int, dict]]]:
    import lupa.lua51 as lupa

    found: dict[str, dict[int, dict]] = collections.defaultdict(dict)
    for save in saves:
        lua = lupa.LuaRuntime(unpack_returned_tuples=True)
        lua.execute(save.read_text(encoding="utf-8-sig", errors="replace"))
        raw = lua.globals().ForeverFlipRaw
        scans = raw and raw.scans
        if not scans:
            continue
        for i in range(1, len(scans) + 1):
            s = scans[i]
            if s and s.rows and s.at:
                found[str(s.scope)][int(s.at)] = parse_rows(str(s.rows))
    if not found:
        raise SystemExit("no raw full scans in the saved files")
    if scope is None:
        scope = max(found, key=lambda k: len(found[k]))
    if scope not in found:
        raise SystemExit("no scans of %r; houses: %s" % (scope, ", ".join(sorted(found))))
    return scope, sorted(found[scope].items())


def held_out(scans, strategy, cut: float, hours: float, deposit: float = 0.0):
    """(best minimum return on the first two thirds, its totals there, its totals on the rest), or
    None with too few scans. The parts share no scan, so no sale counts in both."""
    if len(scans) < HELD_OUT:
        return None
    split = len(scans) - len(scans) // 3
    first = {roi: replay(scans[:split], strategy, roi, cut, hours, deposit) for roi in ROIS}
    best = max(ROIS, key=lambda roi: first[roi]["low"] + first[roi]["sold"])
    return best, first[best], replay(scans[split:], strategy, best, cut, hours, deposit)


def report(scope: str, scans, cut: float, hours: float, deposit: float = 0.0) -> None:
    print("house %s: %d scans, %s" % (scope, len(scans), ", ".join(str(at) for at, _ in scans[:12])))
    for name, strategy in (("resale", resale), ("reset", reset)):
        print("%s (sold = units gone at or under the price within %g hours):" % (name, hours))
        for roi in ROIS:
            r = replay(scans, strategy, roi, cut, hours, deposit)
            print("  min return %3d%%: %5d deals, cost %9.1fg, if all sold %8.1fg, sold %8.1fg to %8.1fg, unsold %8.1fg"
                  % (roi * 100, r["deals"], r["cost"] / 1e4, r["planned"] / 1e4, r["low"] / 1e4, r["sold"] / 1e4,
                     r["left"] / 1e4))
        kept = held_out(scans, strategy, cut, hours, deposit)
        if kept:
            best, first, last = kept
            print("  best of %d on the first %d scans: %d%%, %.1fg to %.1fg there, %.1fg to %.1fg on the last %d"
                  % (len(ROIS), len(scans) - len(scans) // 3, best * 100, first["low"] / 1e4, first["sold"] / 1e4,
                     last["low"] / 1e4, last["sold"] / 1e4, len(scans) // 3))
        else:
            print("  %d scans are too few to hold some out: the best setting here may be luck" % len(scans))


def main(argv: list[str] | None = None) -> int:
    p = argparse.ArgumentParser(description=__doc__.split("\n\n")[0])
    p.add_argument("--save", type=pathlib.Path, action="append")
    p.add_argument("--scope")
    p.add_argument("--cut", type=float, default=0.05)
    p.add_argument("--hours", type=float, default=24)
    p.add_argument("--deposit", type=float, default=0, help="share of the sale price lost on units left unsold")
    args = p.parse_args(argv)
    saves = args.save
    if not saves:
        game = devflow.game_folder()
        saves = savedata.active_files(game) if game else []
    if not saves:
        raise SystemExit("no saved file: give --save")
    scope, scans = read_scans(saves, args.scope)
    report(scope, scans, args.cut, args.hours, args.deposit)
    return 0


if __name__ == "__main__":
    sys.exit(main())
