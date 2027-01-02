"""What players tell each other about farming, in the game and through Sync (Modules/FarmShare.lua)."""

import unittest

from farm_world import world
from test_addon import HERE, load_lua, lupa, toc_files

SHARE = '''
S=F.FarmShare;G=F.Share;K=F.FarmStock;T=F.FarmTrip
price(785,900,40) price(2770,150,400)
sent={} G.control=function(kind,...) sent[#sent+1]={kind,...} return true end G.busy=function() return false end
F.db.settings.shareChannel=true F.db.settings.farmShare=true S.reset()
function hear(who,text) G.onControl(text,who..'-Realm','CHANNEL') end
function shelf(npc,items) UnitGUID=function() return 'Creature-0-1-0-1-'..npc..'-0000000001' end
    merchantItems=items fire('MERCHANT_SHOW') fire('MERCHANT_CLOSED') end
function errors() local t={} for _,e in ipairs(F.db.errors or {}) do t[#t+1]=e.message end return table.concat(t,'\\n') end
'''


def share(code='', **more):
    lua = world(SHARE + code, **more)
    errors = lua.eval('errors()')
    assert not errors, errors
    return lua


class RunTests(unittest.TestCase):
    def test_a_run_is_told_on_and_off(self):
        share('''
        P.start({map=1429,what=2770}) run(3)
        assert(#sent==1 and sent[1][1]=='G' and sent[1][2]==1429 and sent[1][4]=='1',#sent)
        run(100) assert(#sent==1) run(S.BEAT) assert(#sent==2,'still there: '..#sent)
        P.finish() run(3) assert(#sent==3 and sent[3][4]=='0')
        ''')

    def test_a_run_after_one_material_is_heard_by_others(self):
        share('''
        P.start({map=1429,what=2770}) run(3)
        local t={} for i,v in ipairs(sent[1]) do t[i]=type(v)=='number' and G.enc(v) or v end -- as Share.control writes it
        hear('Ann','!'..table.concat(t,'|')) assert(S.others(1429)==1,table.concat(t,'|'))
        ''')

    def test_the_way_to_a_merchant_is_nobodys_business(self):
        share('''
        P.toMerchant({npc=1313,name='Maria Lumere',map=1453,x=0.5,y=0.5,items={785},qty={1},gain=1}) run(3+S.BEAT)
        assert(P.run().what=='shop' and #sent==0,#sent)
        P.start({map=1429,what=2770}) run(3) assert(#sent==0 and T.detour(),'the visit still comes first')
        T.skip() run(3) assert(#sent==1 and sent[1][2]==1429,'the farming is')
        ''')

    def test_a_run_set_aside_is_over_for_the_others(self):
        share('''
        P.start({map=1429,what=2770}) P.run().stops=1 run(3) P.start({map=1436,what='herb'}) run(3)
        assert(#sent==2 and sent[2][2]==1429 and sent[2][4]=='0','the next zone is still a ride away')
        world.map=1436 fire('ZONE_CHANGED_NEW_AREA') run(3)
        assert(#sent==3 and sent[3][2]==1436 and sent[3][4]=='1')
        ''')

    def test_nothing_is_told_or_heard_without_consent(self):
        share('''
        F.db.settings.farmShare=false
        P.start({map=1429,what=2770}) run(3) shelf(1313,{{id=785,price=80,available=1}}) run(3) assert(#sent==0)
        hear('Ann','!G|'..G.enc(1429)..'|ore|1') assert(S.others(1429)==nil)
        ''')

    def test_others_are_counted_once_and_forgotten(self):
        share('''
        assert(S.others(1429)==nil,'nobody told anything')
        hear('Ann','!G|'..G.enc(1429)..'|ore|1') hear('Ann','!G|'..G.enc(1429)..'|herb|1')
        hear('Bob','!G|'..G.enc(1429)..'|'..G.enc(2770)..'|1') hear('Cid','!G|'..G.enc(1436)..'|ore|1')
        assert(S.others(1429)==2 and S.others(1436)==1 and S.others(1440)==0)
        assert(F.FarmPlan.crowd(1429).t=='2 others' and F.FarmPlan.crowd(1436).t=='1 other')
        assert(F.FarmPlan.crowd(1440).t=='quiet')
        hear('Bob','!G|'..G.enc(1429)..'|ore|0') assert(S.others(1429)==1)
        run(S.GONE+5) assert(S.others(1429)==0) now=now+S.HEARD assert(S.others(1429)==nil)
        hear('Ann','!G|zzzzzzzzzzz|ore|1') hear('Ann','!G|1') hear('Ann','!G|'..G.enc(1429)..'|dance|1')
        assert(S.others(1429)==nil,'nonsense is no news')
        ''')

    def test_five_others_make_a_run_ask(self):
        share('''
        P.start({map=1429,what=2770})
        for i=1,4 do hear('P'..i,'!G|'..G.enc(1429)..'|ore|1') end assert(not P.question())
        hear('P5','!G|'..G.enc(1429)..'|ore|1') assert(P.question()=='crowded')
        P.run().stay=true assert(not P.question())
        ''')


class ShelfTests(unittest.TestCase):
    def test_a_shelf_is_told_once_and_only_when_it_changed(self):
        share('''
        shelf(1313,{{id=785,price=80,available=2},{id=2589,price=1}}) run(3)
        assert(#sent==1 and sent[1][1]=='S' and sent[1][2]==1313 and sent[1][3]==G.enc(785)..'.'..G.enc(2),#sent)
        shelf(1313,{{id=785,price=80,available=1}}) run(3) assert(#sent==1,'ten minutes apart')
        now=now+S.AGAIN shelf(1313,{{id=785,price=80,available=1}}) run(3) assert(#sent==2)
        hear('Ann','!S|'..G.enc(1313)..'|'..G.enc(785)..'.'..G.enc(1)) now=now+S.AGAIN
        shelf(1313,{{id=785,price=80,available=1}}) run(3) assert(#sent==2,'others know it already')
        ''')

    def test_one_report_is_shown_and_two_count(self):
        share('''
        local text='!S|'..G.enc(1313)..'|'..G.enc(785)..'.'..G.enc(2)
        assert(K.state(1313,785)=='new')
        hear('Ann',text) hear('Ann',text) assert(K.state(1313,785)=='told',K.state(1313,785))
        hear('Bob',text) assert(K.state(1313,785)=='in')
        shelf(1313,{{id=785,price=80,available=0}}) assert(K.state(1313,785)=='out','his own look is newer')
        fire('PLAYER_LOGOUT') local told=F.db.farm.told[F.Engine.scope()][1313] assert(told:find('^785,2,%d+,2;$'),told)
        S.reset() assert(S.shelf(1313,785).n==2,'kept over a reload, without names')
        ''')

    FILE = '''
    now=math.floor(now/3600)*3600+1800
    function file(hours,n,left) -- what Sync brought: so many hours ago, by n players
        assert(S.load('FFM1\\nS|'..F.Engine.scope()..'|1313|'..(math.floor(now/3600)-hours)..'|'..n..'|'..G.enc(785)..'.'..G.enc(left)))
    end
    function word(who,left) hear(who,'!S|'..G.enc(1313)..'|'..G.enc(785)..'.'..G.enc(left)) return S.shelf(1313,785) end
    '''

    def test_how_many_and_when_are_of_one_report(self):
        share(self.FILE + '''
        local e=word('Ann',0) file(9,3,4) e=S.shelf(1313,785)
        assert(e.avail==0 and e.at==now and e.n==1,'three players nine hours ago do not know better: '..e.avail)
        now=now+7200 e=word('Ann',2) file(9,3,4) e=S.shelf(1313,785)
        assert(e.avail==2 and e.at==now and e.n==3,'the same word counts, and the newest look stands')
        file(0,5,0) e=S.shelf(1313,785) assert(e.avail==0 and e.n==5 and e.at==math.floor(now/3600)*3600,'of one hour more players win')
        file(0,2,7) assert(S.shelf(1313,785).avail==0,'and fewer do not')
        now=now+3600 assert(word('Bob',3).avail==3 and S.shelf(1313,785).n==1)
        ''')

    def test_a_full_list_makes_room_for_news(self):
        share(self.FILE + '''
        S.MOST=3
        local function merchant(npc) hear('Ann','!S|'..G.enc(npc)..'|'..G.enc(785)..'.'..G.enc(3)) now=now+60 end
        for npc=1,4 do merchant(npc) end
        assert(not S.shelf(1,785) and S.shelf(2,785) and S.shelf(3,785) and S.shelf(4,785),'the oldest goes')
        file(9,3,4) assert(not S.shelf(1313,785) and S.shelf(2,785),'older than all of them is no news')
        now=now+S.KEEP merchant(5) merchant(6) assert(S.shelf(5,785) and S.shelf(6,785))
        for npc=2,4 do assert(not S.shelf(npc,785),'two days old') end
        ''')


class SyncTests(unittest.TestCase):
    def test_what_is_left_for_sync_names_nobody(self):
        share('''
        shelf(1313,{{id=785,price=80,available=2}})
        local line=F.db.farm.out.stock[1]
        assert(line=='Realm-Alliance|1313|'..math.floor(now/3600)..'|'..G.enc(785)..'.'..G.enc(2),line)
        shelf(1313,{{id=785,price=80,available=1}}) assert(#F.db.farm.out.stock==1,'the newest look only')
        P.start({map=1429,what=2770}) run(65)
        local week=F.db.farm.out.hours[math.floor(now/604800)]
        local key,secs=next(week) assert(key=='1429:'..math.floor(now/3600)%24 and secs>60 and secs<70,key)
        ''')

    def test_hours_are_the_same_for_every_time_zone(self):
        # Berlin and New York: the file holds the hours of UTC, and each player reads them by their own clock.
        for zone in (2, -4, 5.5):
            share(f'''
            local real=date function date(form,at) return real('!'..form,(at or now)+{zone}*3600) end
            F.db.farm=F.db.farm or {{}} F.db.farm.out={{weeks={{[1]={{['1429:20']=60}}}}}}
            P.start({{map=1429,what=2770}}) run(65)
            assert(next(F.db.farm.out.hours[math.floor(now/604800)])=='1429:'..math.floor(now/3600)%24)
            assert(F.db.farm.out.weeks==nil,'counted by the hours of this computer')
            local hours={{}} for i=0,23 do hours[i+1]=i>=18 and i<22 and 200 or 10 end
            S.load('FFM1\\nH|1429|'..table.concat(hours,','))
            local from,to=S.usual(1429)
            assert(from==math.floor(18+{zone})%24 and to==math.floor(22+{zone})%24,from..' '..to)
            ''')

    def test_a_new_place_is_noted_and_a_known_one_is_not(self):
        share('''
        local w,h=T.size(1429)
        local spots=T.places(1429,function(id) return id==2770 end)
        world.x,world.y=spots[1].x/w,spots[1].y/h
        loot('GameObject',1731,{{2770,3}}) assert(not next(F.db.farm.out and F.db.farm.out.fresh or {}),'on the list')
        run(10) world.x,world.y=0.9,0.05 loot('GameObject',1731,{{2770,3}})
        local text for _,t in pairs(F.db.farm.out.fresh) do text=t end
        assert(text:match('^1429 .... 2770\\n$'),text)
        ''')

    def test_the_file_of_sync_is_read(self):
        share('''
        local hour=math.floor(now/3600)
        local spot=F.FarmRoute.spot(0.9,0.05)
        local hours={} for i=1,24 do hours[i]=i>=20 and i<=23 and 200 or 10 end
        assert(S.load('FFM1\\nS|'..F.Engine.scope()..'|1313|'..hour..'|2|'..G.enc(785)..'.'..G.enc(2)..'\\nP|1429|1|2770|'..spot
            ..'\\nH|1429|'..table.concat(hours,',')..'\\nX|later'))
        assert(K.state(1313,785)=='in') local p=S.places(1429) assert(#p==1 and p[1].id==2770 and p[1].n==1)
        local from,to=S.usual(1429) assert((to-from)%24==4,from)
        assert(not S.load('no file') and not S.load(nil))
        -- One player's word is drawn, and waits for a second one before the loop goes there.
        local seen=0 for _,q in ipairs(T.places(1429,function(id) return id==2770 end)) do
            if q.n==1 then seen=seen+1 end end
        assert(seen==1,seen)
        -- Found by this player too: it goes to Sync as the second word, and is drawn once.
        world.x,world.y=0.9,0.05 loot('GameObject',1731,{{2770,3}})
        local text for _,t in pairs(F.db.farm.out.fresh) do text=t end
        assert(text=='1429 '..spot..' 2770\\n',text)
        for _,q in ipairs(T.places(1429,function(id) return id==2770 end)) do assert(q.n~=1) end
        ''')

    def test_the_file_is_read_at_login_and_none_does_not_hold_up_the_others(self):
        for farm, places in (("'FFM1\\nP|1429|2|2770|'..F.FarmRoute.spot(0.9,0.05)..'\\n'", 1), ('nil', 0)):
            lua = lupa.LuaRuntime(unpack_returned_tuples=True)
            load_lua(lua, HERE / 'mock.lua')
            for path in toc_files():
                load_lua(lua, path)
            lua.execute(f'''F=ForeverFlip ForeverFlipShared={{generated=now,uploaded={{}},scans={{}},farm={farm}}}
            local told=0 F.Raw.announceUpdate=function() told=told+1 return true end
            fire('ADDON_LOADED','ForeverFlip')
            for _=1,10 do now=now+1 F.Engine.update(1) end
            assert((F.FarmShare.data and #F.FarmShare.data.places[1429] or 0)=={places} and told==1, told)''')


if __name__ == '__main__':
    unittest.main()
