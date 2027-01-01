"""Which merchant of WoW Forever sells what: the sources, what each of them proves, and Data/TradersForever.lua.

Called by tools/make_places.py (`forever`), which fetches the sources.

Nobody publishes the game's own list, because it lives on Blizzard's servers. So a merchant's good is taken only when

- a player of this game had it in the merchant's window and it was recorded there (tools/make_seen.py), or
- AllTheThings' list for WoW Forever, which people keep from the running game, has it at this merchant (it names what
  is worth collecting and leaves out everyday goods, so what it does not name proves nothing), or
- two databases of the game of 2006 that were made apart, CMaNGOS and VMaNGOS, both have it there, and somebody has met
  the merchant in this game.

The addon tells the first kind from the rest: what players saw there counts, the rest is shown as not seen yet. What a
merchant's recorded window lacks is left out, unless he has only a few of it: the game hides what has sold out.

Where he stands is asked in the same way. AllTheThings still gives the places of a later Orgrimmar and Stormwind for
some: the spot of the two old databases is taken when they agree and AllTheThings names no place near it. Where players
met him far from there, he stands where they met him.

Left out are goods for which something else than gold is asked or a quest or a reputation is needed, merchants who
come only with an event, serve only officers, are called up by a player or stand in a dungeon or a battleground, and
prices nobody can vouch for: the client's price of an item is what a common merchant asks, and the black market's agents
in Riverglades ask a hundred times more.
"""

import collections
import math
import re
import sqlite3

SAME = 60  # yards: two sources that put him this near to each other mean the same spot
CAPITALS = {1453: "A", 1455: "A", 1457: "A", 1454: "H", 1456: "H", 1458: "H"}
TOWN = 150  # yards round a merchant that tell whose town it is
WALKS = 300  # yards: who walks further than this is somewhere on his way, not at the spot of the list
LIMITED = 1  # AllTheThings says "a few at a time" without a number
BLACK = "Agent of the Black Market"
AWAY = 100  # yards: players met him further from the spot of the lists than this, so the spot is wrong
OFFICERS = range(12777, 12806)  # the merchants of the two halls that only officers of the old ranks may enter
CALLED = re.compile(r"^(Basket|Crate) of |Repair Bot|^Happy Camper$")  # of a camp a player has put up


# AllTheThings' lists are Lua: calls, tables and constants. They are read, never run.

TOKEN = re.compile(
    r"\s+|--\[(=*)\[.*?\]\1\]|--[^\n]*"
    r"|(?P<long>\[(?P<eq>=*)\[.*?\](?P=eq)\])"
    r"|(?P<text>\"(?:[^\"\\\n]|\\.)*\"|'(?:[^'\\\n]|\\.)*')"
    r"|(?P<number>0x[0-9a-fA-F]+|\d+\.?\d*(?:[eE][+-]?\d+)?|\.\d+)"
    r"|(?P<name>[A-Za-z_][A-Za-z_0-9]*)"
    r"|(?P<sign>\.\.\.|\.\.|[=~<>]=|[-+*/%^#<>=(){}\[\];:,.])",
    re.S,
)
OPENS = {"function", "if", "do", "repeat"}


class Call:
    """name(args): `n(4217, { ... })` is a creature with its table, `i(11040)` an item."""

    def __init__(self, name, args):
        self.name, self.args = name, args

    @property
    def id(self):
        return self.args[0] if self.args and isinstance(self.args[0], (int, float)) else None

    @property
    def table(self):
        return next((a for a in self.args if isinstance(a, Table)), Table())

    @property
    def groups(self):
        """What hangs under it: the table itself or its `groups`."""
        t = self.table
        inner = t.named.get("groups") or t.named.get("g")
        return t.items + (inner.items if isinstance(inner, Table) else [])


class Table:
    def __init__(self):
        self.items, self.named = [], {}


class Reader:
    def __init__(self, text, at=0):
        self.text, self.at = text, at
        self.kind = self.value = None
        self.next()

    def next(self):
        while True:
            m = TOKEN.match(self.text, self.at)
            if not m:
                if self.at >= len(self.text):
                    self.kind, self.value = None, None
                    return
                raise ValueError(f"cannot read {self.text[self.at:self.at + 40]!r}")
            self.at = m.end()
            if m.lastgroup and m.lastgroup != "eq":
                self.kind, self.value = m.lastgroup, m[m.lastgroup]
                if self.kind == "long" or m["long"]:
                    self.kind, self.value = "text", m["long"].strip("[]=")
                elif self.kind == "text":
                    self.value = re.sub(r"\\(.)", r"\1", self.value[1:-1])
                return

    def take(self, sign):
        if self.value == sign and self.kind in ("sign", "name"):
            self.next()
            return True
        return False

    def table(self):
        out = Table()
        while not self.take("}"):
            if self.kind is None:
                raise ValueError("a table without an end")
            if self.take("["):
                key = self.expression()
                self.take("]")
                self.take("=")
                out.named[key if not isinstance(key, (Table, Call)) else id(key)] = self.expression()
            else:
                value = self.expression()
                if self.kind == "sign" and self.value == "=" and isinstance(value, str):
                    self.next()
                    out.named[value] = self.expression()
                else:
                    out.items.append(value)
            while self.kind == "sign" and self.value in ",;":
                self.next()
        return out

    def skip(self):
        depth = 1
        while depth and self.kind:
            if self.kind == "name":
                depth += self.value in OPENS
                depth -= self.value in ("end", "until")
            self.next()

    def expression(self):
        """A number, a text, a Table or a Call; a constant comes as its dotted name."""
        value = None
        if self.kind == "sign" and self.value in "-#":
            self.next()
            inner = self.expression()
            return -inner if isinstance(inner, (int, float)) else inner
        if self.kind == "number":
            value = float(self.value) if re.search(r"[.eE]", self.value) and "x" not in self.value else int(self.value, 0)
            self.next()
        elif self.kind == "text":
            value = self.value
            self.next()
        elif self.take("{"):
            value = self.table()
        elif self.take("("):
            value = self.expression()
            self.take(")")
        elif self.kind == "name":
            value = self.value
            self.next()
            if value == "function":
                self.skip()
                return None
            if value == "not":
                return self.expression()
            value = {"true": True, "false": False, "nil": None}.get(value, value)
        else:
            raise ValueError(f"unexpected {self.value!r}")
        while True:
            if self.take("."):
                value = f"{value}.{self.value}"
                self.next()
            elif self.take("("):
                args = []
                while not self.take(")"):
                    args.append(self.expression())
                    self.take(",")
                value = Call(value, args)
            elif self.kind == "sign" and self.value == "{" and isinstance(value, str) and "." in value:
                self.next()
                value = Call(value, [self.table()])
            elif self.kind == "sign" and self.value in ("..", "+", "*", "/", "==", "~=", "<", ">", "<=", ">=", "-"):
                self.next()
                self.expression()
            elif self.kind == "name" and self.value in ("and", "or"):
                self.next()
                value = self.expression()
            else:
                return value


def calls(text, pattern):
    """Every call whose beginning fits the pattern."""
    for m in re.finditer(pattern, text):
        yield Reader(text, m.start()).expression()


def under(groups):
    """What the groups hold, through headers and filters, but never what is inside an item."""
    for e in groups:
        if isinstance(e, Call):
            yield e
            if e.name not in ("i", "n", "q", "o", "ach"):
                yield from under(e.groups)


# What one good of a list asks for besides gold. `cost` as a table is a trade for other things.
NEEDS = ("sourceQuest", "sourceQuests", "minReputation", "maxReputation", "e", "u", "questID", "sourceAchievement")


class AllTheThings:
    def __init__(self, folder, maps, size):
        self.maps, self.known, self.shared, self.people, self.names = maps, size, {}, {}, {}
        files = [p.read_text(encoding="utf-8") for p in sorted((folder / "att").rglob("*.lua")) if ".config" not in p.parts]
        for text in files:
            self.share(text)
            # His name and title stand only in the remark behind his number.
            for m in re.finditer(r"\bn\((\d+),\s*\{[ \t]*--[ \t]*([^<(\n]+?)[ \t]*(?:<([^>\n]*)>|\(|$)", text, re.M):
                self.names.setdefault(int(m[1]), (m[2], m[3] or ""))
        for path in sorted((folder / "att" / "zones").rglob("*.lua")):
            for call in calls(path.read_text(encoding="utf-8"), r"\bn\(VENDORS,\s*\{"):
                for npc in under(call.groups):
                    if npc.name == "n" and isinstance(npc.id, int):
                        self.merchant(npc)

    def share(self, text):
        """The lists many merchants have in common, by the name they are called with."""
        for m in re.finditer(r"symselector\s*=\s*SymSelector\.([A-Z_]+)", text):
            start = max(text.rfind("header(", 0, m.start()), text.rfind("\tn(", 0, m.start()) + 1, text.rfind("prof", 0, m.start()))
            try:
                call = Reader(text, start).expression()
            except ValueError:
                continue
            if isinstance(call, Call) and call.table.named.get("symselector") == f"SymSelector.{m[1]}":
                self.shared[m[1]] = [e for e in under(call.groups) if e.name == "i"]

    def chosen(self, sym):
        """{ item: Call or None } of a merchant's `sym`."""
        out = {}
        for step in sym.items if isinstance(sym, Table) else []:
            if isinstance(step, Call) and step.name == "SymSelector.select":
                step_args, words = ["select", "symselector"], list(step.args)
            elif isinstance(step, Table):
                step_args, words = step.items[:2], step.items[2:]
            else:
                continue
            if step_args == ["select", "itemID"]:
                out.update({i: None for i in words if isinstance(i, int)})
            elif step_args == ["select", "symselector"]:
                for name in words:
                    found = self.shared.get(str(name).replace("SymSelector.", ""), [])
                    out.update({e.id: e for e in found})
            elif step_args == ["exclude", "itemID"]:
                for i in words:
                    out.pop(i, None)
        return out

    def merchant(self, npc):
        """A merchant of the list: where he stands, his goods and the goods that are no plain sale."""
        named = npc.table.named
        place, spots = named.get("coord") or named.get("coords") or Table(), []
        for p in (place.items if place.items and isinstance(place.items[0], Table) else [place]) if isinstance(place, Table) else []:
            x, y, zone = (p.items + [None] * 3)[:3]
            zone = self.maps.get(str(zone).replace("MAP.", ""), zone)
            if zone in self.known:
                spots.append((zone, x / 100, y / 100))
        if not spots:
            return
        found = self.chosen(named.get("sym"))
        found.update({e.id: e for e in under(npc.groups) if e.name == "i"})
        closed = any(k in named for k in NEEDS) or isinstance(named.get("cost"), Table)
        goods, traded = {}, set()
        for item, call in found.items():
            needs = call.table.named if call else {}
            cost = needs.get("cost")
            if closed or any(k in needs for k in NEEDS) or isinstance(cost, Table):
                traded.add(item)
            else:
                goods[item] = (LIMITED if needs.get("isLimited") else 0, cost if isinstance(cost, (int, float)) else None)
        races = str(named.get("races", ""))
        name, title = self.names.get(npc.id, ("", ""))
        mine = self.people.setdefault(
            npc.id,
            dict(name=name, title=title, side="A" if races == "ALLIANCE_ONLY" else "H" if races == "HORDE_ONLY" else "",
                 spots=[], goods={}, traded=set(), closed=closed),
        )
        mine["spots"] += spots
        mine["goods"].update(goods)
        mine["traded"] |= traded


# The two databases of 2006


def cmangos(folder, rows, columns_of, groups):
    """{ npc: dict(name, title, faction, goods = { item: (limit, seconds, condition) }, spots, event) }"""
    columns = columns_of(folder, "creature_template")
    at = {n: columns.index(n) for n in ("Entry", "Name", "SubName", "Faction", "NpcFlags", "VendorTemplateId")}
    out, shared = {}, {}
    for r in rows(folder, "creature_template"):
        title = r[at["SubName"]]
        out[int(r[at["Entry"]])] = dict(
            name=r[at["Name"]], title="" if title == "NULL" else title, faction=r[at["Faction"]],
            shop=int(r[at["NpcFlags"]]) & 4 > 0, list=int(r[at["VendorTemplateId"]]), goods={}, spots=[],
        )
    for name, into in (("npc_vendor_template", shared), ("npc_vendor", None)):
        columns = columns_of(folder, name)
        v = [columns.index(n) for n in ("entry", "item", "maxcount", "incrtime", "condition_id")]
        for r in rows(folder, name):
            entry, item, *rest = (int(r[i]) for i in v)
            goods = shared.setdefault(entry, {}) if into is not None else out[entry]["goods"] if entry in out else {}
            goods[item] = tuple(rest)
    for npc in out.values():
        npc["goods"] = {**shared.get(npc["list"], {}), **npc["goods"]}
    event = {r[0] for r in rows(folder, "game_event_creature") if int(r[1]) > 0}
    shared_spot = groups(folder, "0")
    for r in rows(folder, "creature"):
        # No number of its own: whoever its group lists can stand there.
        entries = [r[1]] if r[1] != "0" else [e for e, _ in shared_spot.get(r[0], ("", []))[1]]
        for entry in entries:
            npc = out.get(int(entry))
            if npc and npc["goods"] and r[0] not in event and r[2] in ("0", "1"):
                npc["spots"].append((int(r[2]), float(r[4]), float(r[5])))
    return out


def vmangos(folder):
    """{ npc: dict(goods, always, spots, walks) } of the game's last patch. always: he also stands there without an
    event. walks: how far apart the ends of his way are."""
    path = folder / "vmangos" / "mangos.sqlite"
    base = sqlite3.connect(f"{path.resolve().as_uri()}?mode=ro", uri=True)
    shared, out = collections.defaultdict(dict), collections.defaultdict(lambda: dict(goods={}, always=False, shop=False, spots=[], walks=0))
    for entry, item, *rest in base.execute("select entry, item, maxcount, incrtime, condition_id from npc_vendor_template"):
        shared[entry][item] = tuple(rest)
    for entry, flags, which in base.execute("select entry, npc_flags, vendor_id from creature_template order by patch"):
        out[entry].update(shop=flags & 4 > 0, goods=dict(shared.get(which, {})))
    for entry, item, *rest in base.execute("select entry, item, maxcount, incrtime, condition_id from npc_vendor"):
        out[entry]["goods"][item] = tuple(rest)
    for (entry,) in base.execute(
        "select distinct id from creature where patch_max >= 10 and guid not in (select guid from game_event_creature where event > 0)"
    ):
        out[entry]["always"] = True
    ways, owner = collections.defaultdict(list), {}
    for guid, entry, world, x, y in base.execute("select guid, id, map, position_x, position_y from creature where patch_max >= 10 and map < 2"):
        if entry in out:
            out[entry]["spots"].append((world, x, y))
            owner[guid] = entry
    for guid, x, y in base.execute("select id, position_x, position_y from creature_movement"):
        if guid in owner:
            ways[owner[guid]].append((x, y))
    for entry, x, y in base.execute("select entry, position_x, position_y from creature_movement_template"):
        ways[entry].append((x, y))
    for entry, way in ways.items():
        if out[entry]["shop"]:
            out[entry]["walks"] = max(math.dist(a, b) for a in way for b in way)
    return out


def standing(zones, new, was, also):
    """(map, x, y) of a merchant, from the sources that agree."""
    old = was["spots"] if was else []
    said = [(s, zones.place(*s)) for s in new["spots"]] if new else []

    def apart(a, b):
        return math.dist(a[1:], b[1:]) if a[0] == b[0] else math.inf

    for spot in old:
        near = [s for s, at in said if apart(spot, at) <= SAME]
        if near:  # the place of the database, which is exact, on the map somebody named
            return near[0][0], *zones.share(near[0][0], *spot[1:])
    if old and (not said or any(apart(a, b) <= SAME for a in old for b in also["spots"])):
        m = zones.zone(*old[0])
        return m and (m, *zones.share(m, *old[0][1:]))
    return said[0][0] if said else None


def yards(zones, a, b):
    """Between two spots of maps."""
    p, q = zones.place(*a), zones.place(*b)
    return math.dist(p[1:], q[1:]) if p[0] == q[0] else math.inf


def merchants(folder, zones, maps, items, sides, seen, rows, columns_of, groups, report=print):
    """{ npc: dict(name, side, map, x, y, goods = { item: (limit, seconds, seen) }) } of what can be vouched for.
    items: { id: (name, price, quality, needs) } of what a player can sell on."""
    now = AllTheThings(folder, maps, zones.box).people
    old, other = cmangos(folder, rows, columns_of, groups), vmangos(folder)
    count, left, people, moved = collections.Counter(), collections.defaultdict(list), {}, {}
    for entry in sorted(set(now) | {e for e, npc in old.items() if npc["goods"]} | set(seen.goods)):
        new, was, also = now.get(entry), old.get(entry), other.get(entry)
        saw, met = seen.goods.get(entry, {}), seen.people.get(entry)
        goods = {}
        for item in set(new["goods"] if new else ()) | set(was["goods"] if was else ()) | set(saw):
            if item not in items:
                continue
            listed = new and item in new["goods"]
            first = was and was["goods"].get(item)
            second = also and also["goods"].get(item)
            # Where the two count differently, the smaller stock and the longer wait.
            counted = [g for g in (first, second) if g and g[0]]
            limit = (min(g[0] for g in counted), max(g[1] for g in counted)) if counted else (0, 0)
            if item in saw:
                limit = (limit if limit[0] else (LIMITED, 0)) if saw[item][1] else (0, 0)
            why, usual = None, items[item][1]
            if new and item in new["traded"] or new and new["closed"]:
                why = "no plain sale"
            elif items[item][3]:
                why = "needs a reputation"
            elif first and first[2] or second and second[2]:
                why = "needs a quest"
            elif entry in OFFICERS or CALLED.search(met[0] if met else ""):
                why = "only for some"
            elif was and was["shop"] and not new and not (was["spots"] and also and also["always"]):
                why = "not out in the world, or only with an event"
            elif item in saw:
                # Reputation takes up to a fifth off, and the game rounds the price of a stack.
                if not usual * 0.75 - 1 <= saw[item][0] <= usual * 1.11 + 1:
                    why = "another price"
            elif entry in seen.whole and item not in seen.whole[entry] and not limit[0]:
                why = "not in his window"
            elif listed:
                few, cost = new["goods"][item]
                if new["title"] == BLACK or cost and abs(cost - usual) > usual * 0.11:
                    why = "another price"
                elif few and not limit[0]:
                    limit = (few, 0)
            elif not (first and second and was["shop"] and also["shop"]):
                why = "one source"
            elif entry not in seen.known:
                why = "nobody has met him in this game"
            if why:
                left[why].append((entry, item))
            else:
                goods[item] = (*limit[:2], item in saw)
                count["seen" if item in saw else "AllTheThings" if listed else "2006"] += 1
        if not goods:
            continue
        side = sides.get(was["faction"]) if was else ""
        if was and side is None:
            left["an enemy"].extend((entry, i) for i in goods)
            continue
        side = new and new["side"] or side or not was and met and met[1] or ""
        place = standing(zones, new, was, also)
        walks, there = also is not None and also["walks"] > WALKS, seen.standing(entry, zones)
        if there:
            spot, stays = there
            if not place and not stays:
                left["called up by players"].extend((entry, i) for i in goods)
                continue
            near = place and any(s[0] in zones.box and yards(zones, place, s) <= AWAY for s in [spot, *seen.spots.get(entry, ())])
            if not near:
                count["moved to where players met him" if place else "merchants only players know"] += 1
                moved[entry] = (place, spot)
                place, walks = spot, walks or not stays
        if place:
            people[entry] = dict(
                name=was and was["name"] or new and new["name"] or met and met[0], side=side, map=place[0], x=place[1], y=place[2],
                goods=goods, walks=walks,
            )
    # Nobody of the other side gets to a merchant in a capital. Of one new in this game nobody says whose side he is
    # on; in a town of one side he is on it.
    spots = {entry: zones.place(p["map"], p["x"], p["y"]) for entry, p in people.items()}
    for entry, p in people.items():
        if not p["side"] and p["map"] in CAPITALS:
            p["side"] = CAPITALS[p["map"]]
            count["side from the capital"] += 1
        elif not p["side"] and entry not in old:
            round_him = {people[e]["side"] for e, s in spots.items() if s[0] == spots[entry][0] and math.dist(s[1:], spots[entry][1:]) < TOWN}
            if len(round_him - {""}) == 1:
                p["side"] = max(round_him)
                count["side from the town"] += 1
    report(f"goods of merchants: {dict(count)}; left out: { {k: len(v) for k, v in left.items()} }")
    return people, left, moved
