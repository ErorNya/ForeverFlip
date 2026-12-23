"""Stock the player no longer has, removed by right-click on Analytics, By item or in Stock review, no
longer counts there. A player removed it in Stock review and still saw it in red on By item."""
import unittest

from test_addon import SETUP, run
from test_classic_ui import classic, clean

# Cloth that never sold and a bag that sold in part, both bought through the addon five days ago.
STOCK = r'''
local F = ForeverFlip
local D, A, T, UI = F.Data, F.Advisor, F.Trade, F.UI
local c = F.Engine.char()
D.addPosition(c, 'c:10', 'Linen Cloth', 5, 500, 'flip', 150, now - 5 * 86400)
D.addPosition(c, 'i:30', 'Linen Bag', 20, 20000, 'flip', 2000, now - 5 * 86400)
D.sale(c, 'i:30', 'Linen Bag', 15, 30000, now - 4 * 86400)
local function stat(key, scope)
    for _, s in ipairs(F.Analytics.itemStats(scope)) do if s.key == key then return s end end
end
local function row(key)
    for _, r in ipairs(UI.statsTable.rows) do if r:IsShown() and r.key == key then return r end end
end
local function hinted(r)
    tooltipLines = {}
    r.scripts.OnEnter(r)
    for _, line in ipairs(tooltipLines) do
        if tostring(line):find('no longer have this item', 1, true) then return true end
    end
    return false
end
'''

REMOVE = r'''
UI.show('stats'); UI.refresh()
assert(row('c:10') and row('i:30') and T.staleCount() == 2 and T.summary(7).held == 5500)
assert(hinted(row('c:10')), 'the tooltip says how')
row('c:10').scripts.OnClick(row('c:10'), 'RightButton')
assert(row('c:10'), 'nothing goes before the answer')
answerQuestion(); UI.refresh()
assert(not row('c:10') and row('i:30'), 'a row that never sold leaves the list')
row('i:30').scripts.OnClick(row('i:30'), 'RightButton')
answerQuestion(); UI.refresh()
local bag = stat('i:30')
assert(row('i:30') and bag.stock == 0 and not bag.stale, 'a row with sales stays without its stock')
assert(bag.sold == 15 and bag.profit == 15000, 'its sales stay')
assert(not hinted(row('i:30')), 'nothing left to remove')
assert(T.staleCount() == 0 and T.summary(7).held == 0 and #A.positions() == 0)
assert(F.Analytics.itemCount() == #F.Analytics.itemStats())
'''

BRING_BACK = r'''
UI.show('settings:data'); UI.refresh()
assert(A.hiddenRows() == 2 and UI.advisorRestore:IsEnabled())
UI.advisorRestore.scripts.OnClick(UI.advisorRestore, 'LeftButton')
UI.show('stats'); UI.refresh()
assert(row('c:10') and stat('i:30').stock == 5 and T.summary(7).held == 5500, 'brought back')
'''


class RemovedStockTests(unittest.TestCase):
    def test_by_item_removes_stock_and_settings_bring_it_back(self):
        run(SETUP + r'''
        local function answerQuestion()
            local ask = ForeverFlip.UI.confirmFrame
            assert(ask:IsShown() and ask.which == 'FOREVERFLIP_ADVISOR_DELETE', 'it asks first')
            ask.answer(true)
        end
        ''' + STOCK + REMOVE + BRING_BACK)

    def test_the_classic_window_does_the_same(self):
        lua = classic()
        lua.execute(r'''
        StaticPopupDialogs = {}
        local asked
        StaticPopup_Show = function(name) asked = name end
        local function answerQuestion()
            assert(asked == 'FOREVERFLIP_ADVISOR_DELETE', 'it asks first')
            StaticPopupDialogs[asked].OnAccept(); asked = nil
        end
        ''' + STOCK + REMOVE + BRING_BACK)
        clean(lua)

    def test_stock_removed_in_stock_review_leaves_analytics(self):
        run(SETUP + STOCK + r'''
        assert(F.Analytics.results(7).held == 5500 and F.Analytics.results(7).stale == 500)
        assert(A.hideStock('c:10') and not A.hideStock('c:10'), 'removed once')
        assert(not stat('c:10') and stat('i:30').stock == 5)
        assert(T.staleCount() == 1 and T.summary(7).held == 5000)
        assert(F.Analytics.results(7).held == 5000 and F.Analytics.results(7).stale == 0)
        local held = 0
        for _, s in ipairs(F.Analytics.strategies(7)) do held = held + s.held end
        assert(held == 5000, 'the strategies leave it out too')''')

    def test_a_new_purchase_counts_only_its_own_units(self):
        run(SETUP + STOCK + r'''
        A.hideStock('c:10')
        D.addPosition(c, 'c:10', 'Linen Cloth', 2, 200, 'flip', 150, now)
        local cloth = stat('c:10')
        assert(cloth.stock == 2 and cloth.stockCost == 200 and cloth.bought == 7)
        assert(not cloth.stale, 'the wait for a sale starts with the new purchase')
        assert(A.hiddenRows() == 1, 'the removed units can still be brought back')
        D.sale(c, 'c:10', 'Linen Cloth', 2, 400, now)
        cloth = stat('c:10')
        assert(cloth.stock == 0 and cloth.sold == 2 and cloth.profit == 200, 'its sale is booked at its cost')
        D.addPosition(c, 'c:10', 'Linen Cloth', 3, 300, 'flip', 150, now)
        assert(stat('c:10').stock == 3)''')

    def test_a_late_sale_of_removed_units_keeps_its_cost(self):
        # The mail of a sale can arrive after the player removed the stock.
        run(SETUP + STOCK + r'''
        A.hideStock('c:10')
        assert(D.sale(c, 'c:10', 'Linen Cloth', 3, 900, now) == 300)
        local cloth = stat('c:10')
        assert(cloth.sold == 3 and cloth.profit == 600 and cloth.stock == 0)
        D.addPosition(c, 'c:10', 'Linen Cloth', 4, 400, 'flip', 150, now)
        assert(stat('c:10').stock == 4, 'the sold units are not taken off the new ones')''')

    def test_all_characters_removes_what_the_row_shows(self):
        run(SETUP + STOCK + r'''
        local alt = D.char(F.db, F.Engine.realm() .. '-Alt')
        D.addPosition(alt, 'c:10', 'Linen Cloth', 7, 700, 'flip', 150, now - 5 * 86400)
        assert(stat('c:10', true).stock == 12)
        A.hideStock('c:10')
        assert(stat('c:10', true).stock == 7, 'the other character keeps its own')
        assert(F.Analytics.itemCount(true) == #F.Analytics.itemStats(true))
        assert(A.hideStock('c:10', true) and not stat('c:10', true))
        assert(F.Analytics.itemCount(true) == #F.Analytics.itemStats(true))''')


if __name__ == '__main__':
    unittest.main()
