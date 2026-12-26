"""Between houses compares only the items that changed since its last comparison (Advisor.houses,
Share.changesSince); its rows must be those of a whole comparison."""

import unittest

from test_addon import run
from test_deals_repaint_cost import HOUSES


CHANGES = HOUSES + """
debugprofilestop = nil
a.history['c:11'] = lot(100, 900) b.history['c:11'] = lot(100, 900)
local S, compared = F.Share, {}
local estimate = A.estimate
A.estimate = function(key, ...) compared[key] = (compared[key] or 0) + 1 return estimate(key, ...) end
local function finish()
    local steps = 0
    while A.housesJob do A.housesStep() steps = steps + 1 assert(steps < 1000) end
end
local function add(house, key, h) house.history[key] = h S.historyChanged(house.history, key) end
local function same()
    local got, want = A.houses('count'), A.compareHouses()
    assert(#got == #want and #got > 0, #got .. ' rows, not ' .. #want)
    for i, row in ipairs(want) do
        for k, v in pairs(row) do assert(got[i][k] == v, row.key .. ' ' .. k) end
    end
end
A.houses('page') finish()
local first = A.houses('page')
compared = {}
"""


class HousesChangeTests(unittest.TestCase):
    def test_a_new_item_is_compared_alone(self):
        run(CHANGES + """
        add(a, 'c:12', lot(100, 800))
        assert(A.houses('page') == first and not A.housesJob, 'its house alone has it, and a moment is waited')
        add(b, 'c:12', lot(100, 800))
        now = now + A.HOUSES_CATCH_UP
        assert(A.houses('page') == first and A.housesJob, 'the rows stay while it is compared')
        finish()
        assert(compared['c:12'] and not compared['c:10'] and not compared['c:11'])
        assert(A.houses('page') ~= first and #A.houses('page') == #first + 2)
        same()
        """)

    def test_the_chip_waits_longer(self):
        run(CHANGES + """
        add(a, 'c:12', lot(100, 800)) add(b, 'c:12', lot(100, 800))
        now = now + A.HOUSES_COUNT_WAIT - 1
        assert(A.houses('count') == first and not A.housesJob)
        now = now + 1
        assert(A.houses('count') == first and A.housesJob)
        finish() same()
        compared, now = {}, now + A.HOUSES_COUNT_WAIT
        assert(A.houses('count') and not A.housesJob, 'nothing changed since')
        """)

    def test_a_forgotten_item_and_a_shared_price_change_their_rows(self):
        run(CHANGES + """
        a.history['c:10'] = nil S.historyChanged(a.history, 'c:10')
        b.history['c:11'].shared = { at = now, m = 5000, min = 100, n = 5 }
        S.noteChange(b.history, 'c:11')
        now = now + A.HOUSES_CATCH_UP
        A.houses('page') finish()
        for _, row in ipairs(A.houses('page')) do assert(row.key ~= 'c:10') end
        same()
        """)

    def test_changes_during_a_comparison_wait_for_the_next(self):
        run(CHANGES + """
        add(a, 'c:12', lot(100, 800)) add(b, 'c:12', lot(100, 800))
        now = now + A.HOUSES_CATCH_UP
        A.houses('page')
        add(a, 'c:13', lot(100, 700)) add(b, 'c:13', lot(100, 700))
        finish()
        now = now + A.HOUSES_CATCH_UP
        A.houses('page') finish() same()
        """)

    def test_the_age_of_the_rows_still_asks_for_a_whole_comparison(self):
        run(CHANGES + """
        for _ = 1, A.HOUSES_SECONDS / A.HOUSES_CATCH_UP - 1 do
            add(a, 'c:' .. (2000 + _), lot(100, 800))
            now = now + A.HOUSES_CATCH_UP
            A.houses('page') finish()
        end
        assert(not compared['c:10'])
        now = now + A.HOUSES_CATCH_UP
        A.houses('page') finish()
        assert(compared['c:10'], 'the prices are ten minutes old')
        """)

    def test_a_log_that_started_over_means_every_item(self):
        run(CHANGES + """
        S.CHANGES = 5
        for i = 1, 12 do add(a, 'c:' .. (2000 + i), lot(100, 800)) end
        now = now + A.HOUSES_CATCH_UP
        A.houses('page') finish()
        assert(compared['c:10'] and compared['c:11'])
        same()
        """)

    def test_new_prices_of_a_house_still_mean_every_item(self):
        run(CHANGES + """
        b.siteAt = now + 1
        assert(A.houses('page') == first and A.housesJob and not A.housesJob.changed)
        finish() same()
        """)


if __name__ == '__main__':
    unittest.main()
