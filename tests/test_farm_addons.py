"""What is read from GatherMate2, GatherLite and Questie while they are installed (Modules/FarmAddons.lua)."""

import unittest

from test_farm_maps import maps
from test_farm_pages import PAGES
from test_farm_plan import plan
from test_farm_share import share

READ = '''
A,T,K=F.FarmAddons,F.FarmTrip,F.FarmStock
debugprofilestop=function() return os.clock()*1000 end
local wide,high=T.size(1429)
function every(id) return function(other) return not id or other==id end end
function count(map,id) return #T.places(map,every(id)) end
-- The first question only asks; the reading goes on in the frames after it.
function read() T.places(1429,every()) run(12) for _=1,200 do if not A.working() then return end run(0.05) end error('never read') end
function theirs(map) local out={} for _,p in ipairs(T.places(map or 1429,every())) do if p.from then out[#out+1]=p end end return out end
-- A corner of Elwynn Forest with no place of the list near it.
local function at(x,y) return math.floor(x*10000)*1000000+math.floor(y*10000)*100 end
function mate(nodes)
    GatherMate2={GetNodesForZone=function(_,map,kind,all) assert(all==true) return pairs((nodes[map] or {})[kind] or {}) end,
        DecodeLoc=function(_,id) return math.floor(id/1000000)/10000,math.floor(id%1000000/100)/10000 end}
end
MATE={[1429]={['Mining']={[at(0.02,0.02)]=201,[at(0.02,0.03)]=9999},['Herb Gathering']={[at(0.03,0.97)]=401}}}
function questie(o)
    GetLibQuestieDB=function(rules,who)
        assert(rules==6 and who=='ForeverFlip') asked=(asked or 0)+1
        return {Object={spawns=function(id) return (o.objects or {})[id] end},
            Item={vendors=function(id) return (o.vendors or {})[id] end},
            Npc={name=function(id) return o.npcs[id].name end,npcFlags=function(id) return o.npcs[id].flags end,
                friendlyToFaction=function(id) return o.npcs[id].side end,spawns=function(id) return o.npcs[id].spawns end}}
    end
end
'''


class PlaceTests(unittest.TestCase):
    def test_without_them_nothing_changes(self):
        plan(READ + '''
        local before=count(1429) read()
        assert(count(1429)==before and #theirs()==0 and not next(A.maps()) and not A.working())
        ''')

    def test_gathermate_adds_what_the_list_does_not_have(self):
        plan(READ + '''
        local known=T.listed(1429)[1] local before=count(1429)
        mate(MATE) read()
        local new=theirs() assert(#new==2 and count(1429)==before+2,#new)
        local ore=new[1].group=='ore' and new[1] or new[2]
        assert(ore.items[1].id==2770 and ore.from=='GatherMate2' and ore.pins)
        assert(math.abs(ore.x-0.02*wide)<1 and math.abs(ore.y-0.02*high)<1,ore.x..' '..ore.y)
        assert(T.tally(1429,every(2770))==count(1429,2770),'the count of the continent agrees with the zone')
        ''')

    def test_a_rich_vein_of_theirs_needs_more_skill(self):
        plan(READ + '''
        mate({[1429]={['Mining']={[at(0.02,0.02)]=214,[at(0.02,0.9)]=215}}}) learn('Mining',186,250) read()
        local function wants(id,need) return id==10620 and F.FarmPlan.can(id,need) end
        assert(#T.places(1429,wants)==1 and T.tally(1429,wants)==1,'the small one only')
        known[#known].rank=275 F.FarmPlan.forgetSkills() assert(#T.places(1429,wants)==2 and T.tally(1429,wants)==2)
        ''')

    def test_a_known_place_is_not_doubled(self):
        plan(READ + '''
        local copper for _,p in ipairs(T.listed(1429)) do
            for _,i in ipairs(p.items) do if i.id==2770 then copper=copper or p end end
        end
        local x,y=(copper.x+15)/wide,copper.y/high
        local before=count(1429)
        mate({[1429]={['Mining']={[math.floor(x*10000)*1000000+math.floor(y*10000)*100]=201}}})
        GatherLite={GetNodesForMap=function(_,kind,map)
            return kind=='mining' and map==1429 and {{object=1731,posX=0.02,posY=0.02},{object=1731,posX=0.021,posY=0.02},{object=5,posX=0.5,posY=0.5}} or {}
        end}
        read() assert(#theirs()==1 and theirs()[1].from=='GatherLite' and count(1429)==before+1,#theirs())
        ''')

    def test_an_own_find_stands_before_theirs(self):
        plan(READ + '''
        mate(MATE) read() assert(#theirs()==2)
        T.own(1429)[1]={x=0.02*wide,y=0.02*high,id=2770,found=1,empty=0} T.version=T.version+1
        assert(#theirs()==1 and theirs()[1].group=='herb')
        ''')

    def test_questie_gives_the_zones_the_list_has_not(self):
        plan(READ + '''
        world.maps[2482]={name='Mount Hyjal',kind=3,parent=1415,wide=3473,high=2315,c=1,n=5000,w=-1500}
        local spots={} for i=1,30 do spots[i]={10+i*2.5,20+(i%7)*9} end
        questie({objects={[1731]={[616]=spots,[12]={{2,2},{-1,-1}},[99999]={{5,5}}}}})
        P.zone(2482).ore,P.zone(2482).herb,P.zone(2482).loops=nil,nil,nil -- as if nobody had met anything there
        local before=count(1429) read()
        assert(count(1429)==before+1,count(1429)-before) assert(#theirs(2482)==30 and theirs(2482)[1].from=='Questie',#theirs(2482))
        assert(not theirs(2482)[1].pins,'Questie draws no ore on the map')
        assert(P.grows(2482)[2770] and not P.grows(1429)[7911])
        local way=T.way(2482,2770) for _=1,200 do if way then break end run(0.05) way=T.way(2482,2770) end
        assert(way and #way>=3,'a loop through them')
        assert(#T.places(2482,every(2770))==30)
        ''')

    def test_questie_supplements_an_existing_loop_in_hyjal(self):
        plan(READ + '''
        learn('Herbalism',182,300)
        local function total()
            local way,wait=T.way(2482,'herb')
            for _=1,200 do if not wait then break end run(0.05) way,wait=T.way(2482,'herb') end
            local n=0 for _,p in ipairs(way) do n=n+p.n end return n
        end
        local before=total()
        questie({objects={[566788]={[616]={{2,2},{2,2},{5,5},{8,8}}},[657410]={[616]={{9,9}}}}}) read()
        assert(#theirs(2482)==3 and total()==before+3,'three extra places on the loop')
        assert(P.first(2482,'herb')[248823]>0 and not P.zone(2482).up[248823])
        F.UI.optionSet('farmAddons',false) run(1)
        assert(total()==before and not P.first(2482,'herb')[248823])
        ''')

    def test_hyjal_loop_obeys_the_skill_filter_before_and_after_a_skill_up(self):
        plan(READ + '''
        learn('Herbalism',182,280)
        questie({objects={[566788]={[616]={{2,2},{5,5},{8,8}}}}}) read()
        local function check()
            local way,wait=T.way(2482,'herb')
            for _=1,200 do if not wait then break end run(0.05) way,wait=T.way(2482,'herb') end
            local n=0 for _,p in ipairs(way) do n=n+p.n end
            local shown=T.tally(2482,function(id,need) return P.group(id)=='herb' and N.can(id,need) end)
            assert(n==shown,n..' on loop vs '..shown..' on map')
            return n
        end
        local before=check()
        known[#known].rank=300 N.forgetSkills()
        assert(check()>=before+5)
        ''')

    def test_an_addon_that_changed_is_left_alone(self):
        plan(READ + '''
        mate(MATE) GatherMate2.GetNodesForZone=nil
        questie({objects={[1731]={[12]={{2,2}}}}}) read()
        assert(A.READERS[1].broken and #theirs()==1 and theirs()[1].from=='Questie','the others go on')
        GetLibQuestieDB=function() error('gone') end A.reset() read() assert(#theirs()==0)
        ''')

    def test_the_switch_leaves_them_out(self):
        plan(READ + '''
        mate(MATE) questie({vendors={[785]={250001}},npcs={[250001]={name='Zo',flags=4,side='AH',spawns={[12]={{50,50}}}}}})
        read() assert(#theirs()==2 and #A.sellers(785)==1)
        F.UI.optionSet('farmAddons',false) run(1) assert(#theirs()==0 and #A.sellers(785)==0 and not A.working())
        F.UI.optionSet('farmAddons',true) read() assert(#theirs()==2 and #A.sellers(785)==1)
        ''')

    def test_they_are_asked_only_after_they_have_loaded(self):
        plan(READ + '''
        T.places(1429,every()) assert(not A.settled and not A.working() and #A.sellers(785)==0)
        mate(MATE) run(12) for _=1,50 do run(0.05) end
        assert(A.settled and #theirs()==2,'nobody asked again and they are there')
        ''')

    def test_nothing_of_theirs_is_saved_or_told(self):
        share('''
        local A=F.FarmAddons local wide,high=T.size(1429)
        GatherMate2={GetNodesForZone=function(_,map,kind) return pairs(map==1429 and kind=='Mining' and {[9000050000]=201} or {}) end,
            DecodeLoc=function() return 0.9,0.05 end}
        T.places(1429,function() return true end) run(13)
        local there for _,p in ipairs(T.places(1429,function() return true end)) do there=there or p.from end
        assert(there=='GatherMate2')
        -- The player finds it: a place of another addon is still news to those who do not have it.
        world.x,world.y=0.9,0.05 loot('GameObject',1731,{{2770,3}})
        local text for _,t in pairs(F.db.farm.out.fresh) do text=t end
        assert(text and text:match('^1429 .... 2770\\n$'),text)
        for k,v in pairs(F.db.farm) do assert(not tostring(k):find('GatherMate')) end
        ''')

    def test_the_games_maps_leave_their_icons_to_them(self):
        maps('''
        local A=F.FarmAddons
        GatherMate2={GetNodesForZone=function(_,map,kind) return pairs(map==1429 and kind=='Mining' and {[1]=201} or {}) end,
            DecodeLoc=function() return 0.02,0.02 end}
        openMap() M.choose('both') openMap() run(13) openMap()
        local all=T.places(1429,function() return true end) local theirs=0
        for _,p in ipairs(all) do theirs=theirs+(p.pins and 1 or 0) end
        assert(theirs==1)
        for _,p in ipairs(M.content(1429).places) do assert(not p.pins) end
        -- On the addon's own map they stand, and the tooltip says who knows them.
        for _,dot in ipairs(M.join(all,1)) do
            if dot.from then
                local said for _,l in ipairs(F.FarmView.dot(1429,dot).lines) do said=said or l[2]=='GatherMate2' end
                assert(said) theirs=theirs+1
            end
        end
        assert(theirs==2)
        ''')


SHOP = READ + '''
addItem(785,'Mageroyal',20,'commodity') price(785,4000,90)
NPCS={[250001]={name='Zo',flags=5,side='AH',spawns={[12]={{50,50}}}},[250002]={name='Horde only',flags=4,side='H',spawns={[12]={{50,50}}}},
    [250003]={name='A teacher',flags=19,side='AH',spawns={[12]={{50,50}}}},[250004]={name='An enemy',flags=4,spawns={[12]={{50,50}}}},
    [250005]={name='In a dungeon',flags=4,side='AH',spawns={[2597]={{50,50}}}},[4217]={name='Old',flags=23,side='A',spawns={[1657]={{35,8}}}}}
questie({vendors={[785]={250001,250002,250003,250004,250005,4217,1313}},npcs=NPCS})
'''


class MerchantTests(unittest.TestCase):
    def test_only_new_merchants_who_sell_to_the_player(self):
        plan(SHOP + '''
        assert(#A.sellers(785)==0,'not before they have loaded') read()
        local names={} for _,s in ipairs(K.sellers(785)) do if s.from then names[#names+1]=s.who.name end end
        assert(table.concat(names,',')=='Zo',table.concat(names,','))
        local p=K.person(250001) assert(p.map==1429 and p.x==0.5 and p.side=='-' and p.from=='Questie')
        ''')

    def test_the_list_comes_first_however_near_theirs_is(self):
        plan(SHOP + '''
        read() local best=K.offer(785,function(who) return who.npc==250001 and 1 or 600 end)
        assert(best.who.npc~=250001 and best.state=='new',best.who.name)
        -- Once the player has seen it there, it counts like any other.
        UnitGUID=function(u) return u=='npc' and 'Creature-0-1-0-1-250001-0000000001' or 'Player-1' end
        merchantItems={{id=785,price=80}} fire('MERCHANT_SHOW') fire('MERCHANT_CLOSED')
        best=K.offer(785,function(who) return who.npc==250001 and 1 or 600 end)
        assert(best.who.npc==250001 and best.state=='in',best.who.name)
        ''')

    def test_the_page_says_who_names_him(self):
        plan(PAGES + "ForeverFlip.Static.traders.goods[785]='80 '" + SHOP + ''' -- as if the list knew nobody
        read() N.reset() ready() local r=row(N.vendorRows(),'v:250001:785')
        assert(r.status.t=='not seen' and not r.counts)
        openPages() F.FarmView.chosen.vendors=r.id local page=open('vendors')
        local said=tostring(page.say)..tostring(page.hint) for _,l in ipairs(page.side or {}) do said=said..tostring(l[2]) end
        assert(said:find('Only Questie names this merchant',1,true),said)
        ''')


if __name__ == '__main__':
    unittest.main()
