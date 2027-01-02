"""The Farm pages outside the Modern window: the Simple mode of both looks, the Classic page and its own small
window for the open world (UI/UIFarmSheet.lua, UISimple.lua, ClassicSimple.lua, ClassicFarm.lua)."""

import unittest

from farm_world import BASE, world
from test_addon import ADDON, load_lua
from test_classic_ui import classic
from test_farm_pages import PAGES, VIEWS
from test_farm_plan import PLAN

EACH = ', '.join(repr(v) for v in VIEWS)
WINDOW = '''
function simple(view)
    if not (UI.simple and UI.simple:IsShown()) then UI.setMode('simple') end
    assert(UI.common.openSimpleFarm(view)) run(0.3) UI.refresh()
    return UI.simple.farm
end
function tab(sheet,words)
    for _,b in ipairs(sheet.tabs) do if b.label:GetText()==words then return b end end
    error('no tab '..words)
end
'''


def checked(lua):
    errors = lua.eval('errors()')
    assert not errors, errors
    return lua


def modern(code, **more):
    return checked(world(PLAN + PAGES + WINDOW + 'openPages()\n' + code, **more))


def old(code, data=True):
    lua = classic()
    if data:
        for name in ('PlacesForever.lua', 'TradersForever.lua'):
            load_lua(lua, ADDON / 'Data' / name)
    lua.execute(BASE + PLAN + PAGES + WINDOW)
    lua.execute("AuctionHouseFrame:Show() fire('AUCTION_HOUSE_SHOW') UI.frame:Show() run(1)")
    lua.execute(code)
    return checked(lua)


class SimpleTests(unittest.TestCase):
    def test_every_page_in_both_looks(self):
        for make in (modern, old):
            for data in (True, False):
                with self.subTest(look=make.__name__, places=data):
                    make(f'''
                    if {str(data).lower()} then ready() end
                    for _,view in ipairs({{{EACH}}}) do
                        local s=simple(view)
                        assert(s.page.view==view and s.frame:IsVisible(),view)
                        assert(s.say:GetText() and s.say:GetText()~='',view..' says nothing')
                        assert(s.map:IsShown()==(s.page.map~=nil),view)
                    end
                    ''', data=data)

    def test_the_farm_tab_takes_the_place_of_the_other_lists(self):
        for make in (modern, old):
            with self.subTest(look=make.__name__):
                make('''
                UI.setMode('simple') ready()
                local w=UI.simple w.tabs.farm:Click()
                assert(w.farm.frame:IsVisible() and not w.list:IsVisible() and not w.second:IsVisible())
                local s=w.farm assert(s.rows[1].id=='g:1429:2770' and s.rows[1]:IsShown(),s.rows[1].id)
                assert(s.rows[1].place:GetText()=='Elwynn Forest')
                s.rows[2]:Click() assert(s.page.on.id==s.rows[2].id and s.rows[2].mark:IsShown())
                tab(s,'My runs'):Click() assert(s.view=='runs' and s.empty:IsShown())
                tab(s,'Gather'):Click() assert(s.view=='gather')
                w.main:Click() assert(P.run() and s.view=='run','Start run opens the run')
                assert(s.rows[1].id=='a:'..P.run().at and s.rows[1].name:GetText()=='Elwynn Forest',s.rows[1].id)
                w.tabs.buy:Click()
                assert(not w.farm.frame:IsShown() and w.list:IsVisible() and w.second:IsShown())
                ''')

    def test_the_time_and_the_gold_are_the_same_setting_everywhere(self):
        for make in (modern, old):
            with self.subTest(look=make.__name__):
                make('''
                ready() local s=simple('all')
                s.spans[2]:Click() assert(F.db.settings.farmTime==60,F.db.settings.farmTime)
                assert(s.gold:IsShown() and s.goldLabel:GetText()=='Count my gold')
                s=simple('gather') assert(not s.gold:IsShown() and s.spans[3]:IsShown())
                s=simple('vendors') assert(s.gold:IsShown() and not s.spans[1]:IsShown())
                s=simple('runs') assert(s.spans[1]:IsShown() and not s.gold:IsShown())
                s=simple('map') assert(s.gold:IsShown() and s.goldLabel:GetText()=='Only what I can gather' and s.under:IsShown())
                local all=#s.page.map.places s.spans[2]:Click() assert(V.kind=='ore' and #s.page.map.places<=all)
                s.gold:SetChecked(false) s.gold.scripts.OnClick(s.gold) assert(F.db.settings.farmCan==false)
                ''')

    def test_an_empty_list_offers_the_step_that_fills_it(self):
        modern('''
        local s=simple('all')
        assert(#s.page.rows==0,'without places nothing is known')
        assert(s.main().label=='Full scan' or s.page.step~='scan',s.main().label)
        s=simple('runs') assert(s.main().label=='Gather') s.press() assert(s.view=='gather')
        ''', data=False)


class ClassicPageTests(unittest.TestCase):
    def test_the_menu_has_the_six_pages(self):
        old('''
        local found
        for _,g in ipairs(UI.GROUPS) do if g.label=='Farm' then found=g end end
        assert(found and #found.pages==6)
        for _,p in ipairs(found.pages) do UI.show(p[1]) run(0.2) assert(UI.section=='farm' and UI.farmView==p[1]:sub(6)) end
        UI.show('farm:zones') assert(UI.menuId=='farm:all','a page opened from another one marks that one')
        ''')

    def test_every_page_and_the_columns_of_deals(self):
        old(f'''
        ready()
        for _,view in ipairs({{{EACH}}}) do assert(open(view).view==view,view) end
        open('all')
        local s=UI.farmSheet
        assert(s.facts:GetText():find('Elwynn Forest',1,true) and s.facts:GetText():find('Usual price',1,true),s.facts:GetText())
        ''')


NEW = """
local function says(row)
    local lines={}
    local enter=row:GetScript('OnEnter') if not enter then return '' end
    local text,line=GameTooltip.SetText,GameTooltip.AddLine
    GameTooltip.SetText=function(_,t) lines[#lines+1]=t end GameTooltip.AddLine=function(_,t) lines[#lines+1]=t end
    enter(row) GameTooltip.SetText,GameTooltip.AddLine=text,line
    return table.concat(lines,' ')
end
local function plates(row)
    local n=0
    for _,w in ipairs(widgets) do if w.kind=='FontString' and w.parent==row and w:IsShown() and w:GetText()=='NEW' then n=n+1 end end
    return n
end
local names={} for i,c in ipairs(UI.categories) do names[i]=c.group.label end
assert(names[1]=='Deals' and names[2]=='Farm' and names[3]=='Shopping list' and names[#names]=='Settings',table.concat(names,', '))
UI.refresh()
for i,c in ipairs(UI.categories) do
    assert(plates(c)==(i==2 and 1 or 0),names[i])
    assert((says(c):find('not been tested in the game',1,true)~=nil)==(i==2),names[i]..': '..says(c))
end
UI.setMode('simple') UI.refresh()
for id,tab in pairs(UI.simple.tabs) do
    assert(plates(tab)==(id=='farm' and 1 or 0),id)
    assert((says(tab):find('not been tested in the game',1,true)~=nil)==(id=='farm'),id)
end
"""


class NewPageTests(unittest.TestCase):
    """Farm stands under Deals, and its entry says that the page is new and little tested."""

    def test_in_the_modern_window_and_simple(self):
        modern(NEW)

    def test_in_the_classic_window_and_simple(self):
        old(NEW)


class AwayTests(unittest.TestCase):
    AWAY = "AuctionHouseFrame:Hide() fire('AUCTION_HOUSE_CLOSED') run(1)\n"

    def test_it_opens_away_from_the_auction_house(self):
        old(self.AWAY + f'''
        ready() UI.openFromButton()
        local w=UI.farmAway assert(w and w:IsVisible() and w.part.id=='farm')
        for _,view in ipairs({{{EACH}}}) do
            UI.common.farm.openAt(view) run(0.2)
            assert(w.part.sheet.page.view==view and w.part.sheet.frame:IsVisible(),view)
        end
        UI.openFromButton() assert(not w:IsShown(),'a second click closes it')
        ''')

    def test_its_analytics(self):
        old(self.AWAY + '''
        UI.openFarmAway() local w=UI.farmAway w.lower[2]:Click()
        local s=w.part.sheet assert(w.part.id=='analytics' and s.page.view=='results')
        assert(s.say:GetText():find('Earned'),s.say:GetText())
        s.spans[3]:Click() assert(F.FarmView.days.results==30)
        tab(s,'Loot'):Click() assert(s.page.view=='loot')
        ''')

    def test_a_run_from_it(self):
        old(self.AWAY + '''
        ready() UI.common.farm.openAt('gather')
        local s=UI.farmAway.part.sheet s.mainButton:Click()
        assert(P.run() and ForeverFlipRun:IsShown() and s.view=='run' and s.page.rows[1].run==P.run())
        UI.common.farm.openRunMap(P.run()) assert(s.view=='map' and V.at.with=='run' and s.map:IsShown(),s.view)
        UI.common.farmRun.finish() assert(s.view=='run' and UI.farmAway:IsShown(),s.view)
        ''')


if __name__ == '__main__':
    unittest.main()
