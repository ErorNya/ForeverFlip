"""Rare endings: a green with one or two auctions of its ending, far under the item's other endings, is a row to
review. It is never a deal, never in a total, and is bought only after an approval of its own."""
import unittest

from test_addon import run
from test_classic_ui import classic


# Copper: the sword of the Whale at 30s, three other endings around 1g.
RARE = """
local F = ForeverFlip
local D, T, UI, M = F.Deals, F.Trade, F.UI, F.Market
local s = F.db.settings
s.sniper, s.autoVerify = false, false
s.minProfit, s.minROI = 100, 0.2
money = 1000000
addItem(20, 'Northern Shortsword', 1070, 'gear')
local function sword(ending, price, qty)
    addAuction(20, price, qty or 1, 'Seller', 'Northern Shortsword of ' .. ending)
end
local k = F.Util.key('gear', 20, 'Northern Shortsword of the Whale')
local function others()
    sword('the Bear', 9000); sword('the Eagle', 10000); sword('the Owl', 12000)
end
local function lead() return D.review(k, 'flip') end
local function plain(text) return (text:gsub('|c%x%x%x%x%x%x%x%x', ''):gsub('|r', '')) end
"""


class Rule(unittest.TestCase):
    def test_one_lot_far_under_the_other_endings_is_a_review(self):
        run(RARE + """
        sword('the Whale', 3000); others(); fullScan()
        local d = assert(lead(), 'no row')
        assert(d.review == 'ending' and d.mode == 'flip' and d.qty == 1 and d.cost == 3000, d.review)
        assert(d.siblingPrice == 10000 and d.exit == F.Util.stepDown(10000), d.exit)
        assert(d.profit == M.net(d.exit, 1) - 3000 - d.risk and d.risk > 0 and d.vendor == 1070, d.profit)
        """)

    def test_a_second_lot_of_the_ending_is_the_price_to_beat(self):
        run(RARE + """
        sword('the Whale', 3000); sword('the Whale', 7000); others(); fullScan()
        local d = assert(lead())
        assert(d.exit < 7000 and d.exitNext == 7000 and d.cost == 3000, d.exit)
        """)

    def test_three_lots_of_the_ending_give_no_row(self):
        run(RARE + """
        sword('the Whale', 3000); sword('the Whale', 9000); sword('the Whale', 9500); others(); fullScan()
        local d = lead()
        assert(not d or d.review ~= 'ending')
        """)

    def test_two_other_endings_are_too_few_to_compare_with(self):
        run(RARE + """
        sword('the Whale', 3000); sword('the Bear', 9000); sword('the Eagle', 10000); fullScan()
        assert(not lead())
        """)

    def test_an_item_with_no_other_ending_on_sale_gives_no_row(self):
        run(RARE + "sword('the Whale', 3000); fullScan() assert(not lead())")

    def test_more_than_half_of_their_price_gives_no_row(self):
        run(RARE + "sword('the Whale', 5001); others(); fullScan() assert(not lead())")

    def test_an_ending_asked_far_over_its_usual_price_counts_at_the_usual_one(self):
        run(RARE + """
        local history = F.Data.market(F.db, F.Engine.scope()).history
        for _, ending in ipairs({ 'the Bear', 'the Eagle', 'the Owl' }) do
            history[F.Util.key('gear', 20, 'Northern Shortsword of ' .. ending)] =
                { scan = { market = 4000, at = now - 86400 }, days = { { d = math.floor(now / 86400) - 1, m = 4000, n = 3 } } }
        end
        sword('the Whale', 3000); others(); fullScan()
        assert(not lead(), 'they are listed at 1g and usually go at 40s')
        """)

    def test_the_players_own_auction_of_the_ending_gives_no_row(self):
        run(RARE + """
        sword('the Whale', 3000); addAuction(20, 9000, 1, 'Me', 'Northern Shortsword of the Whale'); others()
        fullScan()
        assert(not lead())
        """)

    def test_the_smallest_resale_still_applies(self):
        run(RARE + "s.minProfit = 1000000 sword('the Whale', 3000); others(); fullScan() assert(not lead())")

    def test_retail_versions_of_an_item_are_not_endings(self):
        run(RARE + """
        F.AH.isRetail = function() return true end
        local g = { key = k, id = 20, kind = 'gear', rows = { { unit = 3000, qty = 1 } }, scope = F.Engine.scope() }
        local slice = { why = {}, reviews = D.reviewIndex(), endings = function() return { 9000, 10000, 12000 } end }
        D.evaluate(g, 1070, {}, now, slice)
        assert(not slice.reviews.flip[k])
        F.AH.isRetail = function() return false end
        D.evaluate(g, 1070, {}, now, slice)
        assert(slice.reviews.flip[k], 'the same auctions on WoW Forever')
        """)


class Review(unittest.TestCase):
    ROW = RARE + "sword('the Whale', 3000); others(); fullScan() assert(lead())\n"

    def test_it_is_never_a_deal_or_part_of_a_total(self):
        run(self.ROW + """
        assert(#D.list == 0 and not D.best('flip') and #T.runTargets() == 0 and not T.canBuy(lead()))
        UI.show('deals:flip'); UI.refresh()
        local found
        for _, d in ipairs(UI.dealSorted) do found = found or d.key == k end
        assert(found, 'listed on Resale')
        assert(not UI.dealExpected(lead(), now), 'no expected profit')
        """)

    def test_the_minimum_sale_chance_of_the_player_decides_whether_it_is_listed(self):
        run(self.ROW + """
        local function rows(page)
            UI.show(page); UI.refresh()
            for _, d in ipairs(UI.dealSorted) do if d.key == k then return true end end
            return false
        end
        local chance, approx = UI.dealSaleChance(lead(), now)
        assert(chance == M.ENDING_CHANCE and approx, 'what was counted for such auctions, as an estimate')
        for _, page in ipairs({ 'deals:flip', 'deals:all' }) do
            s.allMinSaleChance = 0.45
            assert(rows(page), page)
            s.allMinSaleChance = 0.6
            assert(not rows(page), page)
        end
        UI.show('deals:flip')
        local said
        for _, w in ipairs(widgets) do
            local text = w:IsVisible() and w.kind == 'FontString' and w:GetText()
            said = said or text and plain(text):find('1 below Minimum sale chance 60%', 1, true)
        end
        assert(said, 'the page says what it leaves out')
        """)

    def test_the_row_and_its_details_say_what_it_is(self):
        run(self.ROW + """
        assert(plain(UI.dealStateText(lead())) == 'Rare ending', UI.dealStateText(lead()))
        local text = plain(table.concat(UI.dealDetail(lead(), nil, nil, now), ' | '))
        for _, part in ipairs({ 'Rare ending', 'other endings of this item are listed at about 1g', 'a merchant pays 10s 70c',
            'the deposit of', '4 to 5 in 10' }) do
            assert(text:find(part, 1, true), part .. ' is missing in: ' .. text)
        end
        """)

    def test_a_check_keeps_the_row_while_the_price_holds_and_drops_it_after(self):
        run(self.ROW + """
        UI.show('deals:flip'); UI.selectDeal(k, true); answer(); UI.refresh()
        local d = assert(lead(), 'the check has the item alone and still knows the others')
        assert(d.checkedAt and d.siblingPrice == 10000 and d.review == 'ending')
        D.verifyCallback(k, { { unit = 8000, qty = 1 } }, true)
        assert(not lead())
        """)

    def test_it_is_bought_after_an_approval_and_a_click_of_its_own(self):
        run(self.ROW + """
        UI.show('deals:flip'); UI.selectDeal(k, true); answer(); UI.refresh()
        local approve = UI.approveVendor
        assert(approve:IsShown() and approve:IsEnabled() and not UI.buyButton:IsEnabled())
        approve:Click()
        assert(D.pending(k) and not T.op and not lastCall('PlaceBid'))
        now = now + 1; D.step(); answer(); UI.refresh()
        local d = assert(D.forPurchase(k, 'flip'), 'approved for one purchase')
        assert(d.cost == 3000 and d.lots[1].auctionID and not d.review)
        assert(#D.list == 0 and not D.best('flip'), 'still no deal')
        UI.buyButton:Click()
        assert(lastCall('PlaceBid') and lastCall('PlaceBid')[2] == d.lots[1].auctionID)
        """)

    def test_a_dearer_auction_is_not_approved(self):
        run(self.ROW + """
        UI.show('deals:flip'); UI.selectDeal(k, true); answer(); UI.refresh()
        assert(D.approveReview(k, 'flip'))
        for _, a in ipairs(auctions) do if a.buyout == 3000 then a.buyout = 3500 end end
        now = now + 1; D.step(); answer(); UI.refresh()
        assert(not D.forPurchase(k, 'flip'))
        """)

    def test_the_limits_of_a_resale_are_not_approved_away(self):
        run(self.ROW + """
        assert(#UI.common.reviewLimits(lead()) == 0, 'it misses no limit: it is only unproven')
        """)

    def test_other_leads_on_resale_stay_read_only(self):
        run(RARE + """
        addItem(500, 'Wool', 1050, 'commodity')
        addAuction(500, 1000, 1, 'A'); addAuction(500, 1500, 6, 'B')
        addAuction(500, 1550, 3, 'C'); addAuction(500, 1600, 12, 'D')
        s.minProfit, s.minROI = 50, 0.1
        fullScan()
        assert(D.review('c:500', 'flip').review == 'listings')
        UI.show('deals:flip'); UI.selectDeal('c:500', true); answer(); UI.refresh()
        assert(not D.approveReview('c:500', 'flip') and not UI.approveVendor:IsShown())
        assert(UI.buyButton:GetText() == 'Review only' and not UI.buyButton:IsEnabled())
        """)

    def test_classic_approves_it_with_its_one_button(self):
        lua = classic()
        lua.execute(RARE.replace("local F = ForeverFlip\n", "") + """
        auctions = {}
        sword('the Whale', 3000); others(); fullScan()
        UI.show('deals:flip'); UI.selectDeal(k, true); answer(); UI.refresh()
        assert(UI.buyButton:GetText() == 'Approve once' and UI.buyButton:IsEnabled(), UI.buyButton:GetText())
        """)


if __name__ == '__main__':
    unittest.main()
