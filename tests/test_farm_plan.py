"""What to farm and buy: the rows of the pages, the trip and the zones (Modules/FarmPlan.lua, FarmStock.lua)."""

import unittest

from farm_world import world

PLAN = '''
N=F.FarmPlan;K=F.FarmStock;T=F.FarmTrip
function ready()
    for _=1,400 do local a=N.answer() if a and not N.working() then return a end run(0.05) end
    error('the plan never ends')
end
function show(rows)
    local t={}
    for i,r in ipairs(rows) do
        t[i]=string.format('%s|%s|%s|%s|%s|%s|%s|%s',r.id,r.name,r.sub or '',tostring(r.qty),tostring(r.profit),
            r.status and r.status.t or '',tostring(r.counts),tostring(r.dim))
    end
    return table.concat(t,'\\n')
end
function row(rows,id) for i,r in ipairs(rows) do if r.id==id then return r,i end end error(id..' is not in\\n'..show(rows)) end
function errors() local t={} for _,e in ipairs(F.db.errors or {}) do t[#t+1]=e.message end return table.concat(t,'\\n') end
price(2770,150,400) price(2447,90,300) price(765,60,300) price(2449,80,200) price(2589,40,500) price(2835,5,100)
learn('Mining',186,60)
'''


def plan(code='', **more):
    lua = world(PLAN + code, **more)
    errors = lua.eval('errors()')
    assert not errors, errors
    return lua


# Each frame a scan uses all the time the addon has; a look at the clock takes 0.05 ms.
BUSY = '''
local at=0 debugprofilestop=function() at=at+0.05 return at end
F.Scan.stepDue=function() return true end F.Scan.step=function() at=at+20 end
function frames(most)
    for n=1,most do run(0.05) if not N.working() then return n end end
    error('not ready after '..most..' frames')
end
'''


class GatherTests(unittest.TestCase):
    def test_a_rare_ore_is_no_row_until_the_player_has_brought_it(self):
        plan('''
        price(2775,900,300) learn('Mining',186,150)
        local function silver() for _,r in ipairs(N.gatherRows()) do if r.what==2775 then return r end end end
        ready() assert(not silver(),'nothing to promise an hour of')
        P.saved().rates[1429]={[2775]={secs=3600,stops=20,found=9,got={}}}
        F.Engine.changed() N.version=N.version+1 ready() assert(not silver(),'none came of that run')
        ''')

    def test_the_best_zone_of_each_material_and_what_the_player_cannot_gather(self):
        plan('''
        ready()
        local rows=N.gatherRows()
        local r,i=row(rows,'g:1429:2770')
        assert(i==1 and r.name=='Copper Ore' and r.sub=='Elwynn Forest' and r.about=='~','the first row is '..show(rows))
        -- 6 veins twice an hour, two pieces each, 17 of the 20 minutes: 6.8 pieces.
        assert(math.abs(r.qty-6.8)<0.01,r.qty)
        assert(math.abs(r.profit-6.8*r.parts[1].q.net)<1 and r.counts,r.profit)
        assert(r.status.t=='no data','nobody can know who is there')
        local h=row(rows,'g:1429:2447')
        assert(h.dim and h.status.t=='Herbalism' and not h.profit)
        learn('Herbalism',182,60) N.reset() ready()
        h=row(N.gatherRows(),'g:1429:2447')
        assert(not h.dim and h.profit>0)
        ''')

    def test_more_time_and_no_limit_change_the_figures(self):
        plan('''
        ready() local short=row(N.gatherRows(),'g:1429:2770').qty
        F.db.settings.farmTime=60 local long=row(N.gatherRows(),'g:1429:2770').qty
        assert(math.abs(long-24*57/60)<0.01 and long>short,long)
        F.db.settings.farmTime=0 assert(math.abs(row(N.gatherRows(),'g:1429:2770').qty-24)<0.01)
        ''')

    def test_own_runs_replace_the_first_figure(self):
        plan('''
        F.Farm.saved().rates[1429]={[2770]={secs=1800,stops=60,found=20,got={[2770]=30},at=now}}
        ready() local r=row(N.gatherRows(),'g:1429:2770')
        -- half of the hour is his own: 60 an hour, the other half the first 24.
        assert(math.abs(r.qty-(30+12)*17/60)<0.01 and r.about=='~',r.qty)
        F.Farm.saved().rates[1429][2770].secs=3600 N.reset() ready()
        r=row(N.gatherRows(),'g:1429:2770')
        assert(math.abs(r.qty-30*17/60)<0.01 and r.about=='',r.qty)
        ''')

    def test_a_price_without_sales_is_shown_and_not_counted(self):
        plan('''
        price(2770,150) ready() local r=row(N.gatherRows(),'g:1429:2770')
        assert(r.ask and not r.counts and not r.day,show(N.gatherRows()))
        ''')

    def test_a_flooded_market_takes_only_what_it_sells_in_two_days(self):
        plan('''
        price(2770,150,3) F.db.settings.farmTime=0 ready()
        local r=row(N.gatherRows(),'g:1429:2770') local q=r.parts[1].q
        assert(math.abs(r.profit-(q.perDay*2*q.net+(24-q.perDay*2)*q.vendor))<2,r.profit)
        ''')

    def test_a_zone_far_above_the_level_is_dim(self):
        plan('''
        world.level=10 world.maps[1436].low=30 price(2771,900,500) learn('Mining',186,120)
        F.Farm.saved().rates[1436]={[2771]={secs=3600,stops=60,found=20,got={[2771]=30},at=now}}
        ready() local r=row(N.gatherRows(),'g:1436:2771')
        assert(r.dim and r.status.t=='level 30+',show(N.gatherRows()))
        ''')

    def test_a_material_of_the_shopping_list_saves_its_whole_price(self):
        plan('''
        F.db.shopping={['c:2770']={qty=4}} ready()
        local r=row(N.gatherRows(),'g:1429:2770')
        assert(r.sub:find('you need 4'),r.sub)
        ''')


class VendorTests(unittest.TestCase):
    SELL = '''
    price(785,900,40) -- Mageroyal, 80c at Bernard Gump in Stormwind, one at a time
    '''

    def test_an_item_nobody_saw_is_shown_and_not_counted(self):
        plan(self.SELL + '''
        ready() local r=row(N.vendorRows(),'v:1302:785')
        -- Antonio Perelli has it too, but he walks between two zones, so the other one named is who stands still.
        assert(r.name=='Mageroyal' and r.sub=='Bernard Gump, Stormwind City • or Maria Lumere',r.sub)
        assert(r.status.t=='maybe there' and not r.counts and r.qty==2 and r.cost==80)
        assert(math.abs(r.profit-2*(r.parts[1].q.net-80))<1)
        ''')

    def test_a_visit_tells_what_is_there_and_when_it_is_back(self):
        plan(self.SELL + '''
        UnitGUID=function(u) return u=='npc' and 'Creature-0-1-0-1-1302-0000000001' or 'Player-1' end
        local name=UnitName UnitName=function(u) if u=='npc' then return 'Bernard Gump' end return name(u) end
        world.map=1453 fire('ZONE_CHANGED_NEW_AREA')
        merchantItems={{id=785,price=80,available=1}} fire('MERCHANT_SHOW') fire('MERCHANT_CLOSED')
        N.reset() ready() local r=row(N.vendorRows(),'v:1302:785')
        assert(r.status.t=='1 left' and r.counts and r.qty==1,show(N.vendorRows()))
        merchantItems={{id=785,price=80,available=0},{id=2589,price=1}} fire('MERCHANT_SHOW') fire('MERCHANT_CLOSED')
        assert(K.state(1302,785)=='out')
        N.reset() ready() r=row(N.vendorRows(),'v:1313:785') -- the other merchant who may have it
        merchantItems={{id=785,price=80,available=0}} UnitGUID=function() return 'Creature-0-1-0-1-1313-0000000001' end
        fire('MERCHANT_SHOW') fire('MERCHANT_CLOSED')
        N.reset() ready() r=row(N.vendorRows(),'v:8305:785') -- the third
        assert(r.status.t=='maybe there' and N.stockWord('new').t=='not seen' and N.stockWord('out').t=='sold out' and N.stockWord('no').t=='not sold')
        local seller for _,s in ipairs(K.sellers(785)) do seller=s.who.npc==1302 and s or seller end
        now=now+7300 assert(K.state(1302,785,seller)=='new','he has it again after two hours')
        merchantItems={{id=2589,price=1}} fire('MERCHANT_SHOW') fire('MERCHANT_CLOSED')
        assert(K.state(1313,785)=='out','the game takes what has sold out off his window')
        ''')

    # A merchant no list has, met by a character of either side.
    MEET = '''
    addItem(990001,'Odd Thing',5,'commodity') price(990001,90000,40)
    function meet(npc,faction)
        UnitFactionGroup=function() return faction end
        UnitGUID=function(u) return u=='npc' and 'Creature-0-1-0-1-'..npc..'-0000000001' or 'Player-1' end
        merchantItems={{id=990001,price=10}} fire('MERCHANT_SHOW') fire('MERCHANT_CLOSED')
    end
    function play(faction) UnitFactionGroup=function() return faction end end
    function there(npc) for _,w in ipairs(K.onMap(1429)) do if w.npc==npc then return true end end return false end
    function sells(npc) for _,s in ipairs(K.sellers(990001)) do if s.who.npc==npc then return true end end return false end
    '''

    def test_a_merchant_met_by_the_other_side_is_not_offered(self):
        plan(self.MEET + '''
        meet(999001,'Horde') assert(there(999001))
        play('Alliance') assert(not there(999001),'he is no merchant of this side')
        meet(999001,'Alliance') assert(there(999001)) play('Horde') assert(there(999001),'both sides have met him')
        P.saved().npcs[999002]='1429 '..F.FarmRoute.spot(0.5,0.5)..' Old Friend' K.version=K.version+1
        assert(K.person(999002).name=='Old Friend' and there(999002),'kept before the side was')
        ''')

    def test_one_auction_house_for_both_sides_does_not_mix_their_merchants(self):
        plan(self.MEET + '''
        F.Compat.caps.factionHouses=false local scope=F.Engine.scope() price(990001,90000,40)
        meet(999001,'Horde') play('Alliance')
        assert(F.Engine.scope()==scope and K.met()[990001] and not sells(999001) and not K.nearest(990001))
        play('Horde') assert(sells(999001) and K.nearest(990001).npc==999001)
        ''')

    def test_the_purse_buys_the_best_return_first(self):
        plan(self.SELL + '''
        price(2449,2000,40) -- three Earthroot at 80c
        money=250 ready() local rows=N.vendorRows()
        assert(not row(rows,'v:1302:2449').poor and row(rows,'v:1302:785').poor==false,show(rows))
        local got,left=N.afford(ready().offers,250)
        assert(#got==1 and got[1].item==2449 and left==10,#got)
        money=70 rows=N.vendorRows() assert(row(rows,'v:1302:2449').status.t=='too dear')
        F.db.settings.farmGold=false rows=N.vendorRows() assert(row(rows,'v:1302:2449').status.t=='maybe there')
        ''')

    def test_the_other_side_is_left_out(self):
        plan(self.SELL + '''
        UnitFactionGroup=function() return 'Horde' end
        ready() for _,r in ipairs(N.vendorRows()) do assert(r.who.npc~=1302,r.id) end
        ''')


class PageTests(unittest.TestCase):
    def test_a_levelling_plan_counts_as_needed(self):
        plan('''
        ready() assert(not row(N.gatherRows(),'g:1429:2770').sub:find('you need',1,true))
        F.Levelling.have=function() return 4 end
        F.Levelling.want({materials={[2770]=20},steps={},training=0,patternCost=0,vendorBack=0})
        assert(F.Levelling.wanted[2770]==16 and N.needs()[2770]==16)
        run(6) ready() local r=row(N.gatherRows(),'g:1429:2770')
        assert(r.sub:find('you need 16',1,true) or r.sub:find('you need',1,true),r.sub)
        ''')

    def test_a_craft_that_brings_more_is_named(self):
        plan('''
        addItem(2840,'Copper Bar',10,'commodity') price(2770,100) price(2840,260)
        F.Engine.char().recipes={[1]={name='Copper Bar',out=2840,n=1,r={{2770,1}},learned=true}}
        ready() local r=row(N.gatherRows(),'g:1429:2770')
        assert(r.sub:find('craft Copper Bar: +63%',1,true),r.sub)
        price(2840,60) N.reset() ready() r=row(N.gatherRows(),'g:1429:2770')
        assert(r.craft.gain<0 and not r.sub:find('craft',1,true),r.sub)
        F.FarmView.choose('gather',r.id) local p=F.FarmView.page('gather')
        assert(p.hint:find('less than selling it',1,true),p.hint)
        ''')

    def test_the_bags_are_left_to_selling(self):
        plan(VendorTests.SELL + '''
        F.Advisor.shownPlan=function() return {{id='post',gold=90000,minutes=4,count=30,items={{key='c:2770',gold=90000}}}} end
        ready() local rows=N.allRows() row(rows,'g:1429:2770')
        for _,r in ipairs(rows) do assert(r.kind=='gather' or r.kind=='vendor',r.id..' is '..tostring(r.kind)) end
        assert(N.best(rows).id=='g:1429:2770',N.best(rows).id)
        ''')

    def test_everything_is_the_sum_of_gather_and_vendors(self):
        plan(VendorTests.SELL + '''
        ready()
        local function sum(what)
            local all,gather,goods=N.allRows(),N.gatherRows(),N.vendorRows()
            assert(#gather>0 and #goods>0 and #all==#gather+#goods,what..': '..#all..' is not '..#gather..' and '..#goods)
            for _,list in ipairs({gather,goods}) do for _,r in ipairs(list) do row(all,r.id) end end
            return all
        end
        row(sum('20 minutes'),'g:1429:2447') -- what he cannot gather yet is in both
        F.db.settings.farmTime=0 sum('no limit') F.db.settings.farmTime=60 sum('an hour')
        money=10 sum('a small purse')
        F.db.settings.farmTime=20 money=100000
        -- A merchant half an hour away: a row all the same, but below and with his minutes.
        for _,o in ipairs(N.answer().offers) do o.way=1800 end now=now+61
        local all=sum('far merchants')
        local seen=0 for i,r in ipairs(all) do
            if r.kind=='vendor' then seen=seen+1
                assert(r.dim and not r.counts and r.sub:find('30 min away',1,true),show(all))
                assert(not row(N.vendorRows(),r.id).sub:find('min away',1,true),'the row of Vendors stays as it was')
            end
        end
        assert(seen>0 and N.best(all).kind=='gather')
        local count=F.UI.common.farm.counter('allRows')()
        assert(count==#N.gatherRows()+#N.vendorRows(),count)
        local page=F.FarmView.page('all')
        assert(page.count=='Gather: '..#N.gatherRows()..' + Vendors: '..#N.vendorRows(),page.count)
        ''')

    def test_zones_and_the_minutes_to_them(self):
        plan('''
        ready() local rows=N.zoneRows()
        local r=row(rows,'z:1429') assert(r.minutes==0 and r.name=='Elwynn Forest' and r.best)
        local w=row(rows,'z:1436') assert(w.minutes>1 and w.minutes<15,w.minutes)
        ''')

    def test_another_house_of_the_player_that_pays_more(self):
        plan('''
        local other='Dawn-Alliance'
        F.db.chars['Alt-Dawn']=nil
        F.db.chars['Dawn-Alt']={profile={faction='Alliance'}}
        F.db.markets[other]={history={}} price(2770,400,300,other)
        ready() local rows=N.serverRows()
        local r=row(rows,'s:2770')
        assert(r.house=='Dawn, Alliance' and r.gain>1 and r.there>r.ask,tostring(r.house))
        ''')

    def test_a_trip_takes_the_merchant_when_he_is_worth_the_way(self):
        plan('''
        price(785,90000,40) ready()
        local trip=N.trip()
        assert(trip.row.id=='g:1429:2770' and trip.before[1] and trip.before[1].who.npc==1302,'to him first')
        assert(not trip.box and trip.maybe>0 and trip.farm<17 and trip.farm>10,trip.farm)
        F.db.settings.farmTime=60 trip=N.trip()
        assert(trip.box.map==1453 and trip.after[1].who.npc==1302 and not trip.before[1],'on the way to the auction house')
        price(785,900,40) price(2770,3000,400) now=now+61 N.reset() ready() trip=N.trip()
        assert(not trip.before[1] and not trip.after[1],'a few silver are not worth the way')
                ''')

    def test_a_trip_leaves_out_who_the_gold_no_longer_covers(self):
        plan('''
        local a=ready()
        local function offer(npc,name,x,y,item)
            local who={npc=npc,name=name,map=1429,x=x,y=y}
            return {item=item,who=who,seller={who=who},price=10000,qty=1,gain=500000,state='in',way=60,q={perDay=5},info={}}
        end
        a.offers={offer(1,'First',0.45,0.5,785),offer(2,'Second',0.5,0.55,2450)}
        F.db.settings.farmTime=60
        local function go(gold) F.Engine.wallet=function() return gold end N.version=N.version+1 now=now+1 return N.trip() end
        local both,one,none=go(20000),nil,nil assert(#both.before==2)
        one=go(10000) none=go(0) assert(#one.before==1 and #one.before[1].buy==1 and #none.before==0,#one.before)
        assert(none.farm>one.farm and one.farm>both.farm,'the time of a visit that is left out goes to farming')
        assert(math.abs(none.farm-one.farm-one.before[1].extra/60)<0.01)
        one=go(10000) F.FarmView.showMap(1429,'trip',{row=one.row}) assert(F.FarmView.page('map'))
        ''')

    def test_gear_to_buy_shows_what_it_brings(self):
        plan('''
        addItem(990002,'Fine Boots',100) local key=F.AH.keyFor(990002) assert(key and key:sub(1,2)~='c:',key)
        local h={scan={market=50000,at=now},days={{d=math.floor(now/86400),min=50000,m=50000,q=10}}}
        F.Market.recordSales(h,{[50000]=5},86400,now) h.sales.pairs=20
        F.Data.market(F.db,F.Engine.scope()).history[key]=h P.forgetQuotes()
        P.start({map=1429,what=2770,buy={{npc=1,name='Cobbler',map=1429,x=0.5,y=0.5,items={990002,785},qty={1,1},price={10000,80}}}})
        local seen={} for _,r in ipairs(F.FarmView.page('run').rows) do seen[r.id]=r end
        local boots=seen['b:1:990002'] assert(boots.profit>30000,tostring(boots.profit))
        assert(seen['b:1:785'],'goods by the piece are there as before')
        ''')

    def test_nothing_is_known_without_the_lists_and_without_prices(self):
        plan('''ready() assert(#N.gatherRows()==0 and #N.vendorRows()==0 and #N.allRows()==0 and #N.zoneRows()==0)
        assert(N.trip()==nil and N.best({})==nil)''', data=False)

    def test_a_scan_does_not_hold_up_a_page_that_waits(self):
        # A scan being packed took the whole share of each frame, and the list came after 37 seconds.
        plan(BUSY + '''
        N.reset() assert(not N.answer() and N.waited())
        local n=frames(60) assert(n<=12,n..' frames for the first list')
        -- New prices for a list that is on the screen come behind the scan, but they come.
        now=now+N.FRESH F.Engine.changed() assert(N.answer() and N.working() and not N.waited())
        n=frames(400) assert(n>2 and n<=300,n..' frames for the next one')
        ''')

    def test_a_page_opened_in_a_fight_gets_its_list(self):
        plan(BUSY + '''
        InCombatLockdown=function() return true end
        N.reset() N.answer() frames(200)
        F.Scan.step=function() end F.Scan.stepDue=function() return false end
        now=now+N.FRESH F.Engine.changed() N.answer() run(3)
        assert(N.working() and N.answer(),'a list that is there waits for the end of the fight')
        InCombatLockdown=function() return false end run(1) assert(not N.working())
        ''')

    def test_a_page_that_waited_is_drawn_at_once(self):
        plan('''
        N.reset() N.answer() F.Engine.urgent=nil while N.working() do N.work() end assert(F.Engine.urgent)
        F.Engine.urgent=nil now=now+N.FRESH F.Engine.changed() N.answer() while N.working() do N.work() end
        assert(not F.Engine.urgent,'a newer list takes its turn')
        ''')

    def test_the_first_list_is_ready_before_farm_is_opened(self):
        plan('''
        N.reset() run(3) assert(not N.working(),'nobody looks at the addon')
        fire('AUCTION_HOUSE_SHOW') UI.frame:Show()
        local told=0 F.Engine.listen('farmPlan',function() told=told+1 end)
        run(3) assert(told==0,'no page has to be drawn for it')
        assert(N.answer() and #N.allRows()>0)
        ''')

    def test_a_character_who_can_gather_nothing_sees_the_page(self):
        plan('''
        known={} learn('Cooking',185,1) UnitLevel=function() return 1 end K.items=function() return {} end ready()
        local rows=N.allRows() assert(#rows>0) for _,r in ipairs(rows) do assert(r.dim and not r.entry,r.id) end
        assert(not N.trip(rows[1]),'nowhere to go yet')
        local page=F.FarmView.page('all') assert(page.on==rows[1] and page.main)
        ''')

    def test_the_prices_of_another_house_are_not_shown(self):
        plan('''
        ready() local mine=N.answer()
        F.Engine.house='Neutral'
        assert(N.answer()==nil and N.waited(),'another house has other prices')
        ready() assert(N.answer()~=mine and N.answer().house==F.Engine.scope())
        ''')

    def test_prices_are_read_again_only_when_one_changed(self):
        plan('''
        ready() local read,quote=0,F.Market.usual
        F.Market.usual=function(...) read=read+1 return quote(...) end
        local function again() read=0 now=now+N.FRESH N.answer() ready() return read end
        K.version=K.version+1 assert(again()==0,'the stock of a merchant is no price: '..read)
        F.Engine.changed() assert(again()>0)
        ''')

    def test_the_whole_plan_is_worked_out_in_pieces(self):
        plan('''
        local at=0 debugprofilestop=function() at=at+0.05 return at end
        local n=0 repeat n=n+1 local a=N.answer() run(0.05) until a and not N.working() or n>2000
        assert(n>3 and n<2000,n)
        ''')


if __name__ == '__main__':
    unittest.main()
