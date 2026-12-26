"""The money formulas: sale chances, deposits, bid returns, lot matching, Sale chance, sweep rates,
lost deposits, craft counts and Analytics days."""
import unittest

import test_selling_flow
from test_addon import SETUP, run


class SaleChancesTests(unittest.TestCase):
    def test_a_far_tail_is_not_read_as_certain(self):
        run(SETUP + '''local M = ForeverFlip.Market
        local p = M.saleChances(1000, 24, 48)(2000)
        assert(p > 2e-5 and p < 5e-5, 'about 0.0031%: ' .. p)
        local q = M.saleChances(1000, 24, 48)(1500)
        assert(q > 0.9 and q < 1, tostring(q))''')

    def test_the_tail_falls_as_k_grows(self):
        run(SETUP + '''local tail = ForeverFlip.Market.saleChances(30, 12, 24)
        local last = 1
        for k = 1, 200 do local p = tail(k); assert(p <= last + 1e-12, k); last = p end
        assert(tail(0) == 1)''')


class UndercutDepositTests(unittest.TestCase):
    def test_cancelling_does_not_lose_the_old_deposit_twice(self):
        run(test_selling_flow.AntiUndercutTests.PLAN + '''local plan = T.fightPlans()[1]
        local vendor = F.AH.vendorPrice(30, true)
        local fee = plan.cancel - F.Trade.depositFor(F.AH.keyFor(30), 1, 2) -- what the cancel books
        assert(plan.vendor.ev == vendor - fee, plan.vendor.ev .. ' vs ' .. (vendor - fee))''')


class BidReturnTests(unittest.TestCase):
    def test_a_first_bid_keeps_the_minimum_return(self):
        run(SETUP + '''local F, B = ForeverFlip, ForeverFlip.Bids
        local s = F.db.settings
        s.minProfit, s.minROI = 100, 0.2
        local worth = B.value('i:30', 30, F.Data.market(F.db, F.Engine.scope()).history)
        local j = { scope = F.Engine.scope() }
        B.consider(j, 'i:30', 'item', { id = 30, band = 0, minBid = worth - 150, count = 1 })
        B.finish(j, F.Data.market(F.db, j.scope).history)
        assert(#B.candidates == 0, 'profit above the minimum, but the return is under 20%')
        j = { scope = F.Engine.scope() }
        B.consider(j, 'i:30', 'item', { id = 30, band = 0, minBid = B.maxBid(worth), count = 1 })
        B.finish(j, F.Data.market(F.db, j.scope).history)
        assert(#B.candidates == 1)''')


class LotMatchingTests(unittest.TestCase):
    def test_another_sellers_smaller_lot_is_no_partial_sale(self):
        run(SETUP + '''local M = ForeverFlip.Market
        -- Seller 111 left and seller 222 came: no confirmed sale, only a vanished lot that the next scan
        -- must confirm (the gone list), never 5 units read as bought out of one lot.
        local _, byPrice, gone = M.trackSales({ 100, 10, 3 }, { 100, 5, 3 }, 900, { 111 }, { 222 })
        local suspect = gone[2] or 0
        assert((byPrice[100] or 0) - suspect == 0 and suspect == 10, 'confirmed sales: ' .. ((byPrice[100] or 0) - suspect))
        local sold = M.trackSales({ 100, 10, 3 }, { 100, 5, 3 }, 900, { 111 }, { 111 })
        assert(sold == 5, 'the same seller: 5 bought')''')


class ChanceFilterTests(unittest.TestCase):
    def test_purchases_at_another_price_do_not_raise_sale_chance(self):
        run(SETUP + '''local M = ForeverFlip.Market
        local function h(extra)
            local x = { sales = { pairs = 4, hours = 24, at = now, b = {}, confirmedUnits = 0, lots = 10, log = {} } }
            M.bucketAdd(x.sales.b, 1000, 10)
            for i = 1, 10 do x.sales.log[#x.sales.log + 1] = now .. ':1000:1:l' end
            if extra then
                x.sales.confirmedUnits = 100
                for i = 1, 10 do table.insert(x.sales.log, 1, now .. ':1:10:p') end
            end
            return x
        end
        local a = M.saleChance(h(false), 1000, 5, now)
        local b = M.saleChance(h(true), 1000, 5, now)
        assert(math.abs(a - b) < 1e-9, a .. ' vs ' .. b)''')


class SweepRateTests(unittest.TestCase):
    def test_a_long_pair_at_the_usual_rate_is_not_a_sweep(self):
        run(SETUP + '''local M = ForeverFlip.Market
        local h, t = {}, now
        for _ = 1, 3 do t = t + 900; M.recordSales(h, { [100] = 4 }, 900, t) end
        t = t + 3 * 3600
        M.recordSales(h, { [100] = 48 }, 3 * 3600, t)
        assert((h.sales.sweeps or 0) < 0.5, 'the same 16 an hour: ' .. tostring(h.sales.sweeps))''')

    def test_sweeps_fade_with_the_pairs(self):
        run(SETUP + '''local M = ForeverFlip.Market
        local h = { sales = { pairs = 99, pairsSeen = 99, sweeps = 99, hours = 10, at = now, b = {}, rates = {} } }
        local t = now
        for _ = 1, 60 do t = t + 3 * 3600; M.recordSales(h, { [100] = 1 }, 900, t) end
        assert(h.sales.sweeps / h.sales.pairsSeen < 0.5, 'old sweeps weigh less: ' .. h.sales.sweeps / h.sales.pairsSeen)''')


class CutTests(unittest.TestCase):
    def test_the_cut_is_a_whole_percent_rounded_down_on_the_whole_sale(self):
        run(SETUP + '''local M = ForeverFlip.Market
        assert(M.net(30, 1) == 29 and M.net(19, 1) == 19 and M.net(21, 1) == 20, 'a copper is lost only when whole')
        assert(M.net(30, 7) == 210 - 10, 'one cut on the lot, not seven')
        assert(M.net(30, 1, 0.15) == 26 and M.net(10000, 1, 0.0499) == 9500, 'a measured 4.99% is 5%')''')

    def test_break_even_and_the_cut_agree(self):
        run(SETUP + '''local M = ForeverFlip.Market
        for qty = 1, 7 do for cost = 1, 400 do
            local price = M.breakEven(cost, qty, 'commodity')
            assert(M.net(price, qty) >= cost, cost .. ' x ' .. qty)
            assert(price == 1 or M.net(price - 1, qty) < cost, 'a cheaper price does: ' .. cost .. ' x ' .. qty)
        end end''')


class PurchaseSizeTests(unittest.TestCase):
    def test_a_purchase_of_twenty_is_one_buyer_for_the_range(self):
        run(SETUP + '''local M = ForeverFlip.Market
        local low, high = M.rateRange(40, 20)
        local wideLow, wideHigh = M.rateRange(40, 20, 20)
        assert(low < 40 and high > 40 and wideLow < low and wideHigh > high, wideLow .. ' .. ' .. wideHigh)
        assert(math.abs(select(2, M.rateRange(40, 20, 1)) - high) < 1e-9 and M.rateRange(0, 20, 20) == 0)
        local h = {}
        M.recordSales(h, { [100] = 20 }, 3600, now)
        M.recordSales(h, { [100] = 10 }, 3600, now)
        assert(M.purchaseSize(h, 100) == 15 and M.purchaseSize(h, 500) == 1 and M.purchaseSize(nil, 100) == 1)''')

    def test_a_post_sells_when_the_buyer_comes_before_the_undercut(self):
        run(SETUP + '''local M = ForeverFlip.Market
        assert(M.postChance(0, 1, 48) == 0 and M.postChance(0, 0, 48) == 0)
        assert(math.abs(M.postChance(0.1, 0, 24) - (1 - math.exp(-2.4))) < 1e-9, 'nobody undercuts')
        assert(math.abs(M.postChance(1, 3, 1000) - 0.25) < 1e-9, 'one buyer to three undercuts')''')

    def test_the_median_of_an_even_count_is_the_mean_of_the_middle_two(self):
        run(SETUP + '''local M = ForeverFlip.Market
        assert(M.median({ 9, 1, 5 }) == 5 and M.median({ 40, 10, 30, 20 }) == 25)''')


class LostDepositTests(unittest.TestCase):
    def test_a_rarely_sold_item_loses_many_deposits(self):
        run(SETUP + '''local F, M = ForeverFlip, ForeverFlip.Market
        F.Trade.rate = function() return 0.05 end
        local a = M.advice(30, 'i:30', nil, 5000)
        assert(math.abs(a.tries - 20) < 1e-9, '19 posts expire before the one that sells: ' .. a.tries)''')

    def test_break_even_is_the_lowest_price_that_returns_the_cost(self):
        run(SETUP + '''local M = ForeverFlip.Market
        assert(M.breakEven(9, 1) == 9, tostring(M.breakEven(9, 1)))
        assert(M.net(M.breakEven(1000, 1), 1) >= 1000)''')


class CraftCountTests(unittest.TestCase):
    def test_a_day_of_crafts_divides_by_the_units_made(self):
        run(SETUP + '''local F, UI = ForeverFlip, ForeverFlip.UI
        local asked
        F.Crafting.plan = function(_, _, crafts) asked = crafts; return { crafts = crafts, materials = {} } end
        F.Crafting.canMake = function() return 100 end
        UI.ensurePage("crafting")
        UI.craftSelected = { id = 1, n = 5, perDay = 10 }
        UI.craftCount:SetText('10')
        UI.craftStartRun()
        -- The field counts products: ten of a recipe that makes five are two crafts.
        assert(asked == 2, tostring(asked))''')


class AnalyticsDaysTests(unittest.TestCase):
    def test_totals_outlive_the_journal(self):
        run(SETUP + '''local F = ForeverFlip
        local c = F.Data.char(F.db, F.Engine.owner())
        for i = 1, 501 do
            F.Data.log(c, { at = now, kind = 'sell', key = 'c:10', name = 'Linen Cloth', qty = 1, amount = 10, profit = 1 })
        end
        assert(#c.journal == 500)
        local r = F.Analytics.results(7, now)
        assert(r.profit == 501 and r.sales == 501, r.profit .. ' / ' .. r.sales)''')



class UnseenSalesTests(unittest.TestCase):
    def test_a_day_without_a_sale_is_no_proof_it_never_sells(self):
        run(SETUP + '''local F, M = ForeverFlip, ForeverFlip.Market
        local real = M.saleability
        local hours = 24
        M.saleability = function() return { known = true, perDay = 0, hours = hours } end
        local short = M.advice(30, 'i:30', { sales = {} }, 280000)
        hours = 60 * 24
        local long = M.advice(30, 'i:30', { sales = {} }, 280000)
        M.saleability = real
        assert(short.tries < 6, 'a day watched: a fair chance ' .. short.tries)
        assert(long.tries > short.tries * 3, 'two months without a sale: hardly any')''')


if __name__ == '__main__':
    unittest.main()
