"""Places on the game's world map and minimap, their menus and tooltips (UI/UIFarmMap.lua)."""

import unittest

from farm_world import world
from test_farm_run import RUN

MAPS = RUN.replace('UI=nil', '') + '''
M=F.UI.common.farmMap
WorldMapFrame=CreateFrame('Frame','WorldMapFrame',UIParent) WorldMapFrame.mapID=1429
local scroll=CreateFrame('Frame',nil,WorldMapFrame) local child=CreateFrame('Frame',nil,scroll)
rawset(WorldMapFrame,'ScrollContainer',scroll) rawset(scroll,'Child',child)
Minimap=CreateFrame('Frame','Minimap',UIParent)
function openMap(map)
    WorldMapFrame.mapID=map or 1429
    EventRegistry:TriggerEvent('WorldMapOnShow')
    M.world.GetSize=function() return 1002,668 end
    EventRegistry:TriggerEvent('MapCanvas.MapSet',WorldMapFrame.mapID)
    return M.world
end
function followMinimap()
    if M.mini then M.mini.GetWidth=function() return 140 end M.wake() end
    return M.mini
end
'''


def maps(code='', **more):
    lua = world(MAPS + code, **more)
    errors = lua.eval('errors()')
    assert not errors, errors
    return lua


class WorldMapTests(unittest.TestCase):
    def test_the_run_stands_on_the_map_of_its_zone(self):
        maps('''
        M.chooseWorld('run') local w=openMap() assert(w.draw.dots==0,'no run, nothing drawn')
        begin() w=openMap()
        assert(w.draw.lines==#T.trail.stops and w.draw.dots>#T.trail.stops,'stops, and the next one twice')
        local before=w.draw.dots stop(true) assert(w.draw.dots>before,'a passed stop gets its hole')
        openMap(1436) assert(w.draw.dots==0,'not on another map')
        openMap(1429) P.finish() assert(w.draw.dots==0 and w.draw.lines==0)
        ''')

    def test_places_by_kind_and_skill(self):
        maps('''
        local w=openMap() local first=w.draw.dots local shops=#F.FarmView.shops(1429).list
        M.chooseWorld('ore') local ore=w.draw.dots assert(ore>0 and w.draw.lines==0)
        assert(shops>10 and first==ore+shops,'everything from the start, without the herbs he cannot gather')
        M.chooseWorld('herb') assert(w.draw.dots==0,'herbs need Herbalism')
        assert(w.say:GetText():find('needs a skill'),w.say:GetText())
        F.db.settings.farmCan=false M.wake() local herb=w.draw.dots assert(herb>0 and w.say:GetText()=='')
        M.chooseWorld('both') assert(w.draw.dots==ore+herb+shops)
        M.chooseWorld('off') assert(w.draw.dots==0)
        assert(M.mode()=='run','the minimap keeps its own choice')
        ''')

    def test_the_places_and_the_run_together(self):
        maps('''
        local w=openMap() local places=w.draw.dots assert(places>0 and w.draw.lines==0)
        local faint M.drawPlaces=(function(draw) return function(d,spots,o) faint=o.alpha return draw(d,spots,o) end end)(M.drawPlaces)
        begin() openMap() assert(faint and faint<1,'behind the loop') assert(w.draw.lines==#T.trail.stops and w.draw.dots==places+#T.trail.stops+1,w.draw.dots)
        -- The stop of the run is under the pointer before the place it was made of.
        local s=T.trail.stops[3] local wide,high=T.size(1429) local said
        w.GetLeft=function() return 0 end w.GetTop=function() return 668 end w.GetWidth=function() return 1002 end
        w.GetEffectiveScale=function() return 1 end UIParent.GetEffectiveScale=function() return 1 end
        w:GetParent().IsMouseOver=function() return true end
        GetCursorPosition=function() return s.x/wide*1002,668-s.y/high*668 end
        M.tip=function(_,map,spot,state) said={map,spot,state} end
        w.scripts.OnUpdate(w,1) assert(said and said[1]==1429 and said[2].x==s.x and said[3]==nil,'a stop to come')
        T.trail.passed[3]='0' w.over=nil w.scripts.OnUpdate(w,1) assert(said[3]=='done')
        P.finish() openMap() assert(w.draw.lines==0 and w.draw.dots==places,'the places stay without a run')
        said=nil w.scripts.OnUpdate(w,1) assert(said and said[2].items[1].id==2770,'and tell what grows there')
        ''')

    def test_merchants_stand_on_it_as_on_the_farm_map(self):
        maps('''
        local V=F.FarmView local marks,said={}
        M.drawShops=(function(draw) return function(d,shops,o) marks=shops return draw(d,shops,o) end end)(M.drawShops)
        local w=openMap() M.chooseWorld('shop') local list=V.shops(1429).list
        assert(#marks==#list and w.draw.dots==#list and w.draw.lines==0,'the merchants alone: '..w.draw.dots)
        w.GetLeft=function() return 0 end w.GetTop=function() return 668 end w.GetWidth=function() return 1002 end
        w.GetEffectiveScale=function() return 1 end UIParent.GetEffectiveScale=function() return 1 end
        w:GetParent().IsMouseOver=function() return true end
        local s=list[1] GetCursorPosition=function() return s.x*1002,668-s.y*668 end
        M.tipShop=function(_,shop,still) said=shop assert(still,'a click there belongs to the game') end
        w.scripts.OnUpdate(w,1) assert(said and said.x==s.x and said.y==s.y,'his tooltip')
        for _,mode in ipairs({'ore','run','off'}) do M.chooseWorld(mode) assert(#marks==0 or mode=='off',mode) end
        M.chooseWorld('shop') openMap(1453) assert(w.draw.dots==#V.shops(1453).list and w.draw.dots>20,'in a city too')
        begin() openMap() assert(w.draw.lines==#T.trail.stops,'the run shows with every choice')
        ''')

    def test_a_merchant_turns_golden_when_the_plan_is_there(self):
        maps('''
        local w=openMap() M.chooseWorld('shop') local paying
        M.drawShops=function(_,shops) paying=0 for _,s in ipairs(shops) do paying=paying+(s.visit and 1 or 0) end end
        addItem(6270,'Pattern: Blue Linen Vest',5,'commodity') price(6270,5000,4) N.reset() M.wake() assert(paying==0,'nobody knows yet')
        for _=1,200 do if paying>0 then break end run(0.1) end assert(paying>0,'without opening the map again')
        ''')

    def test_a_hover_over_merchants_offers_no_click(self):
        maps('''
        local shop={name='Brog',visit=true} local hint
        F.FarmView.shopCard=function() return {head='Brog',lines={},hint='Click'} end
        GameTooltip.AddLine=function(_,t) hint=t end
        M.tipShop(UIParent,shop,true) assert(hint==nil) M.tipShop(UIParent,shop) assert(hint=='Click')
        ''')

    def test_it_lies_over_the_explored_ground_and_under_the_pins(self):
        # The game draws explored ground on level 2002 of its map and the first pins on 2014.
        maps('''
        local level CreateFrame=(function(make) return function(...)
            local f=make(...) local set=f.SetFrameLevel f.SetFrameLevel=function(self,n) level=n if set then set(self,n) end end return f
        end end)(CreateFrame)
        openMap() assert(level and level>2009 and level<2014,level)
        ''')

    def test_the_button_on_the_map_hides_everything(self):
        maps('''
        rawset(WorldMapFrame,'WorldMapTrackingOptionsButton',{}) begin()
        local w=openMap() local b=M.switch assert(b and w.draw.dots>0)
        b.scripts.OnClick(b,'LeftButton') assert(M.worldMode()=='off' and w.draw.dots==0 and w.draw.lines==0)
        b.scripts.OnClick(b,'LeftButton') assert(M.worldMode()=='both' and w.draw.dots>0)
        M.chooseWorld('ore') b.scripts.OnClick(b,'LeftButton') b.scripts.OnClick(b,'LeftButton')
        assert(M.worldMode()=='ore','what was chosen comes back')
        local menu MenuUtil={CreateContextMenu=function(owner,f) assert(owner==b) menu=f end}
        b.scripts.OnClick(b,'RightButton') assert(menu and M.worldMode()=='ore')
        ''')

    def test_a_route_of_his_own_is_there_before_the_run(self):
        maps('''
        T.keepRoute({{map=1429,x=1200,y=900,group='ore'},{map=1429,x=1500,y=1200,group='ore'},{map=1436,x=900,y=1000,group='ore'}})
        M.chooseWorld('run') local w=openMap() assert(w.draw.dots==2 and w.draw.lines>0,w.draw.dots)
        openMap(1436) assert(w.draw.dots==1)
        T.keepRoute({}) openMap(1429) assert(w.draw.dots==0)
        ''')

    def test_a_dot_keeps_its_size_when_the_map_is_enlarged(self):
        maps('''
        local w=openMap() M.chooseWorld('ore')
        GetCursorPosition=function() return 0,0 end w.GetEffectiveScale=function() return 2 end UIParent.GetEffectiveScale=function() return 1 end
        w.scripts.OnUpdate(w,1) assert(w.zoom==2,w.zoom)
        ''')

    def test_the_menus_of_both_maps(self):
        maps('''
        local menus={} Menu={ModifyMenu=function(id,f) menus[id]=f end}
        -- The menus are asked for once at the start: a fresh module of it reads them here.
        local titles,radios,checks={}, {}, {}
        local root={CreateDivider=function() end,CreateTitle=function(_,t) titles[#titles+1]=t end,
            CreateRadio=function(_,t,is,set) radios[#radios+1]={t,is,set} end,
            CreateCheckbox=function(_,t,is,set) checks[#checks+1]={t,is,set} end}
        M.addMenu(function() return 1429 end)(nil,root)
        assert(#radios==5 and radios[1][1]=='This run' and radios[1][2](),'the run is the first choice')
        assert(titles[#titles]:find('No run is on'),titles[#titles])
        radios[3][3]() assert(M.mode()=='herb')
        checks={} M.addMenu(function() return 1429 end)(nil,root)
        assert(checks[1][1]:find('hidden') and checks[1][2](),checks[1][1])
        checks[1][3]() assert(F.db.settings.farmCan==false)
        radios={} M.addMenu(function() return 1429 end,true)(nil,root)
        assert(#radios==6 and radios[1][1]=='Ore, herbs, merchants and the run' and radios[1][2](),'the world map starts with everything')
        radios[4][3]() assert(radios[4][1]=='Merchants' and M.worldMode()=='shop')
        radios[6][3]() assert(M.worldMode()=='off' and M.mode()=='herb')
        ''')


class MinimapTests(unittest.TestCase):
    def test_it_follows_the_player_and_sleeps_without_a_run(self):
        maps('''
        ride(1429,0.5,0.5,20) assert(not M.mini,'nothing is made without a reason')
        begin() local m=followMinimap() assert(m.scripts.OnUpdate and m.draw.dots>=2,'the next stop at least')
        P.finish() assert(not m.scripts.OnUpdate and m.draw.dots==0)
        ''')

    def test_the_next_stop_stays_on_the_rim(self):
        maps('''
        begin() local m=followMinimap()
        local goal=T.goal() ride(1429,goal.x>0.5 and 0.1 or 0.9,goal.y,20) M.wake()
        assert(m.draw.dots>=2,'far away it still points there')
        ''')


class TooltipTests(unittest.TestCase):
    def test_a_vein_tells_its_price_and_the_players_rate(self):
        maps('''
        P.saved().names['Copper Vein']=2770
        local lines={} local add=GameTooltip.AddDoubleLine
        GameTooltip.AddDoubleLine=function(_,l,r) lines[#lines+1]=l..'='..tostring(r) end
        M.onObject(GameTooltip,{lines={{leftText='Copper Vein'}}})
        assert(#lines>0,'nothing was added')
        lines={} M.onObject(GameTooltip,{lines={{leftText='Mailbox'}}}) assert(#lines==0)
        F.db.settings.farmTip=false M.onObject(GameTooltip,{lines={{leftText='Copper Vein'}}}) assert(#lines==0)
        GameTooltip.AddDoubleLine=add
        ''')


if __name__ == '__main__':
    unittest.main()
