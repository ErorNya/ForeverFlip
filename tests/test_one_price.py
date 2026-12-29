"""One sell price everywhere (Market.postPrice): the tooltip's recommendation, the Sell page's
suggestion and the Resale exit follow the same rule and say the same reason, so a player never sees
three different prices for one item."""

import unittest

from test_addon import SETUP, clean, run, TOOLTIP



class PostPriceTests(unittest.TestCase):
    def test_the_rule(self):
        out = run(SETUP + '''local M = ForeverFlip.Market
        local function p(o) o.kind = 'gear'; local price, why = M.postPrice(o); return tostring(price) .. ' ' .. tostring(why) end
        return table.concat({
            p({ usual = 13474, cheapest = 13000, limit = 26948 }),
            p({ usual = 13474, cheapest = 30000, limit = 26948 }),
            p({ usual = 13474, cap = 6950, cheapest = 13000, limit = 26948 }),
            p({ usual = 13474, cap = 6950 }),
            p({ usual = 13474 }),
            p({}),
        }, ' | ')''')
        undercut, ignored, capped, sales, usual, none = out.split(' | ')
        self.assertTrue(undercut.endswith(' undercut'), undercut)
        self.assertLess(int(undercut.split()[0]), 13000)
        self.assertTrue(ignored.endswith(' usual'), ignored)
        self.assertLessEqual(int(ignored.split()[0]), 13474)
        self.assertTrue(capped.endswith(' sales'), capped)
        self.assertLessEqual(int(capped.split()[0]), 6950)
        self.assertEqual(sales, capped)
        self.assertTrue(usual.endswith(' usual'), usual)
        self.assertEqual(none, 'nil nil')

    def test_the_sell_page_and_the_resale_exit_agree(self):
        out = run(SETUP + '''local F, M = ForeverFlip, ForeverFlip.Market
        local h = { scan = { market = 13474, at = 0 } }
        M.saleCap = function() return 6950 end
        M.demandAt = function() return { perDay = 5, pairs = 3, sold = 10 } end
        local resale = M.postPrice({ kind = 'gear', usual = 13474, cap = M.saleCap(h), cheapest = 20000,
            limit = F.Trade.postLimit(13474), undercut = F.Trade.undercut })
        local exit = M.evaluate({ { unit = 4400, qty = 1 }, { unit = 20000, qty = 1 } }, {
            kind = 'gear', history = h, now = 0, market = 6950, usual = 13474, saleCap = 6950,
            limit = F.Trade.postLimit(13474), undercut = F.Trade.undercut, budget = 1e9,
            settings = { minProfit = 1, minROI = 0 } })
        return tostring(resale) .. ' ' .. tostring(exit and exit.exit) .. ' ' .. tostring(exit and exit.exitWhy)''')
        resale, exit, why = out.split()
        self.assertEqual(resale, exit, out)
        self.assertEqual(why, 'sales')

    def test_a_fake_price_sets_no_price_with_the_limit_off(self):
        # Jouster's Chestplate: one lot at 90g over six at 1g made a resale to sell at 89g 99s 99c.
        run(SETUP + '''local F, M = ForeverFlip, ForeverFlip.Market
        local s, h = F.db.settings, { scan = { market = 10000, at = 0 } }
        s.maxPricePercent = 0
        M.demandAt = function() return { perDay = 50, pairs = 3, sold = 100 } end
        assert(F.Trade.postLimit(10000, h) == 30000 and F.Trade.postLimit(nil, {}) == nil)
        local function exit(next)
            local d = M.evaluate({ { unit = 5000, qty = 6 }, { unit = next, qty = 1 } }, {
                kind = 'gear', history = h, now = 0, market = 10000, usual = 10000,
                limit = F.Trade.postLimit(10000, h), undercut = F.Trade.undercut, budget = 1e9,
                settings = { minProfit = 1, minROI = 0 } })
            return d.exit
        end
        assert(exit(900000) <= 10000, 'the usual price, not just under 90g')
        assert(exit(29000) == F.Trade.undercut(29000), 'a dear lot still counts')
        h.lp = 400000
        assert(M.fakeAbove(h) == 1200000, 'an item that long cost more is not cheap for good')
        s.maxPricePercent = 2
        assert(F.Trade.postLimit(10000, h) == 20000, 'a lower limit of the player stands')''')

    # Incendicite Ore: a wall at 31c made the usual price, the player bought it, and the next seller asked 1s 31c.
    ORE = SETUP + """local F, M = ForeverFlip, ForeverFlip.Market
        local T, UI, s = F.Trade, F.UI, F.db.settings
        fullScan()
        F.Scan.last.groups = nil
        local h = F.Data.market(F.db, F.Engine.scope()).history['c:10']
        h.scan.market, h.lp, h.days, h.flow = 31, nil, nil, nil
        h.sales = { pairs = 3, hours = 24, b = {} }
        M.bucketAdd(h.sales.b, 199, 50)
        s.maxPricePercent, s.minPricePercent, s.sellMinReturn, s.matchPrice, s.saleMode = 1.8, 0, .01, false, 'quick'
        putBag(0, 1, 10, 20); fire('BAG_UPDATE_DELAYED')
        F.Data.addPosition(F.Data.char(F.db, F.Engine.owner()), 'c:10', 'Linen Cloth', 20, 640, 'flip', nil, now)
        local item = { key = 'c:10', id = 10, kind = 'commodity', count = 20 }
        local function next(unit) T.prices['c:10'] = { at = now, rows = { { unit = unit, qty = 200 } } } end
        """

    def test_a_seller_below_what_buyers_paid_is_not_ignored(self):
        run(self.ORE + """assert(M.usual(h) == 31 and M.salePrice(h) == 199)
        next(131)
        local price, floor, cheapest, why = T.suggest(item)
        assert(price == 130 and floor == 35 and cheapest == 131 and why == 'undercut', price .. ' ' .. floor .. ' ' .. why)
        assert(not T.quote('c:10', 10).belowFloor)
        next(250)
        price, floor, cheapest, why = T.suggest(item)
        assert(price == 31 and why == 'normal', 'above what buyers paid the limit holds: ' .. price)
        F.Rules.apply(s, { maxPricePercent = 60 }, { maxPricePercent = 'exact' })
        assert(T.postLimit(31, h) == 60, 'a limit typed in money stands')
        """)

    def test_the_minimum_names_the_seller_left_out(self):
        run(self.ORE + """next(250)
        UI.show('sell:sale'); UI.selectSell(UI.common.sellItems()[1]); next(250); UI.refresh()
        local text, market = UI.sellBox.full(), 'The market is below your minimum'
        local left_out = 'Only the usual price of 31c is below your minimum: the cheapest seller asks 2s 50c, more than'
        text = text:gsub('|c%x%x%x%x%x%x%x%x', ''):gsub('|r', '')
        assert(text:find(left_out, 1, true) and not text:find(market, 1, true), text)
        h.sales.b = {}; M.bucketAdd(h.sales.b, 31, 50)
        next(32); UI.refresh()
        text = UI.sellBox.full()
        assert(text:find(market, 1, true), 'a seller below the minimum is the market: ' .. text)
        """)

    def test_without_a_sale_seen_resale_asks_no_more_than_the_usual_price_of_the_week(self):
        # Massacre Sword of the Gorilla: 4g 75s, the next lot at 60g 50s, 7g 60s in the middle of the week.
        def pick(days, sale_cap='nil'):
            return run(SETUP + '''local F, M = ForeverFlip, ForeverFlip.Market
            local h = { scan = { market = 47550, at = 0 }, days = {} }
            for i, m in ipairs({ %s }) do h.days[i] = { d = i + 1, m = m, min = 47550, n = 2 } end
            M.demandAt = function() return { perDay = 0, pairs = 0 } end
            local d = M.evaluate({ { unit = 47550, qty = 1 }, { unit = 605000, qty = 1 } }, {
                kind = 'gear', history = h, now = 8 * 86400, market = 47550, usual = 47550, saleCap = %s,
                undercut = F.Trade.undercut, budget = 1e9, settings = { minProfit = 1, minROI = 0 },
                siteDemand = function() return { pairs = 2, perDay = 0.7, sold = 4, site = true } end,
                siteChance = function() return 0.42 end })
            return tostring(d and d.exit) .. ' ' .. tostring(d and d.exitWhy)''' % (days, sale_cap))
        week = '68633, 141521, 48888, 47535, 249590, 245396, 76073'
        exit, why = pick(week).split()
        self.assertEqual(why, 'median')
        self.assertTrue(70000 < int(exit) <= 76073, exit)
        # The week's price is the lot's own: nothing says it can be sold for more.
        self.assertEqual(pick('47550, 47550, 47550, 47550'), 'nil nil')
        # Buyers seen paying that much: the next lot is the price to beat again.
        self.assertGreater(int(pick(week, '600000').split()[0]), 500000)

    def test_sale_chance_from_a_measured_rate_falls_above_the_usual_price(self):
        # The same units a day, asked at the same price today: one item cost that much all week, the other never.
        out = run(SETUP + '''local M = ForeverFlip.Market
        local now = 9 * 86400
        local function saleChance(usual, price)
            local h = { scan = { market = 50000, at = now }, days = {} }
            for i = 2, 8 do h.days[i - 1] = { d = i, m = usual, min = 47550, n = 2 } end
            return (M.rateSaleChance(h, 0.7, 160, price, 1, now, now))
        end
        return table.concat({ saleChance(300000, 310000), saleChance(76000, 604999), saleChance(76000, 76000) }, ' ')''')
        helmet, sword, usual = map(float, out.split())
        self.assertGreater(helmet, 0.35)
        self.assertLess(sword, 0.1)
        self.assertGreater(usual, helmet)

    def test_resale_uses_the_price_with_the_highest_expected_profit(self):
        def pick(saleChance, per_day=5, rows='{ unit = 4000, qty = 3 }, { unit = 20000, qty = 1 }'):
            return run(SETUP + '''local F, M = ForeverFlip, ForeverFlip.Market
            local h = { scan = { market = 13474, at = 0 } }
            M.demandAt = function() return { perDay = %s, pairs = 3, sold = 10 } end
            M.saleChance = function(_, price) return %s end
            local d = M.evaluate({ %s }, {
                kind = 'gear', history = h, now = 0, market = 9000, usual = 13474, saleCap = 9000,
                limit = F.Trade.postLimit(13474), undercut = F.Trade.undercut, budget = 1e9,
                settings = { minProfit = 1, minROI = 0 } })
            return tostring(d and d.exit) .. ' ' .. tostring(d and d.exitWhy) .. ' ' .. tostring(d and d.qty)''' % (per_day, saleChance, rows))
        exit, why, qty = pick('price > 10000 and 0.1 or 0.9').split()
        self.assertEqual(why, 'sales', 'hardly anyone buys under the next lot: sell at what buyers paid')
        self.assertLessEqual(int(exit), 9000)
        exit, why, qty = pick('0.9').split()
        self.assertEqual(why, 'undercut', 'it sells there too: the higher price')
        self.assertGreater(int(exit), 13474)
        # One sale a day: one unit, not the three under the next lot (whole lots are bought).
        exit, why, qty = pick('0.9', 1, '{ unit = 4000, qty = 1 }, { unit = 7000, qty = 2 }, { unit = 20000, qty = 1 }').split()
        self.assertEqual(qty, '1', 'no more than sells in a day')
        self.assertLess(int(exit), 7000, 'one step under the next lot left')


class TooltipTests(unittest.TestCase):
    def test_a_resale_deal_sets_the_recommendation(self):
        text = clean(run(SETUP + '''fullScan(); local F = ForeverFlip
        F.Deals.get = function() return { key = 'c:10', kind = 'commodity', mode = 'flip', qty = 2, exit = 75,
            exitWhy = 'undercut', exitNext = 76, profit = 30 } end
        F.Deals.dealSaleChance = function() return 0.5 end
        F.Market.env.vendorPrice = function() return 1, 'client' end''' + TOOLTIP))
        self.assertIn('Recommendation = Auction at 75c', text)
        self.assertNotIn('Why ', text, 'no reason when no other route comes close')

    def test_a_clear_route_is_one_short_line(self):
        text = clean(run(SETUP + 'fullScan()' + TOOLTIP))
        rec = text.split('Recommendation')[1].split('Demand')[0]
        self.assertTrue(rec.startswith(' = Vendor at 1s ## '), text)
        self.assertNotIn('Why ', rec)
        self.assertNotIn('Pays more', rec)


    def test_vendor_price_covers_the_stack_and_sale_chance_is_coloured(self):
        raw = run(SETUP + """fullScan(); local F = ForeverFlip
        F.Deals.saleChanceAt = function() return 0.9 end
        tooltipLines = {}
        GameTooltip.itemLink = link(10)
        for _, fn in ipairs(tooltipCalls) do fn(GameTooltip, { lines = { { type = 11, price = 300 } } }) end
        return table.concat(tooltipLines, ' ## ')""")
        text = clean(raw)
        self.assertIn('Vendor price = (3 x 1s)  3s', text)
        self.assertIn(ForeverFlip_good() + '90%', raw.split('Sells at')[1].split(' ## ')[0])


def ForeverFlip_good():
    return run(SETUP + 'return ForeverFlip.UI.C.good')


if __name__ == '__main__':
    unittest.main()
