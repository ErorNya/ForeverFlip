"""Any row of Advisor's tabs can be removed by right-click, after a confirmation, in both windows;
Settings > Data brings the removed rows back. Asked by a player whose tabs filled with rows they
had no use for."""
import unittest

from test_addon import SETUP, run
from test_classic_ui import classic

# Linen Cloth in the bags of this character and of an alt: one Warehouse row.
WAREHOUSE = r'''
local F, A, UI = ForeverFlip, ForeverFlip.Advisor, ForeverFlip.UI
putBag(0, 1, 10, 20)
A.snapshot(false)
local alt = F.Data.char(F.db, F.Engine.realm() .. '-Alt')
alt.stock = { bags = { [10] = 5 } }
A.cache.warehouse = nil
local function shownRows(t)
    local n = 0
    for _, r in ipairs(t.rows) do if r:IsShown() then n = n + 1 end end
    return n
end
'''

REMOVE = r'''
UI.show('advisor:chars'); UI.refresh()
local t = UI.advisorTables.chars
assert(shownRows(t) == 1, 'the cloth row is there')
local row = t.rows[1]
row.scripts.OnEnter(row)
local hint = false
for _, line in ipairs(tooltipLines) do
    if tostring(line):find('Right-click to remove this row', 1, true) then hint = true end
end
assert(hint, 'the tooltip says how')
row.scripts.OnClick(row, 'RightButton')
assert(shownRows(t) == 1, 'nothing goes before the answer')
answerQuestion('FOREVERFLIP_ADVISOR_DELETE'); UI.refresh()
assert(shownRows(t) == 0, 'the row is gone')
assert(#A.warehouse() == 1 and A.hiddenRows() == 1, 'only hidden: the stock record stays')
'''


class AdvisorRowTests(unittest.TestCase):
    def test_a_warehouse_row_is_removed_and_brought_back(self):
        run(SETUP + r'''
        local function answerQuestion(which)
            local ask = ForeverFlip.UI.confirmFrame
            assert(ask:IsShown() and ask.which == which, 'it asks first')
            ask.answer(true)
        end
        ''' + WAREHOUSE + REMOVE + r'''
        UI.show('settings:data'); UI.refresh()
        assert(UI.advisorRestore:IsEnabled())
        UI.advisorRestore.scripts.OnClick(UI.advisorRestore, 'LeftButton')
        UI.show('advisor:chars'); UI.refresh()
        assert(shownRows(t) == 1 and A.hiddenRows() == 0, 'brought back')''')

    def test_rows_are_told_apart_per_tab(self):
        run(SETUP + r'''
        local A = ForeverFlip.Advisor
        local houses = {
            { key = 'c:10', from = 'R-Alliance', to = 'R-Neutral' },
            { key = 'c:10', from = 'R-Neutral', to = 'R-Alliance' },
        }
        assert(A.hideRow('houses', houses[1]))
        local left = A.visible('houses', houses)
        assert(#left == 1 and left[1] == houses[2], 'the other direction stays')
        assert(A.hideRow('rivals', { name = 'Undercutter', keys = {} }))
        assert(#A.visible('rivals', { { name = 'Undercutter' }, { name = 'Fair' } }) == 1)
        assert(#A.visible('gather', { { key = 'c:10' } }) == 1, 'another tab keeps its rows')
        assert(not A.hideRow('plan', { key = 'c:10' }), 'plans have their own removal')''')

    def test_the_classic_window_removes_and_brings_back_too(self):
        lua = classic()
        lua.execute(r'''
        StaticPopupDialogs = {}
        local asked
        StaticPopup_Show = function(name) asked = name end
        local function answerQuestion(which)
            assert(asked == which, 'it asks first')
            StaticPopupDialogs[asked].OnAccept()
        end
        ''' + WAREHOUSE + REMOVE + r'''
        UI.show('settings:data'); UI.refresh()
        UI.advisorRestore.scripts.OnClick(UI.advisorRestore, 'LeftButton')
        UI.show('advisor:chars'); UI.refresh()
        assert(shownRows(t) == 1 and A.hiddenRows() == 0, 'brought back')''')


if __name__ == '__main__':
    unittest.main()
