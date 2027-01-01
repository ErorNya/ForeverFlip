"""What players saw in WoW Forever: merchants' windows, where people stand, and the veins and plants they met.

Called by tools/make_places.py. Two open collections hold it:

- forever-db (github.com/foreverfraddons/forever-db, GPL-3.0). Only the files of its own recorder are read, `recorded`
  and `combed`; its merged lists also hold what other sites publish and are left alone.
- ForeverDB.net (GPL-3.0 with a credit, see NOTICE.md). Only what it marks as seen in this game is read, not the
  spots and goods it has from the databases of 2006.

A recording proves what is in it. What it lacks proves something only when the recorder read the merchant's whole
window, because most of them stopped before all of it had loaded.
"""

import collections
import hashlib
import json
import math
import re
import urllib.parse
import urllib.request
from concurrent.futures import ThreadPoolExecutor

RECORDINGS = "foreverfraddons/forever-db"
FOREVERDB = "https://foreverdb.net/"
AGENT = {"User-Agent": "make_places"}
B36 = "0123456789abcdefghijklmnopqrstuvwxyz"
SPREAD = 300  # yards: recorded further apart than this, he walks or is called up by players


def read(url):
    return urllib.request.urlopen(urllib.request.Request(url, headers=AGENT), timeout=60).read()


def fetch(folder):
    out = folder / "seen"
    tree = json.loads(read(f"https://api.github.com/repos/{RECORDINGS}/git/trees/HEAD?recursive=1"))["tree"]
    names = [t["path"] for t in tree if t["path"].startswith(("recorded/", "combed/")) and t["path"].endswith(".json")]
    wanted = [(out / "recorded" / n.replace("/", "_"), f"https://raw.githubusercontent.com/{RECORDINGS}/HEAD/" + urllib.parse.quote(n), None) for n in names]
    listed = json.loads(read(FOREVERDB + "downloads/addon-manifest.json"))["data"]["files"]
    wanted += [(out / f["path"].split("/")[-1], FOREVERDB + f["url"], f["sha256"]) for f in listed if f["path"] in ("Data/NPCs.lua", "Data/Gather.lua")]

    def one(job):
        path, url, digest = job
        data = read(url)
        if digest and hashlib.sha256(data).hexdigest() != digest:
            raise SystemExit(f"{path.name}: not the file the site lists")
        path.parent.mkdir(parents=True, exist_ok=True)
        path.write_bytes(data)

    with ThreadPoolExecutor(12) as pool:
        list(pool.map(one, wanted))
    print(f"seen by players: {len(names)} recordings and ForeverDB.net's lists")


class Seen:
    """goods: { npc: { item: (price of one, limited) } }. whole: { npc: items } of windows read to the end.
    people: { npc: (name, side, (map, x, y) or None) } seen in this game. spots: { npc: [(map, x, y)] }.
    nodes: { (map, object): [(x, y)] }."""

    def __init__(self, folder):
        self.goods, self.whole, self.people = collections.defaultdict(dict), collections.defaultdict(set), {}
        self.spots, self.nodes, self.known = collections.defaultdict(list), collections.defaultdict(list), set()
        for path in sorted((folder / "seen" / "recorded").glob("*.json")):
            self.recording(json.loads(path.read_text(encoding="utf-8")))
        self.merchants((folder / "seen" / "NPCs.lua").read_text(encoding="utf-8"))
        self.gathered((folder / "seen" / "Gather.lua").read_text(encoding="utf-8"))

    def good(self, npc, item, price, stack, limited):
        kept = self.goods[npc].get(item)
        each = price / max(1, stack)
        # The reputation of who looked lowers the price, so the dearest is nearest to the full one.
        self.goods[npc][item] = (max(each, kept[0]) if kept else each, bool(limited or kept and kept[1]))

    def recording(self, data):
        for npc, window in (data.get("vend") or {}).items():
            if npc.isdigit() and isinstance(window, dict):
                for item, (price, stack, *few) in ((i, r) for i, r in window.items() if i.isdigit()):
                    self.good(int(npc), int(item), price, stack, few and few[0])
        for npc, window in (data.get("vendx") or {}).items():
            if npc.isdigit():
                self.whole[int(npc)].update(int(i) for i in window["i"])
        for thing, by in (data.get("sp") or {}).items():
            what, number = thing.split(":") if ":" in thing else (thing[0], thing[1:])
            for zone, flat in by.items():
                if zone.isdigit():
                    spots = [(x / 1000, y / 1000) for x, y in zip(flat[::2], flat[1::2])]
                    if what == "c":
                        self.spots[int(number)] += [(int(zone), *s) for s in spots]
                    else:
                        self.nodes[int(zone), int(number)] += spots

    def merchants(self, text):
        for m in re.finditer(r'\[(\d+)\]=\{"([^"]*)","[^"]*",(\d+),([\d.]+),([\d.]+),(?:"([AH]*)"|nil)?,?(1|nil|0)?\}', text):
            self.known.add(int(m[1]))
            if m[7] == "1":
                side = m[6] if m[6] in ("A", "H") else ""
                self.people[int(m[1])] = (m[2], side, (int(m[3]), float(m[4]) / 100, float(m[5]) / 100))
        sold = text[text.index("ns.sold = {") : text.index("ns.soldNames")]
        for m in re.finditer(r"\[(\d+)\]=\{([\d,]*)\}", sold):
            v = [int(n) for n in m[2].split(",")]
            for npc, price, stack, few in zip(*(v[k::4] for k in range(4))):
                if npc in self.people:
                    self.good(npc, int(m[1]), price, stack, few)

    def gathered(self, text):
        """`f`: what players of this game met; `c`, the places of 2006, is left alone."""
        kinds = {}
        for m in re.finditer(r'^    \[(\d+)\] = \{ n = "[^"]+", p = "(\w+)"(.*?)\},?$', text[text.index("kinds = {") :], re.M):
            objects = re.search(r" o = \{([^}]*)\}", m[3])
            if m[2] in ("herb", "mine") and objects:
                kinds[m[1]] = int(re.search(r"\d+", objects[1])[0])
        zones = text[text.index("  zones = {") :]
        for m in re.finditer(r"^    \[(\d+)\] = \{(.*?)^    \} \},?$", zones, re.M | re.S):
            for kind, flat in re.findall(r'\[(\d+)\] = \{ c = "[^"]*", f = "([^"]*)"', m[2]):
                if kind in kinds:
                    at = [(B36.index(flat[i]) * 36 + B36.index(flat[i + 1])) / 1000 for i in range(0, len(flat), 2)]
                    self.nodes[int(m[1]), kinds[kind]] += zip(at[::2], at[1::2])

    def standing(self, npc, zones):
        """(map, x, y) where players met him and whether he stays there, or None."""
        spots = [s for s in self.spots.get(npc, []) if s[0] in zones.box]
        said = self.people.get(npc, (None, None, None))[2]
        if said and said[0] in zones.box:
            spots.append(said)
        if not spots:
            return None
        world = [zones.place(*s) for s in spots]

        def apart(a, b):
            return math.dist(a[1:], b[1:]) if a[0] == b[0] else math.inf

        # The spot nearest to all the others: a single bad reading does not move him.
        middle = min(range(len(spots)), key=lambda i: sum(min(apart(world[i], w), 1000) for w in world))
        return spots[middle], max(apart(world[middle], w) for w in world) <= SPREAD
