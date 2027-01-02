"""A run: riding the loop, what stands in the way, a reload, what it teaches and what it earned (Modules/FarmTrip.lua)."""

import unittest

from farm_world import world

RUN = '''
N=F.FarmPlan;T=F.FarmTrip
price(2770,150,400) price(2835,5,100) price(2447,90,300)
learn('Mining',186,60)
UI=nil
function ready()
    for _=1,400 do local a=N.answer() if a and not N.working() then return a end run(0.05) end
    error('the plan never ends')
end
function begin(limit,what)
    ready() local r
    for _,e in ipairs(N.gatherRows()) do if e.what==(what or 2770) then r=e end end
    F.db.settings.farmTime=limit or 0
    assert(N.startRun(r),'no run')
    for _=1,2000 do if not T.working() then break end run(0.05) end
    run(0.5)
    return P.run()
end
-- Rides to the next stop and past it; `find` opens a vein there.
function stop(find)
    local goal=T.goal()
    ride(goal.map,goal.x,goal.y,40)
    if find then loot('GameObject',1731,{{2770,3},{2835,2}}) run(1) end
    local next=T.goal()
    if not find then ride(next.map,next.x+(next.x<0.5 and 0.03 or -0.03),next.y,40) end
end
function errors() local t={} for _,e in ipairs(F.db.errors or {}) do t[#t+1]=e.message end return table.concat(t,'\\n') end
'''


def ride(code='', **more):
    lua = world(RUN + code, **more)
    errors = lua.eval('errors()')
    assert not errors, errors
    return lua


class RideTests(unittest.TestCase):
    def test_the_loop_leads_from_stop_to_stop(self):
        ride('''
        local r=begin()
        assert(#T.trail.stops>=5,'a loop of '..#T.trail.stops)
        local first=T.goal() assert(first.kind=='node' and first.map==1429 and T.now.dist)
        ride(1429,first.x,first.y,20) assert(T.now.here,'at the stop')
        loot('GameObject',1731,{{2770,3},{2835,2}}) run(1)
        assert(r.stops==1 and r.found==1 and r.got[2770]==3 and r.got[2835]==2)
        local second=T.goal() assert(second.x~=first.x or second.y~=first.y,'on to the next')
        ride(1429,second.x,second.y,20)
        local third_at=T.trail.at
        ride(1429,second.x+(second.x<0.5 and 0.03 or -0.03),second.y,20)
        assert(r.stops==2 and r.found==1 and r.empty==1 and T.trail.at==third_at+1,'passed without a find')
        assert(r.marks=='10',r.marks)
        ''')

    def test_a_rare_ore_rides_the_places_it_can_be_at(self):
        ride('''
        local zone,map=F.Static.places.zones
        for id,z in pairs(zone) do if z.oreKinds and table.concat(z.oreKinds,' '):find('2775:') and (not map or id<map) then map=id end end
        assert(not zone[map].loops[2775])
        local way,wait=T.way(map,2775)
        for _=1,2000 do if not T.working() then break end run(0.05) end
        way=T.way(map,2775) assert(way and #way>=3,'a loop of the silver places')
        assert(T.known(map,2775)==nil)
        ''')

    def test_the_arrow_turns_with_the_player(self):
        ride('''
        begin() local g=T.goal()
        world.x,world.y=g.x,g.y+0.1 world.facing=0 run(0.3)
        assert(math.abs(T.now.turn)<0.01 and T.now.facing,'north of him, he faces north')
        world.facing=math.pi/2 run(0.3)
        assert(math.abs(T.now.turn+math.pi/2)<0.01 and not T.now.facing,'to his right when he faces west: '..T.now.turn)
        assert(math.abs(T.now.dist-0.1*F.Farm.zone(1429).high)<2,T.now.dist)
        ''')

    def test_a_corner_cut_leaves_the_stops_before_it(self):
        ride('''
        begin() local at=T.trail.at local s=T.trail.stops[at+2]
        local w,h=T.size(1429)
        world.x,world.y=s.x/w,s.y/h run(0.5)
        assert(T.trail.at==at+2,'at '..T.trail.at)
        ''')

    def test_a_find_is_remembered_and_drawn_into_the_next_loop(self):
        ride('''
        world.x,world.y=0.9,0.05
        loot('GameObject',1731,{{2770,3}})
        local n=0 for _,p in ipairs(T.places(1429,function(id) return id==2770 end)) do
            local w,h=T.size(1429) if math.abs(p.x-0.9*w)<30 and math.abs(p.y-0.05*h)<30 then n=n+1 end
        end
        assert(n==1,'one new place: '..n)
        run(10) loot('GameObject',1731,{{2770,3}})
        fire('PLAYER_LOGOUT') assert(F.db.farm.places[1429]:find('2770'))
        ''')

    def test_a_loop_appears_once_enough_places_are_found(self):
        ride('''
        local zone=F.Static.places.zones[1429] zone.loops,zone.ore=nil,nil
        P.start({map=1429,what=2770}) run(1) assert(#T.trail.stops==0 and not T.goal())
        for i=1,3 do
            world.x,world.y=0.2+0.1*i,0.3+0.05*(i%2) run(20) loot('GameObject',1731,{{2770,3}}) run(1)
            assert(#T.trail.stops==(i<3 and 0 or 3),i..' finds, '..#T.trail.stops..' stops')
        end
        assert(T.goal().kind=='node' and T.trail.passed[1]=='1' and T.trail.at==2,'not back to the vein just opened')
        world.x,world.y=0.7,0.6 loot('GameObject',1731,{{2770,3}}) run(1) assert(#T.trail.stops==3,'the loop stays')
        ''')

    def test_places_of_others_make_a_loop_too(self):
        ride('''
        local zone=F.Static.places.zones[1429] zone.loops,zone.ore=nil,nil
        P.start({map=1429,what=2770}) run(1) assert(#T.trail.stops==0)
        local spots='' for i=1,4 do spots=spots..F.FarmRoute.spot(0.2+0.1*i,0.3+0.05*(i%2)) end
        assert(F.FarmShare.load('FFM1\\nP|1429|2|2770|'..spots)) run(1) assert(#T.trail.stops==4)
        ''')

    def test_skipping_twice_leaves_a_stop_out(self):
        ride('''
        local r=begin() local n,s=#T.trail.stops,T.next()
        for lap=1,2 do
            for i=1,n do if T.next()==s then T.skip() break else T.trail.at=T.trail.at%n+1 end end
        end
        assert(#T.trail.stops==n-1,'left out') assert(T.leftCount(1429)==1)
        T.bringBack(1429) assert(T.leftCount(1429)==0)
        ''')

    def test_a_merchant_of_the_trip_comes_first(self):
        ride('''
        ready() local row=N.gatherRows()[1]
        N.startRun(row,{before={{who={npc=1302,name='Bernard Gump',map=1453,x=0.6,y=0.5},buy={{item=785,qty=2,gain=700}}}},farmed=500})
        run(1) local g=T.goal() assert(g.kind=='shop' and g.name=='Bernard Gump' and T.now.dist>100,'over the border')
        assert(P.run().farmed==0 and T.detour())
        UnitGUID=function(u) return u=='npc' and 'Creature-0-1-0-1-1302-0000000001' or nil end
        merchantItems={{id=2589,price=1}} fire('MERCHANT_SHOW') run(1) fire('MERCHANT_CLOSED') run(1)
        assert(T.goal().kind=='node' and not T.detour(),'then the loop')
        ''')


class PauseTests(unittest.TestCase):
    def test_a_reload_goes_on_and_a_login_waits(self):
        ride('''
        local r=begin() stop(true) stop(false) local secs,at=r.secs,T.trail.at
        fire('PLAYER_LOGOUT') T.reset() now=now+20
        fire('PLAYER_ENTERING_WORLD',false,true) run(1)
        assert(P.run().secs<secs+3 and not P.run().paused,'the reload does not count')
        for _=1,2000 do if not T.working() and #T.trail.stops>0 then break end run(0.05) end
        assert(T.trail.at==at,'the same stop: '..T.trail.at..' for '..at)
        fire('PLAYER_LOGOUT') T.reset() now=now+90000
        fire('PLAYER_ENTERING_WORLD',true,false) run(5)
        assert(P.run().paused=='left' and P.question()=='paused')
        local was=P.run().secs run(5) assert(P.run().secs==was)
        P.resume() run(2) assert(P.run().secs>was)
        ''')

    def test_bags_that_are_full_again_ask_again(self):
        ride('''
        F.Compat.freeReagentSlots=function() return free or 10 end
        begin() free=0 assert(P.question()=='full' and T.toMail())
        T.skip() run(1) assert(T.goal().kind=='node' and not P.question(),'he knows it')
        free=10 run(1) free=0 run(1) assert(P.question()=='full','he made room, and it is full again')
        T.toMail() T.skip() run(1) assert(not P.question())
        fire('MAIL_SHOW') fire('MAIL_CLOSED') assert(P.question()=='full','a mailbox was there and the bags are still full')
        ''')

    def test_time_up_full_bags_and_idle(self):
        ride('''
        F.Compat.freeReagentSlots=function() return free or 10 end
        local r=begin(20) assert(r.limit==1200 and not P.question())
        r.secs=1200 assert(P.question()=='time') P.noLimit() assert(not P.question())
        free=0 assert(P.question()=='full')
        assert(T.toMail() and T.goal().kind=='mail' and not P.question(),'led to a mailbox')
        fire('MAIL_SHOW') free=10 fire('MAIL_CLOSED') assert(T.goal().kind=='node')
        now=now+1 run(1) r.lootAt=r.secs-P.IDLE run(1) assert(r.paused=='idle',tostring(r.paused))
        loot('GameObject',1731,{{2770,3}}) assert(not r.paused,'loot goes on by itself')
        world.afk=true run(1) assert(r.paused=='away') world.afk=false run(2) assert(not r.paused)
        ''')


class ResultTests(unittest.TestCase):
    def test_a_run_is_kept_teaches_and_earns(self):
        ride('''
        local r=begin()
        for i=1,6 do stop(i%2==0) end
        r.farmed=1800 r.secs=1900
        local result=P.finish()
        assert(not P.run() and result.stops>=6 and result.found==3)
        local rate=F.db.farm.rates[1429][2770] assert(rate.secs==1800 and rate.got[2770]==9)
        assert(result.taught.id==2770 and result.taught.hour==18 and result.taught.from==24,result.taught.hour)
        assert(result.taught.to==21 and result.taught.own==0 and result.taught.now==30,result.taught.to)
        local list=P.sessions(7) assert(#list==1)
        local earned,rest,units,sold=P.sessionMoney(list[1])
        assert(earned==0 and rest>0 and units>=15 and sold==0,rest)
        P.onSale('c:2770',5,700,2) -- two of them were bought
        earned,rest,units,sold=P.sessionMoney(list[1])
        assert(earned==420 and sold==3,earned)
        P.onNamedSale('Copper Ore',20,2000)
        earned,rest,units,sold=P.sessionMoney(list[1]) assert(sold==9,'never more than it brought: '..sold)
        ''')

    def test_the_mail_of_a_sale_pays_the_run(self):
        ride('''
        begin() stop(true) stop(true) P.finish()
        F.Trade.onInvoice({item='Copper Ore',bid=900,cut=45,count=6})
        local earned,_,_,sold=P.sessionMoney(P.sessions(7)[1])
        assert(sold==6 and earned==855,earned)
        ''')

    def test_worth_an_hour_falls_when_the_place_dries_up(self):
        ride('''
        local r=begin() for i=1,8 do P.stop(true) P.add('c:2770',3,'m') r.farmed=r.farmed+60 end
        local _,rich=P.worthNow() for i=1,20 do P.stop(false) r.farmed=r.farmed+60 end
        local _,poor=P.worthNow() assert(rich>0 and poor<rich/3,rich..' '..poor)
        ''')

    def test_a_repair_is_charged_once(self):
        ride('''
        local r=begin()
        local function gather(n) for _=1,n do P.stop(true) P.add('c:2770',3,'m') r.farmed=r.farmed+60 end end
        gather(5) r.repairs=10000 local _,low=P.worthNow()
        gather(20) local _,hour=P.worthNow() local pays=P.total({['c:2770']=3})*60
        assert(math.abs(hour-pays)<pays/20,'the last stops brought '..pays..', not '..hour)
        r.repairs=20000 local _,after=P.worthNow() assert(low<hour and after<hour,'a repair just paid lowers it')
        ''')

    def test_a_flight_is_timed_once(self):
        ride('''
        local function point(id,name,map)
            local _,n,w=T.world(map,0.5,0.5)
            return {nodeID=id,name=name,position={x=(20000-w)/40000,y=(10000-n)/26667},faction=2}
        end
        world.points[1415]={point(2,'Stormwind',1453),point(4,'Sentinel Hill',1436)}
        world.map,world.x,world.y=1453,0.5,0.5 T.forgetFlights()
        local guess,about=T.between({map=1453,x=0.5,y=0.5},{map=1436,x=0.5,y=0.5})
        assert(math.abs(guess-88)<2 and about,'78 seconds plus boarding')
        local back,estimate=T.between({map=1436,x=0.5,y=0.5},{map=1453,x=0.5,y=0.5})
        assert(math.abs(back-92)<2 and estimate,'82 in the other direction')
        fire('PLAYER_CONTROL_LOST') world.taxi=true run(90)
        world.map,world.taxi=1436,false fire('PLAYER_CONTROL_GAINED')
        assert(F.db.farm.flights['2:4']==90,tostring(F.db.farm.flights['2:4']))
        local secs,still=T.between({map=1453,x=0.5,y=0.5},{map=1436,x=0.5,y=0.5})
        assert(math.abs(secs-100)<2 and not still,'and ten seconds to get on: '..secs)
        local reverse,aboutBack=T.between({map=1436,x=0.5,y=0.5},{map=1453,x=0.5,y=0.5})
        assert(reverse==back and aboutBack,'a personal flight only replaces its own direction')
        ''')


TRACK = '''
local on=true F.Compat.tracking=function() return {{index=2,name='Find Minerals',spell=2580,active=on}} end
function track(set) on=set end
function at(i) local s=T.trail.stops[i] return s.x/T.size(1429),s.y/select(2,T.size(1429)) end
'''


class EmptyStopTests(unittest.TestCase):
    def test_a_stop_with_nothing_there_is_left_by_itself(self):
        ride(TRACK + '''
        local r=begin() local goal,i=T.goal(),T.trail.at
        ride(1429,goal.x,goal.y,20) assert(T.now.here and T.now.wait and T.now.wait<=4,'it counts down')
        run(2) assert(T.trail.at==i,'not at once')
        local told F.Engine.listen('farmStop',function() told=T.now.here end)
        run(3) assert(T.trail.at==i+1 and r.stops==1 and r.empty==1 and r.marks=='0',r.marks)
        assert(not T.now.wait and T.trail.leftAt and T.now.dist>0,'the arrow is on the next one')
        assert(told==false,'from the moment the card hears of it')
        -- Without the tracking he has to look around.
        track(false) goal=T.goal() ride(1429,goal.x,goal.y,20) run(6) assert(T.trail.at==i+1,'6 seconds are not enough')
        run(5) assert(T.trail.at==i+2)
        local all=T.trail.stops T.trail.stops={all[T.trail.at]} T.trail.at=1 local n=r.stops goal=T.goal()
        ride(1429,goal.x,goal.y,20) run(30) assert(r.stops==n,'the only stop is not passed again and again')
        T.trail.stops=all T.trail.at=i+2
        F.db.settings.farmSkip=false goal=T.goal() ride(1429,goal.x,goal.y,20) run(30) assert(T.trail.at==i+2 and not T.now.wait,'switched off')
        ''')

    def test_it_waits_for_a_fight_a_vein_being_opened_and_one_the_pointer_found(self):
        ride(TRACK + '''
        begin() local goal,i=T.goal(),T.trail.at
        InCombatLockdown=function() return true end
        ride(1429,goal.x,goal.y,20) run(8) assert(T.trail.at==i and not T.now.wait,'a fight')
        InCombatLockdown=function() return false end
        fire('UNIT_SPELLCAST_SENT','player','Copper Vein') run(8) assert(T.trail.at==i,'he is mining')
        loot('GameObject',1731,{{2770,3}}) run(1) assert(T.trail.at==i+1 and P.run().empty==0 and P.run().found==1)
        goal=T.goal() ride(1429,goal.x,goal.y,20)
        -- The game says what is under the pointer, in the world as on the minimap.
        UI.common.farmMap.onDot(nil,{lines={{leftText='|TInterface\\\\x:0|t Copper Vein'}}}) run(20) assert(T.trail.at==i+1,'seen')
        run(40) assert(T.trail.at==i+2,'but nobody took it')
        '''.replace('begin()', "begin() UI=F.UI", 1))

    def test_cloth_has_no_empty_stops_to_leave(self):
        ride(TRACK + '''
        price(2589,60,200) local r=begin(0,2589) local goal=T.goal() assert(goal and goal.kind=='node')
        local i=T.trail.at ride(1429,goal.x,goal.y,20) run(30) assert(T.trail.at==i and not T.now.wait,'enemies come back')
        ''')

    def test_a_find_after_all_takes_the_empty_stop_back(self):
        ride(TRACK + '''
        local r=begin() local goal,i=T.goal(),T.trail.at
        ride(1429,goal.x,goal.y,20) run(5) assert(T.trail.at==i+1 and r.empty==1)
        local function counted() local n=0 for _,p in ipairs(T.own(1429)) do if p.id==0 then n=n+p.empty end end return n end
        assert(counted()==1)
        loot('GameObject',1731,{{2770,3}}) run(1)
        assert(r.stops==1 and r.found==1 and r.empty==0 and r.marks=='1' and counted()==0,r.stops..' '..r.marks)
        assert(T.trail.at==i+1 and T.trail.passed[i]=='1')
        ''')

    def test_a_skip_in_sight_of_the_minimap_is_an_empty_stop(self):
        ride(TRACK + '''
        begin() local lap=#T.trail.stops
        for _=1,2 do local i=T.trail.at local x,y=at(i) world.x,world.y=x+0.02,y run(1) T.skip() end
        assert(P.run().stops==2 and P.run().empty==2 and not next(P.run().skips),'seen empty, not unwanted')
        for _,p in ipairs(T.own(1429)) do assert(p.id~=0 or p.empty==1) end
        assert(#T.trail.stops==lap)
        -- From afar nobody saw it.
        local x,y=at(T.trail.at) world.x,world.y=(x+0.5)%1,y run(1) T.skip() assert(next(P.run().skips))
        ''')

    def test_how_many_empty_stops_are_too_many(self):
        ride('''
        begin() local part,pace=T.odds(1429,2770) assert(part and part>0 and part<1 and pace==T.PACE,part)
        local n=T.crowdAt(1429,2770) assert(n>=6,n)
        local r=P.run() r.empty=n-1 T.trail.stops[n+5]=T.trail.stops[1] -- a loop longer than that
        for i=#T.trail.stops+1,n+5 do T.trail.stops[i]=T.trail.stops[1] end
        assert(not T.crowded()) r.empty=n assert(T.crowded())
        -- A whole empty loop is enough, whatever is usual.
        T.crowdAt=function() return nil end r.empty=#T.trail.stops-1 assert(not T.crowded())
        r.empty=#T.trail.stops assert(T.crowded())
        -- His own runs know better.
        local own=P.rateOf(1429,2770,true) own.stops,own.found,own.secs=100,80,2000
        part,pace=T.odds(1429,2770) assert(part==0.8 and pace==20)
        ''')

    def test_another_layer_starts_the_loop_again(self):
        ride(TRACK + '''
        local r=begin() for _=1,3 do stop(false) end assert(r.empty>=3 and next(T.trail.passed))
        r.stay=true r.layer='wanted'
        fire('SHARD_TRANSFER_IMMINENT') assert(r.layer=='soon') fire('SHARD_TRANSFER_CANCELLED') assert(r.layer=='wanted')
        local x,y=at(4) world.x,world.y=x+0.005,y
        fire('SHARD_TRANSFER') assert(not r.layer and not r.stay and r.empty==0 and not next(T.trail.passed))
        assert(T.trail.at==4 and r.next==4,T.trail.at)
        r.layer='wanted' stop(true) assert(not r.layer,'a vein here after all')
        -- Who changes layers for another reason is asked nothing.
        fire('SHARD_TRANSFER_IMMINENT') assert(not r.layer)
        ''')


class SeveralTests(unittest.TestCase):
    """Another run does not end the one under way: it waits with what it brought."""

    def test_a_second_run_sets_the_first_aside(self):
        ride('''
        local a=begin() stop(true) a.secs,a.farmed=300,300
        local b=P.start({map=1436,what='herb'}) assert(P.run()==b and a.paused=='held' and not b.paused)
        assert(#P.runs()==2 and P.runs()[1]==b and P.runs()[2]==a and #P.saved().sessions==0)
        loot('GameObject',1618,{{2447,2}}) run(1) assert(b.loot['c:2447']==2 and not a.loot['c:2447'],'loot goes to the one under way')
        local secs=a.secs run(30) assert(a.secs==secs,'its time stands')
        P.resume(a) assert(P.run()==a and not a.paused and b.paused=='held' and #T.trail.stops>=5,'they change places')
        local s=P.finish(b) assert(s.loot and P.run()==a and #P.runs()==1 and #P.saved().sessions==1,'one that waits can be finished')
        P.finish() assert(#P.runs()==0 and #P.saved().sessions==2)
        ''')

    def test_the_same_goal_goes_on_with_its_run(self):
        ride('''
        local a=begin() stop(true) a.secs=300
        assert(P.start({map=a.map,what=a.what},600)==a and a.limit==900 and #P.runs()==1,'the clock gets the new time')
        P.pause('you') assert(P.start({map=a.map,what=a.what})==a and not a.paused and not a.limit)
        P.start({map=1436,what='herb'}) assert(P.start({map=a.map,what=a.what})==a and P.run()==a)
        ''')

    def test_a_run_that_brought_nothing_is_not_kept(self):
        ride('''
        begin() P.start({map=1436,what='herb'}) assert(#P.runs()==1 and #P.saved().sessions==0)
        ''')

    def test_the_oldest_of_too_many_is_finished(self):
        ride('''
        for i,map in ipairs({1429,1436,1453,1440,1415,1429,1436}) do
            local r=P.start({map=map,what=i<6 and 'ore' or 'herb'}) r.loot={['c:2770']=i} r.stops=1
        end
        assert(#P.runs()==P.HELD+1 and #P.saved().sessions==1 and P.saved().sessions[1].place==1429)
        ''')

    def test_those_that_wait_outlast_a_reload(self):
        ride('''
        local a=begin() stop(true) local b=P.start({map=1436,what='herb'})
        assert(P.saved().held[1]==a and P.saved().run==b)
        ''')


class CharacterTests(unittest.TestCase):
    """The account has one list of runs, and each character sells at a house of their own."""

    OTHER = '''
    function play(name,faction,guid)
        fire('PLAYER_LOGOUT') T.reset() now=now+600
        UnitName=function() return name end UnitFactionGroup=function() return faction end
        UnitGUID=function() return guid end
        fire('PLAYER_ENTERING_WORLD',true,false) run(1)
    end
    UnitGUID=function() return 'Player-1' end
    '''

    def test_a_run_of_another_character_is_not_gone_on_with(self):
        ride(self.OTHER + '''
        local a=begin(20) stop(true) a.secs=300 local had=a.loot['c:2770']
        play('Other','Horde','Player-2')
        assert(P.run()==a and a.paused=='left') loot('GameObject',1731,{{2770,3}}) run(1)
        assert(a.loot['c:2770']==had,'what the other one loots is not of this run')
        P.resume() local b=P.run()
        assert(b~=a and b.owner==F.Engine.owner() and b.scope=='Realm-Horde' and b.map==a.map and b.what==a.what)
        assert(not b.paused and b.limit==900 and not next(b.loot),tostring(b.limit))
        assert(P.runs()[2]==a and a.scope=='Realm-Alliance' and a.loot['c:2770']==had,'it waits for its own character')
        ''')

    def test_the_same_goal_on_another_character_is_a_run_of_its_own(self):
        ride(self.OTHER + '''
        local a=begin() stop(true) play('Other','Horde','Player-2')
        local b=P.start({map=a.map,what=a.what}) assert(b~=a and b.scope=='Realm-Horde' and #P.runs()==2)
        b.stops,b.loot=1,{['c:2770']=1} play('Tester','Alliance','Player-1') assert(P.run()==b and b.paused=='left')
        assert(a.owner==F.Engine.owner() and P.start({map=a.map,what=a.what})==a and P.run()==a and P.runs()[2]==b)
        ''')

    def test_a_run_away_from_the_keyboard_does_not_wake_up_on_another_character(self):
        ride(self.OTHER + '''
        local a=begin() stop(true) world.afk=true run(1) assert(a.paused=='away')
        world.afk=false a.paused='away' play('Other','Horde','Player-2') run(3)
        assert(P.run()==a and a.paused=='left' and #P.runs()==1,tostring(a.paused))
        ''')

    def test_a_visit_to_a_dungeon_is_not_gone_on_with(self):
        ride(self.OTHER + '''
        world.dungeon='Deadmines' fire('ZONE_CHANGED_NEW_AREA') loot('Creature',1,{{2589,2}}) run(1)
        local first=P.saved().visit assert(first and next(first.loot))
        now=now-600 play('Other','Horde','Player-2') local visit=P.saved().visit
        assert(visit~=first and visit.owner==F.Engine.owner() and not next(visit.loot))
        ''')

    def test_a_merchant_for_this_character_does_not_join_that_run(self):
        ride(self.OTHER + '''
        local a=begin() stop(true) play('Other','Horde','Player-2')
        local r=P.toMerchant({npc=1,name='Near',map=1429,x=0.52,y=0.5,items={785},qty={1},gain=1})
        assert(r~=a and r.what=='shop' and not a.buy and a.paused=='held',tostring(a.paused))
        ''')

    def test_errands_of_another_character_stay_open(self):
        ride(self.OTHER + '''
        local a=P.toMerchant({npc=1,name='Near',map=1429,x=0.52,y=0.5,items={785},qty={1},gain=1})
        play('Other','Horde','Player-2')
        UnitGUID=function(u) return u=='npc' and 'Creature-0-1-0-1-1-0000000001' or 'Player-2' end
        merchantItems={{id=785,price=80}} assert(not next(T.wanted()))
        fire('MERCHANT_SHOW') run(1) fire('MERCHANT_CLOSED') fire('AUCTION_HOUSE_SHOW') run(1)
        assert(P.run()==a and #a.buy==1 and not a.buy[1].met)
        P.resume() assert(not P.run(),'chosen by the prices of another house, so there is nothing to go on with')
        ''')


class BoxTests(unittest.TestCase):
    """The mailboxes and auction houses the player used."""

    def test_only_those_of_the_own_side_are_offered(self):
        ride('''
        F.Static.places.houses={} F.Static.places.boxes={}
        world.map,world.x,world.y=1453,0.5,0.5 fire('AUCTION_HOUSE_SHOW') fire('AUCTION_HOUSE_CLOSED')
        fire('MAIL_SHOW') fire('MAIL_CLOSED')
        assert(T.nearestBox('house').map==1453 and T.nearestBox('mail').map==1453)
        UnitFactionGroup=function() return 'Horde' end
        assert(not T.nearestBox('house') and not T.nearestBox('mail'),'of the other side')
        fire('MAIL_SHOW') assert(T.nearestBox('mail'))
        ''')

    def test_a_neutral_house_is_not_one_to_sell_at(self):
        ride('''
        F.Static.places.houses={} GetSubZoneText=function() return 'Booty Bay' end
        fire('AUCTION_HOUSE_SHOW') fire('AUCTION_HOUSE_CLOSED') assert(not T.nearestBox('house'))
        GetSubZoneText=function() return '' end
        fire('AUCTION_HOUSE_SHOW') fire('AUCTION_HOUSE_CLOSED') assert(T.nearestBox('house'))
        ''')

    def test_one_saved_without_a_side_is_not_trusted(self):
        ride('''
        F.Static.places.houses={} P.saved().boxes={house1453=F.FarmRoute.spot(0.5,0.5)}
        assert(not T.nearestBox('house'))
        ''')


class MerchantTests(unittest.TestCase):
    """Start run on a merchant leads to him as to a vein, alone or as a part of a farming run."""

    SELL = '''
    price(785,900,40) UnitGUID=function(u) return u=='npc' and 'Creature-0-1-0-1-'..(npc or 1302)..'-0000000001' or 'Player-1' end
    function visit(id,goods) npc=id merchantItems=goods fire('MERCHANT_SHOW') run(1) end
    function away() fire('MERCHANT_CLOSED') run(1) end
    ready()
    '''

    def test_alone_it_ends_at_the_auction_house(self):
        ride(self.SELL + '''
        local r=N.startVisit(1302) assert(r and r.what=='shop' and P.run()==r and r.map==1453)
        run(1) local g=T.goal() assert(g.kind=='shop' and g.name=='Bernard Gump' and T.now.dist>100)
        assert(r.buy[1].price[1]==80 and r.buy[1].qty[1]==2)
        run(700) assert(not r.paused,'a long way is no idling')
        visit(1302,{{id=785,price=80,available=2}}) assert(T.shop().kind=='stock') away()
        g=T.goal() assert(P.run()==r and g.kind=='house' and g.name=='Auction house' and #r.buy==0,g and g.kind)
        fire('AUCTION_HOUSE_SHOW') run(1) assert(not P.run() and #P.saved().sessions==0,'nothing was farmed, so no run is kept')
        ''')

    def test_a_merchant_without_the_goods_ends_it_at_once(self):
        ride(self.SELL + '''
        N.startVisit(1302) visit(1302,{{id=2589,price=1}}) assert(T.shop().kind=='out') T.shopDone() away()
        assert(not P.run(),'nothing bought, nowhere to go')
        N.startVisit(1302) T.skip() assert(not P.run(),'skipped')
        ''')

    def test_goods_the_game_has_not_loaded_yet_are_not_missing(self):
        ride(self.SELL + '''
        local K=F.FarmStock N.startVisit(1302)
        visit(1302,{{id=2589,price=1},{id=785,price=80,available=2,late=true}})
        assert(K.state(1302,785)=='in',K.state(1302,785)) assert(not T.shop(),'nothing to ask while the thing has no link')
        merchantItems[2].late=nil run(1) assert(T.shop().kind=='stock' and T.shop().offer.left==2)
        away() visit(8305,{{id=2589,price=1},{id=785,price=80,available=1,blank=true}})
        assert(K.state(8305,785)=='new','one of his goods is not known yet: '..K.state(8305,785))
        merchantItems[2].blank=nil run(1) assert(K.state(8305,785)=='one',K.state(8305,785))
        ''')

    def test_what_a_filter_hides_is_not_missing(self):
        ride(self.SELL + '''
        local K=F.FarmStock
        -- The game sets its filter back when the window opens, after the addons have heard of it.
        merchantFilter=LE_LOOT_FILTER_BOE visit(1302,{{id=2589,price=1}}) assert(K.state(1302,785)=='new',K.state(1302,785))
        merchantFilter=LE_LOOT_FILTER_CLASS fire('MERCHANT_UPDATE') run(1) assert(K.state(1302,785)=='out',K.state(1302,785))
        ''')

    def test_limited_goods_vanish_from_the_window_when_they_are_sold_out(self):
        ride(self.SELL + '''
        local K=F.FarmStock N.startVisit(1302) visit(1302,{{id=2589,price=1}})
        assert(K.state(1302,785)=='out' and T.shop().kind=='out',K.state(1302,785)) T.shopDone() away()
        now=now+K.WAIT+60 assert(K.state(1302,785)=='new','it is likely back')
        visit(1302,{{id=785,price=80,available=1}}) assert(K.state(1302,785)=='one') merchantItems={{id=2589,price=1}}
        fire('MERCHANT_UPDATE') run(1) assert(K.state(1302,785)=='out','bought by the player or by somebody else')
        ''')

    def test_what_never_runs_out_and_is_not_there_is_not_sold(self):
        ride(self.SELL + '''
 local K=F.FarmStock price(2880,900,40) -- Weak Flux, 1s; 66 Tharynn Bouden always has it
        visit(66,{{id=2589,price=1}}) assert(K.state(66,2880)=='no',K.state(66,2880))
        now=now+K.KNOWN+60 assert(K.state(66,2880)=='new','a month later nobody knows')
        ''')

    def test_nobody_is_sent_to_a_merchant_known_not_to_sell_it(self):
        ride(self.SELL + '''
        local K=F.FarmStock price(2880,900,40)
        local first=K.nearest(2880) visit(first.npc,{{id=2589,price=1}}) away()
        assert(K.state(first.npc,2880)=='no' and K.nearest(2880).npc~=first.npc,'his window had none')
        assert(F.Merchant.seller(2880).npc~=first.npc)
        now=now+K.KNOWN+60 assert(K.nearest(2880).npc==first.npc,'a month later nobody knows')
        ''')

    def test_a_price_that_fell_on_the_way(self):
        ride(self.SELL + '''
        N.startVisit(1302) price(785,60,40) P.forgetQuotes()
        visit(1302,{{id=785,price=80,available=2}}) assert(T.shop().kind=='poor',T.shop().kind)
        ''')

    def test_it_joins_the_run_under_way(self):
        ride(self.SELL + '''
        local r=begin() stop(true) local at=T.trail.at
        assert(N.startVisit(1302)==r and #P.runs()==1,'the same run') run(1)
        assert(T.goal().kind=='shop' and T.detour()) local farmed=r.farmed run(20) assert(r.farmed==farmed,'the way there is no farming')
        N.startVisit(1302) assert(#r.buy==1,'he is on it once')
        visit(1302,{{id=785,price=80,available=2}}) away()
        assert(T.goal().kind=='node' and P.run()==r and not T.detour(),'and on with the farming')
        ''')

    def test_farming_started_on_the_way_to_him_takes_him_along(self):
        ride(self.SELL + '''
        N.startVisit(1302) local r=begin()
        assert(r.what==2770 and r.buy[1].npc==1302 and #P.runs()==1 and T.goal().kind=='shop','one run: him first, then the loop')
        ''')

    def test_the_nearest_merchant_comes_first(self):
        ride(self.SELL + '''
        local near={npc=1,name='Near',map=1429,x=0.52,y=0.5,items={785},qty={1},gain=1}
        local far={npc=2,name='Far',map=1436,x=0.1,y=0.9,items={785},qty={1},gain=1}
        P.toMerchant(far) local r=P.toMerchant(near) assert(r.buy[1]==near and r.buy[2]==far)
        visit(1,{{id=785,price=80,available=1}}) away() assert(T.goal().name=='Far' and r.map==1436)
        ''')

    def test_a_merchant_visited_out_of_order_is_done_with(self):
        ride(self.SELL + '''
        local function to(npc,map) return {npc=npc,name='M'..npc,map=map,x=0.5,y=0.5,items={785},qty={1},gain=1} end
        local r=P.start({map=1429,what='shop',buy={to(1,1429),to(2,1436),to(3,1453)}})
        npc=2 assert(T.wanted()[785],'the window is drawn before the run hears of it')
        visit(2,{{id=785,price=80,available=1}}) assert(T.shop() and T.shop().kind=='stock' and r.buy[1].npc==2)
        away() assert(#r.buy==2 and T.goal().name=='M1' and r.map==1429,T.goal().name)
        visit(1,{{id=785,price=80,available=1}}) away() assert(T.goal().name=='M3')
        npc=9 assert(not next(T.wanted())) visit(9,{{id=785,price=80}}) away() assert(#r.buy==1,'a stranger changes nothing')
        ''')


class RouteMerchantTests(unittest.TestCase):
    """A merchant between the veins of the player's own route."""

    WAY = MerchantTests.SELL + '''
    local wide,high=T.size(1429)
    function vein(x,y) return {map=1429,x=x*wide,y=y*high,group='ore'} end
    function shop(id) local p=F.FarmStock.person(id) local w,h=T.size(p.map) return {map=p.map,x=p.x*w,y=p.y*h,group='shop',npc=id} end
    way=T.packRoute({vein(0.5,0.5),shop(1302),vein(0.6,0.6),vein(0.4,0.6)})
    r=P.start({map=1429,what='ore',way=way}) run(1)
    function mine(x,y) ride(1429,x,y,20) loot('GameObject',1731,{{2770,3}}) run(1) end
    '''

    def test_the_arrow_leads_to_him_in_his_turn(self):
        ride(self.WAY + '''
        assert(#T.trail.stops==4 and T.trail.stops[2].npc==1302 and T.goal().kind=='node') mine(0.5,0.5)
        local g=T.goal() assert(g.kind=='shop' and g.npc==1302 and g.name=='Bernard Gump' and g.map==1453 and not T.detour(),g.kind)
        assert(r.stops==1 and r.found==1)
        npc=1302 assert(T.wanted()[785],'marked in his window before the run hears of it')
        visit(1302,{{id=785,price=80,available=2}}) assert(T.shop() and T.shop().kind=='stock' and P.question()=='shop') away()
        assert(T.trail.at==3 and T.goal().kind=='node' and r.stops==1 and r.marks=='1','he is no stop with a vein')
        T.skip() T.skip() assert(T.trail.lap==2 and T.trail.at==1) T.skip()
        assert(T.trail.at==3,'once in a run is enough, not '..T.trail.at)
        ''')

    def test_a_vein_on_the_way_to_him_does_not_drop_him(self):
        ride(self.WAY + '''
        local id=F.FarmStock.onMap(1429)[1].npc P.finish()
        r=P.start({map=1429,what='ore',way=T.packRoute({vein(0.5,0.5),shop(id),vein(0.6,0.6),vein(0.4,0.6)})}) run(1)
        mine(0.5,0.5) assert(T.goal().npc==id) mine(0.6,0.6)
        assert(r.found==2 and T.goal().npc==id,'still to visit') visit(id,{{id=785,price=80,available=2}}) away()
        assert(T.trail.at==4,'and the vein that was mined meanwhile is done, not '..T.trail.at)
        ''')

    def test_standing_at_a_later_stop_does_not_drop_him(self):
        ride(self.WAY + '''
        ride(1429,0.6,0.6,20) run(1) assert(T.trail.at<=2,'not past the merchant: '..T.trail.at)
        ''')

    def test_a_vein_beside_him_counts(self):
        ride(self.WAY + '''
        local p for _,w in ipairs(F.FarmStock.onMap(1429)) do p=p or w end
        P.finish() r=P.start({map=1429,what='ore',way=T.packRoute({shop(p.npc),vein(0.9,0.1),vein(0.1,0.9)})}) run(1)
        mine(p.x,p.y) assert(r.found==1 and T.goal().kind=='shop' and T.goal().npc==p.npc,'the vein, not the merchant')
        visit(p.npc,{{id=2589,price=1}}) assert(not T.shop(),'he had nothing to sell that pays, so there is nothing to ask') away()
        assert(T.trail.at==2 and not r.goods)
        ''')

    def test_he_can_be_skipped_and_visited_early(self):
        ride(self.WAY + '''
        visit(1302,{{id=785,price=80,available=2}}) assert(T.shop().kind=='stock') away()
        assert(T.trail.at==1 and T.goal().kind=='node') T.skip() assert(T.trail.at==3,'already visited')
        P.finish() r=P.start({map=1429,what='ore',way=way}) T.skip() assert(T.goal().kind=='shop','a new run asks him again')
        local stops=r.stops T.skip() assert(T.trail.at==3 and r.stops==stops,'no empty stop')
        ''')

    def test_a_reload_remembers_him(self):
        ride(self.WAY + '''
        T.skip() visit(1302,{{id=785,price=80,available=2}}) away() T.lay(r) assert(T.trail.at==3)
        T.skip() T.skip() T.skip() assert(T.trail.at==3)
        ''')


if __name__ == '__main__':
    unittest.main()
