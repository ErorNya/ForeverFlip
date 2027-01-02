"""Farm on Retail: the merchants of its own list, and the tools that decide who is on it and what he asks."""

import json
import math
import pathlib
import sys
import tempfile
import unittest
from unittest.mock import patch

from farm_world import BASE
from test_addon import ADDON, load_lua, runtime

sys.path.insert(0, str(ADDON.parent / 'tools'))
import make_gather  # noqa: E402
import make_prices  # noqa: E402
import make_retail  # noqa: E402


def retail(code):
    lua = runtime()
    lua.execute('ForeverFlip.Compat.isRetail=function() return true end ForeverFlip.AH.isRetail=ForeverFlip.Compat.isRetail')
    for name in ('PlacesRetail.lua', 'TradersRetail.lua'):
        load_lua(lua, ADDON / 'Data' / name)
    lua.execute(BASE + 'K,N=F.FarmStock,F.FarmPlan\n' + code)
    return lua


class ListTests(unittest.TestCase):
    def test_reports_and_own_places_carry_no_marks_of_the_other_game(self):
        retail('''
        local T=F.FarmTrip local map=2405
        local function ore(id) return id==237359 end
        local base=#T.places(map,ore)
        assert(base>0 and T.tally(map,ore)==base)
        local a,b=F.FarmRoute.spot(.1,.2),F.FarmRoute.spot(.7,.8)
        assert(F.FarmShare.load('FFM1\\nP|2405|1|237359|'..a..'\\nP|2405|2|237359|'..b))
        assert(#T.places(map,ore)==base+2 and T.tally(map,ore)==base+1)
        local w,h=T.size(map)
        T.own(map)[1]={id=237359,x=.1*w,y=.2*h,found=1,empty=0} T.version=T.version+1
        assert(#T.places(map,ore)==base+2 and T.tally(map,ore)==base+2)
        for _,p in ipairs(T.places(map,ore)) do
            local dated,reported=false,false
            for _,line in ipairs(F.FarmView.dot(map,p).lines) do
                assert(not line[1]:find('Classic') and not line[1]:find('WoW Forever'))
                if line[1]=='List date' then dated=line[2]==F.Static.places.date end
                if line[1]:find('Reported in Retail',1,true) then reported=true end
            end
            assert(dated==reported and reported==(not p.own and not p.n))
        end
        ''')

    def test_midnight_reports_make_loops_without_yield_or_spawn_counts(self):
        retail('''
        local T,R=F.FarmTrip,F.FarmRoute
        local n,loops=0,0
        for map,zone in pairs(F.Static.places.zones) do
            local known=P.grows(map)
            local last={}
            assert(not zone.up and #T.listed(map)>0,map)
            for _,p in ipairs(T.listed(map)) do
                assert(p.x>0 and p.x<zone.wide and p.y>0 and p.y<zone.high)
                assert(not last[p.group] or last[p.group]>=p.y,'south first')
                last[p.group]=p.y
                n=n+1
                for _,i in ipairs(p.items) do
                    assert(i.seen and known[i.id] and P.group(i.id)==p.group and not i.need)
                end
            end
            for _,what in ipairs({'ore','herb','both'}) do
                local way,wait=T.way(map,what)
                if wait then
                    T.work(math.huge)
                    way,wait=T.way(map,what)
                end
                assert(not wait)
                if way then assert(#way>=R.LEAST) loops=loops+1 end
            end
        end
        assert(n>300 and loops>=10,n..' places and '..loops..' loops')
        ''')

    def test_a_retail_find_replaces_a_bundled_pin_and_hides_its_source(self):
        retail('''
        local T=F.FarmTrip
        local map=2437 local p=assert(T.listed(map)[1])
        local n=#T.all(map)
        T.own(map)[1]={id=p.items[1].id,x=p.x+1,y=p.y,found=1,empty=0}
        T.version=T.version+1
        local all=T.all(map)
        assert(#all==n and all[1].instead and all[1].own==1)
        for _,line in ipairs(F.FarmView.dot(map,all[1]).lines) do
            assert(not line[1]:find('Reported in Retail',1,true) and line[1]~='List date')
        end
        ''')

    def test_outdoor_subzones_do_not_move_reports_into_parent_coordinates(self):
        retail('''
        local T=F.FarmTrip
        for map,n in pairs({[2405]=61,[2437]=200,[2444]=19,[2536]=19}) do
            assert(#T.listed(map)==n)
            for _,what in ipairs({'ore','herb','both'}) do
                local way,waiting=T.way(map,what)
                if waiting then T.work(math.huge) way=T.way(map,what) end
                assert(way and #way>=3 and next(P.first(map,what)))
            end
        end
        for _,id in ipairs({2132,2393,2502,2505,1429}) do assert(not P.zone(id)) end
        ''')

    def test_three_qualities_are_one_place_even_after_learning_another_grade_first(self):
        retail(r'''
        local db=F.Static.places
        assert(db.objects[381209]==191460 and db.objects[381102]==190395)
        P.saved().kinds[191460]=191461
        for first,third in pairs(db.third) do
            assert(db.second[first] and P.group(first))
            for _,q in ipairs({first,db.second[first],third}) do
                assert(P.plain(q)==first and P.group(q)==P.group(first))
            end
        end
        local spot=F.FarmRoute.spot(.1,.2)
        assert(F.FarmShare.load('FFM1\nP|2022|2|191462|'..spot..'\n'))
        assert(F.FarmShare.places(2022)[1].id==191460)
        assert(P.grows(2022)[191460] and not next(P.first(2022,'herb')))
        ''')

    def test_no_first_yield_for_two_stops_or_an_unlocated_material(self):
        retail('''
        local T=F.FarmTrip
        assert(not next(P.first(2413,'ore')) and not next(P.first(2215,'herb')))
        assert(not next(P.first(2022,'herb')) and #T.listed(2022)==0)
        local places=T.own(2022)
        for i,x in ipairs({100,180,140,110,400}) do places[i]={id=191460,x=x,y=100,found=1} end
        T.version=T.version+1
        assert(not next(P.first(2022,'herb')) and not T.way(2022,'herb'))
        places[6]={id=191464,x=700,y=100,found=1} T.version=T.version+1
        local rate=P.first(2022,'herb')
        assert(rate[191460]==60 and rate[191464]==60 and not rate[191467])
        assert(#T.way(2022,'herb')==3)
        ''')

    def test_only_the_selected_profession_appears_in_an_unlocated_zone(self):
        retail('''
        local V=F.FarmView
        learn('Herbalism',182,1) learn('Mining',186,1)
        addItem(191460,'Hochenblume',2,'commodity') addItem(190395,'Serevite Ore',5,'commodity')
        world.maps[2022]={name='The Waking Shores',kind=3,parent=1978,wide=4000,high=2000,c=1,n=2000,w=3000}
        V.kind='herb' V.showMap(2022)
        local found=false
        for _,line in ipairs(V.page('map').side) do
            assert(line[2]~='Serevite Ore')
            found=found or line[2]=='Hochenblume'
        end
        assert(found)
        ''')

    def test_grade_three_counts_at_its_own_price_in_a_mixed_haul(self):
        retail('''
        learn('Herbalism',182,1)
        for i=0,2 do price(191460+i,1000*(i+1),500) end
        local r=P.rateOf(1429,'herb',true)
        r.secs=3600 r.got={[191460]=30,[191461]=10,[191462]=5,[191464]=100}
        local tip=F.FarmView.vein(191462)
        assert(tip[2][2]=='45 an hour')
        local text=tip[3][2]
        price(191462,10000000,500)
        assert(F.FarmView.vein(191460)[3][2]~=text)
        ''')

    def test_planted_herbs_count_as_loot_without_a_place_or_share(self):
        retail('''
        local T=F.FarmTrip
        local calls=0 F.FarmShare.onPlace=function() calls=calls+1 end
        for object,id in pairs(F.Static.places.planted) do
            assert(P.group(id)=='herb' and not F.Static.places.objects[object])
        end
        P.saved().objects[612101]=236776
        addItem(236776,'Argentleaf',2,'commodity') addItem(191462,'Hochenblume',2,'commodity')
        local runHere=P.start({map=1429,what='herb'})
        loot('GameObject',612101,{{236776,2}}) run(5)
        loot('GameObject',384291,{{191462,1}}) run(5)
        local n=0 for _,e in ipairs(P.loot(1)) do if e.how=='h' then n=n+e.qty end end
        assert(not next(runHere.got) and runHere.extra['c:191462']==1)
        assert(n==3 and calls==0 and #T.own(1429)==0 and not P.saved().objects[384291])
        loot('GameObject',381209,{{191462,1}}) run(5)
        assert(calls==1 and T.own(1429)[1].id==191460 and runHere.got[191462]==1)
        ''')

    def test_gatherlite_keeps_materials_beyond_the_first_ninety(self):
        from test_farm_addons import READ
        retail(READ + '''
        GatherLite={GetNodesForMap=function(_,kind,map)
            if kind=='herbalism' and map==2022 then
                return {{posX=.3,posY=.5,object=381209},{posX=.5,posY=.9,object=384291}}
            end
            return {}
        end}
        read()
        local list=theirs(2022)
        assert(#list==1 and list[1].items[1].id==191460 and list[1].from=='GatherLite')
        ''')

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

    def test_reports_require_the_exact_wild_variant_in_the_zone_and_merge_in_yards(self):
        class Zones:
            box = {1: (), 2: ()}

            @staticmethod
            def size(zone):
                return 2000, 1000

        names = {(1, 'herb', 'Bloom'): 7, (1, 'herb', 'Transplanted Bloom'): 7, (1, 'herb', 'Wild Bloom'): 7}
        records = [(1, 'herb', .1, .2, 'Bloom'), (1, 'herb', .1, .23, 'Wild Bloom'),
                   (1, 'herb', .13, .2, 'Bloom'), (1, 'herb', .5, .5, 'Transplanted Bloom'),
                   (1, 'herb', .3, .7, 'Lasher'), (2, 'herb', .4, .4, 'Bloom'), (1, 'ore', .7, .3, 'Bloom')]
        with patch.object(make_gather, 'read', return_value=records):
            result = make_gather.retail(None, Zones, names, 40)
        self.assertEqual(result, {(1, 'herb'): [(.1, .2, 7), (.13, .2, 7)]})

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
