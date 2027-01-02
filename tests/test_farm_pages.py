"""The Farm pages: what each shows, and that the window draws it (Modules/FarmView.lua, UI/UIFarm.lua)."""

import unittest

from farm_world import world
from test_farm_plan import PLAN

VIEWS = ('all', 'gather', 'vendors', 'map', 'run', 'runs', 'loot', 'zones', 'server')
PAGES = '''
V=F.FarmView
function openPages()
    AuctionHouseFrame=AuctionHouseFrame or CreateFrame('Frame','AuctionHouseFrame')
    fire('AUCTION_HOUSE_SHOW') run(1) UI.refresh()
end
function open(view) UI.show('farm:'..view) run(0.3) UI.refresh() return UI.farmState.page end
function shownText(needle)
    for _,w in ipairs(widgets) do
        if w.kind=='FontString' and w:IsVisible() and tostring(rawget(w,'text') or ''):find(needle,1,true) then return w end
    end
end
'''


def pages(code='', **more):
    lua = world(PLAN + PAGES + code, **more)
    errors = lua.eval('errors()')
    assert not errors, errors
    return lua


class ModernTests(unittest.TestCase):
    def test_every_page_opens_without_places_and_without_prices(self):
        pages(f'''
        openPages()
        for _,view in ipairs({{{', '.join(repr(v) for v in VIEWS)}}}) do
            local page=open(view)
            assert(page and page.view==view, view)
            assert(page.say and page.say~='', view..' says nothing')
        end
        ''', data=False)

    def test_every_page_opens_with_a_plan(self):
        pages(f'''
        openPages() ready()
        for _,view in ipairs({{{', '.join(repr(v) for v in VIEWS)}}}) do
            local page=open(view)
            assert(page and page.view==view, view)
            assert(page.say and page.say~='', view..' says nothing')
        end
        ''')


if __name__ == '__main__':
    unittest.main()
