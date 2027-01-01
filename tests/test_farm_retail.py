"""Farm on Retail: the merchants of its own list, and the tools that decide who is on it and what he asks."""

import json
import math
import pathlib
import sys
import tempfile
import unittest

from farm_world import BASE
from test_addon import ADDON, load_lua, runtime

sys.path.insert(0, str(ADDON.parent / 'tools'))
import make_prices  # noqa: E402
import make_retail  # noqa: E402


def retail(code):
    lua = runtime()
    for name in ('PlacesRetail.lua', 'TradersRetail.lua'):
        load_lua(lua, ADDON / 'Data' / name)
    lua.execute("ForeverFlip.Compat.isRetail=function() return true end ForeverFlip.AH.isRetail=ForeverFlip.Compat.isRetail\n" + BASE + 'K,N=F.FarmStock,F.FarmPlan\n' + code)
    return lua


class ListTests(unittest.TestCase):
    def test_every_line_can_be_read(self):
        retail('''
        local people,pairs_=0,0
        for _,line in ipairs(F.Static.traders.npcs) do people=people+1
            local id,side,map,x,name=line:match('^(%d+) ([AH%-]) (%d+) (....) ~?(.+)$')
            assert(id and F.FarmStock.person(tonumber(id)).name==name,line)
        end
        for item,text in pairs(F.Static.traders.goods) do
            local plain,few=text:match('^[%d%.]+ (%S*)(.*)$') assert(plain,item)
            K.each(K.good(item),function(n) pairs_=pairs_+1 assert(F.Static.traders.npcs[n],item) end)
        end
        assert(people>400 and pairs_>1300,people..' merchants, '..pairs_)
        ''')

    def test_nobody_stands_in_a_zone_that_changed_or_closed(self):
        lua = retail("maps={} for _,line in ipairs(F.Static.traders.npcs) do maps[tonumber(line:match('^%d+ . (%d+)'))]=true end")
        maps = set(lua.eval('maps').keys())
        self.assertFalse(maps & (make_retail.CHANGED | make_retail.CLOSED))
        # Maps from 1411 to 1458 are those of WoW Forever: a merchant on one of them came from the wrong game.
        self.assertFalse(maps & set(range(1411, 1459)))

    def test_what_both_lists_have_counts(self):
        retail('''
        local seen,rest=0,0
        for item in pairs(F.Static.traders.goods) do for _,s in ipairs(K.sellers(item)) do
            local state=K.state(s.who.npc,item,s)
            assert(state==(s.known and not s.limit and 'in' or 'new'),state) assert(s.who.side~='H')
            if s.known then seen=seen+1 else rest=rest+1 end
        end end
        assert(seen>rest and rest>0,seen..' and '..rest)
        ''')

    def test_a_merchant_far_away_is_shown_and_not_advised(self):
        retail('''
        world.maps[85]={name='Orgrimmar',kind=3,parent=1415,wide=1737,high=1159,c=1,n=2000,w=-4000}
        world.maps[69]={name='Feralas',kind=3,parent=1415,wide=6950,high=4633,c=1,n=-2000,w=5000}
        local item,who for id in pairs(F.Static.traders.goods) do for _,s in ipairs(K.sellers(id)) do if s.who.map==69 and s.known then item,who=id,s.who end end end
        addItem(item,'Far',5,'commodity') price(item,90000000,40)
        N.answer() while N.working() do N.work(math.huge) end
        local row for _,r in ipairs(N.vendorRows()) do if r.item==item or r.id:find(':'..item..'$') then row=r end end
        assert(row and row.ship~=false,'listed') local trip=N.trip() assert(not trip or #(trip.before or {})==0 and #(trip.after or {})==0)
        ''')


class Towns:
    """One map of a thousand yards each way."""

    @staticmethod
    def places(m, x, y):
        yield m, x * 1000, y * 1000


class SourceTests(unittest.TestCase):
    ZONE = '''
m(SOME_PLACE, {
  n(VENDORS, {
    n(1, {  -- Ann <General Goods>
      ["coord"] = { 50.0, 50.0, SOME_PLACE }, ["races"] = ALLIANCE_ONLY,
      ["g"] = { i(10), i(11, { ["cost"] = { { "i", 99, 5 } } }), i(12, { ["isLimited"] = true }), i(13, { ["timeline"] = { "removed 8.0.1" } }), i(14, { ["cost"] = 700 }) },
    }),
    n(2, {  -- Bob
      ["coord"] = { 50.0, 50.0, SOME_PLACE }, ["description"] = "Only there in July.", ["g"] = { i(10) },
    }),
    n(3, {  -- Cid
      ["coord"] = { 10.0, 10.0, SOME_PLACE }, ["g"] = { i(10) },
    }),
    -- #if BEFORE 11.0.0
    n(4, {  -- Dan
      ["coord"] = { 50.0, 50.0, SOME_PLACE }, ["g"] = { i(10) },
    }),
    -- #endif
    n(5, {  -- Eve
      ["coord"] = { 50.0, 50.0, SOME_PLACE }, ["g"] = { i(10) }, ["sourceQuests"] = { 7 },
    }),
    n(6, {  -- Flo
      ["coord"] = { 50.0, 50.0, SOME_PLACE }, ["g"] = { i(10) },
    }),
  }),
}),
'''

    def folder(self, second):
        out = pathlib.Path(tempfile.mkdtemp())
        zone = out / 'att-standard' / '02 - Outdoor Zones' / 'Some place.lua'
        zone.parent.mkdir(parents=True)
        zone.write_text(self.ZONE, encoding='utf-8')
        for name, text in (('att-retail/maps.lua', 'SOME_PLACE = 37;\n'), ('trinity/merchants.json', json.dumps(second))):
            (out / name).parent.mkdir(exist_ok=True)
            (out / name).write_text(text, encoding='utf-8')
        return out

    def people(self, second):
        items = {i: (f'Item {i}', 100.0, 1, False, 100) for i in range(10, 15)}
        said = []
        found = make_retail.merchants(self.folder(second), items, {'1': 'A', '2': 'H', '3': ''}, Towns, said.append)
        return found, said[0]

    @staticmethod
    def second(**of):
        row = dict(name='x', faction='3', goods={'10': True}, at=[[37, 500, 500]])
        return {**row, **of}

    def test_the_list_is_read_for_the_game_of_today(self):
        found, said = self.people({'1': self.second(faction='1')})
        self.assertEqual(sorted(found), [1, 3, 6], said)
        ann = found[1]
        self.assertEqual((ann['name'], ann['side'], ann['map'], ann['x'], ann['y']), ('Ann', 'A', 37, 0.5, 0.5))
        # 11 is a trade, 13 is gone, 14 costs something else than the game's price.
        self.assertEqual(ann['goods'], {10: (0, 0, True), 12: (1, 0, False)})
        self.assertEqual(found[6]['goods'], {10: (0, 0, False)})
        self.assertIn('unread 0', said)

    def test_two_places_for_one_merchant_leave_him_out(self):
        found, said = self.people({'1': self.second(faction='1'), '3': self.second()})
        self.assertEqual(sorted(found), [1, 6], said)

    def test_a_side_only_the_second_list_names_needs_a_town_of_that_side(self):
        found, _ = self.people({'1': self.second(faction='1'), '6': self.second(faction='1')})
        self.assertEqual(found[6]['side'], 'A')
        found, _ = self.people({'1': self.second(faction='1'), '6': self.second(faction='2')})
        self.assertNotIn(6, found)

    def test_a_trade_in_the_second_list_is_no_sale(self):
        found, _ = self.people({'6': self.second(goods={'10': False})})
        self.assertNotIn(6, found)

    def test_conditions(self):
        for words, now in (('AFTER 7.0.3', True), ('BEFORE TBC', False), ('NOT ANYCLASSIC', True), ('AFTER 12.5', False), ('ANYRETAIL', True)):
            self.assertEqual(make_retail.holds(words), now, words)

    def test_no_spawn_says_nothing_about_the_place(self):
        self.assertIsNone(make_retail.apart(Towns, (37, 0.5, 0.5), []))
        self.assertEqual(make_retail.apart(Towns, (37, 0.5, 0.5), [[37, 500, 530]]), 30)
        self.assertEqual(make_retail.apart(Towns, (37, 0.5, 0.5), [[38, 500, 500]]), math.inf)


class PriceTests(unittest.TestCase):
    TABLES = {
        'ImportPriceQuality': [dict(ID='2', Data='1.0')],
        'ImportPriceArmor': [dict(ID='5', ClothModifier='1.0', LeatherModifier='1.5', ChainModifier='2.0', PlateModifier='3.0')],
        'ImportPriceShield': [dict(ID='2', Data='1.3')],
        'ImportPriceWeapon': [dict(ID='4', Data='2.0')],
        'ItemPriceBase': [dict(ItemLevel=str(n), Armor=str(n * 10), Weapon=str(n * 20)) for n in range(1, 101)],
        'Item': [dict(ID='7', SubclassID='3')],
        'ItemSquishEra': [dict(ID='1', Patch='0', CurveID='0'), dict(ID='2', Patch='120000', CurveID='5')],
        'CurvePoint': [dict(CurveID='5', Pos_0=a, Pos_1=b) for a, b in (('1', '1'), ('10', '10'), ('110', '60'))],
    }
    MAIL = dict(ID='7', ItemLevel='30', OverallQualityID='1', InventoryType='5', Flags_1='0', BuyPrice='9999', PriceVariance='1.0', PriceRandomValue='1.0', ItemSquishEraID='0')

    def price(self, squished, **of):
        prices = make_prices.Prices(None, None, lambda _folder, name, _build: iter(self.TABLES[name]), squished)
        return prices.of({**self.MAIL, **of})

    def test_clothes_and_weapons_cost_by_their_level(self):
        self.assertEqual(self.price(False), 600)
        self.assertEqual(self.price(False, InventoryType='20'), 600, 'a robe is a chest')
        self.assertEqual(self.price(False, InventoryType='17'), 1200)

    def test_retail_presses_the_level_first(self):
        self.assertEqual(self.price(True), 400)
        self.assertEqual(self.price(True, ItemSquishEraID='2'), 600, 'made after the press')

    def test_a_fixed_price_and_other_goods_keep_the_named_one(self):
        self.assertEqual(self.price(True, Flags_1='16384'), 9999)
        self.assertEqual(self.price(True, InventoryType='0'), 9999)


if __name__ == '__main__':
    unittest.main()
