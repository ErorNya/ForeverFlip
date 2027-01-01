"""Which merchant of Retail sells what for plain gold, for Data/TradersRetail.lua. Called by tools/make_places.py.

AllTheThings' main list (MIT) is what its players keep of the running game: recipes, clothes and other things worth
collecting, with the merchant and his place. It names only these, so everyday goods are missing here. Every line is
compared with TrinityCore's world database, made apart from it. Nothing of that one is written into the addon's file: a
good counts as seen where both have it at the same merchant in the same place, a good only AllTheThings has is shown as
not seen yet, and a merchant whom the two put in different places is left out.

Left out is what would send a player to somebody he does not meet: merchants of holidays, garrisons, class halls and
covenants, of zones that open only after quests or look different after them (Darnassus has burnt down for everybody who
played on), those a remark of the list ties to a condition, and everybody whose side nobody can tell for certain.

Getting TrinityCore's database needs the program 7z.
"""

import collections
import json
import math
import re
import subprocess
import urllib.request

from make_merchants import LIMITED, NEEDS, Call, Reader, Table

TRINITY = "https://api.github.com/repos/TrinityCore/TrinityCore/releases?per_page=20"
ZONES = "02 - Outdoor Zones/"
NOW = (12, 1, 7)
AGES = {"TBC": 2, "WRATH": 3, "CATA": 4, "MOP": 5, "WOD": 6, "LEGION": 7, "BFA": 8, "SL": 9, "DF": 10, "TWW": 11, "MID": 12, "TLT": 13}
NEEDS = {*NEEDS, "customCollect", "lockCriteria", "sourceAchievements", "pvp", "classes", "questIDs", "altQuests", "sourceQuestNumRequired"}
# The same towns look different, and have other people in them, once a player has done the quests of a later age.
CHANGED = {14, 17, 18, 57, 62, 81, 89, 90, 94, 95, 110, 249, 467, 998}
# Open only after quests, only to some, or never again.
CLOSED = {174, 407, 626, 739, 1355, 1462, 1525, 1536, 1565, 1702, 1970, 2085, 2118, 2151, 2216, 2369, 2472, 2541}
UNSURE = {390}  # the Vale of Eternal Blossoms is attacked from time to time: he may be there or not
THERAMORE = (70, 0.67, 0.49, 0.06)  # map, place, and the share of the map round it that lies in ruins
SOMETIMES = re.compile(r"\bonly\b|controls|not always|requires|must have|different inns", re.I)
WALKS = re.compile(r"\bwalks|\bwalking|travels|pathing", re.I)
NOBODY = (None, "0")  # the second list has only his name
CITIES = {84: "A", 87: "A", 103: "A", 1161: "A", 85: "H", 86: "H", 88: "H", 110: "H", 1165: "H", 463: "H"}
AWAY = 100  # yards: further apart the two lists do not mean the same place
TOWN = 0.03  # of a map: the merchants this near to each other belong to one town
CONDITION = re.compile(r"^\s*--\s*#(if|elseif|else|endif)\b[ \t]*([^\n]*)$", re.I)
VALUE = re.compile(r"'((?:[^'\\]|\\.|'')*)'|([^,()']+)|(\()|(\))")


def holds(words):
    """A condition of AllTheThings' files for the version of today: `AFTER 7.0.3`, `BEFORE TBC`, `NOT ...`."""
    words = words.upper().split()
    if not words:
        return True
    if words[0] == "NOT":
        return not holds(" ".join(words[1:]))
    if words[0] in ("AFTER", "SINCE", "BEFORE"):
        at = words[1] if len(words) > 1 else ""
        version = (AGES[at],) if at in AGES else tuple(int(n) for n in re.findall(r"\d+", at)[:3])
        return bool(version) and (NOW >= version) == (words[0] != "BEFORE")
    return words[0] in ("RETAIL", "MAINLINE", "ANYRETAIL")


def today(text):
    """The file without the lines meant for another version of the game."""
    out, stack = [], []
    for line in text.split("\n"):
        m = CONDITION.match(line)
        word = m and m[1].lower()
        if word == "if":
            stack.append([holds(m[2])] * 2)
        elif word == "elseif" and stack:
            now = not stack[-1][1] and holds(m[2])
            stack[-1] = [now, stack[-1][1] or now]
        elif word == "else" and stack:
            stack[-1] = [not stack[-1][1], True]
        elif word == "endif" and stack:
            stack.pop()
        out.append("" if m or not all(on for on, _ in stack) else line)
    return "\n".join(out)


def gone(timeline):
    """{ "added 5.0.4", "removed 8.0.1" }: whether the last of it that has happened took the thing out."""
    there = True
    for e in timeline.items if isinstance(timeline, Table) else []:
        word = str(e).upper()
        version = tuple(int(n) for n in re.findall(r"\d+", word)[:3])
        if "ADDED" in word:
            there = version <= NOW
        elif "REMOVED" in word or "DELETED" in word:
            there = bool(version) and version > NOW
        elif "CREATED" in word:
            there = False
    return not there


def closed(named):
    return any(k in named for k in NEEDS) or gone(named.get("timeline"))


def own(call):
    """What a call says of itself, without what hangs under it."""
    return {k: v for k, v in call.table.named.items() if k not in ("groups", "g")}


SHARED = ("shareddata", "bubble", "appendgroups", "prependgroups")


def below(call):
    """(what it shares with them, call) of everything directly under a call."""
    if call.name.lower().startswith(SHARED):
        head = call.args[0] if call.args and isinstance(call.args[0], Table) else Table()
        found = [(head.named, e) for t in call.args[1:] for e in (t.items if isinstance(t, Table) else [t])]
    else:
        t = call.table
        found = [({}, e) for e in t.items]
        for inner in (t.named.get("groups"), t.named.get("g")):
            found += [({}, e) for e in (inner.items if isinstance(inner, Table) else [inner])]
    for head, e in found:
        e = Call("", [e]) if isinstance(e, Table) else e
        if isinstance(e, Call):
            yield head, e


def gold(named):
    """The price in copper, None where the list gives none, False for a trade."""
    cost = named.get("cost")
    if isinstance(cost, Table):
        plain = len(cost.items) == 1 and isinstance(cost.items[0], Table) and cost.items[0].items[:1] == ["g"]
        return cost.items[0].items[1] if plain else False
    return cost if isinstance(cost, (int, float)) else None


class Standard:
    """people: { npc: dict(name, spots, side, walks, goods = { item: (limited, price or None) }) }"""

    def __init__(self, folder):
        root, self.people, self.maps, self.unread = folder / "att-standard", {}, {}, 0
        for name, number in re.findall(r"^\s*(?:MAP\.)?([A-Z0-9_]+)\s*=\s*(\d+)", today((folder / "att-retail" / "maps.lua").read_text(encoding="utf-8")), re.M):
            self.maps[name] = int(number)
        for path in sorted(root.rglob("*.lua")):
            text = today(path.read_text(encoding="utf-8"))
            names = {int(n): name.strip() for n, name in re.findall(r"\bn\((\d+),\s*\{?[ \t]*--[ \t]*([^<(\n]+)", text)}
            for m in re.finditer(r"\bn\(VENDORS,", text):
                try:
                    call = Reader(text, m.start()).expression()
                except ValueError:
                    self.unread += 1
                    continue
                self.visit(call, own(call), names)

    def visit(self, call, kept, names):
        for head, e in below(call):
            named = {**kept, **head, **({} if e.name.lower().startswith(SHARED) else own(e))}
            if gone(named.get("timeline")):
                continue
            if e.name == "n" and isinstance(e.id, int) and e.id > 0:
                self.merchant(e, named, names.get(e.id))
            else:
                self.visit(e, named, names)

    def merchant(self, npc, named, name):
        remark = str(named.get("description") or "")
        spots = self.spots(named)
        if closed(named) or not spots or not name or SOMETIMES.search(remark):
            return
        goods = {}
        for item, its in self.goods(npc, {k: v for k, v in named.items() if k == "cost"}):
            if not closed(its) and gold(its) is not False and not SOMETIMES.search(str(its.get("description") or "")):
                goods[item] = (bool(its.get("isLimited")), gold(its))
        races = str(named.get("races", ""))
        side = "A" if "ALLIANCE" in races else "H" if "HORDE" in races else ""
        mine = self.people.setdefault(npc.id, dict(name=name, spots=spots, side=side, walks=bool(WALKS.search(remark)), goods={}))
        mine["goods"].update(goods)

    def goods(self, call, kept):
        for head, e in below(call):
            named = {**kept, **head, **({} if e.name.lower().startswith(SHARED) else own(e))}
            if e.name in ("i", "toy", "ig") and isinstance(e.id, int):
                yield e.id, named
            elif not (e.name in ("i", "toy", "ig", "n", "q", "o", "ach") and isinstance(e.id, int) and e.id > 0):
                yield from self.goods(e, {k: v for k, v in named.items() if k not in ("coord", "coords", "races", "description")})

    def spots(self, named):
        place, out = named.get("coords") or named.get("coord"), []
        for p in (place.items if place.items and isinstance(place.items[0], Table) else [place]) if isinstance(place, Table) else []:
            x, y, zone = (p.items + [None] * 3)[:3]
            zone = self.maps.get(str(zone).split(".")[-1], zone)
            if isinstance(zone, int) and isinstance(x, (int, float)) and isinstance(y, (int, float)):
                out.append((zone, x / 100, y / 100))
        return out


def fetch(folder, get):
    """TrinityCore's newest world database, cut to what it says of the merchants AllTheThings lists."""
    found = json.loads(urllib.request.urlopen(urllib.request.Request(TRINITY, headers={"User-Agent": "make_places"}), timeout=60).read())
    packed = folder / "trinity" / "world.7z"
    get(next(a["browser_download_url"] for r in found for a in r["assets"] if a["name"].startswith(f"TDB_full_{NOW[0]}")), packed)
    compare(folder, packed)


def compare(folder, packed):
    """Writes { npc: dict(name, faction, goods = { item: sold for plain gold }, at = [(world, x, y)]) }."""
    out = {str(n): dict(name=None, faction=None, goods={}, at=[]) for n in Standard(folder).people}
    world = subprocess.Popen(["7z", "x", "-so", str(packed), "*world*"], stdout=subprocess.PIPE, stderr=subprocess.DEVNULL)
    columns, making, filling = collections.defaultdict(list), None, None
    for line in world.stdout:
        if line.startswith(b"CREATE TABLE `"):
            making = line.split(b"`")[1].decode()
        elif making and line.startswith(b"  `"):
            columns[making].append(line.split(b"`")[1].decode())
        elif line.startswith(b")"):
            making = None
        if line.startswith(b"INSERT INTO `"):
            filling = line.split(b"`")[1].decode()
            line = line[line.index(b"VALUES") + 6 :]
        if filling not in ("npc_vendor", "creature_template", "creature"):
            continue
        row = None
        for m in VALUE.finditer(line.decode("utf-8", "replace")):
            if m[3]:
                row = []
            elif m[4] and row is not None:
                r, row = dict(zip(columns[filling], row)), None
                his = out.get(r["id" if filling == "creature" else "entry"])
                if not his:
                    continue
                if filling == "creature_template":
                    his["name"], his["faction"] = r["name"], r["faction"]
                elif filling == "creature":
                    his["at"].append((int(r["map"]), float(r["position_x"]), float(r["position_y"])))
                elif r["type"] == "1":
                    his["goods"][r["item"]] = r["ExtendedCost"] == "0" and r["PlayerConditionID"] in ("0", "")
            elif row is not None:
                row.append(m[1] if m[1] is not None else m[2].strip())
        if line.rstrip().endswith(b";"):
            filling = None
    (folder / "trinity" / "merchants.json").write_text(json.dumps(out), encoding="utf-8")
    print(f"TrinityCore: {sum(bool(p['goods']) for p in out.values())} of {len(out)} merchants to compare with")


def apart(towns, spot, others):
    """Yards from a spot of a map to the nearest of the places, None where one side has none."""
    found = [math.dist(mine[1:], p[1:]) if mine[0] == p[0] else math.inf for mine in towns.places(*spot) for p in others]
    return min(found) if found else None


def merchants(folder, items, sides, towns, report=print):
    """{ npc: dict(name, side, map, x, y, walks, goods = { item: (limit, 0, seen) }) }, as make_merchants has it."""
    listed, other = Standard(folder), json.loads((folder / "trinity" / "merchants.json").read_text(encoding="utf-8"))
    count, people = collections.Counter(), {}
    for entry, p in sorted(listed.people.items()):
        its = other.get(str(entry)) or dict(name=None, faction=None, goods={}, at=[])
        open_ones = [s for s in p["spots"] if s[0] not in CHANGED | CLOSED and not (s[0] == THERAMORE[0] and math.dist(s[1:], THERAMORE[1:3]) < THERAMORE[3])]
        if not open_ones:
            count["of a place that is closed or changed"] += 1
            continue
        away = {s: apart(towns, s, its["at"]) for s in open_ones}
        place = min(open_ones, key=lambda s: math.inf if away[s] is None else away[s])
        if away[place] is not None and away[place] > AWAY and not p["walks"]:
            count["in another place in the second list"] += 1
            continue
        known = away[place] is not None and place[0] not in UNSURE
        goods = {}
        for item, (few, cost) in p["goods"].items():
            usual = items[item][1] if item in items else 0
            if not usual or items[item][3]:
                count["goods: cannot be sold on"] += 1
            elif cost and min(abs(cost - usual), abs(cost - items[item][4])) > usual * 0.11:
                count["goods: another price"] += 1
            elif its["goods"].get(str(item)) is False:
                count["goods: not for plain gold"] += 1
            else:
                goods[item] = (LIMITED if few else 0, 0, known and str(item) in its["goods"])
        if goods:
            people[entry] = dict(name=p["name"], side=p["side"] or CITIES.get(place[0], ""), map=place[0], x=place[1], y=place[2],
                                 walks=p["walks"], goods=goods, sides=sides.get(its["faction"]) if its["faction"] not in NOBODY else "")
    for entry, p in list(people.items()):
        # AllTheThings names no side where he trades with both. Where the second list has him for one of them, a town of that
        # side has to bear it out.
        if p["side"] or p["sides"] == "":
            continue
        town = {q["side"] for q in people.values() if q["map"] == p["map"] and math.dist((q["x"], q["y"]), (p["x"], p["y"])) < TOWN}
        if p["sides"] and town - {""} == {p["sides"]}:
            p["side"] = p["sides"]
        else:
            count["of a side only one list tells"] += 1
            del people[entry]
    seen = sum(g[2] for p in people.values() for g in p["goods"].values())
    report(f"merchants of Retail: {len(people)}, goods both lists have there: {seen}; unread {listed.unread}; left out: {dict(count)}")
    return people
