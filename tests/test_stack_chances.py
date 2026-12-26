"""What sells above the usual price, behind cheaper lots, and as a whole stack."""

import unittest

from test_addon import SETUP, run
from test_site_demand import SITE


PAST = SETUP + '''
local M = ForeverFlip.Market
local hour, day = math.floor(now / 3600), math.floor(now / 86400)
-- The last day hour by hour: the usual price and the units sold.
local function past(prices, sold)
    local h = {}
    for i = 0, 23 do
        h.siteHours = M.ringPut(h.siteHours, hour - 23 + i, prices(i), M.HOURS_KEPT)
        h.siteSoldHours = M.ringPut(h.siteSoldHours, hour - 23 + i, sold(i), M.HOURS_KEPT)
    end
    return h
end
local function near(a, b, by) return math.abs(a - b) < (by or 1e-9) end
'''

# The site counts 130 sales of c:10 a day. The player's own scans saw 15 minutes
# without a sale. `lot` puts 20 of the player's on sale behind `ahead` cheaper units.
BEHIND = SITE + '''
local T = F.Trade
ForeverFlipShared.scans[1] = text .. "//fr." .. S.enc(1300000) .. ".k/sh.0.4/0.2s"
ForeverFlipShared.revisions[scope] = 'ac.01'
assert(F.Raw.importCommunity() == 1)
M.recordSales(h, {}, 900, now)
local function lot(price, ahead)
    owned = {{auctionID=6, itemKey={itemID=10}, quantity=20, buyoutAmount=price, status=0, timeLeftSeconds=43200}}
    fire('OWNED_AUCTIONS_UPDATED')
    T.prices[key] = { rows = {{unit=price-5, qty=ahead}}, at = now }
    return T.fightPlans()[1]
end
'''


class AboveUsualTests(unittest.TestCase):
    def test_the_past_of_the_item_says_what_sells_above_its_usual_price(self):
        run(PAST + '''
        -- Half of its hours at 100 and half at 130, as many sold in each.
        local h = past(function(i) return i % 2 == 0 and 100 or 130 end, function() return 10 end)
        assert(M.shareAbove(h, 100, 100, 240, now) == 1 and M.shareAbove(h, 100, 90, 240, now) == 1)
        local reached = M.shareAbove(h, 100, 130, 240, now)
        assert(reached > 0.4 and reached < 0.5, 'half of the sales were at 130: ' .. reached)
        assert(M.shareAbove(h, 100, 200, 240, now) < 0.05, 'and none near 200')
        -- Its price never moved: next to nothing is known to sell above it.
        local flat = past(function() return 100 end, function() return 10 end)
        assert(M.shareAbove(flat, 100, 130, 240, now) < reached / 2)''')

    def test_an_item_without_a_past_follows_the_rule_of_all_items(self):
        run(PAST + '''
        assert(near(M.shareAbove(nil, 100, 200, 5, now), 1 / 16))
        assert(near(M.shareAbove({}, 100, 110, 5, now), (100 / 110) ^ 4))
        local h = past(function() return 300 end, function() return 50 end)
        assert(M.shareAbove(h, 100, 200, 5, now) == 0.5, 'never more than the usual price is of the price')
        assert(M.shareAbove(h, nil, 200, 5, now) == 1 and M.shareAbove(h, 0, 200, 5, now) == 1)''')

    def test_the_estimate_a_day_and_the_deals_take_the_same_share(self):
        run(SITE + '''
        local share = M.shareAbove(h, 100, 125, 7.2, now)
        assert(share < 0.5)
        assert(math.abs(D.rateOf(key, h, 125, now).perDay - 7.2 * share) < 1e-9)
        assert(math.abs(D.siteDemand(key, h, 125, now).perDay - 7.2 * share) < 1e-9)''')


class ChanceTests(unittest.TestCase):
    def test_the_two_ways_to_count_a_known_rate_meet(self):
        run(PAST + '''
        for _, perDay in ipairs({ 20, 200, 5000 }) do
            local tail, last = M.rateChances(perDay, 48), 1
            for k = 1, 200 do
                local p = tail(k)
                assert(p <= last and p >= 0, perDay .. ' ' .. k)
                last = p
            end
            assert(tail(64) - tail(65) < 0.02, 'no step at the switch')
        end
        assert(M.rateChances(0, 48)(1) == 0 and M.rateChances(5, 48)(0) == 1)''')

    def test_a_lot_waits_for_the_cheaper_ones_and_for_its_own_buyers(self):
        run(PAST + '''
        local shelf, own = M.rateChances(500, 48), M.rateChances(20, 48)
        local tail = M.behind(own, shelf, 400)
        assert(tail(1) == shelf(401) and shelf(401) < own(1), 'the cheaper lots hold it')
        assert(tail(60) == own(60) and own(60) < shelf(460), 'too few pay its price')
        assert(M.behind(own, shelf, 0) == own and tail(0) == 1)''')

    def test_a_stack_never_beats_one_unit(self):
        run(PAST + '''
        local tail = M.rateChances(20, 48)
        local last = tail(1)
        for _, qty in ipairs({ 2, 10, 40, 200 }) do
            local p = tail(qty)
            assert(p < last, qty .. ': ' .. p)
            last = p
        end
        assert(M.rateChances(0, 48)(5) == 0)''')


class WaitTests(unittest.TestCase):
    def test_waiting_goes_by_the_sales_the_deal_was_bought_on(self):
        run(BEHIND + '''
        assert(D.saleChanceOf(key, 100, 1, now) > 0.9)
        assert(M.demandAt(h, 100).pairs == 1 and M.demandAt(h, 100).sold == 0, 'its own scans saw no sale')
        local plan = lot(100, 15)
        assert(plan.estimated == 'site' and plan.rate == 130 and not plan.thin)
        local w = plan.wait
        assert(w.one == nil and w.p > 0.4 and w.units > 5, tostring(w.p))
        assert(lot(100, 500).wait.p < w.p, 'more cheaper units, less chance')''')

    def test_waiting_above_the_usual_price_counts_the_cheaper_units_against_every_buyer(self):
        run(BEHIND + '''
        local w = lot(110, 30).wait
        local paying = M.rateChances(D.rateOf(key, h, 110, now).perDay, 12)
        assert(paying(50) < w.p, 'the 30 cheaper units are not left to those who pay 110')
        assert(w.p <= paying(20) and w.p > 0)''')

    def test_the_page_says_only_the_chance_of_the_whole_lot(self):
        for look in ("run", "classic"):
            with self.subTest(look=look):
                code = BEHIND + '''
                lot(100, 15)
                UI.show('undercuts'); UI.undercutTable.rows[1]:Click()
                local w, text = T.fightPlans()[1].wait, UI.fightBox.full()
                assert(not text:find('One sells', 1, true) and text:find(UI.pctText(w.p), 1, true), text)
                '''
                if look == "run":
                    run(code)
                else:
                    from test_classic_ui import classic
                    classic(code)


class SaleChanceTests(unittest.TestCase):
    DEAL = BEHIND + '''
    local d = { key = key, id = 10, kind = 'commodity', mode = 'flip', exit = 100, qty = 300, cost = 21000 }
    '''

    def test_a_deal_tells_the_chance_of_its_whole_stack(self):
        run(self.DEAL + '''
        local p, approx = UI.dealSaleChance(d, now)
        assert(approx and math.abs(p-M.rateChances(130,24)(300))<0.001, p)
        d.qty = 1
        assert(UI.dealSaleChance(d, now) > p)
        d.qty, d.mode = 300, 'vendor'
        assert(UI.dealSaleChance(d, now) == 1, 'a merchant takes them all')''')

    def test_the_cheaper_lots_a_deal_buys_do_not_stand_in_front_of_it(self):
        run(self.DEAL + '''
        d.exit = 110
        T.prices[key] = { rows = {{unit=70, qty=300}}, at = now }
        local deal, held = UI.dealSaleChance(d, now), D.saleChanceOf(key, 110, d.qty, now)
        assert(deal == D.siteChance(key, 110, d.qty, now, D.BOUGHT_OUT))
        assert(held <= deal, deal .. ' ' .. held)''')

    def test_the_row_and_the_tip_show_one_probability(self):
        run(self.DEAL + '''
        local p = UI.dealSaleChance(d, now)
        local tip = UI.common.dealTip('x', d, { brief = true, history = h, now = now })
        local found
        for _, row in ipairs(tip.rows) do
            if row[1] == 'Sale chance' then found = row[2] end
            assert(not tostring(row[1]):find('Sale chance, all',1,true))
        end
        assert(found and found:find(UI.pct(p) .. '%', 1, true), tostring(found))
        local text
        local cell = { SetText = function(_, value) text = value end, GetText = function() return text end }
        UI.showSaleChance({ cols = { cell } }, 1, p, false)
        assert(text:find(UI.pct(p) .. '%',1,true) and not text:find('/',1,true), text)''')


if __name__ == "__main__":
    unittest.main()
