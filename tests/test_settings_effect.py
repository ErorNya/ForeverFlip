"""Every setting changes what it says it changes. The other modules test how each rule works; here the
switches and checks no other test turned are turned, and the result has to follow."""

import unittest

from test_addon import SETUP, clean, run, runtime
from test_buy_guards import UNIQUE
from test_classic_ui import classic
from test_match_price import CHECKED
from test_median_resale import BASE as RESET

# Item 10 with everything a tooltip can say about it.
TIP = SETUP + r'''fullScan()
local F, UI, M = ForeverFlip, ForeverFlip.UI, ForeverFlip.Market
local s = F.db.settings
local h = F.Data.market(F.db, F.Engine.scope()).history['c:10']
local today = math.floor(now / 86400)
h.days = {}
for i = 1, 14 do h.days[i] = { d = today - 14 + i, m = 60 + i, min = 60, n = 20 } end
M.timing = function() return { ready = true, spread = .3, low = { p = 1, w = 1 }, high = { p = 3, w = 5 } } end
M.showTimes = function() return true end
M.longTrend = function() return 'peak', 1.5, 100 end
M.warnings = function() return { flood = { units = 900, usual = 20 } } end
F.Engine.char().positions['c:10'] = { qty = 3, cost = 150, name = 'Linen Cloth', since = now }
F.Static.levellers[10] = '129:1:100'
GameTooltip.itemLink = link(10)
local function hover()
    F.Engine.changed()
    tooltipLines = {}
    tooltipCalls[1](GameTooltip)
    return table.concat(tooltipLines, '\n')
end
'''


class TooltipSwitchTests(unittest.TestCase):
    PARTS = {
        'tooltipSelling': ['Vendor price'],
        'tooltipRecommendation': ['Recommendation'],
        'tooltipDemand': ['Estimated sales / day', 'Recent sales'],
        'tooltipTimes': ['Best time for buy', 'Worst time for buy'],
        'tooltipReferences': ['Community data', 'Trend 3d / 7d / 14d', '30-day price', 'above its 30-day price'],
        'tooltipWarnings': ['Flooded'],
        'tooltipStock': ['You hold'],
        'tooltipLevelling': ['Levellers use it'],
    }

    def test_each_switch_hides_its_own_part_and_no_other(self):
        for build in (runtime, classic):
            lua = build()
            hover = lua.execute(TIP + 'return function(key, on) if key then s[key] = on end return hover() end')
            for key in self.PARTS:
                with self.subTest(window=build.__name__, setting=key):
                    before = clean(hover(None, None))
                    after = clean(hover(key, False))
                    hover(key, True)
                    for other, texts in self.PARTS.items():
                        for text in texts:
                            self.assertIn(text, before)
                            (self.assertNotIn if other == key else self.assertIn)(text, after)

    def test_the_price_history_line(self):
        run(TIP + r'''local spark = UI.tipSpark(M.rangePrices(h, now, 'month'))
        assert(hover():find(spark, 1, true))
        s.tooltipChart = false
        assert(not hover():find(spark, 1, true))''')


class ResetCheckTests(unittest.TestCase):
    """judge(h, { settings = ... }): one check turned, the reset judged again."""

    JUDGE = RESET + r'''
    local function with(h, settings, extra)
        settings.minProfit, settings.minROI = 100, 0.01
        extra = extra or {}
        extra.settings = settings
        return judge(h, extra)
    end
    '''

    def test_days_of_sales(self):
        run(self.JUDGE + r'''rows = { { unit = 5000, qty = 60 } }
        local d = assert(with(history(32), { resetDays = M.NO_LIMIT }))
        local most = math.floor(d.perDay)
        rows = { { unit = 5000, qty = most * 2 } }
        assert(with(history(32), { resetDays = 2, resetNeedsGain = false, resetMinSaleChance = 0 }), 'two days of sales')
        local none, why = with(history(32), { resetDays = 1 })
        assert(not none and why == 'too_much', tostring(why))''')

    def test_undercuts_expected(self):
        run(self.JUDGE + r'''local h = history(32)
        h.sales.cuts = 60
        local d = assert(with(h, { resetMaxCuts = M.NO_LIMIT }))
        assert(d.cuts > 0, tostring(d.cuts))
        local none, why = with(h, { resetMaxCuts = d.cuts / 2 })
        assert(not none and why == 'undercut', tostring(why))''')

    def test_the_price_stays_under_a_jump_and_within_what_buyers_paid(self):
        run(self.JUDGE + r'''rows = { { unit = 2000, qty = 10 }, { unit = 3000, qty = 5 }, { unit = 9000, qty = 3 }, { unit = 12000, qty = 5 } }
        local loose = { capPaid = false, resetNeedsGain = false, resetMinSaleChance = 0, resetDays = M.NO_LIMIT }
        local h = history(0)
        loose.capGap = false
        assert(with(h, loose, { trust = 1 }).exit > 9000)
        loose.capGap = true
        local d = with(h, loose)
        assert(not d or d.exit <= 3000, d and d.exit)
        rows = { { unit = 2000, qty = 3 }, { unit = 12000, qty = 10 } }
        h = history(32)
        M.paidTop = function() return 6000 end
        local free = { capPaid = false, capGap = false }
        assert(with(h, free).exit > 9000)
        free.capPaid = true
        assert(with(h, free).exit <= 6000)''')

    def test_two_sources_that_disagree(self):
        run(self.JUDGE + r'''M.sourcesDisagree = function() return true, 1 end
        local none, why = with(history(32), {})
        assert(not none and why == 'sources_disagree', tostring(why))
        assert(with(history(32), { capSources = false }))''')

    def test_minimum_sale_chance_and_expected_profit_use_the_displayed_estimate(self):
        run(self.JUDGE + r'''local guess = .02
        rows = { { unit = 5000, qty = 1 } }
        local h = history(0)
        local function ask(settings) return with(h, settings, { chanceEstimate = function() return guess end }) end
        local none, why = ask({ resetMinSaleChance = .3, resetNeedsGain = false })
        assert(not none and why == 'not_selling', tostring(why))
        local d = assert(ask({ resetMinSaleChance = 0, resetNeedsGain = false }))
        assert(d.saleChance == .02 and d.forecast.approx and d.ev < 0, 'an estimate never passes for a measured Sale chance')
        assert(not M.passes(d, { resetNeedsGain = false }) and not M.passes(d, { resetMinSaleChance = 0 }))
        assert(M.passes(d, { resetMinSaleChance = 0, resetNeedsGain = false }))
        none, why = ask({ resetMinSaleChance = 0 })
        assert(not none and why == 'not_selling', 'loses gold on average')
        guess = .7
        d = assert(ask({ resetMinSaleChance = .3 }))
        assert(M.passes(d, {}), 'likely enough')
        guess = nil
        assert(ask({ resetMinSaleChance = .3 }), 'without any figure it stays listed for the player to judge')''')

    def test_the_check_counts_what_a_merchant_takes_back(self):
        run(self.JUDGE + r'''rows = { { unit = 5000, qty = 1 } }
        local d = assert(with(history(0), { resetMinSaleChance = 0 }, { vendor = 4770, chanceEstimate = function() return .05 end }))
        assert(d.exit == 10000 and not M.resetLoses(d, 4770), 'a merchant takes back nearly all of it')''')


GUESSED = RESET + r'''
local s = F.db.settings
s.allMinSaleChance, s.allMaxGold, s.profileLimits, s.resetMinSaleChance = 0, 0, true, .3
local saleChance = .02
D.saleChanceOf = function() return saleChance, true end
local reset = { key = 'c:10', id = 10, kind = 'commodity', link = link(10), mode = 'flip', strategy = 'median', qty = 1,
    cost = 5000, profit = 4500, roi = .9, risk = 0, exit = 10000, lotCount = 1, found = now, weak = true }
D.list[1] = reset
local function step(n) for _ = 1, n or 5 do D.step() end end
local function rows() F.Engine.changed() return #UI.dealsForView('median') end
'''


class EstimatedSaleChanceTests(unittest.TestCase):
    def test_a_listed_reset_is_asked_again_when_the_estimates_are_read_anew(self):
        run(GUESSED + r'''assert(rows() == 1, 'saved by an earlier version, without a figure')
        D.guessResets()
        assert(D.stepDue(false), 'the next frame has work')
        step()
        assert(reset.saleChance == .02 and rows() == 0, 'below Least Sale chance')
        s.resetMinSaleChance = .01
        s.resetNeedsGain = false
        assert(rows() == 1)
        s.resetMinSaleChance = .3
        saleChance = .8
        D.guessResets()
        step()
        assert(rows() == 1, 'likely again')''')

    def test_an_updated_sale_chance_does_not_move_a_reset_in_the_list(self):
        run(GUESSED + r'''s.resetMinSaleChance, s.resetNeedsGain = 0, false
        local other = {}
        for k, v in pairs(reset) do other[k] = v end
        other.key, other.profit, other.saleChance = 'c:11', 10, .9
        D.list[2] = other
        D.guessResets()
        step()
        assert(reset.saleChance == .02 and rows() == 1)
        assert(D.list[1] == reset and D.list[2] == other, 'by profit')''')

    def test_a_held_reset_returns_when_it_is_likely_again(self):
        run(GUESSED + r'''s.resetNeedsGain = false
        D.scope = F.Engine.scope()
        D.guessResets()
        step()
        D.applyLimits()
        assert(not D.get('c:10', 'all') and D.heldByLimits.deals['c:10'], 'held back')
        saleChance = .8
        D.guessResets()
        step()
        assert(D.get('c:10', 'all') == reset and not next(D.heldByLimits.deals))
        -- What was held back in another scan's list stays there.
        saleChance = .02
        D.guessResets()
        step()
        D.applyLimits()
        F.Scan.last = { scope = D.scope, at = now + 5 }
        saleChance = .8
        D.guessResets()
        step()
        assert(not D.get('c:10', 'all'))''')

    def test_the_row_the_player_chose_stays(self):
        run(GUESSED + r'''UI.show('deals:median')
        UI.selected = 'c:10'
        D.guessResets()
        step()
        assert(not reset.saleChance and rows() == 1)''')


class MoneyLimitTests(unittest.TestCase):
    MONEY = RESET + r'''local s, R = F.db.settings, F.Rules
    money = 1000000 -- 100g
    local function set(key, share) R.apply(s, { [key] = share }, { [key] = 'percent' }) end
    for _, key in ipairs({ 'spendShare', 'itemShare', 'medianShare', 'medianDayGold', 'medianItemGold' }) do set(key, 1) end
    '''

    def test_the_gold_for_deals_and_for_one_item(self):
        run(self.MONEY + r'''assert(D.budget() == 1000000 and D.itemBudget() == 1000000)
        set('spendShare', .5)
        assert(D.budget() == 500000, D.budget())
        set('itemShare', .2)
        assert(D.itemBudget() == 200000, D.itemBudget())''')

    def test_the_gold_for_resets(self):
        for key in ('medianShare', 'medianDayGold', 'medianItemGold'):
            with self.subTest(setting=key):
                run(self.MONEY + f'''assert(D.medianRoom('c:10', now) == 1000000)
                set('{key}', .25)
                assert(D.medianRoom('c:10', now) == 250000, D.medianRoom('c:10', now))''')

    def test_the_least_a_vendor_deal_brings(self):
        run(self.MONEY + r'''local vendorRows = { { unit = 60, qty = 10 } }
        local function judge(least)
            return M.evaluate(vendorRows, { kind = 'commodity', vendor = 100, budget = 1000000, now = now,
                settings = { vendorMinDeal = least, vendorMinProfit = 1, vendorMinROI = 0 } })
        end
        assert(judge(400).profit == 400)
        assert(not judge(401))''')


class DealCheckTests(unittest.TestCase):
    def test_the_units_of_a_unique_item(self):
        run(UNIQUE + r'''assert(vendorDeal(light()).qty == 1)
        F.db.settings.carryLimit = false
        assert(vendorDeal(light()).qty == 3)''')

    def test_disenchant_deals_for_a_character_who_cannot(self):
        run(SETUP + r'''local F = ForeverFlip
        F.Disenchant.canDisenchant = function() return false end
        assert(F.Disenchant.active() == false)
        F.db.settings.disenchantKnown = false
        assert(F.Disenchant.active() == true)''')

    def test_stock_that_does_not_sell(self):
        run(SETUP + r'''local F = ForeverFlip
        F.Engine.char().positions['c:10'] = { qty = 5, cost = 100, name = 'Linen Cloth', since = now - 4 * 86400 }
        assert(F.Deals.trust('c:10', now) == .25)
        F.db.settings.lowerUnsold = false
        assert(F.Deals.trust('c:10', now) == 1)''')

    def test_an_item_nobody_buys(self):
        run(SETUP + r'''local F, D, M = ForeverFlip, ForeverFlip.Deals, ForeverFlip.Market
        M.watched = function() return true end
        local seen
        M.evaluateMedian = function(_, ctx) seen = ctx return nil, 'no_gap' end
        local g = { key = 'c:10', kind = 'commodity', id = 10, rows = { { unit = 60, qty = 5 } }, market = 150 }
        local d, why = D.evaluateMedian(g, {}, now)
        assert(not d and why == 'not_selling' and not seen, tostring(why))
        F.db.settings.skipNeverSold = false
        D.evaluateMedian(g, {}, now)
        assert(seen and seen.neverSold)''')

    def test_the_sales_a_bid_needs(self):
        run(SETUP + r'''local F = ForeverFlip
        F.Deals.sellPriceOf = function() return 5000, {} end
        F.Market.saleability = function() return { known = true, perDay = .4 } end
        assert(select(3, F.Bids.value('c:10', 10)) == 'vendor', 'half a sale a day at least')
        F.db.settings.bidMinSales = .3
        assert(select(3, F.Bids.value('c:10', 10)) == 'auction')''')


class SellingTests(unittest.TestCase):
    def test_prices_that_learn(self):
        run(CHECKED + r'''F.Deals.usualOf = function() return 1000 end
        T.rate = function() return 1, { sold = 20, failed = 0 } end
        local price, _, _, why = T.suggest(item)
        assert(price == 149 and why == 'undercut', tostring(price))
        s.adaptivePrice = true
        price, _, _, why = T.suggest(item)
        assert(price > 150 and price <= 165 and why == 'adaptive', tostring(price))''')


if __name__ == '__main__':
    unittest.main()
