"""The scan evaluates every item it reads: what that makes for each item stays small. The site
demand and Sale chance readers are shared functions that take the context back, not two closures per item,
and the own-outcome figures need no table."""
import unittest

from test_addon import SETUP, run


class ScanGarbageTests(unittest.TestCase):
    def test_every_evaluation_shares_its_site_readers(self):
        run(SETUP + """
        local F = ForeverFlip
        local seen = {}
        local evaluate = F.Market.evaluate
        F.Market.evaluate = function(rows, ctx, ...)
            seen[#seen + 1] = ctx
            return evaluate(rows, ctx, ...)
        end
        fullScan()
        assert(#seen >= 2, 'the scan evaluated ' .. #seen)
        assert(seen[1].siteDemand == seen[2].siteDemand and seen[1].siteChance == seen[2].siteChance,
            'one reader for every item')
        assert(seen[1].site ~= seen[2].site, 'each context names its own item')
        local demand = seen[1].siteDemand(100, seen[1])
        assert(demand == nil or type(demand) == 'table')
        """)

    def test_expected_hours_read_the_players_own_posts(self):
        run(SETUP + """
        local F, T = ForeverFlip, ForeverFlip.Trade
        local key = 'c:10'
        local journal = F.Data.char(F.db, F.Engine.owner()).journal
        for i = 1, 4 do
            journal[#journal + 1] = { key = key, kind = 'post', qty = 10, hours = 12, at = now }
            journal[#journal + 1] = { key = key, kind = (i <= 2) and 'sell' or 'expired', qty = 10, at = now }
        end
        -- 20 of 40 units sold within their 12-hour posts of 10.
        local hours, source = T.expectedHours(key, 10, 100)
        assert(source == 'own posts' and math.abs(hours + 12 / math.log(0.5)) < 0.01, tostring(hours))
        assert(T.expectedHours(key, 20, 100) == hours * 2, 'two posts wait twice as long')
        assert(select(2, T.expectedHours('c:99', 10, 100)) ~= 'own posts')
        """)

    def test_commodity_deposit_reader_is_shared_and_durations_agree(self):
        run(SETUP + """
        local F, T = ForeverFlip, ForeverFlip.Trade
        local a = F.AH.depositFn(2001, 'commodity', 2)
        local b = F.AH.depositFn(2001, 'commodity', 2)
        assert(a == b, 'the same item and duration share one reader')
        local c1 = select(1, T.durationCosts('c:2001', 5, 300))
        local c2 = select(1, T.durationCosts('c:2001', 5, 300))
        assert(c1 == nil or c1 ~= c2, 'each caller of durationCosts owns its table')
        local d = T.durationFor('c:2001', 5, 300)
        assert(d == 1 or d == 2 or d == 3)
        """)


if __name__ == '__main__':
    unittest.main()
