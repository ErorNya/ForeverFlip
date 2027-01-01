"""WoW Forever field records for make_places. Only read data files, never run addon code.

Data from Efficient Games (https://efficient.games), licensed under CC BY 4.0
(https://creativecommons.org/licenses/by/4.0/). Positions are filtered and merged, counts
and journey times summarised. Polestar's vendor confirmations are used under GPL-3.0.
See NOTICE.md for attribution and make_places.py for the other sources.
"""

import collections
import hashlib
import json
import math
import re
import sqlite3
import statistics
import zipfile
from contextlib import closing
from concurrent.futures import ThreadPoolExecutor

EG = "JIVESCORP/eg-link-output-wowf/047c5fb4abc02137e358b51b2865c0157aef1915"
POLESTAR = "Polestar-Guides/polestar/faf271e1798a8e984bcf1983a5a5deb93d971d59"
BUILDS = (70790, 70840, 70862, 70888, 70938, 70959, 71037, 71091, 71139, 71309, 71346, 71427, 71542, 71619)
PACK = "https://wowaddons.gg/petit-oeil/wowforever-donnees.zip"
PACK_SHA = "89c53a863fd11e65077e584cdfc96ce329d957fa38be2e1554c33ac4c8fd7d2d"
DATASETS = ("npcs", "creature_details.enUS", "loot", "flights", "vendors", "object_details.enUS")
# Other entries in the same AllTheThings lists whose Forever tooltips say Container.
# They have no verified gathering lock. Do not infer Cultivation from their names alone.
CONTAINERS = {657383, 657389, 657393, 657398, 657406, 657411, 657454, 657455, *range(657461, 657469)}


def fetch(folder, get):
    base = "https://raw.githubusercontent.com/"
    get(base + POLESTAR + "/data/codex/recorded.json", folder / "polestar.json")
    get(base + POLESTAR + "/tools/lib/professions/gathering/fishing-waters.json", folder / "waters.json")
    with ThreadPoolExecutor(max_workers=4) as pool:
        paths = [f"1.60.1.{build}/{name}.json" for build in BUILDS for name in DATASETS]
        jobs = [pool.submit(get, base + EG + "/data/wowf/" + p, folder / "eg" / p) for p in paths]
        for job in jobs:
            job.result()

    if not (folder / "wowaddons.json").exists():
        get(PACK, folder / "wowaddons.zip")
        community(folder)


def community(folder):
    path = folder / "wowaddons.json"
    if not path.exists():
        with zipfile.ZipFile(folder / "wowaddons.zip") as archive:
            raw = archive.read("wowforever.sqlite")
        if hashlib.sha256(raw).hexdigest() != PACK_SHA:
            raise ValueError("WowAddons has changed. Check the new pack or use the v43 extract.")
        with closing(sqlite3.connect(":memory:")) as db:
            db.execute("PRAGMA trusted_schema = OFF")
            db.deserialize(raw)
            db.execute("PRAGMA query_only = ON")
            rows = dict(
                source=PACK_SHA,
                positions=db.execute("""
                    SELECT DISTINCT p.zone, p.id, l.profession, l.item, p.x, p.y
                    FROM positions p JOIN loot l ON p.type=l.type AND p.id=l.id
                    WHERE p.type='object' AND l.profession IN (182,186) AND l.drops>0
                    ORDER BY 1,2,3,4,5,6""").fetchall(),
                stock=db.execute("SELECT npc,item,limited FROM vendors WHERE limited>0 ORDER BY npc,item").fetchall(),
            )
        path.write_text(json.dumps(rows, separators=(",", ":")) + "\n", encoding="utf-8")
    raw = path.read_bytes()
    if hashlib.sha256(raw).hexdigest() != "989518662f974ee7bca1dd322b881b0609d1aa5d9d830a32ce59d6e5ce846269":
        raise ValueError("Expected the checked WowAddons v43 extract")
    return json.loads(raw)


def nearby(folder, zones, objects, checked, ores):
    observed = collections.defaultdict(set)
    for m, entry, line, item, u, v in community(folder)["positions"]:
        if entry in checked and objects.get(entry) == item and line == (186 if item in ores else 182):
            observed[m, entry].add((u, v))
    for data in parts(folder, "npcs"):
        for key, row in data["approached"].items():
            if int(key) in checked and row.get("sources", 0) > 0 and row.get("times", 0) > 0:
                for m, u, v in positions(row, zones):
                    observed[m, int(key)].add((u, v))
    return observed


def corroborate(zones, places, objects, rich, ores, observed, radius=30):
    hits = set()
    for (m, entry), spots in observed.items():
        item = objects[entry]
        kind = "ore" if item in ores else "herb"
        material = (item, rich[entry]) if entry in rich else item
        candidates = [p for p, items in places.get(m, {}).get(kind, {}).items() if material in items]
        if not candidates or m not in zones.box:
            continue
        for u, v in spots:
            if 0 < u < 1 and 0 < v < 1:
                xy = zones.place(m, u, v)[1:]
                distance, key = min((math.dist(xy, p), p) for p in candidates)
                if distance <= radius:
                    hits.add((m, key, material))
    return hits


def parts(folder, name):
    """Newest first. Never substitute data from another game, or silently drop a missing build."""
    for build in reversed(BUILDS):
        version = f"1.60.1.{build}"
        path = folder / "eg" / version / (name + ".json")
        if not path.exists():
            raise SystemExit(f"Missing {path}. Run make_places.py records {folder!s} first.")
        data = json.loads(path.read_bytes())
        meta = data["meta"]
        if meta["product"] != "wowf" or meta["clientBuild"] != version:
            raise ValueError(f"{path}: wrong product or build")
        yield data


def skills(folder, locks, objects, rich, skill, ores):
    """A chest opened by Cultivation is not a wild plant. Keep the higher rank of a rich vein."""
    checked, cultivation = set(), set()
    for data in parts(folder, "object_details.enUS"):
        for key, row in data["objects"].items():
            entry = int(key)
            if entry not in objects or entry in checked or row["type"] != 3:
                continue
            lock = locks.get(row["data"][0])
            if not lock:
                continue
            if (lock["Type_0"], lock["_Index_0"]) == ("3", "1312650"):
                cultivation.add(entry)
                del objects[entry]
                continue
            item = objects[entry]
            kind = "3" if item in ores else "2"
            if (lock["Type_0"], lock["_Index_0"]) != ("2", kind):
                continue
            rank = int(lock["Skill_0"])
            if rank != rich.get(entry, skill.get(item, rank)):
                raise ValueError(f"Check the skill of object {entry} before merging it with item {item}")
            if entry not in rich:
                skill[item] = rank
            checked.add(entry)
    print(f"Forever skills checked: {len(checked)}, Cultivation excluded: {len(cultivation)}")
    containers = CONTAINERS - checked
    for entry in containers:
        objects.pop(entry, None)
    return checked, cultivation | containers


def positions(row, zones):
    """The recorded map and the world position must agree, including on Zephras Isle (world 2991)."""
    for p in row.get("positions", ()):
        m, u, v = p.get("uiMap"), p.get("mapX"), p.get("mapY")
        if m not in zones.box or not u or not v or not (0 < u < 1 and 0 < v < 1):
            continue
        world, x, y = zones.place(m, u, v)
        if p.get("instance") != world or p.get("worldX") is None or p.get("worldY") is None:
            continue
        if math.hypot(x - p["worldX"], y - p["worldY"]) <= 3:
            yield m, u, v


# Ordinary enemies of the new zones. Leave out faction guards, friendly townsfolk and group-only encounters.
# Map and cloth -> enemies. Levels, loot and coordinates all come from the same solo records below.
ENEMIES = {
    (2521, 2589): (270201, 252664, 252820),  # Al'Aketh and the highwaymen
    (2548, 4306): (256798, 255772, 255770, 255774, 256952, 254560, 255769),  # Twilight and Redridge
    (2548, 4338): (257901, 257910, 256799),  # Eastsea and Twilight
    (2482, 14047): (260422, 249228),  # Ashen Acolyte and Fleshflay Ravener
}


def cloth(parts_by_npc, zones, enemies, minimum):
    """Pool solo observations, not the number of times a position was recorded. Loot can be empty."""
    samples = {}
    for (m, item), npcs in ENEMIES.items():
        spots, levels = [], []
        total, drops = 0, 0
        for npc in npcs:
            count, found, where = collections.Counter(), [], []
            for row, kills in parts_by_npc[npc]:
                count["checked"] += kills["deaths"] - kills["unknown"]
                count["empty"] += kills["empty"]
                count["opened"] += row.get("windows", 0)
                count["drops"] += row.get("items", {}).get(str(item), {}).get("drops", 0)
                found.extend(int(n) for n in kills.get("levels", {}) if n.isdigit())
                where.extend(zones.place(z, u, v)[1:] for z, u, v in positions(row, zones) if z == m)
            checked, opened = count["checked"], count["opened"]
            if not found or not where or min(checked, opened) < 20:
                continue
            chance = (checked - count["empty"]) / checked * count["drops"] / opened
            if 100 * chance < minimum:
                continue
            drops += checked * chance
            total += checked
            levels.extend(found)
            for point in where:
                if all(math.dist(point, old) > 20 for old in spots):
                    spots.append(point)
        if spots:
            chance = 100 * drops / total
            samples[m, item] = total
            enemies[m][item] = [spots, [chance], min(levels), max(levels)]
            print(f"Forever cloth {m}/{item}: {total} kills, {len(spots)} places, {chance:.1f}%")
    return samples


def loot(folder, zones, objects, checked, herbs, enemies, minimum):
    """Use openings with the main material. Approaches and shared slots alone cannot confirm a place."""
    nodes, yields = [], collections.defaultdict(collections.Counter)
    npcs = {npc: [] for group in ENEMIES.values() for npc in group}
    for data in parts(folder, "loot"):
        batch = collections.defaultdict(list)
        for key, kills in data["kills"].items():
            match = re.fullmatch(r"npc:(\d+)(?:\|quest)?", key)
            if match and int(match[1]) in npcs:
                npcs[int(match[1])].append((data["sources"].get(key, {}), kills))
        for key, row in data["sources"].items():
            match = re.match(r"object:(\d+)\|spell:\d+\b", key)
            if not match or not row.get("windows"):
                continue
            entry = int(match[1])
            if entry not in checked and entry != 656332:  # Chunk of Amber has no lock record
                continue
            item = objects.get(entry)
            main = row.get("items", {}).get(str(item), {})
            if not item or not main.get("quantity") or main.get("shared") or main.get("quest"):
                continue
            for m, u, v in positions(row, zones):
                batch[m, entry].append((u, v))
            # Exclude builds crossing the December 17 hotfix and openings with a gathering bonus.
            if (data["meta"]["collectedOn"]["first"] > "2026-12-17" and item in herbs and item != 13468
                    and entry not in (656160, 656161) and "bountifulHarvest" not in key):
                yields[item]["opened"] += row["windows"]
                yields[item]["qty"] += main["quantity"]
        nodes.append(batch)
    samples = cloth(npcs, zones, enemies, minimum)
    # Start with two only where ten or more ordinary openings averaged at least three. Keep rare finds out.
    amounts = {i: 2 for i, c in yields.items() if c["opened"] >= 10 and c["qty"] >= 3 * c["opened"]}
    print(f"Forever openings: {sum(len(s) for b in nodes for s in b.values())} positions, herbs at two: {sorted(amounts)}")
    return nodes, amounts, samples


def flights(folder):
    """Median seconds in each direction. Prefer the best supported itinerary if the stops differ."""
    times = collections.defaultdict(list)
    for data in parts(folder, "flights"):
        for key, row in data["routes"].items():
            match = re.fullmatch(r"(\d+)>(\d+)", key)
            if not match:  # includes the frequent flier bonus
                continue
            a, b = map(int, match.groups())
            hops = tuple(row.get("hops", ()))
            if not hops or (hops[0], hops[-1]) != (a, b):
                continue
            for value, n in row.get("seconds", {}).items():
                if float(value) > 0 and n > 0:
                    times[a, b, hops].extend([float(value)] * n)
    best = {}
    for (a, b, hops), sample in sorted(times.items()):
        if len(sample) >= 3 and len(sample) > len(best.get((a, b), ())):
            best[a, b] = sample
    return {f"{a}:{b}": statistics.median(sample) for (a, b), sample in best.items()}


def confirm(folder, people):
    """Only revisit pairs that passed the ordinary vendor, faction, price and quest checks."""
    votes = json.loads((folder / "polestar.json").read_bytes())["vendors"]
    trusted = {(int(n), int(i)) for n, items in votes.items() for i, v in items.items()
               if v.get("trusted") and v["voters"] >= 3}
    seen = set()
    caps = {(n, i): limit for n, i, limit in community(folder)["stock"]}
    limited = set(caps)
    maxima = collections.defaultdict(list)
    for data in parts(folder, "vendors"):
        for n, npc in data["vendors"].items():
            for key, v in npc.get("entries", {}).items():
                item = v.get("itemId")
                if not item or key != f"item:{item}" or v.get("costItems") or not (v.get("costs") or v.get("bartered")):
                    continue
                pair = int(n), item
                if v.get("limited"):
                    limited.add(pair)
                # Record only single-unit sales. Zero also vetoes a conflict with unlimited stock.
                maximum = v.get("stockMax", 0) if v.get("limited") and v.get("stack") == 1 else 0
                maxima[pair].append(maximum)
                if v.get("sources", 0) >= 2:
                    seen.add(pair)
    count = collections.Counter()
    for npc, p in people.items():
        for item, (limit, wait, known) in p["goods"].items():
            pair = npc, item
            confirmed = known or pair in trusted or pair in seen
            if not limit and pair in limited:
                # A single report suffices to withhold an endless supply, not to infer a count or a timer.
                confirmed = False
            if confirmed != known:
                count["confirmed" if confirmed else "withheld"] += 1
            # One with no timer is the fallback for "limited". The same maximum in two builds,
            # with at least two sources in one of them, improves only that cap. It says nothing about today.
            values = maxima.get(pair, ())
            if (limit == 1 and not wait and pair in seen and len(values) >= 2 and len(set(values)) == 1
                    and values[0] > 1 and caps.get(pair, 0) <= values[0]):
                limit = values[0]
                count["observed maximum"] += 1
            p["goods"][item] = limit, wait, confirmed
    print(f"Additional Forever stock checks: {dict(count)}")
