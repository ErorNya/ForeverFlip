"""What a merchant asks for an item, from the client's own tables. Called by tools/make_places.py.

The item table names a price, but for clothes and weapons the client works it out from the item's level, its quality, its
slot and its cloth unless the item is marked as having a fixed one. On Retail the level is first pressed through the
curve of 12.0, and the price named in the table is the one from before: Scalemail Vest says 59s 85c there and costs
48c. Against 11,684 selling prices the addon had noted in the game this is right for 99 of a hundred; the named
ones were right for three.
"""

import bisect

TABLES = ("ImportPriceQuality", "ImportPriceArmor", "ImportPriceShield", "ImportPriceWeapon", "ItemPriceBase", "Item")
SQUISHED = ("ItemSquishEra", "CurvePoint")  # Retail only
FIXED = 0x4000
WEAPONS = {21: "1", 22: "2", 13: "3", 17: "4", 15: "5", 26: "5"}  # slot: line of the weapons' table
SHIELD, ROBE, CHEST = 14, 20, 5
CLOTHES = {1, 2, 3, 5, 6, 7, 8, 9, 10, 11, 12, 16, 23}
STUFF = {"2": "LeatherModifier", "3": "ChainModifier", "4": "PlateModifier"}


class Prices:
    def __init__(self, folder, build, table, squished):
        self.quality, self.armor, self.shield, self.weapon, self.base, self.kind = (
            {r["ItemLevel" if name == "ItemPriceBase" else "ID"]: r for r in table(folder, name, build)} for name in TABLES
        )
        self.points, self.era = [], None
        if squished:
            last = max(table(folder, "ItemSquishEra", build), key=lambda r: int(r["Patch"]))
            self.era = last["ID"]
            self.points = sorted((float(r["Pos_0"]), float(r["Pos_1"])) for r in table(folder, "CurvePoint", build) if r["CurveID"] == last["CurveID"])

    def level(self, r):
        level = int(r["ItemLevel"])
        if not self.points or r["ItemSquishEraID"] == self.era:
            return level
        at = min(max(bisect.bisect_left(self.points, (level,)), 1), len(self.points) - 1)
        (a, low), (b, high) = self.points[at - 1], self.points[at]
        return int(low + (high - low) * (min(max(level, a), b) - a) / (b - a) + 0.5)

    def of(self, r):
        """The price in copper of a line of ItemSparse, of the lot where the merchant sells several at once."""
        slot, named = int(r["InventoryType"]), int(r["BuyPrice"])
        base, quality = self.base.get(str(self.level(r))), self.quality.get(str(int(r["OverallQualityID"]) + 1))
        slot = CHEST if slot == ROBE else slot
        if int(r["Flags_1"]) & FIXED or not (slot in WEAPONS or slot in CLOTHES or slot == SHIELD) or not base or not quality:
            return named
        if slot in WEAPONS:
            much = float(self.weapon[WEAPONS[slot]]["Data"]) * float(base["Weapon"])
        elif slot == SHIELD:
            much = float(self.shield["2"]["Data"]) * float(base["Armor"])
        else:
            stuff = STUFF.get(self.kind.get(r["ID"], {}).get("SubclassID"), "ClothModifier")
            much = float(self.armor[str(slot)][stuff]) * float(base["Armor"])
        return int(much * float(quality["Data"]) * float(r["PriceVariance"]) * float(r["PriceRandomValue"]))
