"""Writes the farm data of ForeverFlip/Data: where ore, herbs and cloth are found, the loops through them, and
which merchant sells what.

    python tools/make_places.py fetch  <folder>          gets the sources into a folder outside the repository
    python tools/make_places.py records <folder>         refresh field records and Retail journal tables
    python tools/make_places.py forever <folder>         Data/PlacesForever.lua and Data/TradersForever.lua
    python tools/make_places.py retail <folder>          Data/PlacesRetail.lua and Data/TradersRetail.lua

Start it above <folder>: one that is not inside the folder you start in is refused, so that a mistyped path cannot
read or overwrite files elsewhere.

Sources, all of them free to use in a GPLv3 addon (see NOTICE.md):

- CMaNGOS classic-db (GPL-3.0): the places of veins, herbs, enemies and merchants, which veins share a place, how
  many are up at a time, merchants' limited goods and the enemies' cloth.
- VMaNGOS (GPL-2.0 or later): a second account of the same merchants, made apart from the first.
- AllTheThings (MIT): which material grows in which zone of this game, and its merchants' goods worth collecting.
- forever-db and ForeverDB.net (GPL-3.0): what players of this game recorded, read by tools/make_seen.py.
- EG Link (CC BY 4.0) and Polestar (GPL-3.0): field observations, read by tools/make_forever.py.
- VoidLayer (GPL-3.0): gathering reports for each game, read by tools/make_gather.py.
- The game client's own tables, read from wago.tools: maps and their sizes, items' prices, the skill a vein needs.

CMaNGOS describes the game of 2006. WoW Forever's old zones kept their maps, so the places fit: most veins
and plants players met there stand within 40 yards of a place of the same kind, and the rest are added. The new zones
have only what players met, and the addon adds what its own player and others find.
"""

import collections
import csv
import datetime
import gzip
import json
import math
import os
import pathlib
import re
import sys
import urllib.parse
import urllib.request
import zipfile
from concurrent.futures import ProcessPoolExecutor, ThreadPoolExecutor

import make_forever
import make_gather
import make_merchants
import make_prices
import make_retail
import make_seen

ROOT = pathlib.Path(__file__).resolve().parent.parent
DATA = ROOT / "ForeverFlip" / "Data"
ROUTE = ROOT / "ForeverFlip" / "Modules" / "FarmRoute.lua"
FOREVER, RETAIL = "1.60.1.71619", "12.1.7.71586"
CLASSIC = "https://raw.githubusercontent.com/cmangos/classic-db/HEAD/Full_DB/ClassicDB_1_12_1_z2815.sql.gz"
VMANGOS = "https://api.github.com/repos/vmangos/core/releases/tags/db_latest"
ATT = "ATTWoWAddon/AllTheThings"
TABLES = {
    FOREVER: ("UiMap", "UiMapAssignment", "ItemSparse", "Lock", "FactionTemplate", *make_prices.TABLES),
    RETAIL: ("UiMap", "UiMapAssignment", "Spell", "SpellName", "ItemSparse", "FactionTemplate", *make_prices.TABLES, *make_prices.SQUISHED),
}
KEEP = (
    "gameobject gameobject_template gameobject_spawn_entry pool_gameobject pool_pool pool_template "
    "gameobject_loot_template creature creature_template creature_loot_template reference_loot_template "
    "creature_spawn_entry npc_vendor npc_vendor_template game_event_creature "
    "spawn_group spawn_group_entry spawn_group_spawn"
).split()

ORE = {
    2770: "Copper Vein", 2771: "Tin Vein", 2775: "Silver Vein", 2772: "Iron Deposit", 2776: "Gold Vein",
    3858: "Mithril Deposit", 7911: "Truesilver Deposit", 10620: "Thorium Vein", 11370: "Dark Iron Deposit",
}
HERB = {
    2447: "Peacebloom", 765: "Silverleaf", 2449: "Earthroot", 785: "Mageroyal", 2450: "Briarthorn",
    3820: "Stranglekelp", 2453: "Bruiseweed", 3355: "Wild Steelbloom", 3369: "Grave Moss", 3356: "Kingsblood",
    3357: "Liferoot", 3818: "Fadeleaf", 3821: "Goldthorn", 3358: "Khadgar's Whisker", 3819: "Wintersbite",
    4625: "Firebloom", 8831: "Purple Lotus", 8836: "Arthas' Tears", 8838: "Sungrass", 8839: "Blindweed",
    8845: "Ghost Mushroom", 8846: "Gromsblood", 13464: "Golden Sansam", 13463: "Dreamfoil",
    13465: "Mountain Silversage", 13466: "Plaguebloom", 13467: "Icecap", 13468: "Black Lotus",
}
CLOTH = {2589: "Linen", 2592: "Wool", 4306: "Silk", 4338: "Mageweave", 14047: "Runecloth", 14256: "Felcloth"}
# Taken into the lists only as "may also come up": they have no places of their own.
RARE = {2775, 2776, 7911, 13468}
CITIES = {1453, 1454, 1455, 1456, 1457, 1458}
OLD = 1458  # the last zone map of 2006: the places of that game are not looked for in the new zones
NEW = 200000  # items from here on are WoW Forever's own
LEAST = 5  # a material with fewer places in a zone gets no loop
CLOTH_CHANCE = 10  # per cent: below this an enemy is not worth walking to for cloth
SAME = 40  # yards: a vein met this near to a listed place of its kind is that place
CLOTH_LEAST = 25  # places: fewer enemies than this are dead within a few minutes


# Sources


def below(typed):
    """The folder typed on the command line, when it is inside the one the command was started in."""
    here = os.path.join(os.path.realpath(os.curdir), "")
    folder = os.path.realpath(typed)
    if not folder.startswith(here):
        raise SystemExit(f"{folder} is not inside {here}. Start the command in a folder above it.")
    return pathlib.Path(folder)


def get(url, out):
    request = urllib.request.Request(url, headers={"User-Agent": "make_places"})
    out.parent.mkdir(parents=True, exist_ok=True)
    out.write_bytes(urllib.request.urlopen(request, timeout=120).read())
    print(f"{out.name}: {out.stat().st_size // 1024} KB")


def fetch(folder):
    get(CLASSIC, folder / "classicdb.sql.gz")
    cut(folder)
    newest = json.loads(urllib.request.urlopen(VMANGOS, timeout=60).read())
    packed = folder / "vmangos" / "database.zip"
    get(next(a["browser_download_url"] for a in newest["assets"] if a["name"].startswith("db-sqlite")), packed)
    with zipfile.ZipFile(packed) as files:
        inside = next(n for n in files.namelist() if n.endswith("mangos.sqlite"))
        (folder / "vmangos" / "mangos.sqlite").write_bytes(files.read(inside))
    for build, tables in TABLES.items():
        for table in tables:
            get(f"https://wago.tools/db2/{table}/csv?build={build}", folder / f"{table}-{build}.csv")
    make_seen.fetch(folder)
    make_forever.fetch(folder, get)
    make_gather.fetch(folder, get)
    fetch_lists(folder)
    make_retail.fetch(folder, get)
    (folder / "read.txt").write_text(datetime.date.today().isoformat(), encoding="utf-8")


def fetch_lists(folder):
    """AllTheThings' files for both games."""
    tree = json.loads(
        urllib.request.urlopen(f"https://api.github.com/repos/{ATT}/git/trees/HEAD?recursive=1", timeout=60).read()
    )
    head = ".contrib/.db/forever/"
    names = [(t["path"], folder / "att" / t["path"][len(head):]) for t in tree["tree"] if t["path"].startswith(head) and t["path"].endswith(".lua")]
    head = ".contrib/.db/standard/"
    for t in tree["tree"]:
        if t["path"].startswith(head + make_retail.ZONES) and t["path"].endswith(".lua"):
            names.append((t["path"], folder / "att-standard" / t["path"][len(head):]))

    def one(job):
        name, out = job
        out.parent.mkdir(parents=True, exist_ok=True)
        url = f"https://raw.githubusercontent.com/{ATT}/HEAD/" + urllib.parse.quote(name)
        out.write_bytes(urllib.request.urlopen(url, timeout=60).read())

    with ThreadPoolExecutor(12) as pool:
        list(pool.map(one, names))
    for part in ("Mining", "Herbalism"):
        url = f"https://raw.githubusercontent.com/{ATT}/HEAD/.contrib/.db/standard/10%20-%20Professions/{part}.lua"
        get(url, folder / "att-retail" / f"{part.lower()}.lua")
    get(f"https://raw.githubusercontent.com/{ATT}/HEAD/.contrib/.db/shared/lib/Constants/Maps.lua", folder / "att-retail" / "maps.lua")
    print(f"AllTheThings: {len(names)} files")


def cut(folder):
    """The database without the tables nobody reads here: 26 MB of 190."""
    keep = False
    with gzip.open(folder / "classicdb.sql.gz", "rb") as source, open(folder / "classic.sql", "wb") as out:
        for line in source:
            if line.startswith(b"INSERT INTO `"):
                keep = line.split(b"`")[1].decode() in KEEP
            elif line.startswith((b"CREATE", b"--", b"/*", b"LOCK", b"UNLOCK")):
                keep = False
            if keep:
                out.write(line)


def rows(folder, table):
    """The rows of a table, as text."""
    head, on = b"INSERT INTO `" + table.encode() + b"` ", False
    with open(folder / "classic.sql", "rb") as source:
        for line in source:
            if line.startswith(b"INSERT INTO `"):
                on = line.startswith(head)
                at = line.find(b"VALUES") + 6
            else:
                at = 0
            if not on:
                continue
            text = line.decode("utf-8", "replace")
            while True:
                at = text.find("(", at)
                if at < 0:
                    break
                at += 1
                row = []
                while True:
                    if text[at] == "'":
                        end, part = at + 1, []
                        while text[end] != "'" or text[end + 1] == "'":
                            if text[end] == "\\" or text[end] == "'":
                                part.append(text[end + 1])
                                end += 2
                            else:
                                part.append(text[end])
                                end += 1
                        row.append("".join(part))
                        at = end + 1
                    else:
                        end = at
                        while text[end] not in ",)":
                            end += 1
                        row.append(text[at:end])
                        at = end
                    at += 1
                    if text[at - 1] == ")":
                        break
                    while text[at] == " ":
                        at += 1
                yield row


def table(folder, name, build):
    with open(folder / f"{name}-{build}.csv", encoding="utf-8", newline="") as source:
        yield from csv.DictReader(source)


class Zones:
    """The zone maps of one client: where they lie in the world and how large they are."""

    def __init__(self, folder, build):
        self.name, self.box, self.area = {}, {}, {}
        kinds = {}
        for r in table(folder, "UiMap", build):
            self.name[int(r["ID"])], kinds[int(r["ID"])] = r["Name_lang"], r["Type"]
        for r in table(folder, "UiMapAssignment", build):
            m = int(r["UiMapID"])
            if kinds.get(m) == "3" and m not in self.box and r["OrderIndex"] == "0":
                x0, y0, x1, y1 = (float(r[f"Region_{i}"]) for i in (0, 1, 3, 4))
                self.box[m] = (int(r["MapID"]), x0, y0, x1, y1)
                if r["AreaID"] != "0":
                    self.area[int(r["AreaID"])] = m
        self.by_name = {self.name[m].lower(): m for m in self.box}
        self.marks = collections.defaultdict(list)

    def size(self, m):
        _, x0, y0, x1, y1 = self.box[m]
        return y1 - y0, x1 - x0

    def share(self, m, x, y):
        """The world's x runs north and y runs west; a map starts at its top left corner."""
        _, x0, y0, x1, y1 = self.box[m]
        return (y1 - y) / (y1 - y0), (x1 - x) / (x1 - x0)

    def around(self, world, x, y):
        found = []
        for m, (w, x0, y0, x1, y1) in self.box.items():
            if w == world and m <= OLD and x0 <= x <= x1 and y0 <= y <= y1:
                found.append(((x1 - x0) * (y1 - y0), m))
        return [m for _, m in sorted(found)]

    # The maps are rectangles and overlap: Ratchet lies on the map of Durotar too. No table of the client says where
    # one zone ends, so a spot belongs to the zone of the places round it that somebody has named. Against 49,860
    # creatures whose zone is known, the smallest map alone is wrong for 28 of a hundred, this for one in two hundred.
    NEAR = 5
    CELL = 250

    def place(self, m, u, v):
        """A share of a map as a spot of the world."""
        world, x0, y0, x1, y1 = self.box[m]
        return world, x1 - v * (x1 - x0), y1 - u * (y1 - y0)

    def mark(self, m, world, x, y):
        self.marks[world, int(x // self.CELL), int(y // self.CELL)].append((x, y, m))

    def zone(self, world, x, y, wild=False):
        """wild: nothing grows in a city, so what stands at its foot is of the zone round it."""
        inside = [m for m in self.around(world, x, y) if not (wild and m in CITIES)]
        if len(inside) < 2:
            return inside[0] if inside else None
        a, b, near = int(x // self.CELL), int(y // self.CELL), []
        for i in range(a - 3, a + 4):
            for j in range(b - 3, b + 4):
                near += ((math.dist((x, y), (u, v)), m) for u, v, m in self.marks.get((world, i, j), ()) if m in inside)
        weight = collections.Counter()
        for far, m in sorted(near)[: self.NEAR]:
            weight[m] += 1 / (far + 20)
        return weight.most_common(1)[0][0] if weight else inside[0]


class Towns:
    """Every map of one client, towns and caves with their own ones too, to turn a spot into yards."""

    def __init__(self, folder, build):
        self.parts = collections.defaultdict(list)
        for r in table(folder, "UiMapAssignment", build):
            x0, y0, x1, y1 = (float(r[f"Region_{i}"]) for i in (0, 1, 3, 4))
            u0, v0, u1, v1 = (float(r[k]) for k in ("UiMin_0", "UiMin_1", "UiMax_0", "UiMax_1"))
            if x1 > x0 and y1 > y0:
                self.parts[int(r["UiMapID"])].append((int(r["MapID"]), x0, y0, x1, y1, u0, v0, u1, v1))

    def places(self, m, x, y):
        for world, x0, y0, x1, y1, u0, v0, u1, v1 in self.parts.get(m, ()):
            if u0 <= x <= u1 and v0 <= y <= v1:
                yield world, x1 - (y - v0) / (v1 - v0) * (x1 - x0), y1 - (x - u0) / (u1 - u0) * (y1 - y0)


def landmarks(folder, zones):
    """Spots whose zone somebody has written down: everything AllTheThings gives a place to. Veins and plants, whose
    lists carry the zone's name, are added by `nodes`."""
    maps = att_maps(folder)
    for path in sorted((folder / "att").rglob("*.lua")):
        if ".config" in path.parts:
            continue
        for x, y, name in re.findall(r"\{\s*([\d.]+),\s*([\d.]+),\s*MAP\.([A-Z0-9_]+)\s*\}", path.read_text(encoding="utf-8")):
            m = maps.get(name)
            if m in zones.box and m <= OLD:
                zones.mark(m, *zones.place(m, float(x) / 100, float(y) / 100))


SPELLED = {"stranglehorn vale": "stranglethorn vale", "swamp of sorrow": "swamp of sorrows"}


def digits():
    chars = [chr(c) for c in range(35, 127) if c not in (92, 124)]
    return chars


CHARS = digits()


def pack1(n):
    return CHARS[max(0, min(89, round(n)))]


def pack2(n):
    n = max(0, min(8099, round(n)))
    return CHARS[n // 90] + CHARS[n % 90]


def spot(x, y):
    return pack2(x * 8099) + pack2(y * 8099)


# Places


def groups(folder, kind):
    """Spawns that share one list of what can be there: { guid: (name, [(entry, share)], how often one is up) }.
    kind: "0" for creatures, "1" for objects. A group that waits for a state of the world is left out."""
    named = {r[0]: r for r in rows(folder, "spawn_group") if r[2] == kind and r[4] == r[5] == "0"}
    lists, members = collections.defaultdict(list), collections.defaultdict(list)
    for r in rows(folder, "spawn_group_entry"):
        if r[0] in named:
            lists[r[0]].append((r[1], int(r[4]) / 100))
    for r in rows(folder, "spawn_group_spawn"):
        if r[0] in named:
            members[r[0]].append(r[1])
    out = {}
    for group, spawns in members.items():
        given = sum(share for _, share in lists[group])
        free = sum(1 for _, share in lists[group] if not share)
        # An entry without a chance of its own takes its part of what the others leave.
        entries = [(e, share or max(0, 1 - given) / free) for e, share in lists[group]]
        most = int(named[group][3])
        for guid in spawns:
            out[guid] = (named[group][1], entries, min(1, most / len(spawns)) if most else 1)
    return out


def pool_shares(pool_of):
    """The chance of each object when the pool picks one. Several can have a set chance."""
    free, given = collections.Counter(), collections.Counter()
    for pool, chance in pool_of.values():
        if chance:
            given[pool] += chance
        else:
            free[pool] += 1
    return {
        guid: (chance or max(0, 100 - given[pool]) / free[pool]) / 100
        for guid, (pool, chance) in pool_of.items()
    }


def nodes(folder, zones):
    """{ map: { "ore"/"herb": [(x, y, {item: chance})] } } and how many of each item are up at a time."""
    wanted = {}
    skills = {int(r["ID"]): r for r in table(folder, "Lock", FOREVER)}
    need, templates = collections.defaultdict(set), {}
    for r in rows(folder, "gameobject_template"):
        name = r[3]
        if name.startswith("Ooze Covered "):
            name = name[13:]
        if name in ("Small Thorium Vein", "Rich Thorium Vein"):
            name = "Thorium Vein"
        templates[r[0]] = (r[3], name)
    names = {n: ("ore", i) for i, n in ORE.items()} | {n: ("herb", i) for i, n in HERB.items()}
    for r in rows(folder, "gameobject_template"):
        if templates[r[0]][1] in names:
            wanted[r[0]] = names[templates[r[0]][1]]
            lock = skills.get(int(r[8]))
            if lock and "Zul'Gurub" not in r[3]:
                need[wanted[r[0]][1]].add(int(lock["Skill_0"]))
                wanted[r[0]] += (int(lock["Skill_0"]),)
    many = collections.defaultdict(list)
    for guid, entry in rows(folder, "gameobject_spawn_entry"):
        many[guid].append(entry)
    grouped = groups(folder, "1")
    pool_of = {r[0]: (r[1], float(r[2])) for r in rows(folder, "pool_gameobject")}
    pools = {r[0]: (int(r[1]), r[2]) for r in rows(folder, "pool_template")}
    mother = {r[0]: (r[1], float(r[2])) for r in rows(folder, "pool_pool")}
    shares = pool_shares(pool_of)
    children = collections.Counter(top for top, _ in mother.values())

    def named_in(text, inside):
        text = text.lower()
        for wrong, right in SPELLED.items():
            text = text.replace(wrong, right)
        for name, m in zones.by_name.items():
            if name in text and m in inside:
                return m

    def zone_of(guid, pool, world, x, y):
        inside = zones.around(world, x, y)
        if guid in grouped:
            return named_in(grouped[guid][0], inside)
        seen = set()
        while pool and pool not in seen:
            seen.add(pool)
            m = named_in(pools[pool][1] if pool in pools else "", inside)
            if m:
                return m
            pool = mother[pool][0] if pool in mother else None
        return None

    def often(guid):
        """The share of the time in which this object is up: its chance in its pool, and the pool's in the one above."""
        if guid not in pool_of:
            return grouped[guid][2] if guid in grouped else 1.0
        pool = pool_of[guid][0]
        limit = pools[pool][0] if pool in pools else 1
        up = min(1.0, shares[guid] * limit)
        while pool in mother:
            pool, _ = mother[pool]
            limit = pools[pool][0] if pool in pools else 1
            up *= min(1.0, limit / max(1, children[pool]))
        return up

    places = collections.defaultdict(lambda: collections.defaultdict(dict))
    up = collections.defaultdict(collections.Counter)
    lost = []
    for r in rows(folder, "gameobject"):
        guid, world, x, y = r[0], int(r[2]), float(r[4]), float(r[5])
        if r[1] == "0" and not many[guid] and guid in grouped:
            entries = [e for e in grouped[guid][1] if e[0] in wanted]
        else:
            entries = [e for e in ([r[1]] if r[1] != "0" else many[guid]) if e in wanted]
            entries = [(e, 1 / len(entries)) for e in entries]
        if not entries or world not in (0, 1):
            continue
        m = zone_of(guid, pool_of.get(guid, (None, 0))[0], world, x, y)
        if not m:
            lost.append((guid, world, x, y, entries))
            continue
        zones.mark(m, world, x, y)
        put(places, up, zones, m, x, y, entries, wanted, often(guid))
    for guid, world, x, y, entries in lost:  # the few without a zone in their pool's name
        m = zones.zone(world, x, y, True)
        if m:
            put(places, up, zones, m, x, y, entries, wanted, often(guid))
    skill = {item: min(s) for item, s in need.items()}
    for spots in (kinds[k] for kinds in places.values() for k in kinds):
        for items in spots.values():
            for item, more in [key for key in items if isinstance(key, tuple)]:
                share = items.pop((item, more))
                items[item if more <= skill[item] else (item, more)] += share
    rich = {int(entry): kept[2] for entry, kept in wanted.items() if len(kept) > 2 and kept[2] > skill[kept[1]]}
    return places, up, skill, {int(entry): kept[1] for entry, kept in wanted.items()}, rich


OFFSETS = sorted(((a, b) for a in range(-3, 4) for b in range(-3, 4)), key=lambda d: (math.hypot(*d), d))


def spot_key(spots, x, y):
    # Veins of several ores in one place are one object each, a few inches apart.
    key = round(x), round(y)
    for dx, dy in OFFSETS:
        near = key[0] + dx, key[1] + dy
        if near in spots:
            return near
    return key


def put(places, up, zones, m, x, y, entries, wanted, often):
    for entry, share in entries:
        kind, item, *need = wanted[entry]
        key = spot_key(places[m][kind], x, y)
        spots = places[m][kind].setdefault(key, collections.Counter())
        spots[(item, need[0]) if need else item] += often * share
        up[m][item] += often * share


def met(zones, places, up, objects, rich, seen, ores, openings=(), reports=None):
    """Add missing places and return the material and skill players saw at each spot."""
    count, total, near = collections.Counter(), collections.defaultdict(list), collections.defaultdict(list)
    records = set()
    for m, kinds in places.items():
        for kind, spots in kinds.items():
            for (x, y), items in spots.items():
                for i, often in items.items():
                    item = i[0] if isinstance(i, tuple) else i
                    near[m, i].append(((x, y), (x, y)))
                    total[item].append(often)
                    total[kind].append(often)
    # Keep the original anchor of each recording. All later builds use the same nearest-neighbour index.
    def batches():
        for batch in (seen.nodes, *openings):
            for key, spots in sorted(batch.items()):
                yield key, spots, False
        for key, spots in sorted((reports or {}).items()):
            yield key, spots, True

    for (m, entry), spots, seed in batches():
        if entry not in objects or m not in zones.box or m in CITIES:
            continue
        item = objects[entry]
        kind = "ore" if item in ores else "herb"
        # How often one is up there nobody has counted: as often as elsewhere.
        shares = total[item] or total[kind]
        often = sum(shares) / len(shares)
        material = (item, rich[entry]) if entry in rich else item
        candidates = near[m, material]
        if seed and not candidates:
            continue  # The seed alone cannot introduce a material or a higher skill to a zone.
        for u, v in sorted(set(spots)):
            if not (0 < u < 1 and 0 < v < 1):
                continue
            _, x, y = zones.place(m, u, v)
            distance, key = min(((math.dist((x, y), q), k) for q, k in candidates), default=(math.inf, None))
            if distance <= SAME:
                count["known"] += 1
            else:
                key = spot_key(places[m][kind], x, y)
                items = places[m][kind].setdefault(key, collections.Counter())
                # When a rich and a small vein share a spot, keep both skills. Only one can be up.
                other = next((i for i in items if (i[0] if isinstance(i, tuple) else i) == item), None)
                if other is not None:
                    items[other] /= 2
                    items[material] = items[other]
                else:
                    # An extra alternative at one spot cannot put more than one plant or vein there.
                    items[material] = often
                    # The seed gives no count of simultaneous spawns. Keep the existing zone estimate.
                    if not seed:
                        up[m][item] += often
                    total_here = sum(items.values())
                    if total_here > 1:
                        for candidate, weight in items.items():
                            base = candidate[0] if isinstance(candidate, tuple) else candidate
                            items[candidate] = weight / total_here
                            if not seed:
                                up[m][base] -= weight - items[candidate]
                # Compare recordings before rounding to yards, or a place on the edge of SAME can disappear.
                candidates.append(((x, y), key))
                count["new zones" if m > OLD else "old zones"] += 1
            records.add((m, key, material))
    print(f"veins and plants players met: {dict(count)}")
    return records


HIDDEN = {"Unseen"}  # invisible to most players


def cloth(folder, zones):
    """Ordinary enemies that drop cloth: { map: { item: ([(x, y)], chance, lowest level, highest level) } }."""
    share = collections.defaultdict(list)
    for r in rows(folder, "reference_loot_template"):
        share[int(r[0])].append(r)
    drops = collections.defaultdict(dict)

    def add(entry, item, chance):
        if item in CLOTH and chance > 0:
            drops[entry][item] = drops[entry].get(item, 0) + chance

    for r in rows(folder, "creature_loot_template"):
        chance, least = abs(float(r[2])), int(float(r[4]))
        if least < 0:
            group = share.get(-least, [])
            for g in group:
                if int(g[1]) in CLOTH and int(float(g[4])) > 0:
                    rest = [x for x in group if x[3] == g[3]]
                    own = abs(float(g[2])) or 100 / max(1, len(rest))
                    add(int(r[0]), int(g[1]), chance * own / 100)
        else:
            add(int(r[0]), int(r[1]), chance)
    columns = columns_of(folder, "creature_template")
    at = {n: columns.index(n) for n in ("Entry", "Name", "MinLevel", "MaxLevel", "Rank", "LootId", "Faction")}
    npc = {r[at["Entry"]]: r for r in rows(folder, "creature_template")}
    foes = foes_of(folder)
    out = collections.defaultdict(lambda: collections.defaultdict(lambda: [[], [], 99, 0]))
    several = collections.defaultdict(list)
    for r in rows(folder, "creature_spawn_entry"):
        several[r[0]].append(r[1])
    for guid, (_, entries, _) in groups(folder, "0").items():
        several[guid] = several[guid] or [e for e, _ in entries]
    for r in rows(folder, "creature"):
        world, x, y = int(r[2]), float(r[4]), float(r[5])
        entry = r[1] if r[1] != "0" else (several[r[0]] or ["0"])[0]
        who = npc.get(entry)
        if world not in (0, 1) or not who or who[at["Rank"]] != "0" or who[at["Faction"]] not in foes or who[at["Name"]] in HIDDEN:
            continue
        for item, chance in drops.get(int(who[at["LootId"]]), {}).items():
            if chance >= CLOTH_CHANCE:
                m = zones.zone(world, x, y)
                # Enemies round a city fall into its map; nobody farms there.
                if m and m not in CITIES:
                    e = out[m][item]
                    e[0].append((x, y))
                    e[1].append(chance)
                    e[2] = min(e[2], int(who[at["MinLevel"]]))
                    e[3] = max(e[3], int(who[at["MaxLevel"]]))
    return out


def foes_of(folder):
    """The factions both sides may fight and no town belongs to: guards and townspeople carry cloth too."""
    out = set()
    for r in table(folder, "FactionTemplate", FOREVER):
        group, friends = int(r["FactionGroup"]), int(r["FriendGroup"])
        if not group & 7 and not friends & 7:
            out.add(r["ID"])
    return out


def boxes(folder, zones):
    """The mailboxes and the auctioneers of each map, by the side that can use them."""
    columns = columns_of(folder, "creature_template")
    at = {n: columns.index(n) for n in ("Entry", "NpcFlags", "Faction")}
    sides, served, sells = side_of(folder), {}, set()
    for r in rows(folder, "creature_template"):
        flags, side = int(r[at["NpcFlags"]]), sides.get(r[at["Faction"]])
        if flags & 4100 and side is not None:  # 4 sells things, 4096 is an auctioneer
            served[r[at["Entry"]]] = side
            if flags & 4096:
                sells.add(r[at["Entry"]])
    people, houses = collections.defaultdict(list), {}
    for r in rows(folder, "creature"):
        if r[1] in served:
            people[int(r[2])].append((float(r[4]), float(r[5]), served[r[1]], r[1] in sells))
    kinds, mail = {r[0]: r[1] for r in rows(folder, "gameobject_template")}, {}

    def add(out, side, world, x, y):
        m = zones.zone(world, x, y)
        spots = out.setdefault(m, {}).setdefault(side or "-", []) if m else []
        # Several mailboxes or auctioneers side by side are one place to go to.
        if m and all(math.dist((x, y), q) > 60 for q in spots):
            spots.append((x, y))

    for world, list_ in people.items():
        for x, y, side, sold in list_:
            if sold:
                add(houses, side, world, x, y)
    for r in rows(folder, "gameobject"):
        if kinds.get(r[1]) == "19":
            world, x, y = int(r[2]), float(r[4]), float(r[5])
            # A mailbox has no side of its own: the merchants round it tell whose town it stands in.
            near = collections.Counter(side for a, b, side, _ in people[world] if math.dist((x, y), (a, b)) < 150)
            add(mail, "" if near["A"] and near["H"] or not near else near.most_common(1)[0][0], world, x, y)
    lines = ["    -- Mailboxes and auctioneers by side (- for both): four characters a spot."]
    for name, out in (("boxes", mail), ("houses", houses)):
        lines.append(f"    {name} = {{")
        for m, by in sorted(out.items()):
            parts = []
            for side, spots in sorted(by.items()):
                text = quote("".join(spot(*zones.share(m, x, y)) for x, y in spots))
                parts.append(f'["-"] = {text}' if side == "-" else f"{side} = {text}")
            lines.append(f"        [{m}] = {{ {', '.join(parts)} }}, -- {zones.name[m]}")
        lines.append("    },")
        print(name, sum(len(s) for by in out.values() for s in by.values()))
    return lines


def columns_of(folder, name):
    """The database's own column names, from the full file: they change between its versions."""
    saved = folder / "columns.json"
    known = json.loads(saved.read_text()) if saved.exists() else {}
    if name not in known:
        names = None
        with gzip.open(folder / "classicdb.sql.gz", "rb") as source:
            for line in source:
                if line.startswith(b"CREATE TABLE `" + name.encode() + b"`"):
                    names = []
                elif names is not None and line.startswith(b"  `"):
                    names.append(line.split(b"`")[1].decode())
                elif names is not None and line.startswith(b")"):
                    break
        known[name] = names
        saved.write_text(json.dumps(known))
    return known[name]


# Loops


def runner():
    from lupa.lua51 import LuaRuntime

    lua = LuaRuntime(unpack_returned_tuples=True, register_eval=False)
    lua.execute("ForeverFlip = {}")
    lua.execute(ROUTE.read_text(encoding="utf-8"))
    return lua, lua.eval(
        """function(text, wide, high, kinds)
            local R, want = ForeverFlip.FarmRoute, nil
            if kinds then want = function(k) return kinds[k] end end
            local stops = R.stops(R.places(text, wide, high), want)
            if #stops < R.LEAST then return nil, 0, 0 end
            local way = R.rank(R.loop(stops))
            return R.packLoop(way, wide, high), #way, R.length(way)
        end"""
    )


def loop(job):
    name, text, wide, high, kinds = job
    lua, run = runner()
    packed, stops, length = run(text, wide, high, lua.table_from({k: True for k in kinds}) if kinds else None)
    return name, packed, stops, length


def quote(text):
    return '"' + text.replace("\\", "\\\\").replace('"', '\\"') + '"'


def forever(folder, players):
    zones = Zones(folder, FOREVER)
    landmarks(folder, zones)
    found, up, skill, seen, rich = nodes(folder, zones)
    enemies = cloth(folder, zones)
    grows, now, objects = att_places(folder, zones)
    seen.update(objects)
    skill.update(now)
    ores = set(ORE) | new_ore(folder)
    locks = {int(r["ID"]): r for r in table(folder, "Lock", FOREVER)}
    checked, containers = make_forever.skills(folder, locks, seen, rich, skill, ores)
    if missing := set(seen.values()) - skill.keys():
        raise ValueError(f"No gathering skill for {sorted(missing)}")
    openings, amounts, samples = make_forever.loot(folder, zones, seen, checked, HERB, enemies, CLOTH_CHANCE)
    reports = make_gather.forever(folder, checked, seen, rich, ores, zones, CITIES)
    records = met(zones, found, up, seen, rich, players, ores, openings, reports)
    observed = make_forever.nearby(folder, zones, seen, checked, ores)
    nearby = make_forever.corroborate(zones, found, seen, rich, ores, observed) - records
    print("Additional nearby sightings:", len(nearby))
    flights = make_forever.flights(folder)
    examples = make_gather.examples(folder, zones, table(folder, "Item", FOREVER), table(folder, "ItemSparse", FOREVER))
    jobs, zone_lines, counted = [], {}, collections.Counter()
    for m in sorted(set(found) | set(enemies) | set(grows)):
        wide, high = zones.size(m)
        entry = {"text": {}, "kinds": {}}
        for kind in ("ore", "herb"):
            spots = found.get(m, {}).get(kind, {})
            kinds, text = [], []
            for (x, y), items in sorted(spots.items()):
                total = sum(items.values()) or 1
                shares = []
                for i, v in items.items():
                    key = (m, (x, y), i)
                    mark = "+" if key in records else "?" if key in nearby else ""
                    shares.append((round(100 * v / total), i if isinstance(i, tuple) else (i, 0), mark))
                shares.sort(reverse=True)
                # Shares in steps of ten keep the number of kinds small.
                name = tuple((i, max(1, round(s / 10)), need, met_here) for s, (i, need), met_here in shares)
                if name not in kinds:
                    kinds.append(name)
                sx, sy = zones.share(m, x, y)
                text.append(spot(sx, sy) + pack1(kinds.index(name)))
                counted[kind] += 1
            if len(kinds) > 89:
                raise SystemExit(f"{zones.name[m]}: {len(kinds)} kinds of place, 89 fit")
            entry["text"][kind], entry["kinds"][kind] = "".join(text), kinds
            for item in sorted({i for k in kinds for i, *_ in k} - RARE):
                has = {n for n, k in enumerate(kinds) if any(i == item for i, *_ in k)}
                if sum(1 for t in text if CHARS.index(t[4]) in has) >= LEAST:
                    jobs.append(((m, str(item)), entry["text"][kind], wide, high, has))
            if len(text) >= LEAST:
                jobs.append(((m, kind), entry["text"][kind], wide, high, None))
        if entry["text"]["ore"] and entry["text"]["herb"]:
            jobs.append(((m, "both"), entry["text"]["ore"] + entry["text"]["herb"], wide, high, None))
        for item, (spots, chances, low, top) in sorted(enemies.get(m, {}).items()):
            if len(spots) >= CLOTH_LEAST:
                text = "".join(spot(*zones.share(m, x, y)) + pack1(0) for x, y in spots)
                counted["cloth"] += len(spots)
                entry.setdefault("cloth", {})[item] = (len(spots), round(sum(chances) / len(chances)), low, top)
                jobs.append(((m, str(item)), text, wide, high, None))
        zone_lines[m] = entry
    with ProcessPoolExecutor() as pool:
        loops = collections.defaultdict(dict)
        longest = 0
        for (m, name), packed, stops, length in pool.map(loop, jobs, chunksize=4):
            if not packed:
                continue  # Nearby places can all belong to one stop. Leave them on the map.
            loops[m][name] = packed
            counted["stops"] += stops
            longest = max(longest, stops)
    out = [
        "-- Where ore and herbs grow and which enemies carry cloth in WoW Forever, with the loops through them.",
        "-- Written by tools/make_places.py from CMaNGOS classic-db (GPL-3.0), AllTheThings (MIT) and what players",
        "-- recorded for forever-db, ForeverDB.net and VoidLayer (GPL-3.0). Positions, skills, yields and flight times adapted",
        "-- from Efficient Games (https://efficient.games), CC BY 4.0 (https://creativecommons.org/licenses/by/4.0/). See NOTICE.md.",
        *opening("PlacesForever.lua"),
        "-- skill: what a vein or plant needs. kinds: the materials of a place, how many times in ten each comes up, and the",
        f"-- skill when this one needs more, as a rich vein does. A + means players recorded this kind within {SAME} yards.",
        "-- ore, herb: five characters a place (FarmRoute.places). loops: seven a stop (FarmRoute.unpackLoop).",
        "-- up: how many are there at a time. grows: seen in this zone, places unknown.",
        "F.Static.places = {",
        f'    date = "{(folder / "read.txt").read_text().strip()}",',
        "    skill = { " + ", ".join(f"[{i}] = {s}" for i, s in sorted(skill.items())) + " },",
        "    containers = { " + ", ".join(f"[{i}] = true" for i in sorted(containers)) + " },",
        "    herbYield = { " + ", ".join(f"[{i}] = {n}" for i, n in sorted(amounts.items())) + " },",
        "    flights = { " + ", ".join(f'["{k}"] = {v:g}' for k, v in sorted(flights.items())) + " },",
        *listed("ore", set(seen.values()) & ores),
        *listed("herb", set(seen.values()) - ores),
        *objects_of(seen),
        "    rich = { " + ", ".join(f"[{e}] = {n}" for e, n in sorted(rich.items())) + " }, -- what a rich vein needs",
        "    -- The map of each area: Questie names its places by area.",
        "    areas = { " + ", ".join(f"[{a}] = {m}" for a, m in sorted(zones.area.items())) + " },",
        *activities(examples),
        *boxes(folder, zones),
        "    zones = {",
    ]
    for m, entry in zone_lines.items():
        wide, high = zones.size(m)
        out.append(f"        [{m}] = {{ -- {zones.name[m]}")
        out.append(f"            wide = {round(wide)}, high = {round(high)},")
        for kind in ("ore", "herb"):
            if entry["text"][kind]:
                names = ", ".join(quote(" ".join(f"{i}:{s}" + (f":{need}" if need else "") + recorded
                                                 for i, s, need, recorded in k)) for k in entry["kinds"][kind])
                out.append(f"            {kind} = {quote(entry['text'][kind])},")
                out.append(f"            {kind}Kinds = {{ {names} }},")
        ups = {i: v for i, v in up.get(m, {}).items() if i not in RARE}
        if ups:
            out.append("            up = { " + ", ".join(f"[{i}] = {max(1, round(v))}" for i, v in sorted(ups.items())) + " },")
        if entry.get("cloth"):
            out.append("            cloth = {")
            for i, (n, chance, low, top) in entry["cloth"].items():
                sample = f", kills = {samples[m, i]}" if (m, i) in samples else ""
                out.append(f"                [{i}] = {{ n = {n}, chance = {chance}, low = {low}, top = {top}{sample} }},")
            out.append("            },")
        there = {i for kind in ("ore", "herb") for k in entry["kinds"][kind] for i, *_ in k}
        more = sorted(grows.get(m, set()) - there)
        if more:
            out.append("            grows = { " + ", ".join(map(str, more)) + " },")
        if loops[m]:
            out.append("            loops = {")
            for name, packed in sorted(loops[m].items()):
                key = f"[{name}]" if name.isdigit() else name
                out.append(f"                {key} = {quote(packed)},")
            out.append("            },")
        out.append("        },")
    out += ["    },", "}"]
    write("PlacesForever.lua", out)
    print(dict(counted), "zones", len(zone_lines), "loops", sum(map(len, loops.values())), "longest", longest)
    return zones


def activities(examples):
    def encode(value):
        return quote(value) if isinstance(value, str) else str(value)

    lines = ["    activities = {"]
    for m, by in sorted(examples.items()):
        entries = [f"{kind} = {{ " + ", ".join(map(encode, items)) + " }" for kind, items in sorted(by.items())]
        lines.append(f"        [{m}] = {{ " + ", ".join(entries) + " },")
    return lines + ["    },"]


def listed(name, items):
    return [f"    {name}Items = {{ " + ", ".join(map(str, sorted(items))) + " },"]


def objects_of(seen):
    """The game's number of a vein or plant, and the material it is there for."""
    return ["    objects = { " + ", ".join(f"[{e}] = {i}" for e, i in sorted(seen.items())) + " },"]


def new_ore(folder):
    text = (folder / "att" / "professions" / "mining.lua").read_text(encoding="utf-8")
    return {int(i) for i in re.findall(r"^\s*(\d+),?\s*-- .* Ore\b", text, re.M)}


# Retail's zones of Midnight, by the names AllTheThings has for them.
MIDNIGHT = {"EVERSONG_WOODS": 2395, "VOIDSTORM": 2405, "HARANDAR": 2413, "ZULAMAN": 2437, "THE_COILED_ISLE": 2512}


RETAIL_CLOTH = ((236963, 236965), (237015, 237016), (237017, 237018))  # Midnight's, in both qualities


def retail_nodes(folder, zones):
    current = make_retail.today
    root = folder / "att-retail"
    constants = current((root / "maps.lua").read_text(encoding="utf-8"))
    maps = {name: int(number) for name, number in
            re.findall(r"^\s*([A-Z][A-Z0-9_.]+)\s*=\s*(\d+)", constants, re.M)}
    parents = {int(r["ID"]): int(r["ParentUiMapID"]) for r in table(folder, "UiMap", RETAIL)
               if r["Type"] == "3" and r["System"] == "0"}
    allowed = parents.keys() & zones.box.keys()
    allowed -= make_retail.CHANGED | make_retail.CLOSED | make_retail.UNSURE | make_retail.CITIES.keys()
    allowed -= {2393, 2112, 2339, *range(1411, 1459)}
    classes = {int(r["ID"]): r["SubclassID"] for r in table(folder, "Item", RETAIL) if r["ClassID"] == "7"}
    items = {int(r["ID"]): r["Display_lang"] for r in table(folder, "ItemSparse", RETAIL) if r["Bonding"] == "0"}
    grows, objects, plants = collections.defaultdict(set), {}, {}
    kinds, names, qualities = {}, {}, collections.defaultdict(dict)
    entries = []
    for job, kind, subclass in (("mining", "ore", "7"), ("herbalism", "herb", "9")):
        text = current((root / f"{job}.lua").read_text(encoding="utf-8"))
        for m in re.finditer(r"^\s*o\((\d+),\s*\{[ \t]*--[ \t]*([^\n]*)", text, re.M):
            body = block(text, text.index("{", m.start()))
            area = re.search(r"\bmaps\s*=\s*\{(.*?)\}", body, re.S)
            gives = re.search(r"\bgather\((.*?)\)", body, re.S)
            if not area or not gives or "REMOVED_" in body:
                continue
            ids = {maps.get(n) for n in re.findall(r"\b[A-Z][A-Z_0-9.]+\b", re.sub(r"--[^\n]*", "", area[1]))}
            name = m[2].strip()
            planted = name.startswith(("Transplanted ", "Self-Grown "))
            active = ids & allowed
            if not active and not planted:
                continue
            first = re.match(r"\s*\{?\s*(\d+)", gives[1])
            item = int(first[1]) if first else None
            if classes.get(item) != subclass or not items.get(item):
                continue
            material = items[item]
            if material.removesuffix(" Ore") not in name:
                continue
            for number, stars in re.findall(r"^\s*(\d+),?[ \t]*--[ \t]*[^+\n]+?(\++)[ \t]*$", gives[1], re.M):
                number = int(number)
                if classes.get(number) == subclass and items.get(number) == material:
                    if qualities[material].setdefault(len(stars), number) != number:
                        raise ValueError(f"Conflicting quality for {material}")
            entries.append((int(m[1]), name, item, kind, active, planted))
    second, third = dict(RETAIL_CLOTH), {}
    for entry, name, item, kind, active, planted in entries:
        grades = qualities.get(items[item])
        if grades:
            if 1 not in grades or item not in grades.values():
                continue
            item = grades[1]
            for rank, target in ((2, second), (3, third)):
                if rank in grades:
                    target[item] = grades[rank]
        kinds[item] = kind
        if planted:
            plants[entry] = item
            continue
        if objects.setdefault(entry, item) != item:
            raise ValueError(f"Conflicting object {entry}")
        for z in active:
            grows[z].add(item)
            key = z, kind, name
            if names.setdefault(key, item) != item:
                raise ValueError(f"Ambiguous gathering object: {key}")
    child = maps["MAP.MIDNIGHT.SLAYERS_RISE_OUTDOOR"]
    parent = maps["MAP.MIDNIGHT.VOIDSTORM"]
    if child in allowed and parents[child] == parent:
        w, a, b, c, d = zones.box[child]
        world, x, y, xx, yy = zones.box[parent]
        if w == world and x <= a < c <= xx and y <= b < d <= yy:
            for (m, kind, name), item in list(names.items()):
                if m == parent:
                    names.setdefault((child, kind, name), item)
    return grows, second, third, objects, plants, kinds, names


def retail(folder):
    zones = Zones(folder, RETAIL)
    grows, second, third, objects, plants, kinds, names = retail_nodes(folder, zones)
    points = make_gather.retail(folder, zones, names, SAME)
    located = {m for m, _ in points}
    for (m, _), spots in points.items():
        grows[m].update(item for _, _, item in spots)
    out = [
        "-- What grows on Retail and where players have gathered it. A + marks a reported place.",
        "-- Written by tools/make_places.py from AllTheThings (MIT) and VoidLayer (GPL-3.0). See NOTICE.md.",
        *opening("PlacesRetail.lua"),
        "-- second: the same material in the better quality.",
        "F.Static.places = {",
        f'    date = "{(folder / "read.txt").read_text().strip()}",',
        "    skill = {},",
        "    second = { " + ", ".join(f"[{a}] = {b}" for a, b in sorted(second.items())) + " },",
        "    third = { " + ", ".join(f"[{a}] = {b}" for a, b in sorted(third.items())) + " },",
        "    planted = { " + ", ".join(f"[{e}] = {i}" for e, i in sorted(plants.items())) + " },",
        "    clothItems = { " + ", ".join(str(a) for a, _ in RETAIL_CLOTH) + " }, -- from enemies all over Midnight",
        *listed("ore", {i for i, k in kinds.items() if k == "ore"}),
        *listed("herb", {i for i, k in kinds.items() if k == "herb"}),
        *objects_of(objects),
        *activities(make_gather.journal(zones, lambda name: table(folder, name, RETAIL))),
        "    regions = {",
    ]
    for m in sorted(grows.keys() - located):
        wide, high = zones.size(m)
        ids = ", ".join(map(str, sorted(grows[m])))
        out.append(f"        [{m}] = {{ wide = {round(wide)}, high = {round(high)}, grows = {{ {ids} }} }},")
    out.extend(["    },", "    zones = {"])
    for m in sorted(located):
        items = grows[m]
        wide, high = zones.size(m)
        out.append(f"        [{m}] = {{ -- {zones.name[m]}")
        out.append(f"            wide = {round(wide)}, high = {round(high)},")
        out.append("            grows = { " + ", ".join(map(str, sorted(items))) + " },")
        for kind in ("ore", "herb"):
            spots = points.get((m, kind))
            if not spots:
                continue
            ids = sorted({item for _, _, item in spots})
            # FarmTrip.match scans south to north. Variants of one material have the same two qualities.
            text = "".join(spot(u, v) + pack1(ids.index(item)) for u, v, item in sorted(spots, key=lambda p: -p[1]))
            labels = ", ".join(quote(f"{i}:10+") for i in ids)
            out.append(f"            {kind} = {quote(text)},")
            out.append(f"            {kind}Kinds = {{ {labels} }},")
        out.append("        },")
    write("PlacesRetail.lua", out + ["    },", "}"])
    print("zones", len(grows), "objects", len(objects), "materials", len(kinds))
    items = sold(folder, RETAIL)
    write_traders("TradersRetail.lua", make_retail.merchants(folder, items, side_of(folder, RETAIL), Towns(folder, RETAIL)), items, [
        "-- Which merchant of Retail sells what for plain gold, where he stands and what it costs.",
        "-- Written by tools/make_places.py from AllTheThings (MIT) and the client's own item prices; see NOTICE.md.",
        "-- tools/make_retail.py says what is left out and what counts as seen.",
    ])


def opening(name):
    """The first lines of code. The addon's file list names the lists of both games, and each client keeps its own."""
    other = "" if name.endswith("Forever.lua") else "not "
    return [
        "local F = ForeverFlip",
        "-- The game still runs on the file list of 0x40b2 until a restart. That list has no Compat yet here, and names only the",
        "-- files of the running game.",
        f"if F.Compat and {other}F.Compat.isRetail() then",
        "    return",
        "end",
        "F.Static = F.Static or {}",
    ]


def write(name, lines):
    text = "\n".join(lines) + "\n"
    (DATA / name).write_text(text, encoding="utf-8", newline="\n")
    print(f"{name}: {len(text) // 1024} KB")


# AllTheThings


def att_maps(folder):
    text = (folder / "att" / ".config" / "constants" / "maps.lua").read_text(encoding="utf-8")
    return {n: int(v) for n, v in re.findall(r"^\s*([A-Z0-9_]+)\s*=\s*(\d+)\s*;", text, re.M)}


def block(text, at):
    """The text between the brace at `at` and the one that closes it."""
    depth, quoted, i = 0, None, at
    while i < len(text):
        c = text[i]
        if quoted:
            if c == "\\":
                i += 1
            elif c == quoted:
                quoted = None
        elif c in "\"'":
            quoted = c
        elif text.startswith("--", i):
            i = text.find("\n", i)
            if i < 0:
                break
        elif c == "{":
            depth += 1
        elif c == "}":
            depth -= 1
            if depth == 0:
                return text[at + 1 : i]
        i += 1
    return text[at + 1 :]


def att_places(folder, zones):
    """Which material was seen in which of the new zones, and the skill each vein or plant needs in this game."""
    maps = att_maps(folder)
    prices = {int(r["ID"]) for r in table(folder, "ItemSparse", FOREVER)}
    out, skill, objects = collections.defaultdict(set), {}, {}
    for name, known in (("mining", ORE), ("herbalism", HERB)):
        text = (folder / "att" / "professions" / f"{name}.lua").read_text(encoding="utf-8")
        for m in re.finditer(r"\bo\((\d+),\s*\{[ \t]*--[ \t]*([^\n]*)", text):
            body = block(text, text.index("{", m.start()))
            listed = re.search(r"maps\s*=\s*\{(.*?)\}", body, re.S)
            gives = re.search(r"gather\((.*?)\n\s*\)", body, re.S)
            items = [int(i) for i in re.findall(r"^\s*(\d+)", gives[1], re.M)] if gives else []
            # The first thing on the list is what the vein is there for; a new one is not in our tables yet.
            main = next((i for i in items if i in known or i >= NEW), None)
            if int(m[1]) in (656160, 656161):
                # The two starter plants list just one item on the same line.
                single = re.search(r"gather\((\d+)\)", body)
                main = int(single[1]) if single else None
            if main not in prices or int(m[1]) in make_forever.CONTAINERS:
                continue
            objects[int(m[1])] = main
            if main not in known:
                print(f"new {name}: {main} from {m[2].strip()}")
            need = re.search(r"learnedAt\s*=\s*(\d+)", body)
            if need:
                skill[main] = min(skill.get(main, 999), int(need[1]))
            for zone in re.findall(r"MAP\.([A-Z0-9_]+)", listed[1] if listed else ""):
                if maps.get(zone, 0) > OLD and maps[zone] in zones.box:
                    out[maps[zone]].add(main)
    return out, skill, objects


# Merchants


def side_of(folder, build=FOREVER):
    """{ faction template: "A", "H" or "" } - which side may trade with him; None for an enemy of both."""
    out = {}
    for r in table(folder, "FactionTemplate", build):
        group, enemies = int(r["FactionGroup"]), int(r["EnemyGroup"])
        alliance = not enemies & 2 and not (group & 4 and not group & 2)
        horde = not enemies & 4 and not (group & 2 and not group & 4)
        out[r["ID"]] = None if enemies & 1 or not (alliance or horde) else ("" if alliance and horde else "A" if alliance else "H")
    return out


def sold(folder, build=FOREVER):
    """{ item: (name, price of one, quality, needs a reputation, price of the lot) } of what a player can sell on."""
    out, prices = {}, make_prices.Prices(folder, build, table, build == RETAIL)
    for r in table(folder, "ItemSparse", build):
        lot = prices.of(r) if r["Bonding"] in ("0", "2", "3") and int(r["BuyPrice"]) > 0 and int(r["OverallQualityID"]) > 0 else 0
        if lot:
            price = lot / max(1, int(r["VendorStackCount"]))
            out[int(r["ID"])] = (r["Display_lang"], price, int(r["OverallQualityID"]), r["MinFactionID"] != "0", lot)
    return out


def lots_of(items, goods):
    """The lines of the goods a merchant sells several of at once; items as of sold()."""
    lots = {item: round(items[item][4] / items[item][1]) for item in sorted(goods)}
    return ["    lots = {", *(f"        [{item}] = {n}," for item, n in lots.items() if n > 1), "    },"]


def traders(folder, zones, players):
    items = sold(folder)
    people, *_ = make_merchants.merchants(folder, zones, att_maps(folder), items, side_of(folder), players, rows, columns_of, groups)
    make_forever.confirm(folder, people)
    write_traders("TradersForever.lua", people, items, [
        "-- Which merchant of WoW Forever sells what, where he stands and what it costs.",
        "-- Written by tools/make_places.py from what players recorded for forever-db and ForeverDB.net (GPL-3.0), AllTheThings",
        "-- (MIT), CMaNGOS classic-db (GPL-3.0), VMaNGOS (GPL-2.0 or later) and the client's own item prices; see NOTICE.md.",
        "-- Stock checked against Polestar (GPL-3.0) and Efficient Games (https://efficient.games), adapted under CC BY 4.0",
        "-- (https://creativecommons.org/licenses/by/4.0/). The player's own visit takes precedence.",
    ])


def write_traders(name, people, items, head):
    order = sorted(people)
    number = {e: n for n, e in enumerate(order)}
    goods = collections.defaultdict(list)
    for entry in order:
        for item, kept in people[entry]["goods"].items():
            goods[item].append((number[entry], *kept))
    lines = [
        *head,
        *opening(name),
        "-- npcs: id, side (A, H or - for both), map, spot, name, with ~ before the name of one who walks a long way.",
        "-- goods: the price of one in copper, then two characters for the line of each merchant who never runs out: those",
        "-- in whose window players of this game saw it, and after the ! the rest. Who has only a few stands apart, as the",
        "-- two characters, how many he has, a colon, the minutes until the next one, and the ! where nobody saw it.",
        "-- lots: how many pieces he sells at once, where that is more than one.",
        "F.Static.traders = {",
        "    npcs = {",
    ]
    for entry in order:
        p = people[entry]
        walks = "~" if p["walks"] else ""
        lines.append(f"        {quote(f'{entry} {p["side"] or "-"} {p["map"]} {spot(p["x"], p["y"])} {walks}{p["name"]}')},")
    lines += ["    },", "    goods = {"]
    for item, who in sorted(goods.items()):
        plain = ["".join(pack2(n) for n, limit, _, seen in sorted(who) if not limit and seen == first) for first in (True, False)]
        plain = plain[0] + ("!" + plain[1] if plain[1] else "")
        few = "".join(f" {pack2(n)}{limit}:{round(wait / 60)}{'' if seen else '!'}" for n, limit, wait, seen in sorted(who) if limit)
        lines.append(f"        [{item}] = {quote(f'{items[item][1]:.10g} {plain}{few}')},")
    lines += ["    },", *lots_of(items, goods), "}"]
    write(name, lines)
    print("merchants", len(order), "goods", len(goods), "pairs", sum(map(len, goods.values())))


def main():
    if len(sys.argv) < 3:
        raise SystemExit(__doc__)
    what, folder = sys.argv[1], below(sys.argv[2])
    if what == "fetch":
        fetch(folder)
    elif what == "records":
        make_forever.fetch(folder, get)
        make_gather.fetch(folder, get)
        for name in ("Spell", "SpellName"):
            get(f"https://wago.tools/db2/{name}/csv?build={RETAIL}", folder / f"{name}-{RETAIL}.csv")
    elif what == "forever":
        players = make_seen.Seen(folder)
        traders(folder, forever(folder, players), players)
    elif what == "retail":
        retail(folder)
    else:
        raise SystemExit(__doc__)


if __name__ == "__main__":
    csv.field_size_limit(10**9)
    main()
