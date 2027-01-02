"""Read the two lists of VoidLayer gathering reports as data, never as Lua. See NOTICE.md."""

import collections
import hashlib
import json
import math
import re

import make_forever

SOURCE = "bughatti/voidlayer/4800490e7a71041f3f703223737afb512396aa10/Gather/Seed.lua"
DIGEST = "ba9ea9a1057c1e0aa764f5bded6290f7bccdc1e57226980a8985b7b56e9c4310"
GROUP = {"m": "ore", "h": "herb"}


def fetch(folder, get):
    get("https://raw.githubusercontent.com/" + SOURCE, folder / "voidlayer.lua")


def read(folder, game):
    raw = (folder / "voidlayer.lua").read_bytes()
    if hashlib.sha256(raw).hexdigest() != DIGEST:
        raise ValueError("Unexpected VoidLayer seed. Run make_places.py records with the same folder.")
    return reports(raw.decode("utf-8"), game)


def reports(text, game):
    """The same map number can mean different zones in the two games."""
    sections = re.findall(r'^(?:if forever then|else)\s+-- (forever|retail): (\d+) spots[^\n]*\n'
                          r'VG\.SeedData = \{\n(.*?)^\}', text, re.M | re.S)
    if [name for name, _, _ in sections] != ["forever", "retail"]:
        raise ValueError("Missing or ambiguous VoidLayer lists")
    _, count, rows = sections[{"forever": 0, "retail": 1}[game]]
    found = 0
    for line in rows.splitlines():
        match = re.fullmatch(r'\[(\d+)\]="([^"]+)",?', line)
        if not match:
            raise ValueError("Unknown format in VoidLayer seed")
        for record in match[2].split(";"):
            kind, x, y, name = record.split(",", 3)
            found += 1
            if kind in GROUP and 0 < int(x) < 10000 and 0 < int(y) < 10000:
                yield int(match[1]), GROUP[kind], int(x) / 10000, int(y) / 10000, name
    if found != int(count):
        raise ValueError("Incomplete VoidLayer seed")


def forever(folder, checked, objects, rich, ores, zones, cities):
    """Match each name to one material and skill. make_places.met checks the rank in the zone."""
    names = collections.defaultdict(set)
    for data in make_forever.parts(folder, "object_details.enUS"):
        for key, row in data["objects"].items():
            entry = int(key)
            if entry in checked and row["type"] == 3:
                item = objects[entry]
                names["ore" if item in ores else "herb", row["name"]].add(entry)
    batch = collections.defaultdict(list)
    for m, kind, u, v, name in read(folder, "forever"):
        entries = names[kind, name]
        if m not in zones.box or m in cities or len({(objects[e], rich.get(e)) for e in entries}) != 1:
            continue
        entry = min(entries)
        batch[m, entry].append((u, v))
    print("VoidLayer Forever reports before merging:", sum(map(len, batch.values())))
    return batch


def retail(folder, zones, names, same):
    """Use a wild object's exact variant and zone from AllTheThings. Skip player plantings and creatures."""
    points = collections.defaultdict(list)
    for m, kind, u, v, name in read(folder, "retail"):
        item = names.get((m, kind, name))
        if not item or name.startswith("Transplanted ") or m not in zones.box:
            continue
        spots = points[m, kind]
        wide, high = zones.size(m)
        if all(i != item or math.hypot((u - x) * wide, (v - y) * high) > same for x, y, i in spots):
            spots.append((u, v, item))
    print("VoidLayer Retail places:", {k: len(v) for k, v in sorted(points.items())})
    return points


# Skinning ranks from SpellName on Forever. A catch is recorded per map, skinning per creature.
SKINNING = {8613, 8617, 8618, 10768}
FISH = {4603, 6289, 6291, 6303, 6308, 6358, 6359, 6361, 6362, 6522, 8365, 13422, 13754, 13755, 13758,
        13760, 21071, 21153}


def solo(data, zones):
    """Only plain solo windows with coordinates in one zone. Keep bonus and quest windows out."""
    for key, row in data["sources"].items():
        fish = re.fullmatch(r"fishing:(\d+)", key)
        skin = re.fullmatch(r"npc:(\d+)\|spell:(\d+)", key)
        if not fish and (not skin or int(skin[2]) not in SKINNING):
            continue
        coords = list(make_forever.positions(row, zones))
        if not coords or len(coords) != len(row["positions"]) or not row.get("windows"):
            continue
        m = coords[0][0]
        if any(z != m for z, _, _ in coords) or (fish and int(fish[1]) != m):
            continue
        yield m, "fish" if fish else "skin", key, row, coords


def examples(folder, zones, items, sparse):
    leather = {int(r["ID"]) for r in items if r["ClassID"] == "7" and r["SubclassID"] == "6"}
    allowed = {"skin": leather, "fish": FISH}
    trade = {int(r["ID"]) for r in sparse if r["Bonding"] == "0"}
    windows, drops = collections.Counter(), collections.defaultdict(collections.Counter)
    animals, shores = collections.defaultdict(list), collections.defaultdict(list)
    for data in make_forever.parts(folder, "loot"):
        for m, kind, source, row, coords in solo(data, zones):
            for key, info in row.get("items", {}).items():
                item = int(key)
                if item in allowed[kind] and item in trade and not info.get("quest") and not info.get("shared"):
                    drops[m, kind][item] += info["drops"]
                    if kind == "skin":
                        npc = int(source.split("|")[0].split(":")[1])
                        animals[m, npc, item].append((row["windows"], info["drops"], coords))
                    else:
                        shores[m, item].extend(coords)
            windows[m, kind] += row["windows"]
    out = collections.defaultdict(dict)
    for (m, kind), by in drops.items():
        # Two examples at most. A single catch or a short visit cannot start a suggestion.
        ids = sorted((i for i in by if by[i] >= 5), key=lambda i: (-by[i], i))
        if windows[m, kind] >= 20 and ids:
            out[m][kind] = ids[:2]
    names = {}
    for data in make_forever.parts(folder, "creature_details.enUS"):
        for key, creature in data["creatures"].items():
            if creature.get("name"):
                names.setdefault(int(key), creature["name"])
    targets = {}
    for (m, npc, item), rows in animals.items():
        if npc not in names or item not in out.get(m, {}).get("skin", ()):
            continue
        n = sum(r[0] for r in rows)
        found = sum(r[1] for r in rows)
        if n < 20 or found < 5:
            continue
        coords = {pos for _, _, group in rows for pos in group}
        near = [(u, v, zones.place(z, u, v)[1:]) for z, u, v in coords]
        if len(near) < 5:
            continue
        count, u, v = max((sum(math.dist(xy, pt) <= 120 for _, _, pt in near), u, v) for u, v, xy in near)
        if count >= 5:
            targets[m] = max(targets.get(m, ()), (found, count, npc, item, u, v))
    for m, (_, _, npc, item, u, v) in targets.items():
        out[m]["beast"] = [item, names[npc], round(u * 100, 1), round(v * 100, 1)]
    waters = json.loads((folder / "waters.json").read_bytes())["maps"]
    for key, area in waters.items():
        m = int(key)
        if m not in zones.box:
            continue
        candidates = []
        for stand in area.get("stands", ()):
            u, v = stand["x"], stand["y"]
            if stand["people"] < 3 or stand["catches"] < 20 or not (0 < u < 100 and 0 < v < 100):
                continue
            xy = zones.place(m, u / 100, v / 100)[1:]
            for ident, count in stand["fish"].items():
                item = int(ident)
                if item not in trade or item not in FISH or count < 5:
                    continue
                if stand.get("f") != "l" and not any(
                        math.dist(xy, zones.place(z, x, y)[1:]) <= 40 for z, x, y in shores[m, item]):
                    continue
                candidates.append((stand["people"], count, item, u, v))
        if candidates:
            _, _, item, u, v = max(candidates)
            out[m].setdefault("fish", [item])
            out[m]["shore"] = [item, round(u, 1), round(v, 1)]
    return out


# Retail fishing journal. The expansion map identifiers come from UiMap, including six Khaz Algar zones.
FISHING_MAPS = (2395, 2405, 2413, 2437, 2512, 2248, 2214, 2215, 2255, 2346, 2369)


def catches(spells):
    """Read the fixed game data. A pool list can include several zones, so it never pins a pool to a map."""
    for row in spells:
        text = re.sub(r"\|c[0-9a-fA-F]{8}|\|cn[A-Z_]+:|\|[rR]", "", row["Description_lang"])
        if "Areas you can find this fish:" not in text:
            continue
        sections = re.split(r"Areas you can find this fish:|Fishing Pools:|Rates:", text)
        areas = re.findall(r"^- (.+)$", sections[1].strip().replace("\r", ""), re.M)
        pools = sections[2] if "Fishing Pools:" in text else ""
        rate = sections[-1].strip() if "Rates:" in text else ""
        yield int(row["ID"]), areas, re.findall(r"^- (.+)$", pools.strip().replace("\r", ""), re.M), rate


def journal(zones, table):
    """Match journal names to tradeable items. Leave out event-only catches and ambiguous subzones."""
    names = {int(r["ID"]): r["Name_lang"] for r in table("SpellName")}
    maps = {zones.name[m]: m for m in FISHING_MAPS}
    items, out = collections.defaultdict(list), collections.defaultdict(dict)
    lures = {f"Majestic {zones.name[m].removesuffix(' Woods')} Lure": m for m in (2395, 2405, 2413, 2437)}
    for r in table("ItemSparse"):
        if r["Bonding"] == "0":
            items[r["Display_lang"]].append(int(r["ID"]))
        # A lure names a particular zone. It gives no evidence about other creatures' drops.
        m = lures.get(r["Display_lang"])
        if m and zones.name[m] in r["Description_lang"]:
            out[m]["lure"] = [int(r["ID"])]
    for spell, areas, pools, rate in catches(table("Spell")):
        ids = items.get(names.get(spell))
        if not ids or len(ids) != 1 or not pools:
            continue
        if not rate:
            kind = "fish"
        elif rate.endswith("in open water."):
            kind = "water"
        elif rate.endswith("in pools."):
            kind = "pools"
        else:
            continue
        for area in areas:
            if area in maps:
                out[maps[area]].setdefault(kind, []).append(ids[0])
    return out
