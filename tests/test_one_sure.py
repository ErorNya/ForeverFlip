"""One Sure (Market.confidence): rivals' undercuts take nothing off it, the tooltip asks it for the
units to sell as every page does, and a route that is unlikely to sell is never the recommendation."""

import unittest

from test_addon import SETUP, clean, run, TOOLTIP


# A busy ore: 110 units sold at 6s in 4 hours, but rivals undercut eight times an hour.
BUSY = """local M = ForeverFlip.Market
local h = { sales = { pairs = 5, hours = 4, at = 0, sure = 80, lots = 30, cuts = 62, sweeps = 0,
    b = { [2] = 110, [3] = 600 } }, lots = '' }
"""


class SureTests(unittest.TestCase):
    def test_undercuts_and_shelves_cleared_in_one_go_take_nothing_off(self):
        # The sales were counted while rivals undercut, and their cheaper lots are the queue.
        run(SETUP + BUSY + """local sure, parts = M.confidence(h, 600, 1, 0, 1)
        assert(sure > 0.9, sure)
        assert(parts.rival == 62 / 8 and parts.war, 'told beside it')
        h.sales.cuts, h.sales.sweeps = 1e6, 5
        assert(M.confidence(h, 600, 1, 0, 1) == sure)""")

    def test_the_formula_is_the_documented_one(self):
        # 24 units in 6 purchases, a quarter of them in whole lots; 4 cheaper units, 8 h watched.
        run(SETUP + """local M = ForeverFlip.Market
        local h = { sales = { pairs = 9, hours = 8, at = 0, sure = 18, lots = 6, b = {}, bl = {}, log = {} } }
        M.bucketAdd(h.sales.b, 100, 24); M.bucketAdd(h.sales.bl, 100, 6)
        for i = 1, 6 do h.sales.log[i] = '0:100:4:' .. (i == 1 and 'l' or 'p') end
        h.lots, h.lotsAt = '90:4:1', 0
        local sure, parts = M.confidence(h, 100, 1, 0, 1)
        assert(parts.perBuy == 4 and parts.need == 2 and parts.ahead == 4, parts.need)
        assert(math.abs(parts.buys - 21 / 4) < 1e-9 and parts.start == 0.5, parts.buys)
        local q = 12 / (12 + 48)
        local none = q ^ 5.75
        assert(math.abs(sure - (1 - none - 5.75 * (1 - q) * none)) < 1e-9, sure)
        -- Half after 30 days: the age is shown beside it.
        assert(math.abs(M.confidence(h, 100, 1, 30 * 86400, 1) / sure - 0.5) < 0.02)""")

    def test_the_line_beside_a_deal_says_what_holds_it_down(self):
        run(SETUP + BUSY + """
        local F = ForeverFlip
        local D, UI = F.Deals, F.UI
        F.Data.market(F.db, F.Engine.scope()).history['c:10'] = h
        local d = { mode = 'flip', key = 'c:10', id = 10, kind = 'commodity', qty = 1, exit = 5000, cost = 100, profit = 1 }
        h.sales.hours, h.sales.at = 2, now
        assert(UI.sureSentence(d, now):find('at most 50% until a purchase is seen at this price', 1, true),
            UI.sureSentence(d, now))
        d.exit = 600
        local fresh = UI.sureSentence(d, now)
        assert(not fresh:find('until a purchase', 1, true) and not fresh:find('sales data', 1, true), fresh)
        D.sureCache = {}
        assert(UI.sureSentence(d, now + 9 * 3600):find('sales data 9 h old', 1, true), 'its age from six hours on')""")

    def test_nobody_seen_paying_the_price_is_at_most_a_coin_toss(self):
        run(SETUP + BUSY + """for _, hours in ipairs({ 0.25, 2, 8, 48 }) do
            h.sales.hours = hours
            local sure = M.confidence(h, 5000, 1, 0, 1)
            assert(sure <= M.UNSEEN_SURE_MAX, hours .. ': ' .. sure)
        end
        assert(M.confidence(h, 5000, 1, 0, 1) < 0.35, 'two days without a sale say more')
        assert(M.confidence(h, 5000, 1, 0, 0.25) < M.confidence(h, 5000, 1, 0, 1), 'own stock did not sell')""")

    def test_a_higher_price_is_never_surer_and_the_quantity_changes_nothing(self):
        run(SETUP + BUSY + """h.sales.b, h.sales.log = {}, {}
        for price = 200, 900, 100 do
            M.bucketAdd(h.sales.b, price, 6)
            h.sales.log[#h.sales.log + 1] = '0:' .. price .. ':6:p'
        end
        h.lots, h.lotsAt = '300:4:1,650:9:2', 0
        local before = 2
        for price = 100, 1500, 50 do
            local s = M.confidence(h, price, 1, 0, 1)
            assert(s <= before + 1e-9, price .. ': ' .. s .. ' > ' .. before)
            before = s
        end
        local F = ForeverFlip
        local history = F.Data.market(F.db, F.Engine.scope()).history
        history['c:10'] = h
        -- One Sure for an item and a price, whatever the quantity.
        assert(F.Deals.sureAt('c:10', 600, 0) == (M.confidence(h, 600, 1, 0, 1)))""")


    def test_old_posts_are_still_judged_on_their_whole_quantity(self):
        run(SETUP + """local A = ForeverFlip.Analytics
        local c = ForeverFlip.Data.char(ForeverFlip.db, ForeverFlip.Engine.owner())
        for i = 1, A.CALIBRATION_MIN do
            c.journal[#c.journal + 1] = { kind = 'post', key = 'c:' .. i, qty = 5, sure = 0.5, at = now - 900000,
                sureOne = i % 2 == 0 }
            c.journal[#c.journal + 1] = { kind = 'sell', key = 'c:' .. i, qty = 1, at = now - 899000 }
        end
        local seen = {}
        ForeverFlip.Market.calibration = function(records)
            for _, r in ipairs(records) do seen[#seen + 1] = r.ok and 1 or 0 end
            return { n = #records, bins = {} }
        end
        pcall(A.calibration, now)
        local hits = 0
        for _, v in ipairs(seen) do hits = hits + v end
        assert(#seen == A.CALIBRATION_MIN and hits == A.CALIBRATION_MIN / 2, hits)""")


class RouteTests(unittest.TestCase):
    def test_an_unlikely_auction_loses_to_the_vendor(self):
        out = run(SETUP + '''local c = ForeverFlip.Market.chainRoutes({ auction = 18000, sure = 0.01, post = 19900, vendor = 5542 })
        return c.best''')
        self.assertEqual(out, 'vendor')

    def test_the_auction_is_ranked_by_what_it_brings_on_average(self):
        # At 50% it brings 950 beside a vendor's 900, under a tenth more: not worth the wait. Unsold units
        # are worth half of the sale (750), so materials for 700 do not win and materials for 800 do.
        out = run(SETUP + '''local M = ForeverFlip.Market
        return M.chainRoutes({ auction = 1000, sure = 0.5, vendor = 900 }).best .. ' '
            .. M.chainRoutes({ auction = 1000, sure = 0.95, vendor = 900 }).best .. ' '
            .. M.chainRoutes({ auction = 1000, sure = 0.5, disenchant = 700 }).best .. ' '
            .. M.chainRoutes({ auction = 1000, sure = 0.5, disenchant = 800 }).best''')
        self.assertEqual(out, 'vendor auction auction disenchant')

    def test_the_tooltip_and_my_items_send_an_item_the_same_way(self):
        out = run(SETUP + '''local M, checked = ForeverFlip.Market, 0
        for sure = 0.5, 1, 0.05 do
            for vendor = 100, 1100, 50 do
                local routes = { both = true, auction = { revenue = 1000, cut = 0, cost = 0, deposit = 0, profit = 1000 },
                    vendor = { revenue = vendor, profit = vendor, threshold = 1 } }
                local verdict = M.routeVerdict(routes, { sure = sure, reliable = true }, {})
                local best = M.chainRoutes({ auction = 1000, sure = sure, vendor = vendor }).best
                assert(verdict.way == best, sure .. ' ' .. vendor .. ' ' .. verdict.way .. ' ' .. best)
                checked = checked + 1
            end
        end
        return checked''')
        self.assertGreater(int(out), 200)

    def test_only_an_unlikely_auction_recommends_nothing(self):
        text = clean(run(SETUP + '''fullScan(); local F = ForeverFlip
        F.Deals.sureAt = function() return 0.01 end
        F.Market.env.vendorPrice = function() return nil end''' + TOOLTIP))
        self.assertIn('Recommendation = hold, nothing sells now', text)
        self.assertIn('unlikely to sell (Sure 1%)', text)

    def test_the_recommendation_names_the_price_to_post(self):
        text = clean(run(SETUP + '''fullScan(); local F = ForeverFlip
        F.Deals.sureAt = function() return 0.9 end
        F.Market.env.vendorPrice = function() return 1, 'client' end''' + TOOLTIP))
        rec = text.split('Recommendation = ')[1].split(' ## ')[0]
        self.assertRegex(rec, r'^Auction at \d')
        self.assertNotIn('80%:', text)
        # The Demand line shows the same Sure (the deal line here is a vendor deal, sure by definition).
        self.assertIn('Sure 90%', text.split('Sells at ')[1].split(' ## ')[0])


if __name__ == '__main__':
    unittest.main()
