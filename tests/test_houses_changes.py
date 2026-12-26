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
A.requestHouses('manual') finish()
local first = A.houses('page')
compared = {}
"""


class HousesChangeTests(unittest.TestCase):
    def test_a_new_item_is_compared_alone(self):
        run(CHANGES + """
        add(a, 'c:12', lot(100, 800))
        assert(A.houses('page') == first and not A.housesJob, 'one house alone has it')
        add(b, 'c:12', lot(100, 800))
        now = now + 10
        assert(A.houses('page') == first and not A.housesJob, 'the rows stay until an explicit refresh')
        A.requestHouses('quick scan', { ['c:12'] = true })
        finish()
        assert(compared['c:12'] and not compared['c:10'] and not compared['c:11'])
        assert(A.houses('page') ~= first and #A.houses('page') == #first + 2)
        same()
        """)

    def test_the_chip_never_requests_a_comparison(self):
        run(CHANGES + """
        add(a, 'c:12', lot(100, 800)) add(b, 'c:12', lot(100, 800))
        now = now + 60 - 1
        assert(A.houses('count') == first and not A.housesJob)
        now = now + 1
        assert(A.houses('count') == first and not A.housesJob)
        A.requestHouses('manual')
        finish() same()
        compared, now = {}, now + 60
        assert(A.houses('count') and not A.housesJob, 'nothing changed since')
        """)

    def test_a_forgotten_item_and_a_shared_price_change_their_rows(self):
        run(CHANGES + """
        a.history['c:10'] = nil S.historyChanged(a.history, 'c:10')
        b.history['c:11'].shared = { at = now, m = 5000, min = 100, n = 5 }
        S.noteChange(b.history, 'c:11')
        now = now + 10
        A.requestHouses('quick scan', { ['c:10'] = true, ['c:11'] = true }) finish()
        for _, row in ipairs(A.houses('page')) do assert(row.key ~= 'c:10') end
        same()
        """)

    def test_changes_during_a_comparison_wait_for_the_next(self):
        run(CHANGES + """
        add(a, 'c:12', lot(100, 800)) add(b, 'c:12', lot(100, 800))
        now = now + 10
        A.requestHouses('quick scan', { ['c:12'] = true })
        add(a, 'c:13', lot(100, 700)) add(b, 'c:13', lot(100, 700))
        finish()
        now = now + 10
        A.requestHouses('quick scan', { ['c:13'] = true }) finish() same()
        """)

    def test_aging_the_rows_waits_for_an_explicit_comparison(self):
        run(CHANGES + """
        for _ = 1, A.HOUSES_SECONDS / 10 - 1 do
            add(a, 'c:' .. (2000 + _), lot(100, 800))
            now = now + 10
            A.houses('page') finish()
        end
        assert(not compared['c:10'])
        now = now + 10
        assert(not A.housesJob, 'age alone does not start a comparison')
        A.requestHouses('manual') finish()
        assert(compared['c:10'], 'the explicit refresh compares old prices')
        """)

    def test_a_log_that_started_over_means_every_item(self):
        run(CHANGES + """
        S.CHANGES = 5
        for i = 1, 12 do add(a, 'c:' .. (2000 + i), lot(100, 800)) end
        now = now + 10
        A.requestHouses('manual') finish()
        assert(compared['c:10'] and compared['c:11'])
        same()
        """)

    def test_new_prices_of_a_house_still_mean_every_item(self):
        run(CHANGES + """
        b.siteAt = now + 1
        assert(A.houses('page') == first and not A.housesJob)
        A.requestHouses('manual')
        finish() same()
        """)


if __name__ == '__main__':
    unittest.main()
