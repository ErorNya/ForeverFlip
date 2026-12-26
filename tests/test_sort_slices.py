"""The first sort by Sale chance or Est./day of a long page is worked out over several frames
(UIDeals.lua: sortFigures, UI.sortStep). Until then the rows keep the order they have."""

import unittest

from test_addon import runtime
from test_classic_ui import classic, clean
from test_ui_lazy import OPEN


# Every Sale chance costs a millisecond of the addon's clock; the deals' profit rises with their number and
# their Sale chance falls in steps of its own.
DEALS = r"""
local D, spent, reads = F.Deals, 0, 0
debugprofilestop = function() return spent end
local shift = 0
function UI.dealSaleChance(d, at)
    reads, spent = reads + 1, spent + 1
    return ((d.id * 37 + shift) % 251) / 251, false
end
local function fill(count)
    for i = 1, count do
        D.list[i] = {key='c:' .. i, id=i, mode='flip', strategy='median', qty=1,
            exit=23000, cost=2600, profit=1000 + i, risk=200, roi=7.1, kind='commodity'}
    end
    E.changed()
end
local function sorted(by, up)
    for i = 2, #UI.dealSorted do
        local a, b = by(UI.dealSorted[i - 1]), by(UI.dealSorted[i])
        if up and a > b or not up and a < b then return false end
    end
    return true
end
local function profit(d) return d.profit end
local function saleChance(d) return (d.id * 37 % 251) / 251 end
local function sortBy(field, descending)
    UI.dealSort, UI.dealDescending, UI.dealPage, reads = field, descending, 1, 0
    UI.refresh()
end
"""


class SortSliceTests(unittest.TestCase):
    def modern(self, code):
        lua = runtime(False)
        lua.execute(OPEN + DEALS + "fire('AUCTION_HOUSE_SHOW')\n" + code
                    + "\nassert(not F.db.errors or #F.db.errors == 0, F.db.errors and F.db.errors[1] "
                      "and F.db.errors[1].message)")

    def test_the_rows_stay_until_every_figure_is_known(self):
        self.modern(r"""
            fill(252)
            UI.show('deals:all')
            UI.forecastJob = nil
            assert(#UI.dealSorted == 252 and sorted(profit))
            sortBy(7, true)
            assert(reads < 40 and UI.sortJob and sorted(profit), 'one slice: ' .. reads)
            local frames, worst = 0, 0
            while UI.sortJob do
                local before = reads
                UI.sortStep()
                frames, worst = frames + 1, math.max(worst, reads - before)
                assert(frames < 200)
            end
            assert(frames > 5 and worst < 40, frames .. ' ' .. worst)
            assert(sorted(saleChance) and #UI.dealSorted == 252)
            reads = 0
            sortBy(7, false)
            assert(not UI.sortJob and sorted(saleChance, true) and reads < 40, 'kept for the next redraw: ' .. reads)
        """)

    def test_old_figures_are_renewed_without_losing_the_order(self):
        self.modern(r"""
            fill(252)
            UI.show('deals:all')
            sortBy(7, true)
            while UI.sortJob do UI.sortStep() end
            now, shift = now + 11, 5
            sortBy(7, true)
            assert(UI.sortJob and not UI.sortJob.waits and sorted(saleChance), 'the figures of before order them')
            while UI.sortJob do UI.sortStep() end
            E.changed() UI.refresh()
            assert(sorted(function(d) return ((d.id * 37 + shift) % 251) / 251 end))
        """)

    def test_a_deal_with_new_figures_is_worked_out_again(self):
        self.modern(r"""
            fill(100)
            UI.show('deals:all')
            sortBy(7, true)
            while UI.sortJob do UI.sortStep() end
            local real = UI.dealSaleChance
            UI.dealSaleChance = function(d, at) if d.id == 50 then return 2, false end return real(d, at) end
            D.list[50].profit = 5
            E.changed() UI.refresh()
            assert(UI.dealSorted[1].id == 50 and not UI.sortJob)
        """)

    def test_another_page_or_column_ends_the_job(self):
        self.modern(r"""
            fill(252)
            UI.show('deals:all')
            sortBy(7, true)
            assert(UI.sortJob)
            sortBy(5, true)
            assert(not UI.sortJob and sorted(profit))
            sortBy(7, true)
            UI.show('shop')
            if UI.sortJob then UI.sortStep() end
            assert(not UI.sortJob)
            sortBy(7, true)
            fire('AUCTION_HOUSE_CLOSED')
            assert(not UI.sortJob)
        """)

    def test_short_pages_are_sorted_at_once(self):
        self.modern(r"""
            fill(60)
            UI.show('deals:all')
            sortBy(7, true)
            assert(not UI.sortJob and sorted(saleChance))
        """)

    def test_classic_sorts_the_same_way(self):
        lua = classic()
        lua.execute("E = F.Engine\n" + DEALS + r"""
            fill(252)
            UI.show('deals:all')
            sortBy(7, true)
            assert(UI.sortJob)
            for _ = 1, 200 do now = now + 0.02 E.update(0.02) end
            assert(not UI.sortJob and sorted(saleChance))
        """)
        clean(lua)


if __name__ == '__main__':
    unittest.main()
