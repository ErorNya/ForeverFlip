"""Both games learn from time on site, with an optional estimate from the same market."""

import unittest

from test_farm_plan import PLAN, plan
from test_farm_retail import retail
from test_farm_share import share


class ForecastTests(unittest.TestCase):
    def test_only_work_at_the_destination_teaches_the_plan(self):
        share('''
        local r=P.start({map=1436,what=2770})
        run(10) P.add('c:2770',12,'m')
        assert(r.secs>9 and r.farmed==0 and not next(r.got) and #sent==0)
        world.map=1436 fire('ZONE_CHANGED_NEW_AREA') run(5)
        assert(r.farmed>4 and #sent==1 and sent[1][2]==1436)
        P.pause('you') P.add('c:2770',20,'m') assert(not next(r.got))
        P.resume() run(65) P.add('c:2770',5,'m') P.add('c:2835',2,'m')
        P.finish() local own=P.rateOf(1436,2770)
        assert(own.secs<72 and own.got[2770]==5 and own.got[2835]==2)
        local _,week=next(P.saved().out.yields)
        local sample=week['1436:2770']
        assert(sample.runs==1 and sample.counts[2770]==5 and not sample.counts[2835])
        ''')

    def test_an_empty_loop_has_a_result_but_no_made_up_drops(self):
        share('''
        local r=P.start({map=1429,what=2770}) r.farmed,r.secs=3600,3600
        for i=1,38 do P.stop(false) end
        P.finish() local last=P.saved().sessions[1]
        assert(last and last.found==0 and last.stops==38)
        local _,week=next(P.saved().out.yields)
        assert(week['1429:2770'].found==0 and not next(week['1429:2770'].counts))
        local row=F.FarmPlan.farmRow({map=1429,what=2770,own=60,rate=P.rate(1429,2770)},60)
        assert(not row.qty and not row.sub:find('first run'))
        ''')

    def test_recent_median_fades_as_the_player_learns(self):
        share(r'''
        local n=math.floor(F.Engine.clock()/604800)-1
        local function read(game,week,people,items)
            S.load('FFM1\nR|'..game..'|'..week..'|1429|2770|'..people..'|400|30|'..items..'\n')
        end
        read('wow',n,3,'2770:360') assert(P.rate(1429,2770)[2770]==24)
        read('wowf',n-8,3,'2770:360') assert(P.rate(1429,2770)[2770]==24)
        read('wowf',n,2,'2770:360') assert(P.rate(1429,2770)[2770]==24)
        read('wowf',n,3,'2447:360') assert(P.rate(1429,2770)[2770]==24)
        read('wowf',n,3,'2770:360') assert(P.rate(1429,2770)[2770]==30)
        local part,pace=T.odds(1429,2770) assert(part==.4 and pace==30)
        local r=P.rateOf(1429,2770,true) r.secs,r.got[2770]=1800,9
        assert(P.rate(1429,2770)[2770]==24)
        r.secs,r.stops,r.found=3600,60,30
        assert(P.rate(1429,2770)[2770]==9 and T.odds(1429,2770)==.5)
        assert(not P.saved().out,'nothing received is sent on')
        ''')

    def test_competing_targets_change_the_displayed_forecast_once(self):
        share('''
        local N=F.FarmPlan
        local e={map=1429,what=2770,own=60,rate={[2770]=20}}
        local function target(who,what) hear(who,'!G|'..G.enc(1429)..'|'..what..'|1') end
        target('Ann','herb') target('Ben',G.enc(2771)) target('Cid','both')
        local a=N.farmRow(e,60)
        assert(S.others(1429)==3 and a.crowd.n==1 and a.qty==20)
        target('Ann','ore') local b=N.farmRow(e,60)
        assert(b.crowd.n==2 and math.abs(b.qty-16.8)<.001 and b.profit<a.profit)
        assert(e.rate[2770]==20 and b.about=='~')
        ''')

    def test_finishing_a_run_invalidates_the_cached_plan(self):
        plan('''
        ready() local before=row(N.gatherRows(),'g:1429:2770')
        local r=P.start({map=1429,what=2770}) r.farmed,r.secs=3600,3600
        P.add('c:2770',42,'m') P.finish()
        ready() local after=row(N.gatherRows(),'g:1429:2770')
        assert(after.own==60 and after.qty>before.qty)
        ''')

    def test_retail_can_plan_from_confirmed_places_and_keeps_quality_prices(self):
        retail(r'''
        learn('Mining',186,20) price(237359,100,500) price(237361,300,500)
        local S=F.FarmShare local spot=F.FarmRoute.spot(.2,.3)..F.FarmRoute.spot(.4,.5)..F.FarmRoute.spot(.7,.8)
        local n=math.floor(F.Engine.clock()/604800)-1
        S.load('FFM1\nP|1436|2|237359|'..spot..'\nP|1453|1|237359|'..spot..
            '\nR|wow|'..n..'|1436|ore|4|500|42|237359:600 237361:200\n')
        for _=1,400 do if N.answer() and not N.working() then break end run(.05) end
        local a=N.answer() local seen
        for _,e in ipairs(a.by.ore) do
            assert(e.map~=1453)
            if e.map==1436 then seen=e end
        end
        assert(seen and seen.rate[237359]==90 and seen.rate[237361]==10)
        assert(F.FarmTrip.odds(1436,'ore')==.5)
        local row=N.farmRow(seen,60,a)
        assert(#row.parts==2 and row.qty==100 and row.entry.sample.n==4)
        ''')

    def test_forever_current_zone_examples_need_the_profession_and_no_personal_history(self):
        plan('''
        local V=F.FarmView
        assert(not ready().by.skin)
        learn('Skinning',393,1) addItem(2934,'Ruined Leather Scraps',1,'commodity') N.reset()
        local a=ready()
        assert(#a.by.skin==1 and a.by.skin[1].map==1429 and not next(a.by.skin[1].rate))
        V.choose('gather','g:1429:skin') local page=V.page('gather')
        assert(page.hint:find('Ruined Leather Scraps',1,true) and page.hint:find('Stonetusk Boar',1,true))
        assert(not page.on.profit and #page.buttons==0)
        assert(not next(P.observed()) and not T.way(1429,'skin'))
        local e=P.examples(2548)
        assert(e.fish[1]==21153 and e.skin[1]==4234 and not e.lure)
        ''')

    def test_retail_journal_gives_local_examples_without_predicting_catches(self):
        retail(PLAN + '''
        local V=F.FarmView
        learn('Fishing',356,1) learn('Skinning',393,1)
        addItem(238365,"Sin'dorei Swarmer",2,'commodity') addItem(238370,'Shimmer Spinefish',2,'commodity')
        addItem(238652,'Majestic Eversong Lure',2,'commodity')
        for _,id in ipairs({2395,2215,2512}) do
            world.maps[id]={name='Zone',kind=3,parent=2537,wide=4000,high=2000,c=1,n=2000,w=3000}
        end
        local function open(map,what)
            world.map=map fire('ZONE_CHANGED_NEW_AREA') run(4) N.reset()
            local a=ready() assert(#a.by[what]==1 and a.by[what][1].map==map)
            V.choose('gather','g:'..map..':'..what)
            local p=V.page('gather')
            assert(p.on.what==what and not p.on.profit and not p.on.qty and #p.buttons==0)
            return p.hint
        end
        local tip=open(2395,'fish')
        assert(tip:find("Sin'dorei Swarmer",1,true) and tip:find('Shimmer Spinefish',1,true))
        assert(open(2395,'skin'):find('Majestic Eversong Lure',1,true))
        assert(open(2215,'fish'):find('fish here') and P.zone(2215).herb and not next(P.first(2215,'herb')))
        assert(open(2512,'fish'):find('open water'))
        assert(not next(P.observed()) and not next(P.saved().rates))
        for _,i in ipairs(P.examples(2512).pools) do assert(i~=274593 and i~=274589 and i~=274591) end
        assert(not P.examples(1429))
        ''')

    def test_fishing_is_a_local_zone_rate_without_a_node_loop(self):
        share('''
        local N=F.FarmPlan
        addItem(6291,'Raw Brilliant Smallfish',2,'commodity') price(6291,80,600)
        world.fishing=true loot('GameObject',999,{{6291,1}}) run(5)
        for _=1,400 do if N.answer() and not N.working() then break end run(.05) end
        local first=N.answer().by.fish[1]
        assert(first and first.map==1429 and not next(first.rate))
        local r=P.start({map=1429,what='fish'}) run(62)
        loot('GameObject',999,{{6291,3}}) world.fishing=false run(3)
        loot('Creature',299,{{2589,9}}) P.finish() run(3)
        local rate=P.rate(1429,'fish')
        assert(rate[6291]>150 and not rate[2589] and #sent==0)
        assert(not P.saved().out or not next(P.saved().out.yields))
        assert(not T.known(1429,'fish') and not T.goal())
        assert(not next(T.own(1429)))
        ''')

    def test_retail_leather_from_a_creature_teaches_only_the_leather_run(self):
        retail('''
        local id=999998 addItem(id,'Test leather',2,'commodity') price(id,100,500)
        local old=F.Compat.itemClass F.Compat.itemClass=function(i) if i==id then return 7,6 end return old(i) end
        learn('Skinning',393,1)
        loot('Creature',300,{{id,1}}) run(6)
        for _=1,400 do if N.answer() and not N.working() then break end run(.05) end
        assert(N.answer().by.skin[1].map==1429)
        P.start({map=1429,what='skin'}) run(65) loot('Creature',300,{{id,4},{2589,8}})
        run(2) P.finish()
        local rate=P.rate(1429,'skin')
        assert(rate[id]>200 and not rate[2589] and not next(P.saved().places))
        ''')

    def test_repeated_finds_report_observed_intervals_only(self):
        share('''
        T.gathered(2770) local p=T.own(1429)[1]
        local function interval()
            local dot=F.FarmView.dot(1429,{x=p.x,y=p.y,items={{id=2770}}})
            for _,line in ipairs(dot.lines) do if line[1]=='Median time between your finds' then return line[2] end end
        end
        assert(not interval())
        for _,gap in ipairs({300,3000,600}) do now=now+gap T.gathered(2770) end
        assert(interval()=='10 min')
        T.save() T.reset() assert(not interval(),'no offline gaps or saved timestamps')
        ''')

    def test_no_restock_countdown_from_the_fallback_window(self):
        share('''
        K.learn(1313,'Maria',{{id=785,price=80,avail=0}},true,now)
        local state,info=K.state(1313,785,{},now)
        assert(state=='out' and info.estimated==false)
        local _,known=K.state(1313,785,{wait=4800},now)
        assert(known.estimated)
        ''')

    def test_shelf_intervals_require_three_explicit_returns_in_one_market(self):
        for run in (share, retail):
            with self.subTest(game=run.__name__):
                run('''
                local function look(qty, gap, complete)
                    now=now+(gap or 0)
                    local rows=qty and {{id=785,price=80,avail=qty}} or {}
                    K.learn(1313,'Maria',rows,complete~=false,now)
                end
                local function check(expected)
                    local state,info=K.state(1313,785,{},now)
                    assert(state=='out' and not info.estimated and info.interval==expected,info.interval)
                end
                look(0) look(1,10) look(0) look(2,K.WAIT+1)
                look(0) look(nil,100) look(1,180)
                look(0) look(1,300,false) look(1)
                look(0) look(0,120) look(1,180)
                look(0) look(1,1800) look(0) check(nil)
                look(1,600) look(0) check(600)
                local _,info=K.state(1313,785,{wait=4800},now)
                assert(info.samples==3)
                local old=F.Engine.scope
                F.Engine.scope=function() return 'other' end
                look(0) check(nil)
                F.Engine.scope=old check(600)
                look(1,-60) look(0) check(nil)
                ''')

    def test_old_shelf_minimum_and_repeated_checks_cannot_restart_a_countdown(self):
        share('''
        local now,scope=math.floor(now),F.Engine.scope()
        F.db.stock={[scope]={[1313]='785,80,0,3,'..now..','..now..',65;'}}
        local state,info=K.state(1313,785,{},now+90)
        assert(state=='out' and not info.estimated and not info.interval)
        K.learn(1313,'Maria',{{id=785,price=80,avail=0}},true,now+240)
        state,info=K.state(1313,785,{wait=600},now+241)
        assert(state=='out' and info.estimated and info.since==now and info.at==now+240)
        assert(K.state(1313,785,{wait=600},now+601)=='new')
        K.learn(1313,'Maria',{{id=785,price=80,avail=0}},true,now+703)
        state,info=K.state(1313,785,{wait=600},now+704)
        assert(state=='out' and not info.estimated)
        ''')

    def test_twenty_and_sixty_minutes_are_measured_separately_for_each_game(self):
        for run, zone, what, item in ((share,1429,2770,2770), (retail,2437,'ore',237359)):
            for minutes in (20, 60):
                with self.subTest(game=run.__name__, minutes=minutes):
                    run(f'''
                    local m,what,id,minutes={zone},{what!r},{item},{minutes}
                    addItem(id,'Ore',5,'commodity')
                    local before=P.first(m,what)
                    assert(before[id])
                    world.maps[m]=world.maps[1429] world.map=m fire('ZONE_CHANGED_NEW_AREA') run(2)
                    local r=P.start({{map=m,what=what}})
                    r.farmed,r.secs=minutes*60,minutes*60+100
                    P.add('c:'..id,minutes,'m')
                    P.finish()
                    local rate,own=P.rate(m,what)
                    assert(own==minutes and math.abs(rate[id]-(before[id]*(1-minutes/60)+minutes))<.001)
                    ''')

    def test_expired_personal_measurements_do_not_override_new_work(self):
        plan('''
        local old=P.rateOf(1429,2770,true)
        old.at,old.got[2770],old.secs=F.Engine.clock()-57*86400,500,3600
        assert(P.rate(1429,2770)[2770]==24 and P.minutes(1429,2770)==0)
        local r=P.start({map=1429,what=2770}) r.farmed,r.secs=600,600
        P.add('c:2770',8,'m') P.finish()
        assert(P.minutes(1429,2770)==10 and P.rateOf(1429,2770).got[2770]==8)
        ''')

    def test_quality_tooltip_uses_the_retail_group_and_the_same_time_budget_as_gather(self):
        retail('''
        learn('Mining',186,10) price(237359,100,500) price(237361,300,500)
        local S=F.FarmShare local spot=F.FarmRoute.spot(.2,.3)
        S.load('FFM1\\nP|1429|2|237359|'..spot)
        local r=P.rateOf(1429,'ore',true) r.secs=3600 r.got={[237359]=50,[237361]=8}
        local tip=F.FarmView.vein(237359)
        assert(tip[2][2]=='58 an hour',tip[2][2])
        for _=1,400 do if N.answer() and not N.working() then break end run(.05) end
        local seen
        for _,z in ipairs(N.zoneRows()) do if z.map==1429 then seen=z end end
        assert(seen and seen.farm.farm==17 and seen.farm.own==60)
        ''')

    def test_all_empty_stops_override_old_success_odds_and_fractional_yield_stays_fractional(self):
        plan('''
        local r=P.rateOf(1429,2770,true) r.secs,r.stops,r.found=3600,60,0
        assert(not T.odds(1429,2770) and not T.crowdAt(1429,2770))
        local near=N.farmRow({map=1429,what=2770,own=60,rate={[2770]=1}},15)
        assert(near.qty==.25)
        ''')

    def test_personal_card_and_gather_do_not_promise_an_ore_loop(self):
        plan('''
        local V=F.FarmView
        addItem(6291,'Raw Brilliant Smallfish',2,'commodity') price(6291,80,600)
        P.add('c:6291',1,'f') ready()
        V.choose('gather','g:1429:fish') local page=V.page('gather')
        assert(page.on.what=='fish' and page.main.act=='start' and #page.buttons==0)
        assert(N.startRun(page.on)) run(3)
        local w=ForeverFlipRun assert(w.name:GetText()=='Fishing' and not w.row:IsShown())
        assert(not w.known and w.rate:GetText()=='Measuring…')
        ''')

    def test_an_expired_or_malformed_report_never_moves_the_plan(self):
        share(r'''
        local n=math.floor(F.Engine.clock()/604800)-1
        local function check(items)
            S.load('FFM1\nR|wowf|'..n..'|1429|2770|3|500|50|'..items..'\n')
        end
        for _,items in ipairs({'2770:600 2770:240','2770:0','wrong','2770:999999','2770:30 '}) do
            check(items) assert(not S.sample(1429,2770))
        end
        check('2770:300') assert(S.sample(1429,2770))
        now=now+8*604800 assert(not S.sample(1429,2770))
        ''')

    def test_waiting_in_the_zone_without_visiting_a_stop_is_no_measurement(self):
        share('''
        local r=P.start({map=1429,what=2770}) r.farmed,r.secs=120,120
        P.finish()
        assert(not P.rateOf(1429,2770))
        assert(not P.saved().out or not next(P.saved().out.yields))
        ''')

    def test_forecast_explains_the_sample_and_the_adjustment(self):
        plan(r'''
        local S,G,V=F.FarmShare,F.Share,F.FarmView
        F.db.settings.shareChannel=true F.db.settings.farmShare=true
        local n=math.floor(F.Engine.clock()/604800)-1
        S.load('FFM1\nR|wowf|'..n..'|1429|2770|3|400|30|2770:360\n')
        local r=P.rateOf(1429,2770,true) r.secs,r.got[2770],r.stops,r.found=600,9,13,4
        for _,name in ipairs({'Ann','Ben'}) do
            G.onControl('!G|'..G.enc(1429)..'|ore|1',name..'-Realm','CHANNEL')
        end
        ready() V.choose('gather','g:1429:2770') local page=V.page('gather')
        assert(page.hint:find('3 players') and page.hint:find('10 of 60') and page.hint:find('4 of 13'))
        assert(page.hint:find('16%% lower'))
        local before=page.on.qty
        F.db.settings.farmShare=false
        assert(V.page('gather').on.qty>before,'the cached penalty leaves when sharing is off')
        ''')

    def test_missing_or_unreadable_fishing_flag_is_safe(self):
        retail('''
        IsFishingLoot=function() error('unavailable') end
        loot('Creature',300,{{2589,1}}) run(4)
        assert(not next(F.db.errors or {}) and not P.observed()[1429])
        ''')
