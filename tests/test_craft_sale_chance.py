"""What Crafting and Levelling promise of a product: a Sale chance no auction can beat, for the listing time
whose deposit the profit counts, of everything the plan makes, and every material that has to be bought."""

import unittest

from test_addon import SETUP, run
from test_classic_ui import classic
from test_craft_shared_inputs import RECIPES

# Bars that sell thousands a day at 2s, watched for a day.
BUSY = """local F, C, M, D, UI = ForeverFlip, ForeverFlip.Crafting, ForeverFlip.Market, ForeverFlip.Deals, ForeverFlip.UI
local history = F.Data.market(F.db, F.Engine.scope()).history
local function busy(id, price, units)
    local s = { pairs = 20, hours = 24, at = now - 60, confirmedUnits = units, lots = 0, b = {}, bl = {}, log = {} }
    M.bucketAdd(s.b, price, units)
    history['c:' .. id] = { scan = { market = price, low = price, at = now - 60 }, sales = s, lots = price .. ':50:1',
        lotsAt = now - 60 }
    return history['c:' .. id]
end
"""

SMELT = SETUP + BUSY + """
for id, vendor in pairs({ [70] = 10, [71] = 50 }) do addItem(id, 'Item ' .. id, vendor, 'commodity') end
busy(70, 100, 5000)
busy(71, 200, 5000)
F.Engine.char().recipes = { [200] = { name = 'Smelt', out = 71, n = 2, r = { { 70, 2 } }, learned = true } }
C_AuctionHouse.CalculateCommodityDeposit = function(_, d, qty)
    return math.max(1, math.floor(50 * qty * ({ 0.05, 0.2, 0.6 })[d] + 0.01))
end
F.AH.resetDeposits()
local function row()
    D.chanceCache, C.kept, C.few = {}, nil, nil
    F.Engine.changed()
    return C.rowByID(C.profits(true), 200)
end
"""


class SaleChanceCeiling(unittest.TestCase):
    def test_no_auction_is_certain_to_sell(self):
        # Lots shown at 99% and more sold in 96 cases of 100 (docs/analytics-model.md).
        run(SETUP + BUSY + """assert(M.CHANCE_MAX == 0.97)
        local function top(p) return p > 0.965 and p <= M.CHANCE_MAX end
        local h = busy(10, 100, 1e6)
        assert(top(M.saleChance(h, 100, 1, now, 1)), M.saleChance(h, 100, 1, now, 1))
        local tail = M.saleChance(h, 100, 1, now, 1, nil, nil, nil, 24, true)
        assert(tail(0) == 1 and top(tail(1)), tail(1))
        for _, age in ipairs({ 0, 60 }) do
            tail = M.rateTail(1e6, 1e6, 0, 24, 1, age)
            assert(tail(0) == 1 and top(tail(1)), tail(1))
        end
        assert(top((D.saleChanceOf('c:10', 100, 1, now))))""")

    def test_the_surer_price_stays_the_surer_one(self):
        # A flat limit made 95% and 99.9% equal, and Best then took the dearer price.
        run(SETUP + """local M, last = ForeverFlip.Market, -1
        for i = 0, 1000 do
            local p = M.likely(i / 1000)
            assert(p > last, i)
            assert(i > 900 or p == i / 1000, 'right up to 90%')
            last = p
        end
        assert(math.abs(last - M.CHANCE_MAX) < 1e-9, last)""")

    def test_the_fitted_forecast_of_a_scan_keeps_the_ceiling(self):
        run(SETUP + BUSY + """local h = busy(10, 100, 1e6)
        M.MAX_LISTING_HOURS = 24
        local counts = { [80] = 1, [100] = 1e6 }
        local item = M.saleBook('EU Normal-Alliance', 'c:10', now, h, counts, 500, 100, 1)
        item.market = 100
        local p, parts = M.saleFromScan(item, 100, 1, 1, nil, 24)
        assert(parts.calibrated, 'this scan is one the fit is for')
        assert(p > 0.965 and p <= M.CHANCE_MAX, p)""")

    def test_the_fit_reads_the_forecast_it_was_made_from(self):
        # The fit was made on the forecast before M.likely; the drawn-together one would count a sure lot as a doubtful one.
        run(SETUP + BUSY + """local h = busy(10, 100, 40)
        M.MAX_LISTING_HOURS = 24
        local counts = { [80] = 1, [100] = 500 }
        local item = M.saleBook('EU Normal-Alliance', 'c:10', now, h, counts, 20, 100, 1)
        item.market = 100
        local p, parts = M.saleFromScan(item, 100, 1, 1, nil, 24)
        local base = math.min(0.999, parts.p * parts.fresh)
        assert(parts.calibrated and base > 0.98, base)
        local z = -1.143462632 + 0.245701664 * math.log(base / (1 - base)) + 0.393064641 * math.log(item.units)
            + 0.222981844 * math.log(item.lots) + 0.071283186 * math.log(1 + h.sales.hours)
            - 0.085319945 * math.log(1 + (now - h.sales.at) / 3600)
        local want = M.likely(1 / (1 + math.exp(-z)))
        assert(math.abs(p - want) < 1e-9, p .. ' for ' .. want)""")

    def test_a_merchant_still_buys_for_certain(self):
        run(SETUP + """assert(ForeverFlip.Crafting.saleChanceOf({ route = 'vendor' }) == 1)""")


class CraftingFigures(unittest.TestCase):
    def test_the_chance_is_for_the_listing_time_whose_deposit_is_counted(self):
        run(SMELT + """for d = 1, 3 do
            F.db.settings.duration = d
            local r = row()
            local hours = F.Compat.auctionHours(d)
            assert(r.route == 'auction' and r.risk == M.postDeposit(71, 'commodity', 2, d), r.risk)
            assert(r.hours == hours, tostring(r.hours))
            assert(r.saleChance == D.saleChanceOf('c:71', r.exit, 2, now, nil, hours))
        end""")

    def test_the_plan_says_how_likely_all_of_it_sells_and_where_the_loss_starts(self):
        run(SMELT + """busy(71, 200, 60)
        history['c:71'].lots = ''
        F.db.settings.duration = 1
        local r = row()
        local plan = C.plan(200, r, 50, { anySales = true, force = true })
        assert(plan.crafts == 25 or plan.crafts == 50, plan.crafts)
        local sale = C.planSale(r, plan)
        assert(sale.qty == plan.output and sale.price == r.exit and sale.hours == 2)
        assert(sale.chance == D.saleChanceOf('c:71', r.exit, plan.output, now, nil, 2))
        assert(sale.chance < r.saleChance, 'all of them sell less surely than one craft')
        assert(sale.longest == 24 and sale.longChance > sale.chance)
        assert(M.net(sale.least, plan.output) >= plan.cost and M.net(sale.least - 1, plan.output) < plan.cost)
        r.route = 'vendor'
        assert(C.planSale(r, plan) == nil, 'a merchant takes any number')""")

    PAGE = """
        F.db.settings.duration = 1
        UI.show('crafting')
        for _, r in ipairs(UI.craftTable.rows) do
            if r.recipe and r.recipe.id == 200 then r:Click() break end
        end
        local s = assert(UI.craftSelected)
        local plan = assert(C.plan(200, s, 5, { anySales = true }))
        local sale = assert(C.planSale(s, plan))
        local lines = table.concat(UI.craftPlanLines(s, plan), '\\n')
        assert(lines:find('all 10 at', 1, true) and lines:find('in 2 h', 1, true) and lines:find('in 24 h', 1, true), lines)
        assert(lines:find('Below ' .. F.Util.money(sale.least), 1, true), lines)
        """

    def test_the_page_shows_it_in_the_plan(self):
        run(SMELT + self.PAGE)

    def test_the_classic_page_shows_it_too(self):
        classic().execute(SMELT + self.PAGE)

    def test_the_head_of_the_panel_gives_the_chance_of_the_whole_batch(self):
        run(SMELT + """F.db.settings.duration = 1
        UI.show('crafting')
        for _, r in ipairs(UI.craftTable.rows) do
            if r.recipe and r.recipe.id == 200 then r:Click() break end
        end
        UI.craftCount:SetText('10')
        UI.refreshCrafting()
        local note = UI.craftDetail.note:GetText()
        assert(note:find('for all 10 in 2 h', 1, true), note)""")

    def test_the_materials_of_a_self_made_material_are_listed(self):
        run(RECIPES + """local p = plan(2)
        local rows = {}
        for _, row in ipairs(UI.craftMaterials(product(), p)) do rows[row.id] = row end
        assert(rows[63] and rows[63].buy == 0 and rows[63].make == 2, 'made, not bought')
        assert(rows[64] and rows[62], 'the parts and the bars they take')
        local ore = assert(rows[61], 'the ore to buy was not named')
        assert(ore.need == 6 and ore.buy == 6 and ore.cost == 60 and ore.each == 10)
        local total = 0
        for _, row in pairs(rows) do total = total + (row.cost or 0) end
        assert(total == p.spend, 'the panel adds up to what the plan spends')
        local lines = table.concat(UI.craftPlanLines(product(), p), '\\n')
        assert(lines:find('Item 61', 1, true), lines)""")

    def test_the_classic_plan_names_them_too(self):
        classic().execute(RECIPES + """local p = plan(2)
        local lines = table.concat(UI.craftPlanLines(product(), p), '\\n')
        assert(lines:find('Item 61: 6 needed, 0 held, buy 6', 1, true), lines)""")


if __name__ == "__main__":
    unittest.main()
