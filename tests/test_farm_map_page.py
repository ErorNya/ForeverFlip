"""The Map page of the Farm tab: every place, the way from zone to zone, the player's own route and the runs on it
(Modules/FarmView.lua, Modules/FarmTrip.lua, UI/UIFarmMap.lua, UI/UIFarm.lua)."""

import unittest

from farm_world import world
from test_farm_pages import PAGES
from test_farm_run import RUN

MAP = RUN.replace('UI=nil', '') + PAGES + '''
learn('Herbalism',182,60)
openPages() ready()
function page() UI.refresh() return UI.farmState.page end
open('all') panel=UI.farmState.map.map
panel.GetEffectiveScale=function() return 1 end
panel.GetLeft=function() return 0 end
panel.GetTop=function() return 1000 end
-- The pointer on a spot of the map (0-1) and a click there.
function click(x,y,button)
    local w,h=panel:GetSize()
    GetCursorPosition=function() return x*w,1000-y*h end
    panel.scripts.OnMouseDown(panel,button or 'LeftButton') panel.scripts.OnClick(panel,button or 'LeftButton')
    return page()
end
function hover(x,y)
    local w,h=panel:GetSize()
    GetCursorPosition=function() return x*w,1000-y*h end
    panel.watch(panel)
    return rawget(GameTooltip,'text') or ''
end
-- A place of the shown zone, `n` of them apart from the one before.
function pick(map,n,group)
    local wide,high=T.size(map) local got=0
    for _,p in ipairs(T.places(map,function(id) return not group or P.group(id)==group end)) do
        local free=true
        for _,s in ipairs(T.route()) do if s.map==map and math.abs(s.x-p.x)+math.abs(s.y-p.y)<250 then free=false end end
        if free then click(p.x/wide,p.y/high) got=got+1 if got==n then return end end
    end
    error('only '..got)
end
function button(label)
    for _,b in ipairs(UI.farmState.page.buttons) do if b.label==label then UI.common.farm.press(b,UI.farmState.page,UI.farmState.look) return page() end end
    error('no button '..label)
end
function main() UI.common.farm.press(UI.farmState.page.main,UI.farmState.page,UI.farmState.look) run(0.2) return page() end
'''


def on_map(code='', **more):
    lua = world(MAP + code, **more)
    errors = lua.eval('errors()')
    assert not errors, errors
    return lua


class WalkTests(unittest.TestCase):
    def test_it_opens_on_the_zone_of_the_player_with_every_place(self):
        on_map('''
        local p=open('map') assert(p.title=='Elwynn Forest' and p.map.map==1429)
        local all=#T.places(1429,function() return true end)
        assert(#p.map.places==all and p.count=='Places: '..all,p.count)
        assert(panel.draw.dots>100 and panel.draw.lines==0,panel.draw.dots)
        assert(panel.me:IsShown(),'the player stands on it')
        ''')

    def test_the_map_has_the_shape_of_its_picture(self):
        # The game names a size for the map of the whole world that is narrower than its picture by far.
        on_map('''
        world.maps[947].wide,world.maps[947].high=14000,48500 V.at={map=947}
        local p=open('map') assert(p.map.map==947)
        local w,h=panel:GetSize() assert(math.abs(w/h-1002/668)<0.001,w..' x '..h)
        assert(w>600,'it fills the page: '..w)
        local function size(at,what) local n=0 for _,i in ipairs(at) do n=n+panel.pieces[i][what] end return n end
        assert(math.abs(size({1,2,3,4},'width')-w)<1 and math.abs(size({1,5,9},'height')-h)<1,'the picture ends with the panel')
        hover(0.75,0.5) assert(panel.light:IsShown() and panel.light.height<=h)
        local wide,high=T.sheet(1429) assert(wide==T.size(1429) and high>0)
        ''')

    def test_a_city_opens_with_its_merchants_or_the_continent(self):
        on_map('''
        world.map=1453 fire('ZONE_CHANGED_NEW_AREA') run(1)
        local p=open('map') assert(p.map.map==1453 and #p.map.shops>20 and p.map.places[1]==nil)
        assert(p.say:find('merchant',1,true),p.say)
        V.at={} F.FarmStock.onMap=function() return {} end
        assert(open('map').map.map==1415,UI.farmState.page.map.map)
        ''')

    def test_where_the_game_knows_no_map(self):
        on_map('''
        C_Map.GetBestMapForUnit=function() end C_Map.GetFallbackWorldMapID=function() end
        P.here.map=nil T.me=function() end V.at={}
        local p=open('map') assert(p.map.map==nil and p.count=='Places: 0' and p.main.off and #p.buttons==0)
        click(0.5,0.5,'RightButton') click(0.5,0.5) hover(0.5,0.5)
        ''')

    def test_right_click_goes_out_and_left_click_goes_in(self):
        on_map('''
        open('map') local all=#T.places(1429,function() return true end)
        local p=click(0.5,0.5,'RightButton') assert(p.map.map==1415 and p.title=='Eastern Kingdoms')
        local elwynn for _,z in ipairs(p.map.zones) do elwynn=z.map==1429 and z or elwynn end
        assert(elwynn.shown==all and panel.draw.words==#p.map.zones,'a number on each zone')
        assert(p.side[2][2]:find(': ',1,true) and p.side[2].act=='zone','the zones beside it')
        p=click(0.5,0.5,'RightButton') assert(p.map.map==947 and #p.map.zones==1 and p.map.zones[1].shown>all)
        p=click(0.5,0.5,'RightButton') assert(p.map.map==947,'nothing is further out')
        p=click(0.75,0.5) assert(p.map.map==1415,'into the continent')
        p=click(elwynn.x,elwynn.y) assert(p.map.map==1429,'into the zone, not '..p.map.map)
        UI.common.farm.press(click(0,0,'RightButton').side[2],UI.farmState.page,UI.farmState.look)
        assert(page().map.map~=1415,'a name beside the map opens the zone too')
        ''')

    def test_the_zone_under_the_pointer_lights_up(self):
        on_map('''
        open('map') click(0.5,0.5,'RightButton')
        local left,right,top,low=C_Map.GetMapRectOnMap(1429,1415)
        local words=hover(right-0.001,low-0.001) assert(words=='Elwynn Forest',words)
        assert(panel.light:IsShown())
        hover(0.01,0.01) assert(not panel.light:IsShown())
        ''')

    def test_only_what_the_player_can_gather(self):
        on_map('''
        learn('Herbalism',182,60) known={known[1]} N.forgetSkills() -- mining alone
        local p=open('map') local ore=#T.places(1429,function(id) return P.group(id)=='ore' end)
        local all=#T.places(1429,function() return true end)
        assert(#p.map.places==ore and p.count=='Places: '..ore..', hidden: '..all-ore,p.count)
        local switch=UI.common.farm.switch(p) assert(switch.on and switch.label=='Only what I can gather')
        UI.common.farm.flip(p,false) p=page()
        assert(F.db.settings.farmCan==false and #p.map.places==ore and #p.map.closed==all-ore,'the others are faint')
        assert(p.count=='Places: '..all,p.count)
        UI.common.farm.setSpan(p,'herb') p=page() assert(#p.map.places==0 and #p.map.closed==all-ore)
        known[2]={name='Herbalism',rank=60,maxRank=300,line=182} N.forgetSkills() p=page()
        assert(#p.map.places==all-ore and #p.map.closed==0,'learnt since')
        ''')

    def test_one_material_alone(self):
        on_map('''
        local p=open('map') local line
        for _,l in ipairs(p.side) do if l.act=='material' and l.arg==2770 then line=l end end
        local n=#T.places(1429,function(i) return i==2770 end) assert(n>100 and line[2]=='Copper Ore: '..n,line[2])
        UI.common.farm.press(line,p,UI.farmState.look) p=page() assert(#p.map.places==n and V.only==2770)
        UI.common.farm.press(line,p,UI.farmState.look) assert(V.only==nil)
        ''')

    def test_each_place_keeps_its_own_material(self):
        # The digit of a place counts from nought: read as from one, Silverleaf stood where Peacebloom grows.
        on_map('''
        local zone=P.zone(1429) local kinds={} local n={}
        for i,text in ipairs(zone.herbKinds) do kinds[i-1]=text end
        for at=5,#zone.herb,5 do
            -- A starter plant can share a place with another herb. Check every item, once per place.
            local here={}
            for part in kinds[F.FarmRoute.read1(zone.herb,at)]:gmatch('%S+') do
                here[tonumber(part:match('^(%d+):'))]=true
            end
            for id in pairs(here) do n[id]=(n[id] or 0)+1 end
        end
        for id,many in pairs(n) do
            local got=#T.places(1429,function(i) return i==id end) assert(got==many,id..': '..got..' of '..many)
            assert(T.tally(1429,function(i) return i==id end)==many)
        end
        ''')

    def test_without_places_it_says_so(self):
        on_map('''
        local p=open('map') assert(p.count=='Places: 0' and p.say:find('No places known here yet'),p.say)
        assert(p.main.off and p.buttons[1].off)
        ''', data=False)


ZOOM = '''
-- A notch of the wheel with the pointer at x, y of the window; the button held from one point to another.
function wheel(x,y,delta)
    local w,h=panel:GetSize() GetCursorPosition=function() return x*w,1000-y*h end
    panel.scripts.OnMouseWheel(panel,delta)
end
function drag(x1,y1,x2,y2)
    local w,h=panel:GetSize() GetCursorPosition=function() return x1*w,1000-y1*h end
    mouseDown=true panel.scripts.OnMouseDown(panel,'LeftButton')
    GetCursorPosition=function() return x2*w,1000-y2*h end
    panel.me.parent.scripts.OnUpdate(panel.me.parent,0.01)
    mouseDown=false panel.scripts.OnClick(panel,'LeftButton')
end
-- The part of the map in the window, out of where its picture lies: { left, top, times }.
local at={0,0}
function view()
    local first=panel.me.parent.parent local w,h=panel:GetSize()
    return -at[1]/first.width,at[2]/first.height,first.width/w
end
open('map')
panel.me.parent.parent.SetPoint=function(_,_,_,_,x,y) at={x,y} end
'''


class ZoomTests(unittest.TestCase):
    """The wheel enlarges the map of the page, and the left button drags it."""

    def test_the_spot_under_the_pointer_stays_there(self):
        on_map(ZOOM + '''
        local w,h=panel:GetSize() local dots=panel.draw.dots local piece=panel.pieces[1].width
        wheel(0.3,0.6,1) local left,up,times=view()
        assert(times==1.25 and math.abs(left+0.3/times-0.3)<1e-9 and math.abs(up+0.6/times-0.6)<1e-9,left..' '..up)
        for _=1,9 do wheel(0.3,0.6,1) end left,up,times=view()
        assert(math.abs(times-1.25^7)<1e-9 and math.abs(left+0.3/times-0.3)<1e-9,'seven notches are the most: '..times)
        local w2,h2=panel:GetSize() assert(w2==w and h2==h,'the window keeps its size')
        assert(math.abs(panel.pieces[1].width/piece-times)<1e-9 and panel.draw.dots>dots,'dots that ran together part')
        for _=1,9 do wheel(0.9,0.1,-1) end left,up,times=view() assert(left==0 and up==0 and times==1 and panel.draw.dots==dots)
        ''')

    def test_the_map_never_leaves_the_window(self):
        on_map(ZOOM + '''
        wheel(0,0,1) wheel(1,1,1) wheel(1,1,1) drag(0.9,0.9,0.1,0.1) drag(0.9,0.9,0.1,0.1)
        local left,up,times=view() assert(math.abs(left+1/times-1)<1e-9 and math.abs(up+1/times-1)<1e-9,left..' '..up)
        for _=1,4 do drag(0.1,0.1,0.9,0.9) end left,up=view() assert(left==0 and up==0)
        ''')

    def test_what_is_under_the_pointer_is_found_on_the_enlarged_map(self):
        on_map(ZOOM + '''
        V.kind='shop' page() local s for _,e in ipairs(V.shops(1429).list) do s=s or e end
        for _=1,7 do wheel(s.x,s.y,1) end assert(hover(s.x,s.y)==s.name,hover(s.x,s.y))
        drag(s.x,s.y,s.x-0.1,s.y-0.05) assert(hover(s.x-0.1,s.y-0.05)==s.name,'it moved with the map')
        V.kind='ore' page() local wide,high=T.size(1429) local p
        for _=1,5 do wheel(0.5,0.5,-1) end local left,up,times=view()
        for _,e in ipairs(T.places(1429,function(id) return P.group(id)=='ore' end)) do
            local x,y=(e.x/wide-left)*times,(e.y/high-up)*times if x>0.2 and x<0.8 and y>0.2 and y<0.8 then p=e click(x,y) break end
        end
        local r=T.route()[1]
        assert(times>1.5 and r and math.abs(r.x-p.x)+math.abs(r.y-p.y)<40,'the place under it goes on the route')
        ''')

    def test_a_drag_is_no_click(self):
        on_map(ZOOM + '''
        local wide,high=T.size(1429) local p=T.places(1429,function() return true end)[1] local x,y=p.x/wide,p.y/high
        drag(x+0.2,y,x,y) assert(#T.route()==1,'the whole map cannot be dragged, so that is a click') T.keepRoute({}) page()
        for _=1,3 do wheel(x,y,1) end local left=view()
        drag(x,y,x+0.1,y) assert(#T.route()==0 and view()<left)
        drag(x+0.101,y,x+0.1,y) assert(#T.route()==1,'a hand that shakes still clicks')
        ''')

    def test_a_refresh_keeps_it_and_another_map_starts_whole(self):
        on_map(ZOOM + '''
        for _=1,3 do wheel(0.5,0.5,1) end local left,up,times=view() page() local l,u,t=view() assert(l==left and u==up and t==times)
        click(0.5,0.5,'RightButton') assert(page().map.map==1415 and select(3,view())==1)
        wheel(0.5,0.5,1) assert(select(3,view())==1.25) panel.scripts.OnShow(panel) assert(select(3,view())==1,'the page opens whole')
        wheel(0.5,0.5,-1) assert(select(3,view())==1)
        ''')


class RouteTests(unittest.TestCase):
    def test_clicks_make_a_route_and_undo_takes_it_back(self):
        on_map('''
        open('map') pick(1429,1) local p=page()
        assert(#T.route()==1 and p.main.off,'one stop is no run') pick(1429,3) p=page()
        assert(#T.route()==4 and not p.main.off and panel.draw.lines==4 and panel.draw.words==4)
        assert(p.say:find('Your route: 4 stops'),p.say)
        local wide,high=T.size(1429) local s=T.route()[2]
        local words=hover(s.x/wide,s.y/high) assert(words=='Stop 2 of 4',words)
        click(s.x/wide,s.y/high) assert(#T.route()==3,'a click on a stop takes it off')
        button('Undo') assert(#T.route()==4)
        button('Clear route') assert(#T.route()==0 and P.saved().route==nil)
        button('Undo') assert(#T.route()==4)
        local text=P.saved().route T.toggle(1429,1,1,'ore',1) P.saved().route=text assert(#T.route()==4,'read from what is saved')
        ''')

    def test_a_route_is_saved_to_the_yard(self):
        on_map('''
        local stops={{map=1429,x=1200,y=900,group='ore'},{map=1429,x=300,y=2000,group='herb'},{map=1436,x=50,y=1000,group='ore'},{map=1429,x=5,y=5,group='ore'}}
        local text=T.packRoute(stops) local back=T.readRoute(text)
        assert(#back==4) for i,s in ipairs(back) do
            assert(s.map==stops[i].map and s.group==stops[i].group and math.abs(s.x-stops[i].x)<1 and math.abs(s.y-stops[i].y)<1,i)
        end
        local maps=T.routeMaps(text) assert(#maps==2 and maps[1]==1429 and maps[2]==1436)
        assert(T.routeWhat(back)=='both' and T.packRoute({})==nil and #T.readRoute('garbage')==0 and #T.readRoute('77,3:abc')==0)
        ''')

    def test_a_full_route_takes_no_more(self):
        on_map('''
        T.MOST=2 open('map') local told F.Engine.notify=function(t) told=t end
        pick(1429,3) assert(#T.route()==2 and told=='A route holds 2 stops.',told)
        ''')

    def test_a_run_over_the_border(self):
        on_map('''
        open('map') pick(1429,2,'ore') V.goTo(1436) page() pick(1436,2,'ore')
        local p=page() assert(#p.map.stops==4 and p.map.stops[1] and p.map.stops[1].map==1429,'the other zone stays on the route')
        local told={} local onRun=F.FarmShare.onRun F.FarmShare.onRun=function(...) told[#told+1]=P.run() and P.run().map return onRun(...) end
        p=main() local r=P.run()
        assert(UI.farmState.page.view=='run' and r.way and r.map==1429 and r.what=='ore','the run opens on its page')
        assert(p.rows[1].run==r and p.rows[1].status.t=='running' and p.rows[1].name=='Elwynn Forest and 1 more',p.rows[1].name)
        assert(#T.trail.stops==4 and T.goal().map==1429)
        T.skip() assert(T.goal().map==1429) T.skip()
        assert(T.goal().map==1436 and r.map==1436 and told[#told]==1436,'the zone follows over the border')
        local g=T.goal() local before=r.found
        world.map=1436 fire('ZONE_CHANGED_NEW_AREA') ride(1436,g.x,g.y,20) loot('GameObject',1731,{{2770,3}}) run(1)
        assert(r.found==before+1 and r.got[2770]==3,'a find in the second zone')
        T.skip() T.skip() T.skip() T.skip() assert(#T.trail.stops==4 and T.trail.lap==2,'a stop of the own route never drops out')
        r.farmed=1200 local rate=P.saved().rates[1429] local s=P.finish()
        assert(s.way==r.way and P.saved().rates[1429]==rate and P.saved().rates[1436]==nil,'two zones are the rate of neither')
        p=open('runs') assert(p.rows[1].name=='Elwynn Forest and 1 more',p.rows[1].name)
        main() assert(P.run().way==s.way and #T.trail.stops==4,'Run again takes the same route')
        ''')

    def test_a_reload_keeps_the_route_and_the_run(self):
        on_map('''
        open('map') pick(1429,4) main() T.skip() local r=P.run() assert(T.trail.at==2)
        T.lay(r) assert(#T.trail.stops==4 and T.trail.at==2 and T.trail.passed[1]=='0')
        ''')

    def test_the_route_is_on_the_game_map_of_each_zone(self):
        on_map('''
        T.keepRoute({{map=1429,x=1200,y=900,group='ore'},{map=1429,x=1500,y=1200,group='ore'},{map=1436,x=900,y=1000,group='ore'}})
        open('map') main() local M=UI.common.farmMap
        for _,map in ipairs({1429,1436}) do local c=M.content(map) assert(c and c.route and #c.stops==3 and c.at==1,map) end
        local west=M.content(1436).stops[3] assert(west.x==900 or math.abs(west.x-900)<1)
        local seen=M.content(1440).stops assert(seen[1]==false and seen[3]==false,'not on another continent')
        ''')

    def test_a_loop_of_what_does_not_grow_here_names_it(self):
        on_map('''
        V.showMap(1429,'loop',{what=785}) V.at.asked=F.Engine.uptime() UI.common.farm.openAt('map')
        for _=1,2000 do if not T.working() then break end run(0.05) end
        local p=page() assert(V.at.with=='loop' and #p.map.stops==0 and p.say:find('No places of Mageroyal',1,true),p.say)
        ''')

    def test_hyjal_shows_cloth_evidence_and_unfinished_loops(self):
        on_map('''
        world.maps[2482]={name='Mount Hyjal',kind=3,parent=1415,wide=3473,high=2315,c=1,n=5000,w=-1500}
        local function loop(id)
            V.showMap(2482,'loop',{what=id}) V.at.asked=F.Engine.uptime() UI.common.farm.openAt('map')
            for _=1,200 do if not T.working() then break end run(0.05) end
            return page()
        end
        local p=loop(14047)
        assert(p.hint:find('86 enemies',1,true) and p.hint:find('36%',1,true),p.hint)
        p=loop(248821)
        assert(p.say:find('2 of the 3 stops',1,true) and #p.map.stops==0,p.say)
        ''')

    def test_the_loop_becomes_a_route_to_change(self):
        on_map('''
        open('map') pick(1429,2) button('Show loop') for _=1,2000 do if not T.working() then break end run(0.05) end
        local p=page() local n=#p.map.stops assert(V.at.with=='loop' and n>=5 and p.map.tap=='stop')
        button('Change route') p=page() assert(not V.at.with and #T.route()==math.min(n,T.MOST))
        button('Undo') assert(#T.route()==2,'the route from before comes back, not '..#T.route())
        ''')


SHOPS = '''
addItem(6270,'Pattern: Blue Linen Vest',5,'commodity') price(6270,5000,4) N.reset() ready()
function paying() for _,s in ipairs(V.shops(1429).list) do if s.visit then return s end end end
function idle() for _,s in ipairs(V.shops(1429).list) do if not s.visit then return s end end end
'''


class MerchantTests(unittest.TestCase):
    """The merchants stand on the map with a mark of their own."""

    def test_they_are_a_bag_in_another_colour_than_ore_and_herbs(self):
        on_map(SHOPS + '''
        local p=open('map') local M=UI.common.farmMap local seen={}
        local draw={dot=function(_,_,_,colour,_,_,kind) seen[#seen+1]={colour=colour,kind=kind} end}
        M.drawShops(draw,p.map.shops,{wide=1,high=1,scale=1})
        assert(#seen==#p.map.shops and #seen>10)
        for _,s in ipairs(seen) do assert(s.kind=='shop' and (s.colour==M.COLOURS.shop or s.colour==M.COLOURS.idle)) end
        assert(seen[1].colour==M.COLOURS.idle and seen[#seen].colour==M.COLOURS.shop,'those that pay lie on top')
        seen={} M.drawPlaces(draw,p.map.places,{x=1,y=1,size=7})
        for _,s in ipairs(seen) do assert(not s.kind and (s.colour==M.COLOURS.ore or s.colour==M.COLOURS.herb)) end
        ''')

    def test_the_line_beside_the_map_shows_them_alone(self):
        on_map(SHOPS + '''
        local p=open('map') local n=#p.map.shops local line,ore
        for _,l in ipairs(p.side) do line=l.act=='shops' and l or line ore=l.arg==2770 and l or ore end
        assert(line and line[2]=='Merchants: '..n and ore.mark=='ore','its mark stands beside each name')
        UI.common.farm.press(line,p,UI.farmState.look) p=page()
        assert(V.kind=='shop' and #p.map.places==0 and #p.map.shops==n and p.count=='Merchants: '..n,p.count)
        local who=paying() assert(p.side[2].arg==who.npc and p.side[2][2]:find(who.name,1,true),p.side[2][2])
        UI.common.farm.setSpan(p,'ore') p=page() assert(p.map.shops==nil and #p.map.places>0,'ore alone')
        ''')

    def test_the_tooltip_says_what_the_vendors_page_says(self):
        on_map(SHOPS + '''
        open('map') local s=paying() local card=V.shopCard(s) local cost,profit
        local words=hover(s.x,s.y) assert(words==s.name,words)
        for _,l in ipairs(card.lines) do cost=l[1]=='Cost' and l[2] or cost profit=l[1]=='Profit' and l[2] or profit end
        V.showMap(1429,'vendor',{npc=s.npc}) local side=page().side
        assert(side[9][2]==cost and side[11][2]==profit,side[9][2]..' '..side[11][2])
        local none=V.shopCard(idle()) assert(none.lines[1][1]=='Nothing known here pays now.' and not none.hint)
        ''')

    def test_a_click_opens_the_merchant_and_a_run_to_him(self):
        on_map(SHOPS + '''
        open('map') local s=idle() V.kind='shop' page()
        click(s.x,s.y) assert(V.at.with==nil,'nothing to open there')
        s=paying() local p=click(s.x,s.y) assert(V.at.with=='vendor' and p.visit.who.npc==s.npc)
        main() assert(P.run().what=='shop' and P.run().buy[1].npc==s.npc)
        ''')

    def test_the_continent_counts_them(self):
        on_map(SHOPS + '''
        local n=#V.shops(1429).list open('map') V.kind='shop' local p=click(0.5,0.5,'RightButton')
        local elwynn for _,z in ipairs(p.map.zones) do elwynn=z.map==1429 and z or elwynn end
        assert(p.map.map==1415 and elwynn.shown==n and p.side[1][2]=='Merchants' and p.count:find('Merchants: ',1,true))
        assert(hover(elwynn.x,elwynn.y)=='Elwynn Forest' and p.say=='Click a zone to see its merchants.',p.say)
        V.kind='both' p=page() for _,z in ipairs(p.map.zones) do assert(z.map~=1453,'a city has no places') end
        ''')

    def test_only_those_of_the_players_side_and_where_they_were_met(self):
        on_map(SHOPS + '''
        local K=F.FarmStock local mine=#K.onMap(1429) for _,w in ipairs(K.onMap(1429)) do assert(w.side~='H',w.name) end
        local faction=UnitFactionGroup UnitFactionGroup=function() return 'Horde' end
        assert(#K.onMap(1429)<mine) UnitFactionGroup=faction
        local who=K.onMap(1429)[1]
        P.saved().npcs[who.npc]='1436 '..F.FarmRoute.spot(0.5,0.5)..' '..who.name K.version=K.version+1
        assert(#K.onMap(1429)==mine-1,'he stands where the player met him')
        local there=false for _,w in ipairs(K.onMap(1436)) do there=there or w.npc==who.npc end assert(there)
        ''')


class BuildTests(unittest.TestCase):
    """Build route: one click lays a way through everything Places shows in the zone."""

    BUILD = SHOPS + '''
    price(6271,8000,4) -- unknown to every merchant
    -- Presses it and waits until the way is worked out.
    function build(kind)
        if kind then UI.common.farm.setSpan(page(),kind) end
        page() button('Build route')
        for _=1,4000 do if not V.building then break end run(0.05) end
        assert(not V.building,'it never ends') return page()
    end
    function groups() local n={} for _,s in ipairs(T.route()) do n[s.group]=(n[s.group] or 0)+1 end return n end
    function near(s,group) for _,p in ipairs(T.places(1429,function(id) return P.group(id)==group end)) do
        if math.abs(p.x-s.x)<101 and math.abs(p.y-s.y)<101 then return true end end end
    '''

    def test_ore_alone(self):
        on_map(self.BUILD + '''
        open('map') local p=build('ore') local n=groups() local way=T.way(1429,'ore')
        assert(n.ore==#way and n.ore>40 and not n.herb and not n.shop,tostring(n.ore)..' of '..#way)
        for _,s in ipairs(T.route()) do assert(near(s,'ore') and s.map==1429) end
        assert(p.view=='map' and not V.at.with and not p.main.off and #p.map.stops==n.ore)
        assert(p.say:find('Your route: '..n.ore..' stops',1,true),p.say)
        local me,first,wide,high=T.me(),T.route()[1],T.size(1429)
        local function far(s) return (s.x-me.x*wide)^2+(s.y-me.y*high)^2 end
        for _,s in ipairs(T.route()) do assert(far(s)>=far(first)-1,'it starts at the nearest stop') end
        assert(panel.draw.words==1+math.floor(n.ore/10),'a number on every tenth of a long way, not '..panel.draw.words)
        main() assert(P.run().what=='ore' and #T.trail.stops==n.ore and T.goal().kind=='node')
        ''')

    def test_everything_takes_in_the_merchants_that_pay(self):
        on_map(self.BUILD + '''
        open('map') build() local n,pay=groups(),V.shops(1429).paying
        assert(pay>0 and n.shop==pay and n.ore>5 and n.herb>5,(n.ore or 0)..' '..(n.herb or 0)..' '..(n.shop or 0))
        for _,s in ipairs(T.route()) do if s.group=='shop' then
            assert(N.visitOf(s.npc) and s.name,'one with goods that pay') assert(s.x==N.visitOf(s.npc).who.x*T.size(1429))
        else assert(near(s,s.group)) end end
        button('Undo') assert(#T.route()==0,'one step back')
        ''')

    def test_a_material_chosen_beside_the_map(self):
        on_map(self.BUILD + '''
        open('map') UI.common.farm.press({act='material',arg=765},page(),UI.farmState.look)
        build() local n=groups() assert(n.herb==#T.way(1429,765) and not n.ore and not n.shop)
        ''')

    def test_merchants_alone_are_a_way_to_each_of_them(self):
        on_map(self.BUILD + '''
        open('map') local p=build('shop') local n,pay=groups(),V.shops(1429).paying
        assert(n.shop==pay and not n.ore and not n.herb and not p.main.off,'also when it is a single one')
        local order={} for i,s in ipairs(T.route()) do order[i]=s.npc end
        main() local r=P.run() assert(r.what=='shop' and #r.buy==pay and not r.way)
        for i,stop in ipairs(r.buy) do assert(stop.npc==order[i] and stop.items[1] and stop.gain>0) end
        assert(T.goal().kind=='shop' and T.goal().npc==order[1])
        ''')

    def test_where_no_merchant_pays_there_is_nothing_to_build(self):
        on_map('''
        N.visitOf=function() end N.allVisits=function() return {} end
        open('map') UI.common.farm.setSpan(page(),'shop') local p=page()
        assert(p.buttons[1].label=='Build route' and p.buttons[1].off and p.main.off)
        V.goTo(1415) p=page() assert(not p.buttons[1],'a continent has no route of its own')
        ''')

    def test_it_replaces_the_route_from_before(self):
        on_map(self.BUILD + '''
        open('map') pick(1429,2) local text=P.saved().route
        build('ore') build('herb') local n=groups() assert(n.herb and not n.ore)
        button('Undo') assert(groups().ore) button('Undo') assert(P.saved().route==text)
        ''')

    def test_it_waits_for_the_way_and_forgets_it_in_another_zone(self):
        on_map(self.BUILD + '''
        F.Static.places.zones[1429].loops=nil -- so the way has to be worked out
        open('map') page() button('Build route')
        assert(V.building and #T.route()==0 and page().say:find('Working out the way',1,true),page().say)
        V.goTo(1436) page() for _=1,4000 do if not T.working() then break end run(0.05) end run(1)
        assert(not V.building and #T.route()==0,'it was for the zone before')
        ''')

    def test_too_few_places_say_so(self):
        on_map('''
        local told F.Engine.notify=function(t) told=t end
        T.way=function() return nil,false end T.known=function() return 2 end N.allVisits=function() return {} end
        open('map') UI.common.farm.setSpan(page(),'ore') button('Build route')
        assert(#T.route()==0 and told=='You have 2 of the 3 stops needed for a loop here.',told)
        ''')

    def test_a_zone_with_more_stops_than_a_route_holds(self):
        on_map(self.BUILD + '''
        T.MOST=20 open('map') build('ore') local r,way=T.route(),T.way(1429,'ore') assert(#r==20,#r)
        -- The best stops of the whole loop in its order, not its first twenty.
        local at={} for i,s in ipairs(way) do for k,o in ipairs(r) do if math.abs(s.x-o.x)+math.abs(s.y-o.y)<2 then at[k]=i end end end
        local turns=0 for k=1,20 do local a,b=at[k],at[k%20+1] turns=turns+(b<a and 1 or 0) end
        assert(turns==1 or turns==19,'the order of the loop, turned to the player: '..turns)
        assert(math.max(unpack(at))-math.min(unpack(at))>25)
        ''')

    def test_a_merchant_on_the_route_is_saved_by_who_he_is(self):
        on_map(self.BUILD + '''
        open('map') build('shop') local s=T.route()[1] local text=P.saved().route
        local who=F.FarmStock.person(s.npc)
        P.saved().npcs[s.npc]='A1429 '..F.FarmRoute.spot(0.25,0.75)..' '..who.name
        local back=T.readRoute(text)[1] assert(back.npc==s.npc and math.abs(back.x/T.size(1429)-0.25)<0.001,'he moved')
        UnitFactionGroup=function() return 'Horde' end
        for _,o in ipairs(T.readRoute(text)) do assert(F.FarmStock.person(o.npc).side~='A','not one of the other side') end
        local person=F.FarmStock.person F.FarmStock.person=function() end
        assert(#T.readRoute(text)==0 and #T.readRoute('1429,2:'..F.FarmRoute.spot(0.5,0.5)..'o'..text:match(':(.....)'))==1,'nobody knows him any more')
        F.FarmStock.person=person
        ''')

    def test_its_merchants_show_as_bags_and_come_off_with_a_click(self):
        on_map(self.BUILD + '''
        open('map') build() local at,s for i,o in ipairs(T.route()) do if o.group=='shop' then at,s=i,o end end
        local wide,high=T.size(1429) local n=#T.route()
        local words=hover(s.x/wide,s.y/high) assert(words=='Stop '..at..' of '..n,words)
        click(s.x/wide,s.y/high) assert(#T.route()==n-1 and V.at.with==nil)
        local bags,M=0,UI.common.farmMap
        M.drawLoop({dot=function(_,_,_,_,_,_,kind) bags=bags+(kind=='shop' and 1 or 0) end,line=function() end,word=function() end},
            {s},{map=1429,what='both',x=1,y=1,wide=wide,high=high,size=9,thick=1})
        assert(bags==1)
        ''')

    def test_the_run_names_its_merchants_on_the_page_and_the_card(self):
        on_map(self.BUILD + '''
        open('map') build() local s for _,o in ipairs(T.route()) do s=s or o.group=='shop' and o end
        local item=N.visitOf(s.npc).offers[1].item main() local r=P.run()
        local function asked() for _,row in ipairs(open('run').rows) do if row.id=='b:'..s.npc..':'..item then return true end end return false end
        assert(r.way and r.what=='both' and not r.buy and asked(),'what to buy on the way')
        local card=UI.common.farmRun for _=1,#T.trail.stops do if T.goal().kind=='shop' then break end T.skip() end
        assert(T.goal().npc==s.npc) card.refresh()
        assert(card.frame.name:GetText()==s.name and card.frame.rate:GetText():find('maybe',1,true),card.frame.rate:GetText())
        T.skip() card.refresh() assert(not asked() and card.frame.name:GetText()~=s.name)
        ''')


class WayTests(unittest.TestCase):
    """What the buttons of the other pages show on the Map, and the way back to every place."""

    def test_every_map_button_leads_here(self):
        on_map('''
        price(785,900,40) N.reset() ready()
        local function shows(with,map) local p=page() assert(p.view=='map' and V.at.with==with and p.map.map==map,tostring(V.at.with)) end
        open('gather') button('Map') shows('loop',UI.farmState.page.on.map)
        run(1) open('map') assert(V.at.with==nil,'the menu shows every place again')
        open('vendors') local npc=UI.farmState.page.on.who.npc button('Map') shows('vendor',UI.farmState.page.visit.who.map)
        assert(V.at.npc==npc) button('All places') assert(V.at.with==nil and page().view=='map')
        begin() open('run') button('Map') shows('run',1429) assert(page().map.at==T.trail.at)
        click(0.5,0.5,'RightButton') assert(V.at.with==nil and page().map.map==1415,'walking on leaves it')
        ''')

    def test_the_card_of_a_run_opens_it(self):
        on_map('''
        local opened C_Map.OpenWorldMap=function() opened=true end
        local r=begin() open('all') UI.common.farm.openRunMap(r) run(0.3)
        assert(page().view=='map' and V.at.with=='run' and not opened,'not the map of the game')
        ''')


if __name__ == '__main__':
    unittest.main()
