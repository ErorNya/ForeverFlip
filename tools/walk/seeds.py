"""Lists where creatures, objects, ore and herbs of 2006 stood, with their heights: proof of which ground is used.

    python tools/walk/seeds.py <sources folder of make_places.py> <cache folder>

pack.mjs keeps a small island of ground only if something lived there, and never thins away a floor that a vein or a
creature stands on. The addon gets none of these points. Start it in a folder above both, as make_places.py.
"""

import collections
import json
import pathlib
import sys

sys.path.insert(0, str(pathlib.Path(__file__).resolve().parent.parent))
import make_places

KINDS = {*make_places.ORE.values(), *make_places.HERB.values()}


def plain(name):
    """The material an object holds goes by its name; an ooze over a vein does not change it."""
    name = name.removeprefix("Ooze Covered ")
    return "Thorium Vein" if name.endswith("Thorium Vein") else name


def main(sources, cache):
    gathered = {r[0] for r in make_places.rows(sources, "gameobject_template") if plain(r[3]) in KINDS}
    many = collections.defaultdict(set)
    for guid, entry in make_places.rows(sources, "gameobject_spawn_entry"):
        many[guid].add(entry)
    out = {"0": [], "1": []}
    for mark, name in (("c", "creature"), ("g", "gameobject")):
        for r in make_places.rows(sources, name):
            if r[2] in out:
                entries = {r[1]} if r[1] != "0" else many[r[0]]
                kind = "n" if mark == "g" and entries & gathered else mark
                out[r[2]].append([kind, int(r[1]), float(r[4]), float(r[5]), float(r[6])])
    (cache / "seeds.json").write_text(json.dumps(out))
    print({world: dict(collections.Counter(s[0] for s in spots)) for world, spots in out.items()})


if __name__ == "__main__":
    if len(sys.argv) != 3:
        sys.exit(__doc__)
    main(make_places.below(sys.argv[1]), make_places.below(sys.argv[2]))
