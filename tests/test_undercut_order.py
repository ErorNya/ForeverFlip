"""Selling > Undercuts: the steps of a buy out, the price on its button and the ways it ends."""

import unittest

from test_classic_ui import classic
from test_ui_pages import UNDERCUTS, run

# `cloth` is an undercut commodity (2 units of a rival at 2g), its price just read by a search.
ORDER = UNDERCUTS + r'''
local function open(id)
    for _, r in ipairs(shownRows(UI.undercutTable)) do
        if r.plan.auction.auctionID == id then r:Click() end
    end
    UI.refresh()
end
local function cloth(n, id, name)
    undercut(n, id, name, 'commodity')
    T.prices['c:' .. id].rows = { { unit = 20000, qty = 2 } }
    addAuction(id, 20000, 2, 'Rival')
end
local function listed()
    fire('OWNED_AUCTIONS_UPDATED')
    UI.show('undercuts'); UI.refresh()
end
-- The check the order asked for, answered.
local function checked()
    for _ = 1, 40 do if D.search then break end run(0.1) end
    assert(D.search, 'a check is on its way')
    answer(); run(0.1); UI.refresh()
end
local function caption() return UI.fightNext:GetText() end
local function step() UI.fightNext:Click(); UI.refresh() end
local function shows(part) assert(caption():find(part, 1, true), caption()) end
local function gone(id)
    for i = #auctions, 1, -1 do if auctions[i].item == id then table.remove(auctions, i) end end
end
local function spent() return count('PlaceBid') + count('ConfirmCommoditiesPurchase') end
'''


class CommodityOrderTests(unittest.TestCase):
    def test_a_price_just_read_needs_one_more_click_and_nothing_is_bought_before_it(self):
        run(ORDER + r'''cloth(1, 901, 'Wool'); listed(); open(101)
        UI.fightButtons.buyout:Click(); UI.refresh()
        assert(lastCall('StartCommoditiesPurchase')[2] == 901 and lastCall('StartCommoditiesPurchase')[3] == 2)
        assert(not D.pending('c:901'), 'no second search for a price just read')
        shows('Asking the price'); assert(not UI.fightNext:IsEnabled())
        run(1); fire('COMMODITY_PRICE_UPDATED', 20000, 40000); UI.refresh()
        shows('Confirm 4g'); assert(UI.fightNext:IsEnabled() and spent() == 0)
        run(1); step()
        assert(count('ConfirmCommoditiesPurchase') == 1)
        shows('Buying'); assert(not UI.fightNext:IsEnabled())
        fire('COMMODITY_PURCHASE_SUCCEEDED'); UI.refresh()
        assert(not T.fightOrder and not F.Shopping.orderEntry('c:901'), 'the order is done')
        shows('Answer next')''')

    def test_an_old_price_is_checked_before_it_is_asked_for(self):
        run(ORDER + r'''cloth(1, 901, 'Wool')
        T.prices['c:901'].at = now - F.Deals.FRESH - 60
        listed(); open(101)
        UI.fightButtons.buyout:Click(); UI.refresh()
        assert(count('StartCommoditiesPurchase') == 0)
        shows('Checking'); assert(not UI.fightNext:IsEnabled())
        checked()
        shows('Buy 2 for 4g'); assert(UI.fightNext:IsEnabled())
        run(1); step()
        assert(count('StartCommoditiesPurchase') == 1); shows('Asking the price')
        fire('COMMODITY_PRICE_UPDATED', 20000, 40000); run(1); UI.refresh()
        shows('Confirm 4g'); assert(spent() == 0)''')

    def test_a_price_that_only_the_scan_saw_or_nobody_answered_is_checked(self):
        for mark in ('scan', 'silent'):
            with self.subTest(mark):
                run(ORDER + r'''cloth(1, 901, 'Wool'); T.prices['c:901'].%s = true
                listed(); open(101)
                UI.fightButtons.buyout:Click(); UI.refresh()
                assert(count('StartCommoditiesPurchase') == 0); shows('Checking')''' % mark)

    def test_a_dearer_price_is_refused_and_read_again(self):
        run(ORDER + r'''cloth(1, 901, 'Wool'); listed(); open(101)
        UI.fightButtons.buyout:Click()
        gone(901); addAuction(901, 22000, 2, 'Rival')
        fire('COMMODITY_PRICE_UPDATED', 22000, 44000); UI.refresh()
        assert(not T.op and T.fightOrder and spent() == 0)
        checked()
        shows('Buy 2 for 4g 40s')
        assert(T.fightPlans()[1].cheapest == 22000, 'the table shows the price just read')''')

    def test_the_second_click_of_a_double_click_does_not_confirm(self):
        run(ORDER + r'''cloth(1, 901, 'Wool'); listed(); open(101)
        UI.fightButtons.buyout:Click(); fire('COMMODITY_PRICE_UPDATED', 20000, 40000); UI.refresh()
        step(); step()
        assert(spent() == 0, 'the price has to be on the screen first')
        run(1); step(); step()
        assert(count('ConfirmCommoditiesPurchase') == 1)''')

    def test_the_click_after_the_last_one_answers_no_other_auction(self):
        run(ORDER + r'''cloth(1, 901, 'Wool'); undercut(2, 902, 'Yew Staff'); listed(); open(101)
        UI.fightButtons.buyout:Click(); fire('COMMODITY_PRICE_UPDATED', 20000, 40000); run(1); UI.refresh(); step()
        fire('COMMODITY_PURCHASE_SUCCEEDED'); UI.refresh(); shows('Answer next')
        T.wayReady = function() return true end
        UI.refresh(); assert(UI.fightNext:IsEnabled())
        local answered = 0
        T.fightNext = function() answered = answered + 1 end
        step(); assert(answered == 0, 'it was meant for the purchase')
        run(1); UI.refresh(); step(); assert(answered == 1)''')


class ItemOrderTests(unittest.TestCase):
    def test_one_auction_a_click_and_never_on_the_first(self):
        run(ORDER + r'''undercut(1, 901, 'Cloak')
        T.prices['i:901'].rows = { { unit = 20000, qty = 1 }, { unit = 20500, qty = 1 } }
        local a, b = addAuction(901, 20000, 1, 'Rival'), addAuction(901, 20500, 1, 'Other')
        listed(); F.Deals.verify('i:901'); checked(); run(1)
        open(101); UI.fightButtons.buyout:Click(); UI.refresh()
        assert(spent() == 0, 'the lots are known, and still nothing is bought')
        checked()
        shows('Buy 1 for 2g')
        local tiles = UI.fightCard.order.tiles
        assert(tiles[1].value:GetText() == '2' and tiles[3].value:GetText() == F.Util.tileMoney(40500),
            'both auctions, although they differ in price: ' .. tiles[1].value:GetText())
        step(); assert(spent() == 0, 'a double click')
        run(1); step()
        assert(spent() == 1 and lastCall('PlaceBid')[2] == a.id); shows('Buying')
        step(); assert(spent() == 1)
        fire('AUCTION_HOUSE_PURCHASE_COMPLETED', a.id); run(0.1); UI.refresh()
        assert(UI.fightCard.order.tiles[1].sub:GetText():find('1 of 2', 1, true),
            UI.fightCard.order.tiles[1].sub:GetText())
        shows('Buy 1 for 2g 5s'); run(1); step()
        assert(spent() == 2 and lastCall('PlaceBid')[2] == b.id)
        fire('AUCTION_HOUSE_PURCHASE_COMPLETED', b.id); UI.refresh()
        assert(not T.fightOrder)''')


class EndedOrderTests(unittest.TestCase):
    def test_cancel_ends_it_at_every_step(self):
        for name, before in {
            'checking': "T.prices['c:901'].at = now - 500; UI.refresh(); UI.fightButtons.buyout:Click()",
            'ready': "T.prices['c:901'].at = now - 500; UI.refresh(); UI.fightButtons.buyout:Click(); checked()",
            'asking': "UI.fightButtons.buyout:Click()",
            'priced': "UI.fightButtons.buyout:Click(); fire('COMMODITY_PRICE_UPDATED', 20000, 40000)",
        }.items():
            with self.subTest(name):
                run(ORDER + r'''cloth(1, 901, 'Wool'); undercut(2, 902, 'Yew Staff'); listed(); open(101)
                ''' + before + r'''; UI.refresh()
                assert(T.fightOrder and UI.fightCancel:IsShown() and UI.fightCancel:IsEnabled())
                UI.fightCancel:Click(); UI.refresh()
                assert(not T.fightOrder and not T.op and not F.Shopping.orderEntry('c:901'))
                local d = D.forPurchase('c:901', 'shop')
                assert(not (d and d.order), 'no deal is left of it')
                assert(not UI.fightCancel:IsShown() and UI.fightButtons.buyout:IsShown())
                assert(not (T.waiting and T.waiting[101]), 'the auction still asks for an answer')
                if D.search then answer() end
                open(102); run(8); UI.refresh()
                assert(UI.fightButtons.buyout:IsEnabled(), 'another item can be bought out')
                assert(spent() == 0)''')

    def test_a_purchase_on_its_way_cannot_be_cancelled(self):
        run(ORDER + r'''cloth(1, 901, 'Wool'); listed(); open(101)
        UI.fightButtons.buyout:Click(); fire('COMMODITY_PRICE_UPDATED', 20000, 40000); run(1); UI.refresh(); step()
        assert(not UI.fightCancel:IsEnabled())
        local ok, why = T.fightOrderCancel()
        assert(not ok and why == 'busy' and T.fightOrder and T.op.state == 'awaiting')''')

    def test_the_order_ends_when_the_cheaper_units_are_gone(self):
        run(ORDER + r'''cloth(1, 901, 'Wool'); undercut(2, 902, 'Yew Staff')
        T.prices['c:901'].at = now - 500; listed(); open(101)
        UI.fightButtons.buyout:Click(); gone(901); addAuction(901, 30000, 5, 'Rival'); checked()
        assert(not T.fightOrder and not F.Shopping.orderEntry('c:901'))
        assert(F.Engine.message == 'fight_gone', tostring(F.Engine.message))
        open(102); run(8); UI.refresh()
        assert(UI.fightButtons.buyout:IsEnabled(), 'another item can be bought out')''')

    def test_units_the_limits_forbid_keep_the_order(self):
        run(ORDER + r'''cloth(1, 901, 'Wool'); T.prices['c:901'].at = now - 500; listed(); open(101)
        UI.fightButtons.buyout:Click(); money = 100; checked()
        assert(T.fightOrder); shows('Check again')
        assert(UI.fightBar.text:GetText():find('limits', 1, true), UI.fightBar.text:GetText())
        run(8); UI.refresh(); assert(UI.fightNext:IsEnabled())
        money = 1000000; step(); checked(); shows('Buy 2 for 4g')''')

    def test_a_check_without_an_answer_can_be_sent_again(self):
        run(ORDER + r'''cloth(1, 901, 'Wool'); T.prices['c:901'].at = now - 500; F.Scan.last.at = now - 900
        listed(); open(101)
        UI.fightButtons.buyout:Click(); run(90); UI.refresh()
        assert(T.fightOrder and not D.pending('c:901')); shows('Check again')
        step(); assert(D.pending('c:901')); checked(); shows('Buy 2 for 4g')''')


class OpenRowTests(unittest.TestCase):
    def test_another_row_only_leads_back_to_the_order(self):
        run(ORDER + r'''cloth(1, 901, 'Wool'); undercut(2, 902, 'Yew Staff'); listed(); open(101)
        UI.fightButtons.buyout:Click(); fire('COMMODITY_PRICE_UPDATED', 20000, 40000); run(1); UI.refresh()
        assert(UI.fightCard.order:IsShown() and not UI.fightCard.answers:IsShown())
        open(102)
        assert(not UI.fightCard.order:IsShown() and UI.fightCard.answers:IsShown() and not UI.fightCancel:IsShown())
        assert(not UI.fightButtons.buyout:IsEnabled(), 'one buy out runs at a time')
        assert(not caption():find('4g', 1, true), caption())
        step(); assert(spent() == 0 and UI.fightSelected == 101, 'back to it, nothing bought')
        shows('Confirm 4g')
        UI.fightCard.close:Click(); UI.refresh()
        assert(UI.fightCard.prompt:IsShown() and not UI.fightCard.order:IsVisible())
        step(); assert(spent() == 0 and UI.fightSelected == 101); shows('Confirm 4g')
        step(); assert(count('ConfirmCommoditiesPurchase') == 1)''')

    def test_answer_next_opens_the_auction_it_buys_out(self):
        run(ORDER + r'''undercut(1, 902, 'Yew Staff'); cloth(2, 901, 'Wool'); listed(); open(101)
        T.fightPlan = (function(old) return function(a)
            local p = old(a)
            if p then p.verdict = a.auctionID == 102 and 'buyout' or 'wait' end
            return p
        end end)(T.fightPlan)
        UI.refresh(); step()
        assert(T.fightOrder.auctionID == 102 and UI.fightSelected == 102)
        shows('Asking the price')''')

    def test_a_raise_keeps_the_page_open_after_its_auction_left_the_list(self):
        run(ORDER + r'''undercut(1, 901, 'Wool', 'commodity')
        T.prices['c:901'].rows = { { unit = 20000, qty = 2 }, { unit = 40000, qty = 1 } }
        addAuction(901, 20000, 2, 'Rival'); addAuction(901, 40000, 1, 'Other')
        listed(); open(101)
        local cancel = C_AuctionHouse.CancelAuction
        C_AuctionHouse.CancelAuction = function(id) throttleReady = false; return cancel(id) end
        UI.fightButtons.raise:Click(); UI.refresh()
        assert(lastCall('CancelAuction')[2] == 101 and #T.fightPlans() == 0)
        assert(UI.fightCard:IsShown() and UI.fightCard.order:IsShown() and UI.fightNext:IsShown(), 'the order goes on')
        assert(UI.fightCard.title:GetText():find('Wool', 1, true), UI.fightCard.title:GetText())
        throttleReady = true; run(8); UI.refresh()
        shows('Buy 2 for 4g'); step(); assert(count('StartCommoditiesPurchase') == 1)
        fire('COMMODITY_PRICE_UPDATED', 20000, 40000); run(1); UI.refresh(); step()
        fire('COMMODITY_PURCHASE_SUCCEEDED'); UI.refresh()
        assert(not T.fightOrder and not UI.fightCard:IsShown() and not UI.fightNext:IsShown())''')

    def test_one_order_at_a_time(self):
        run(ORDER + r'''cloth(1, 901, 'Wool'); cloth(2, 902, 'Silk')
        T.prices['c:902'].rows[2] = { unit = 40000, qty = 1 }
        listed(); open(101); UI.fightButtons.buyout:Click(); T.cancel()
        open(102); assert(not UI.fightButtons.raise:IsEnabled())
        local plan
        for _, p in ipairs(T.fightPlans()) do if p.key == 'c:902' then plan = p end end
        assert(plan.raise and not plan.raise.blocked)
        for _, id in ipairs({ 'raise', 'buyout' }) do
            local ok, why = T.fight(plan, id)
            assert(not ok and why == 'busy', tostring(why))
        end
        assert(T.fightOrder.key == 'c:901' and not lastCall('CancelAuction'))''')


class OrderPriceTests(unittest.TestCase):
    def test_the_price_stands_in_the_panel_and_not_in_the_status_line(self):
        run(ORDER + r'''cloth(1, 901, 'Wool'); undercut(2, 902, 'Yew Staff'); listed(); open(101)
        UI.fightButtons.buyout:Click(); fire('COMMODITY_PRICE_UPDATED', 20000, 39000); UI.refresh()
        local tiles = UI.fightCard.order.tiles
        assert(tiles[1].value:GetText() == '2' and tiles[3].value:GetText() == F.Util.tileMoney(39000))
        assert(tiles[3].label:GetText():lower() == 'final total', tiles[3].label:GetText())
        assert(tiles[4].value:GetText() == F.Util.tileMoney(25000))
        assert(not UI.status:GetText():find('Total', 1, true), UI.status:GetText())
        open(102); assert(UI.status:GetText():find('Total', 1, true), 'nothing else on the page says it')
        open(101); assert(not UI.status:GetText():find('Total', 1, true))
        UI.show('auctions'); UI.refresh()
        assert(UI.status:GetText():find('Total', 1, true), 'other pages keep it')''')

    def test_the_units_being_bought_out_are_not_announced_as_a_new_deal(self):
        run(ORDER + r'''cloth(1, 901, 'Wool'); T.prices['c:901'].at = now - 500; listed(); open(101)
        local told = {}
        F.Engine.listen('dealNotice', function(name) told[#told + 1] = name end)
        F.Log.sound = function(name) told[#told + 1] = name end
        UI.fightButtons.buyout:Click(); checked(); shows('Buy 2 for 4g')
        assert(#told == 0, tostring(told[1]))''')


class ClassicOrderTests(unittest.TestCase):
    def test_the_buy_out_button_names_each_step(self):
        classic().execute(ORDER + r'''cloth(1, 901, 'Wool'); undercut(2, 902, 'Yew Staff'); listed(); open(101)
        local b = UI.fightButtons.buyout
        assert(b:GetText() == 'buy out' and not UI.fightCancel:IsShown(), b:GetText())
        b:Click(); UI.refresh()
        assert(b:GetText():find('Asking the price', 1, true) and not b:IsEnabled(), b:GetText())
        fire('COMMODITY_PRICE_UPDATED', 20000, 40000); run(1); UI.refresh()
        assert(b:GetText():find('Confirm 4g', 1, true) and b:IsEnabled(), b:GetText())
        assert(UI.fightBox.full():find('Confirm', 1, true), UI.fightBox.full())
        open(102); assert(b:GetText() == 'buy out' and not b:IsEnabled())
        UI.fightNext:Click(); UI.refresh()
        assert(spent() == 0 and UI.fightSelected == 101, 'Answer next leads back to it')
        UI.fightCancel:Click(); UI.refresh()
        assert(not T.fightOrder and not T.op and b:GetText() == 'buy out' and not UI.fightCancel:IsShown())
        run(8); UI.refresh(); b:Click(); fire('COMMODITY_PRICE_UPDATED', 20000, 40000); run(1); UI.refresh(); b:Click()
        assert(count('ConfirmCommoditiesPurchase') == 1)''')


if __name__ == '__main__':
    unittest.main()
