"""The bundled places and merchants of the Farm tab, and the tools that write them (Data/PlacesForever.lua,
Data/TradersForever.lua, tools/make_places.py, tools/make_merchants.py)."""

import collections
import contextlib
import json
import pathlib
import sys
import tempfile
import unittest

from farm_world import world
from test_addon import ADDON

sys.path.insert(0, str(ADDON.parent / 'tools'))
import make_forever  # noqa: E402
import make_gather  # noqa: E402
import make_merchants  # noqa: E402
import make_places  # noqa: E402
import make_seen  # noqa: E402


def data(code):
    return world('K,T=F.FarmStock,F.FarmTrip local S=F.Static.traders\n' + code)


class MerchantListTests(unittest.TestCase):
    def test_every_line_can_be_read(self):
        data('''
        local seen={}
        for n,line in ipairs(S.npcs) do
            local id,side,map,spot,name=line:match('^(%d+) ([AH-]) (%d+) (....) ~?([^~]+)$') assert(name,line)
            local x,y=F.FarmRoute.unspot(spot) assert(x and y and not seen[id] and F.Static.places.areas and tonumber(map)>1400,line) seen[id]=true
        end
        for item in pairs(S.goods) do
            local g,n=K.good(item),0 assert(g and g.price>0,item)
            K.each(g,function(line,limit,wait)
                n=n+1 assert(S.npcs[line],item) assert(wait==nil or wait>0 and limit>0,'a merchant known to have few, and not when more come')
            end)
            -- Two characters each, and a part with a space for those who have few.
            local plain,few=S.goods[item]:match('^%S+ (%S*)(.*)$') local _,more=few:gsub(' ','')
            assert(n==#plain:gsub('!','')/2+more and n>0,item..': '..n)
        end
        ''')

    def test_what_players_saw_there_counts_and_the_rest_does_not(self):
        data('''
        local function at(npc,item) for _,s in ipairs(K.sellers(item)) do if s.who.npc==npc then return s,K.state(npc,item,s) end end end
        UnitFactionGroup=function() return 'Alliance' end
        local s,state,info=at(4177,2392) assert(s.known and state=='in' and info.avail==K.ENDLESS and not info.at,'Melea sells mail to everybody')
        s,state=at(1302,785) assert(s.known and s.limit and state=='new','a few at a time: one may have bought them')
        s,state=at(4177,2148) assert(s and not s.known and state=='new','only the older game has it there')
        ''')

    def test_the_new_zones_have_the_places_players_met(self):
        data('''
        for map,least in pairs({[2482]=150,[2521]=100,[2548]=150,[2652]=10}) do
            local n=#T.listed(map) assert(n>=least,map..' has '..n) assert(map==2652 or F.Farm.zone(map).loops,map..' has no loop')
        end
        ''')

    def test_a_trainer_and_the_black_market_sell_nothing(self):
        # Mathrengyl Bearwalker teaches druids; the old reader took the herb of a quest for his goods.
        data('''
        assert(not S.goods[11040],'Morrowgrain has no merchant')
        for _,line in ipairs(S.npcs) do
            local id=tonumber(line:match('^%d+')) assert(id~=4217 and id~=14860 and id~=263384,line)
        end
        ''')

    def test_a_merchant_stands_in_the_zone_he_is_in(self):
        # The maps overlap: by the smaller one Boorand stood in Durotar and Jason Lemieux in the Alterac Mountains.
        data('''
        for npc,map in pairs({[3934]=1413,[3544]=1424,[6568]=1446,[3322]=1454}) do
            local p=assert(K.person(npc),npc) assert(p.map==map,p.name..' on '..p.map)
        end
        -- The smithy of Orgrimmar, where the game of 2006 has it and not where it stands today.
        local p=K.person(3356) assert(p.map==1454 and p.x>0.7 and p.y<0.4,p.name..' '..p.x..' '..p.y)
        ''')

    def test_a_new_merchant_in_a_town_of_one_side_is_of_that_side(self):
        data('''
        assert(K.person(28989).side=='A','the camp in the Alterac Mountains is of the Alliance')
        assert(K.person(268745).side=='H','Mayhoa Skyhoof stands in Orgrimmar')
        ''')

    def test_the_lists_of_the_addon_say_the_same(self):
        data('''
        local C=F.Crafting
        for item,price in pairs(F.Static.supplies) do
            assert(K.always(item)==price,item..': '..tostring(K.always(item))..' and '..price)
            assert(C.merchantPrice(item)==price,item)
        end
        -- Not a supply of the professions, and still sold without limit: 15 gold, not four times what a merchant pays.
        local price,guessed=C.merchantPrice(18567) assert(price==150000 and guessed==false,price)
        assert(K.always(4357)==nil,'there are only a few of these at a time')
        ''')

    def test_who_walks_a_long_way_comes_after_who_stands(self):
        data('''
        local p=K.person(844) assert(p.walks and p.name=='Antonio Perelli',p.name)
        assert(not K.person(1286).walks)
        ''')

    def test_no_two_places_of_a_kind_are_one_spot(self):
        data('''
        for map in pairs(F.Static.places.zones) do
            for _,group in ipairs({'ore','herb'}) do
                local near=F.FarmRoute.near(2.5)
                for _,p in ipairs(T.listed(map)) do
                    if p.group==group then
                        assert(not near.has(p.x,p.y,group),map..' '..group..' '..p.x..' '..p.y) near.put(p.x,p.y,group)
                    end
                end
            end
        end
        ''')

    def test_every_material_says_what_skill_it_needs(self):
        data('''
        local S=F.Static.places
        for _,list in ipairs({S.oreItems,S.herbItems}) do
            for _,id in pairs(list) do assert(S.skill[id],id..' without a skill') end
        end
        assert(S.skill[248821]==300 and S.skill[248823]==300)
        learn('Herbalism',182,240)
        local _,guess=F.FarmPlan.can(248821)
        local _,known=F.FarmPlan.can(13468)
        assert(guess=='Herbalism 300' and known=='Herbalism 300',guess)
        ''')

    def test_forever_lock_and_loot_agree(self):
        data('''
        local db=F.Static.places
        assert(db.objects[656160]==2447 and db.objects[656161]==765)
        assert(not db.objects[657410] and db.containers[657410] and not db.objects[657411] and db.containers[657411])
        local n={}
        for _,p in ipairs(T.listed(2482)) do
            for _,i in ipairs(p.items) do if i.seen then n[i.id]=(n[i.id] or 0)+1 end end
        end
        assert(n[248815]>=3 and n[248821]>=2 and db.skill[248815]==300)
        assert(not n[248823] and F.Farm.grows(2482)[248823],'no location for Marefoil yet')
        assert(F.Farm.first(2482,'herb')[248821]>0)
        assert(not F.Farm.first(2482,'herb')[248823],'no free income from unlocated herbs')
        ''')

    def test_nearby_sightings_are_neither_gathers_nor_classic_only(self):
        data('''
        local found=0
        for map in pairs(F.Static.places.zones) do
            for _,p in ipairs(T.listed(map)) do
                for _,item in ipairs(p.items) do
                    if item.nearby then
                        assert(not item.seen)
                        found=found+1
                        if found==1 then
                            local card=F.FarmView.dot(map,{x=p.x,y=p.y,items={item}})
                            assert(card.lines[1][1]:find('Spotted nearby',1,true) and card.lines[2][1]=='List date')
                        end
                    end
                end
            end
        end
        assert(found>=500 and not next(P.saved().places))
        ''')

    def test_hyjal_shows_search_areas_only_until_a_player_locates_marefoil(self):
        data('''
        local V=F.FarmView
        learn('Herbalism',182,300) addItem(248823,'Marefoil',1,'commodity')
        V.kind='herb' V.showMap(2482)
        assert(V.page('map').hint:find('Marefoil',1,true))
        T.own(2482)[1]={id=248823,x=100,y=100,found=1} T.version=T.version+1
        assert(not V.page('map').hint:find('Marefoil',1,true))
        ''')

    def test_herbs_start_cautiously_and_learn_from_the_run(self):
        data('''
        local id=13463
        assert(F.Static.places.herbYield[id]==2 and not F.Static.places.herbYield[248821])
        local m=2482
        local up=P.zone(m).up
        assert(P.first(m,id)[id]==math.min(6,up[id])*4)
        assert(P.first(m,248821)[248821]==math.min(6,up[248821])*2)
        assert(not P.first(m,'herb')[13468])
        P.saved().rates[m]={[id]={secs=3600,got={[id]=19}}}
        assert(P.rate(m,id)[id]==19)
        ''')

    def test_cloth_in_the_new_zones(self):
        data('''
        for _,r in ipairs({{2482,14047,56,58},{2521,2589,8,11},{2548,4306,35,40},{2548,4338,41,44}}) do
            local map,id=r[1],r[2]
            local c=F.Farm.zone(map).cloth[id]
            assert(c.n>=25 and c.kills>=80 and c.chance>=10 and c.chance<=50 and c.low==r[3] and c.top==r[4],id)
            assert(#T.way(map,id)>=3 and F.Farm.first(map,id)[id]>0)
        end
        ''')

    def test_extra_stock_evidence_is_not_a_promise_of_unlimited_stock(self):
        data('''
        local function at(npc,item)
            local hit
            K.each(K.good(item),function(line,limit,wait,known)
                if S.npcs[line]:match('^'..npc..' ') then hit={limit=limit,wait=wait,known=known} end
            end)
            return assert(hit,npc)
        end
        assert(at(1298,11285).known,'Jagged Arrow')
        local pattern=at(5944,5772) assert(pattern.limit==1 and pattern.known)
        local fish=at(3497,6289)
        assert(fish.limit==5 and not fish.wait and fish.known and K.state(3497,6289,fish)=='new')
        assert(at(3497,6303).limit==1,'one source per build cannot raise the cap')
        for _,r in ipairs({{12245,1710},{12245,3827},{262471,8489}}) do
            local g=at(r[1],r[2]) assert(not g.known or g.limit,'stock in dispute')
        end
        ''')

    def test_zones_of_high_level_have_their_ore(self):
        # These stand in the spawn groups of the source, which were not read at first.
        data('''
        for map,least in pairs({[1449]=60,[1451]=60,[1428]=60,[1423]=60,[1422]=50}) do
            local n=0 for _,p in ipairs(T.listed(map)) do n=n+(p.group=='ore' and 1 or 0) end
            assert(n>=least,map..' has '..n) assert(F.Farm.zone(map).loops.ore,map)
        end
        ''')


class RichVeinTests(unittest.TestCase):
    """A rich vein of thorium needs 275, a small one 245."""

    def test_a_find_does_not_turn_a_rich_vein_into_a_small_one(self):
        data('''
        local p
        for _,s in ipairs(T.listed(1447)) do
            for _,i in ipairs(s.items) do if i.id==10620 and i.need==275 then p=s end end
        end
        local function thorium(id) return id==10620 end
        local before=T.tally(1447,thorium)
        T.own(1447)[1]={id=10620,x=p.x,y=p.y,found=1,empty=0} T.version=T.version+1
        assert(#T.places(1447,function(id,need) return thorium(id) and not need end)==0,'a rich vein became small')
        assert(T.tally(1447,thorium)==before,'one find counted twice')
        assert(T.open(1447,10620)==0)
        ''')

    def test_the_tooltip_distinguishes_recordings_from_the_old_list(self):
        data('''
        local seen,old=false,false
        for _,p in ipairs(T.listed(1429)) do
            if p.group=='ore' then
                local card=F.FarmView.dot(1429,p)
                for _,line in ipairs(card.lines) do
                    seen=seen or line[1]:find('Seen nearby in WoW Forever',1,true)
                    old=old or line[1]:find('Classic records only',1,true)
                end
            end
        end
        assert(seen and old,'both sources occur in Elwynn Forest')
        for _,p in ipairs(T.listed(2482)) do
            for _,i in ipairs(p.items) do assert(i.seen,'Mount Hyjal has no Classic places') end
        end
        ''')

    def test_a_shared_place_counts_once_and_lists_both_skills(self):
        data('''
        local V=F.FarmView
        learn('Mining',186,300)
        V.kind,V.only='ore',10620
        local map=V.places(2482)
        local mixed,said
        for _,e in ipairs(map.list) do if e.id==10620 then said=e.n end end
        for _,p in ipairs(map.places) do
            local small,rich=false,false
            for _,i in ipairs(p.items) do
                if i.id==10620 then small=small or not i.need rich=rich or i.need==275 end
            end
            if small and rich then mixed=p end
        end
        assert(mixed and said==#map.places and said==T.tally(2482,function(id) return id==10620 end))
        local stop=UI.common.farmMap.spotAt(2482,10620,mixed)
        local tip=V.dot(2482,stop)
        assert(#stop.items==2 and tip.lines[1][1]~=tip.lines[2][1])
        ''')

    def test_a_herb_does_not_count_as_a_find_of_ore(self):
        data('''
        local p=T.listed(1429)[1]
        assert(p.group=='ore')
        T.own(1429)[1]={id=2447,x=p.x,y=p.y,found=3,empty=0} T.version=T.version+1
        local tip=F.FarmView.dot(1429,p)
        assert(tip.lines[#tip.lines][2]=='none yet')
        ''')

    def test_the_same_place_from_sync_and_a_find_never_add_a_stop(self):
        data('''
        local function count()
            local n=0 for _,s in ipairs(T.way(1429,2770)) do n=n+s.n end
            return n
        end
        local function wants(id) return id==2770 end
        local places=T.places(1429,wants)
        local p=places[1] local w,h=T.size(1429) local before=count()
        local spot=F.FarmRoute.spot(p.x/w,p.y/h)
        assert(F.FarmShare.load('FFM1\\nP|1429|2|2770|'..spot))
        assert(#T.places(1429,wants)==#places and count()==before)
        T.own(1429)[1]={id=2770,x=p.x,y=p.y,found=1,empty=0} T.version=T.version+1
        assert(#T.places(1429,wants)==#places and T.tally(1429,wants)==#places and count()==before)
        ''')

    def test_only_new_confirmed_places_change_the_estimated_odds(self):
        data('''
        local before=T.odds(1429,2770)
        local function reports(n)
            assert(F.FarmShare.load('FFM1\\nP|1429|'..n..'|2770|'..F.FarmRoute.spot(.9,.05)))
            return T.odds(1429,2770)
        end
        assert(reports(1)==before)
        local places=T.tally(1429,function(id) return id==2770 end)
        assert(math.abs(reports(2)-P.zone(1429).up[2770]/(places+1))<1e-8)
        ''')

    def test_the_places_follow_the_skill(self):
        data('''
        local N=F.FarmPlan addItem(10620,'Thorium Ore',5,'commodity') learn('Mining',186,250)
        local function wants(id,need) return id==10620 and N.can(id,need) end
        local function count(map) return #T.places(map,wants),T.tally(map,wants) end
        local few,told=count(1449) assert(few>0 and few==told,few..' and '..told)
        assert(count(1447)==0,'Azshara has rich veins alone')
        local _,needs,short=N.can(10620,275) assert(needs=='Mining 275' and short==25,needs)
        local share,need=T.open(1449,10620) assert(share>0 and share<1 and need==275) assert(T.open(1447,10620)==0 and T.open(1413,2770)==1)
        known[1].rank=300 N.forgetSkills() local all,every=count(1449) assert(all>few and all==every) assert(count(1447)>20)
        assert(T.open(1449,10620)==1)
        ''')

    def test_the_loop_leaves_out_what_the_player_cannot_mine(self):
        data('''
        debugprofilestop=function() return os.clock()*1000 end
        local N=F.FarmPlan learn('Mining',186,250)
        local function way() local w,wait=T.way(1449,10620) for _=1,400 do if not wait then break end run(0.05) w,wait=T.way(1449,10620) end return w end
        local small=way() assert(small and #small>=F.FarmRoute.LEAST)
        for _,s in ipairs(small) do
            local near=false
            for _,p in ipairs(T.listed(1449)) do for _,i in ipairs(p.items) do
                near=near or i.id==10620 and not i.need and math.abs(p.x-s.x)<100 and math.abs(p.y-s.y)<100
            end end
            assert(near,'a stop without one vein he can mine')
        end
        known[1].rank=300 N.forgetSkills() local whole=way() assert(#whole>#small,#whole..' and '..#small)
        ''')

    def test_the_plan_says_what_is_missing(self):
        data('''
        local N=F.FarmPlan addItem(10620,'Thorium Ore',5,'commodity') price(10620,5000,200) learn('Mining',186,250) world.level=60
        for _=1,400 do N.answer() if not N.working() then break end run(0.05) end
        for _,e in ipairs(N.answer().by[10620]) do assert(e.map~=1447,'nothing to mine in Azshara yet') end
        ''')


class OnePriceTests(unittest.TestCase):
    def test_the_discount_counts_on_the_farm_tab_too(self):
        data('''
        local C=F.Crafting C.rememberDiscount('Edna',10,now)
        for _,item in ipairs({2321,18567,2605}) do
            local price=C.merchantPrice(item) assert(price==math.floor(K.good(item).price*0.9+0.5),item)
            for _,s in ipairs(K.sellers(item)) do assert(s.price==price,item..': '..s.price..' and '..price) end
        end
        assert(C.lessDiscount(1.5)==1.35,'a stack of arrows is not whole copper apiece')
        ''')

    def test_the_pages_show_the_same_figures(self):
        data('''
        local N,V=F.FarmPlan,F.FarmView learn('Mining',186,300) learn('Herbalism',182,300) world.level=60 money=1e7
        for i,id in ipairs({2770,2771,2772,3858,10620,2447,765,2449,785,2450,8846,13463}) do
            if not F.Util.itemInfo(id) then addItem(id,'Item '..id,5,'commodity') end price(id,500+i*300,100+i)
        end
        for i,id in ipairs({2321,4357,4364,4361}) do addItem(id,'Goods '..id,5,'commodity') price(id,9000+i*500,20+i) end
        for _=1,400 do N.answer() if N.answer() and not N.working() then break end run(0.05) end
        local seen,n={},0
        for _,page in ipairs({'gather','vendors','all'}) do
            for _,r in ipairs(V.page(page).rows) do
                local old=seen[r.id]
                for _,field in ipairs({'name','qty','ask','profit','day','chance','cost'}) do
                    assert(not old or old[field]==r[field],r.id..' '..field..': '..tostring(old and old[field])..' and '..tostring(r[field]))
                end
                n=n+(old and 1 or 0) seen[r.id]=r
            end
        end
        assert(n>=6,'rows on two pages: '..n)
        ''')


class NearestTests(unittest.TestCase):
    def test_every_bundled_loop_reaches_three_stops_and_counts_its_places(self):
        data('''
        local R=F.FarmRoute
        for map,zone in pairs(F.Static.places.zones) do
            for what,text in pairs(zone.loops or {}) do
                local way=R.unpackLoop(text,zone.wide,zone.high)
                assert(#way>=R.LEAST and #text==7*#way,map..' '..what..' has '..#way..' stops')
                local ranks,n={},0
                for _,p in ipairs(way) do
                    assert(p.r>0 and p.r<=#way and not ranks[p.r] and p.n>=1)
                    ranks[p.r],n=true,n+p.n
                end
                local cloth=zone.cloth and zone.cloth[what]
                local count=cloth and cloth.n or T.tally(map,function(id) return P.takes(what,id) end)
                assert(count==n,map..' '..what..' has '..n..' of '..count..' places')
            end
        end
        assert(T.known(1416,3369)==1 and T.known(1424,3858)==2)
        ''')

    def test_packed_rows_run_from_south_to_north_and_every_spot_matches(self):
        data('''
        local R=F.FarmRoute
        for map,zone in pairs(F.Static.places.zones) do
            for _,group in ipairs({'ore','herb'}) do
                local last=R.FULL
                for at=3,#(zone[group] or ''),5 do
                    local y=R.read2(zone[group],at)
                    assert(y<=last,map..' '..group..' out of order') last=y
                end
            end
            local places=T.listed(map)
            for i=1,#places,20 do
                local p=places[i]
                table.insert(T.own(map),{id=p.items[1].id,x=p.x,y=p.y,found=1,empty=0})
            end
            T.version=T.version+1
            assert(#T.all(map)==#places and T.tally(map,function() return true end)==#places,map)
        end
        ''')

    def test_the_grid_finds_what_a_look_at_all_finds(self):
        data('''
        local R=F.FarmRoute local places=T.listed(1413) local near,all=R.grid(places),R.nearest(places)
        math.randomseed(3)
        for _=1,300 do
            local x,y=math.random(0,10133),math.random(0,6756) local best,d
            for _,p in ipairs(places) do local e=(p.x-x)^2+(p.y-y)^2 if not d or e<d then best,d=p,e end end
            local got=all(x,y) assert((got.x-x)^2+(got.y-y)^2==d) assert((near(x,y)~=nil)==(d<=R.JOIN^2+1e-6))
        end
        ''')


class ListReaderTests(unittest.TestCase):
    """AllTheThings' files are Lua calls; only what hangs directly on a merchant is for sale."""

    def read(self, text):
        folder = pathlib.Path(tempfile.mkdtemp())
        (folder / 'att' / 'zones').mkdir(parents=True)
        (folder / 'att' / 'zones' / 'z.lua').write_text(text, encoding='utf-8')
        return make_merchants.AllTheThings(folder, {'DARNASSUS': 1457}, {1457: ()}).people

    def test_what_a_quest_gives_is_not_for_sale(self):
        people = self.read('''root(ROOTS.Zones, { m(DARNASSUS, { n(VENDORS, {
            n(4217, {	-- Mathrengyl Bearwalker <Druid Trainer>
                ["coord"] = { 35.2, 8.0, DARNASSUS },
                ["groups"] = {
                    i(11020, {	-- Evergreen Pouch
                        ["groups"] = { i(11040) },	-- Morrowgrain
                    }),
                    i(2321, { ["cost"] = 100 }),	-- Fine Thread
                    i(9999, { ["cost"] = { { "i", 11040, 5 } } }),	-- for five Morrowgrain
                    i(8888, { ["sourceQuest"] = 3785 }),
                },
            }),
        }) }) })''')
        npc = people[4217]
        self.assertEqual([(m, round(x, 3), round(y, 3)) for m, x, y in npc['spots']], [(1457, 0.352, 0.08)])
        self.assertNotIn(11040, npc['goods'])
        self.assertEqual(npc['goods'][2321], (0, 100))
        self.assertLessEqual({9999, 8888}, npc['traded'])

    def test_a_merchant_behind_a_quest_sells_nothing_to_everyone(self):
        people = self.read('''root(ROOTS.Zones, { m(DARNASSUS, { n(VENDORS, {
            n(1, { ["coord"] = { 10, 20, DARNASSUS }, ["sourceQuest"] = 5, ["groups"] = { i(2321) } }),
        }) }) })''')
        self.assertTrue(people[1]['closed'])
        self.assertEqual(people[1]['goods'], {})


class RecordingTests(unittest.TestCase):
    """What players recorded in the running game (tools/make_seen.py)."""

    class Flat:
        """One zone of a thousand yards each way."""
        box = {1: ()}

        @staticmethod
        def place(m, x, y):
            return 0, x * 1000, y * 1000

    def test_seed_reports_are_separate_and_only_gathering_positions_count(self):
        text = """if forever then   -- forever: 3 spots
VG.SeedData = {
[1]="h,1400,900,Herb;s,5000,3500,Beast;m,0,500,Ore",
}
else   -- retail: 1 spots
VG.SeedData = {
[1]="m,4000,2100,Ore",
}
"""
        self.assertEqual(list(make_gather.reports(text, "forever")), [(1, "herb", .14, .09, "Herb")])
        self.assertEqual(list(make_gather.reports(text, "retail")), [(1, "ore", .4, .21, "Ore")])
        with self.assertRaises(ValueError):
            list(make_gather.reports(text.replace("3 spots", "4 spots"), "forever"))

    def test_extra_pins_do_not_raise_zone_counts_or_introduce_a_different_rank(self):
        places = {1: {'ore': {(100, 100): collections.Counter({10620: .7})}}}
        up = {1: collections.Counter({10620: .7})}
        reports = {(1, 324): [(.12, .10), (.2, .4)], (1, 175404): [(.4, .4)]}
        records = make_places.met(self.Flat, places, up, {324: 10620, 175404: 10620}, {175404: 275},
                                  self.seen({}), {10620}, reports=reports)
        self.assertEqual(len(records), 2)
        self.assertTrue(all(i == 10620 for _, _, i in records))
        self.assertEqual(up[1], {10620: .7})

    def test_catch_and_skin_examples_use_plain_solo_windows_in_one_zone(self):
        p = dict(uiMap=1, mapX=.25, mapY=.15, worldX=250, worldY=150, instance=0)
        row = dict(windows=30, positions=[p])
        keys = ['fishing:1', 'fishing:1|group', 'fishing:2', 'npc:3|spell:8617', 'npc:3|spell:8617|quest',
                'npc:3|spell:8617|bountifulHarvest:1', 'npc:3|spell:99999']
        sources = dict.fromkeys(keys, row)
        sources['npc:3|spell:8618'] = dict(row, positions=[p, dict(p, instance=2)])
        found = [key for _, _, key, _, _ in make_gather.solo({'sources': sources}, self.Flat)]
        self.assertEqual(found, ['fishing:1', 'npc:3|spell:8617'])

    def test_nearby_matches_only_the_nearest_place_of_the_right_rank(self):
        places = {1: {'ore': {(101, 100): {10620: 1}, (110, 100): {(10620, 275): .6}, (120, 100): {(10620, 275): .4}}}}
        observed = {(1, 175404): [(.101, .10), (.6, .7), (0, .1)], (2, 175404): [(.11, .10)]}
        matches = make_forever.corroborate(self.Flat, places, {175404: 10620}, {175404: 275}, {10620}, observed)
        self.assertEqual(matches, {(1, (110, 100), (10620, 275))})
        self.assertEqual(len(places[1]['ore']), 3)

    def test_world_and_zone_have_to_match(self):
        p = dict(uiMap=1, mapX=0.25, mapY=0.15, worldX=250, worldY=150, instance=0)
        positions = [p, dict(p, instance=1), dict(p, worldX=254), dict(p, uiMap=0), dict(p, mapY=0)]
        self.assertEqual(list(make_forever.positions({'positions': positions}, self.Flat)), [(1, 0.25, 0.15)])

    def test_two_sources_at_a_single_place_share_the_same_weight(self):
        places = {1: {'herb': {(100, 100): collections.Counter({2447: 1})}}}
        up = {1: collections.Counter({2447: 1})}
        seen = self.seen({'sp': {'o:656160': {'1': [102, 100]}}})
        batch = {(1, 656160): [(0.101, 0.1)], (1, 656161): [(0.101, 0.1)]}
        records = make_places.met(self.Flat, places, up, {656160: 2447, 656161: 765}, {}, seen, set(), [batch, batch])
        self.assertEqual(records, {(1, (100, 100), 2447), (1, (100, 100), 765)})
        self.assertEqual(up[1], {2447: 0.5, 765: 0.5})

    def test_a_report_matches_only_the_nearest_vein_of_the_same_skill(self):
        places = {1: {'ore': {(100, 100): collections.Counter({10620: 0.3}),
                              (110, 100): collections.Counter({(10620, 275): 0.2}),
                              (130, 100): collections.Counter({(10620, 275): 0.1})}}}
        up = {1: collections.Counter({10620: 0.6})}
        seen = self.seen({'sp': {'o:175404': {'1': [102, 100, 102, 100, 200, 200]}, 'o:324': {'1': [207, 200]}}})
        records = make_places.met(self.Flat, places, up, {324: 10620, 175404: 10620}, {175404: 275}, seen, {10620})
        self.assertIn((10620, 275), places[1]['ore'][200, 200])
        self.assertEqual(records, {(1, (110, 100), (10620, 275)), (1, (207, 200), 10620), (1, (200, 200), (10620, 275))})

    def test_two_skills_at_one_spot_add_no_extra_ore(self):
        places = {1: {'ore': {(100, 100): collections.Counter({10620: 0.4})}}}
        up = {1: collections.Counter({10620: 0.4})}
        seen = self.seen({'sp': {'o:175404': {'1': [102, 100, 101, 100, 1500, 100]}}})
        records = make_places.met(self.Flat, places, up, {175404: 10620}, {175404: 275}, seen, {10620})
        self.assertEqual(records, {(1, (100, 100), (10620, 275))})
        self.assertEqual(places[1]['ore'][100, 100], {10620: 0.2, (10620, 275): 0.2})
        self.assertEqual(up[1][10620], 0.4)


    def seen(self, *recordings, npcs='', sold=''):
        folder = pathlib.Path(tempfile.mkdtemp())
        (folder / 'seen' / 'recorded').mkdir(parents=True)
        for n, data in enumerate(recordings):
            (folder / 'seen' / 'recorded' / f'{n}.json').write_text(json.dumps(data), encoding='utf-8')
        (folder / 'seen' / 'NPCs.lua').write_text(f'ns.npcs = {{{npcs}}}\nns.sold = {{{sold}}}\nns.soldNames = {{}}', encoding='utf-8')
        (folder / 'seen' / 'Gather.lua').write_text(
            'kinds = {\n    [1] = { n = "Copper Vein", p = "mine", item = 2770, o = {1731} },\n  zones = {\n'
            '    [1] = {\n [1] = { c = "0000", f = "5a8c" },\n    } },\n', encoding='utf-8')
        return make_seen.Seen(folder)

    def test_the_price_and_the_stock_of_every_window_are_put_together(self):
        s = self.seen({'vend': {'7': {'10': [90, 1], '11': [500, 5], 't': 1}}}, {'vend': {'7': {'10': [100, 1, 1]}}},
                      {'vendx': {'7': {'i': {'10': 1}}}})
        self.assertEqual(s.goods[7], {10: (100, True), 11: (100, False)})
        self.assertEqual(s.whole[7], {10})

    def test_only_who_was_seen_in_this_game_counts(self):
        s = self.seen(npcs='[7]={"Ann","",1,50,50,"A",1},[8]={"Bob","",1,10,10,"H"}', sold='[10]={7,100,1,0,8,100,1,0}')
        self.assertEqual(s.goods, {7: {10: (100, False)}})
        self.assertEqual((s.people[7][0], s.people[7][1], 8 in s.people, 8 in s.known), ('Ann', 'A', False, True))

    def test_one_bad_reading_does_not_move_him(self):
        s = self.seen({'sp': {'c:7': {'1': [500, 500, 510, 500, 505, 505, 900, 900]}, 'o:1731': {'1': [100, 200]}}})
        spot, stays = s.standing(7, self.Flat)
        self.assertEqual((spot, stays), ((1, 0.505, 0.505), False))
        self.assertIsNone(s.standing(8, self.Flat))
        # 5a and 8c are 190 and 300 tenths of a hundredth, to the base of 36.
        self.assertEqual(s.nodes[1, 1731], [(0.1, 0.2), (0.19, 0.3)])


class SpawnGroupTests(unittest.TestCase):
    def test_only_entries_without_a_chance_share_the_rest(self):
        chances = make_places.pool_shares({'a': (1, 10), 'b': (1, 30), 'c': (1, 0), 'd': (1, 0),
                                          'e': (2, 0), 'f': (2, 0), 'g': (3, 25)})
        self.assertEqual(chances, {'a': 0.1, 'b': 0.3, 'c': 0.3, 'd': 0.3, 'e': 0.5, 'f': 0.5, 'g': 0.25})

    def test_a_group_gives_its_list_to_every_spot(self):
        folder = pathlib.Path(tempfile.mkdtemp())
        (folder / 'classic.sql').write_text(
            "INSERT INTO `spawn_group` VALUES (7,'Silithus - Ore',1,1,0,0,0,0),(8,'War effort',1,1,3,0,0,0),(9,'Wolves',0,0,0,0,0,0);\n"
            'INSERT INTO `spawn_group_entry` VALUES (7,324,0,0,0),(7,2047,0,0,5),(8,324,0,0,0),(9,69,0,0,0);\n'
            'INSERT INTO `spawn_group_spawn` VALUES (7,100,0),(7,101,1),(8,102,0),(9,103,0);\n',
            encoding='utf-8')
        found = make_places.groups(folder, '1')
        self.assertEqual(sorted(found), ['100', '101'])
        name, entries, often = found['100']
        self.assertEqual((name, often), ('Silithus - Ore', 0.5))
        self.assertEqual(dict(entries), {'324': 0.95, '2047': 0.05})


class SourceFolderTests(unittest.TestCase):
    """tools/make_places.py and tools/walk/seeds.py read and write only below the folder they are started in."""

    def setUp(self):
        tmp = tempfile.TemporaryDirectory()
        self.addCleanup(tmp.cleanup)
        self.top = pathlib.Path(tmp.name).resolve()
        (self.top / 'cache' / 'farm').mkdir(parents=True)
        (self.top / 'cache-old').mkdir()

    def test_a_folder_below_the_start_is_taken_even_before_it_exists(self):
        with contextlib.chdir(self.top / 'cache'):
            for typed in ('farm', './farm/', 'farm/../farm', str(self.top / 'cache' / 'farm')):
                self.assertEqual(make_places.below(typed), self.top / 'cache' / 'farm', typed)
            self.assertEqual(make_places.below('new/one'), self.top / 'cache' / 'new' / 'one')

    def test_a_folder_elsewhere_is_refused(self):
        with contextlib.chdir(self.top / 'cache'):
            for typed in ('..', '.', '', '../cache-old', 'farm/../../cache-old', str(self.top / 'cache-old'), str(self.top)):
                with self.assertRaises(SystemExit, msg=typed) as refused:
                    make_places.below(typed)
                self.assertIn(str(self.top / 'cache'), str(refused.exception))

    def test_a_link_that_leads_out_is_refused(self):
        try:
            (self.top / 'cache' / 'link').symlink_to(self.top / 'cache-old', target_is_directory=True)
        except OSError as error:
            self.skipTest(f'links need a right here: {error}')
        with contextlib.chdir(self.top / 'cache'), self.assertRaises(SystemExit):
            make_places.below('link')


if __name__ == '__main__':
    unittest.main()
