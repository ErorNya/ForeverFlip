"""A redraw with nothing new reuses what the last one made: the chip layout, the insight panel and the
key sets of the review lists. The pages redraw on every click and item reply, and each of these made
garbage or moved frames again for the same result."""
import unittest

from test_addon import run


ROWS = """
local F, UI = ForeverFlip, ForeverFlip.UI
local D = F.Deals
F.db.settings.autoVerify, F.db.settings.autoScan = false, false
for id = 1, 30 do
    addItem(id, 'Ore '..id, 500, 'commodity')
    D.list[id] = {key='c:'..id, id=id, kind='commodity', link=link(id), mode='vendor',
        qty=1, cost=id, profit=500-id, maxUnit=id, exit=500, verified=now}
end
UI.show('deals:all')
UI.refresh()
"""


class RedrawReuseTests(unittest.TestCase):
    def test_chips_are_laid_out_again_only_when_something_shown_changes(self):
        run(ROWS + """
        local placed = 0
        for _, chip in ipairs(UI.chips) do
            local set = chip.row.SetPoint
            chip.row.SetPoint = function(...) placed = placed + 1; return set(...) end
        end
        UI.refresh()
        UI.layoutChips(UI.chips)
        assert(placed == 0, 'same chips, counts and width: ' .. placed .. ' points set')
        local before = UI.menuKids['deals:all'].count
        D.list[30] = nil
        F.Engine.changed()
        UI.refresh()
        assert(UI.menuKids['deals:all'].count == before - 1)
        assert(placed == 0, 'a new count inside its place moves nothing: ' .. placed)
        UI.theme.chipCount(UI.menuKids['deals:all'], 1000)
        UI.layoutChips(UI.chips)
        assert(placed > 0, 'a longer number is laid out')
        placed = 0
        UI.layoutChips(UI.chips, true)
        assert(placed > 0, 'a change of fonts or scale forces it')
        placed = 0
        local width = UI.chipBar.GetWidth
        UI.chipBar.GetWidth = function() return 700 end
        UI.layoutChips(UI.chips)
        UI.chipBar.GetWidth = width
        assert(placed > 0, 'a new width is laid out')
        """)

    def test_the_insight_panel_is_drawn_again_only_for_new_figures(self):
        run(ROWS + """
        local drawn = 0
        local fill = UI.fillInsight
        UI.fillInsight = function(...) drawn = drawn + 1; return fill(...) end
        UI.refresh(); UI.refresh()
        assert(drawn == 0, 'the same deal in the same second: ' .. drawn)
        now = now + 1
        UI.refresh()
        assert(drawn == 1, 'a new second redraws the ages')
        F.Engine.changed()
        UI.refresh()
        assert(drawn == 2, 'new data redraws it')
        UI.selected = 'c:5'
        UI.refresh()
        assert(drawn == 3 and UI.dealInsight.itemTip.key == 'c:5', 'another deal')
        F.Locale.current = F.Locale.current == 'ukUA' and 'enUS' or 'ukUA'
        UI.refresh()
        assert(drawn == 4, 'another language')
        """)

    def test_review_counts_stay_right_when_their_key_sets_are_reused(self):
        run(ROWS + """
        local first = D.appendReviews('vendor')
        local again = D.appendReviews('vendor')
        assert(first == again)
        local out = {}
        local n = D.appendReviews('all', out)
        assert(n == #out and n == D.appendReviews('all', {}), 'All counts the same twice')
        """)


if __name__ == '__main__':
    unittest.main()
