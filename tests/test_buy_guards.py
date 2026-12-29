"""Two guards against stock the player is left with. A unique item is offered up to the number the
player can still carry. A stack no merchant has paid for yet can be tried with one unit."""

import unittest

from test_addon import CHECK_SETUP, run
from test_classic_ui import classic

# Item 40 is gear that is Unique in its tooltip; `tip(id, text)` gives any item such a line.
UNIQUE = CHECK_SETUP + '''
ITEM_UNIQUE, ITEM_UNIQUE_MULTIPLE = 'Unique', 'Unique (%d)'
ITEM_LIMIT_CATEGORY = 'Unique: %s (%d)'
F.db.settings.vendorMargin = 0
local tips = {}
local function tip(id, text) tips[id] = text end
C_TooltipInfo = { GetItemByID = function(id)
    return { lines = { { leftText = items[id] and items[id].name }, { leftText = tips[id] }, { type = 11, price = 1 } } }
end }
addItem(40, 'The Light and How to Swing It', 1000, 'gear')
addItem(41, 'Copper Rod', 1000, 'item')
addItem(42, 'Mana Agate', 100, 'commodity')
tip(40, 'Unique')
local function group(id, kind, rows)
    return { key = F.Util.key(kind, id, items[id].name), kind = kind, id = id, rows = rows, market = rows[1].unit }
end
local function light(rows)
    return group(40, 'gear', rows or { { unit = 400, qty = 1, auctionID = 1 }, { unit = 500, qty = 1, auctionID = 2 },
        { unit = 600, qty = 1, auctionID = 3 } })
end
local function vendorDeal(g) return D.evaluate(g, F.AH.vendorPrice(g.id), {}, now) end
'''


class UniqueItemTests(unittest.TestCase):
    def test_a_vendor_deal_takes_one_unit_of_a_unique_item(self):
        run(UNIQUE + '''local d = vendorDeal(light())
        assert(d.mode == 'vendor' and d.qty == 1 and d.cost == 400 and d.profit == 600, tostring(d.qty))
        assert(d.offer.qty == 1 and d.offer.cost == 400 and #d.offer.lots == 1, 'the row shows what can be bought')
        tip(40, nil)
        F.Trade.carryLimits = {}
        assert(vendorDeal(light()).qty == 3, 'the same lots of an ordinary item are all taken')''')

    def test_the_number_in_the_tooltip_is_the_limit(self):
        run(UNIQUE + '''tip(42, 'Unique (5)')
        local d = vendorDeal(group(42, 'commodity', { { unit = 40, qty = 3 }, { unit = 50, qty = 20 } }))
        assert(d.qty == 5 and d.cost == 3 * 40 + 2 * 50 and d.lots[2].qty == 2, tostring(d.qty))
        F.Trade.carryLimits = {}
        tip(42, 'Unique: Mana Gems (2)')
        assert(vendorDeal(group(42, 'commodity', { { unit = 40, qty = 9 } })).qty == 2)''')

    def test_unique_equipped_limits_only_what_is_worn(self):
        run(UNIQUE + '''tip(40, 'Unique-Equipped')
        C_Item.GetItemUniquenessByID = function() return true end
        assert(vendorDeal(light()).qty == 3)''')

    def test_the_item_call_answers_when_there_is_no_tooltip(self):
        run(UNIQUE + '''C_TooltipInfo = nil
        C_Item.GetItemUniquenessByID = function(id) return id == 40 end
        assert(vendorDeal(light()).qty == 1)
        F.Trade.carryLimits = {}
        C_Item.GetItemUniquenessByID = function() error('blocked') end
        assert(vendorDeal(light()).qty == 3, 'a call that fails limits nothing')''')

    def test_a_unit_in_the_bags_or_in_the_mail_leaves_no_room(self):
        run(UNIQUE + '''local g = light()
        putBag(0, 1, 40, 1)
        local d, why = vendorDeal(g)
        assert(not d and why == 'carried', tostring(why))
        bags[0][1] = nil
        assert(vendorDeal(g).qty == 1)
        -- Bought and still in the mailbox: a second one could not be taken out of it.
        F.Data.addPosition(F.Engine.char(), g.key, items[40].name, 1, 400, 'vendor', nil, now)
        assert(not vendorDeal(g))
        -- Up for sale it is not carried.
        T.owned = { { auctionID = 9, key = g.key, id = 40, qty = 1, price = 900 } }
        assert(vendorDeal(g).qty == 1)''')

    def test_a_resale_and_a_disenchant_take_one_too(self):
        run(UNIQUE + '''local M = F.Market
        local h = {}
        M.recordSales(h, { [9000] = 60 }, 24 * 3600, now); h.sales.pairs = 4
        local ctx = { kind = 'gear', budget = 1000000, history = h, market = 9000, now = now, settings = { minProfit = 1, minROI = 0 } }
        local rows = { { unit = 900, qty = 1 }, { unit = 1000, qty = 1 }, { unit = 9000, qty = 1 } }
        assert(M.evaluate(rows, ctx).qty == 2)
        ctx.most = 1
        local d = M.evaluate(rows, ctx)
        assert(not d or d.qty == 1 and d.exit < 1000, 'the lot left behind sets the price')
        ctx.most = 0
        assert(not M.evaluate(rows, ctx))
        F.Disenchant.value = function() return 50000 end
        assert(F.Disenchant.evaluate(rows, 40, 1000000).qty == 3)
        assert(F.Disenchant.evaluate(rows, 40, 1000000, nil, 1).qty == 1)
        assert(not F.Disenchant.evaluate(rows, 40, 1000000, nil, 0))''')

    def test_a_market_reset_needs_every_lot_so_a_unique_item_has_none(self):
        run(UNIQUE + '''local asks = 0
        F.Market.evaluateMedian = function(rows, ctx)
            asks = asks + 1
            if ctx.most then return nil, 'carried' end
            return { mode = 'flip', strategy = 'median', qty = 3, cost = 1500, exit = 9000, profit = 9000, lots = {} }
        end
        local g = light()
        local d, why = D.evaluateMedian(g, {}, now)
        assert(not d and why == 'carried' and asks == 2, tostring(why))''')

    def test_the_shopping_list_stops_at_the_limit(self):
        run(UNIQUE + '''tip(42, 'Unique (5)')
        local g = group(42, 'commodity', { { unit = 150, qty = 30 } })
        F.Shopping.add(g.key, 200, nil, 'Mana Agate')
        local d = D.route(vendorDeal(g), 'shop')
        assert(d and d.qty == 5 and d.cost == 750, tostring(d and d.qty))''')

    def test_the_least_profit_of_a_vendor_deal_counts_the_one_unit(self):
        run(UNIQUE + '''F.db.settings.vendorMinDeal = 1000
        assert(not vendorDeal(light()), 'three units pass 10 silver, the one that can be carried does not')''')

    def test_only_items_with_a_deal_have_their_tooltip_read(self):
        run(UNIQUE + '''tip(41, 'Unique')
        local read, asked = F.Compat.carryLimit, {}
        F.Compat.carryLimit = function(id) asked[id] = (asked[id] or 0) + 1; return read(id) end
        vendorDeal(group(41, 'item', { { unit = 5000, qty = 1, auctionID = 4 } }))
        assert(not asked[41], 'no lot under the merchant price: nothing to ask')
        for _ = 1, 3 do vendorDeal(light()) end
        assert(asked[40] == 1, 'read once: ' .. tostring(asked[40]))''')

    def test_buying_the_one_ends_the_deal(self):
        run(UNIQUE + '''for i = 1, 3 do addAuction(40, 300 + i * 100, 1) end
        fullScan()
        local key
        for _, d in ipairs(D.list) do if d.id == 40 then key = d.key; assert(d.qty == 1) end end
        assert(key, 'the scan found it')
        D.verify(key); answer(); run(0.1)
        local ok, why = T.buy(key, 'vendor')
        assert(ok, tostring(why))
        F.Data.addPosition(F.Engine.char(), key, items[40].name, 1, 400, 'vendor', nil, now)
        D.afterPurchase(T.op)
        assert(not D.get(key, 'all'), 'the next one could not be taken from the mail')''')

    def test_the_card_says_why_the_deal_stops_there(self):
        run(UNIQUE + '''local d = vendorDeal(light())
        local said = {}
        for _, row in ipairs(F.UI.common.dealTip('Buy', d, { now = now }).rows) do said[#said + 1] = tostring(row[1]) end
        said = table.concat(said, ' ')
        assert(said:find('you can carry 1 more', 1, true), said)''')


# The deal of 15 cloth under the merchant price, selected on To vendor and checked. `shift` holds the key.
TRY = CHECK_SETUP + '''local UI = F.UI
local shift = false
IsShiftKeyDown = function() return shift end
fullScan()
UI.show('deals:vendor')
UI.selectDeal('c:10'); if D.search then answer() end
run(0.1); UI.refresh()
local function deal() return D.forPurchase('c:10', 'vendor') end
local function asked()
    local c = lastCall('StartCommoditiesPurchase')
    return c and c[3]
end
local function page()
    return (table.concat(UI.dealDetail(deal(), nil, {}, now), ' | '):gsub('|c%x%x%x%x%x%x%x%x', ''):gsub('|r', ''))
end
local BUY, SELL = 'Shift-click Buy', 'sell it to a merchant before'
'''


class TestBuyTests(unittest.TestCase):
    def both(self, code):
        run(TRY + code)
        lua = classic()
        lua.execute(TRY.replace(CHECK_SETUP, '''local F=ForeverFlip;local D,T=F.Deals,F.Trade
        F.db.settings.sniper=false;F.db.settings.autoVerify=false
        ''') + code)

    def test_the_page_suggests_one_unit_until_a_merchant_has_paid(self):
        self.both('''assert(page():find(BUY, 1, true), page())
        F.db.vendorSeen[10] = { p = 100, t = now, c = 100 }
        assert(not page():find(BUY, 1, true), page())''')

    def test_shift_click_asks_for_one_unit_and_the_next_click_buys_it(self):
        self.both('''shift = true
        UI.buyButton:Click()
        assert(asked() == 1, tostring(asked()))
        assert(deal().qty == 1 and deal().cost == 60 and deal().offer.qty == 15, 'the offer stays whole')
        shift = false
        fire('COMMODITY_PRICE_UPDATED', 60, 60)
        UI.refresh(); run(1)
        UI.buyButton:Click()
        local c = lastCall('ConfirmCommoditiesPurchase')
        assert(c and c[3] == 1, tostring(c and c[3]))''')

    def test_a_plain_click_still_buys_the_whole_offer(self):
        self.both('''UI.buyButton:Click()
        assert(asked() == 15 and deal().qty == 15, tostring(asked()))''')

    def test_cancel_gives_the_whole_offer_back(self):
        self.both('''shift = true
        UI.buyButton:Click()
        assert(deal().qty == 1)
        shift = false
        T.cancel(); UI.refresh()
        assert(deal().qty == 15 and deal().cost == 900, tostring(deal().qty))
        UI.buyButton:Click()
        assert(asked() == 15)''')

    def test_shift_click_never_confirms_the_whole_offer(self):
        self.both('''UI.buyButton:Click()
        fire('COMMODITY_PRICE_UPDATED', 60, 900)
        UI.refresh(); run(1)
        shift = true
        UI.buyButton:Click()
        assert(not lastCall('ConfirmCommoditiesPurchase'), 'the quote of 15 is not what was asked for')
        assert(T.op and T.op.qty == 1 and asked() == 1, tostring(asked()))''')

    def test_a_unit_in_hand_is_to_be_sold_first(self):
        self.both('''putBag(0, 1, 10, 1)
        assert(page():find(SELL, 1, true) and not page():find(BUY, 1, true), page())''')

    def test_the_wallet_note_is_not_shown_for_a_chosen_single_unit(self):
        self.both('''shift = true
        UI.buyButton:Click()
        assert(not page():find('the money covers', 1, true), page())''')

    def test_items_bought_one_auction_a_click_need_no_suggestion(self):
        run(TRY + '''local gear
        for _, d in ipairs(D.list) do if d.kind == 'gear' and d.mode == 'vendor' then gear = d end end
        assert(gear and not D.testBuy(gear))
        local cloth = deal()
        cloth.refused = true
        assert(not D.testBuy(cloth), 'a refusal has its own warning')''')

    def test_a_resale_ignores_the_key(self):
        run(TRY + '''shift = true
        local d = deal()
        d.mode, d.risk, d.lots = 'flip', 0, { { unit = 60, qty = 15 } }
        T.buy('c:10', 'flip', true)
        assert(asked() == 15, tostring(asked()))''')

    def test_the_hover_of_buy_says_it_too(self):
        run(TRY + '''local said = {}
        local card = UI.common.dealTip('Buy', deal(), { now = now })
        for _, row in ipairs(card.rows) do said[#said + 1] = tostring(row[1]) end
        said = table.concat(said, ' ')
        assert(said:find(BUY, 1, true), said)''')


class RecheckTests(unittest.TestCase):
    def test_units_that_came_into_the_bags_count_at_the_click(self):
        for step in ('buy', 'confirm'):
            with self.subTest(step=step):
                run(UNIQUE + f'''tip(42, 'Unique (5)'); addAuction(42, 150, 30)
                local T, key = F.Trade, 'c:42'
                F.Shopping.add(key, 200, nil, 'Mana Agate')
                D.verify(key); run(0.1); answer()
                assert(D.forPurchase(key, 'shop').qty == 5)
                local function got() putBag(0, 1, 42, 3); fire('BAG_UPDATE_DELAYED') end
                local ok, why
                if '{step}' == 'buy' then
                    got()
                    ok, why = T.buy(key, 'shop')
                else
                    assert(T.buy(key, 'shop')); fire('COMMODITY_PRICE_UPDATED', 150, 750)
                    got(); now = now + 1
                    ok, why = T.confirm()
                end
                assert(not ok and why == 'carry_limit', tostring(why))
                assert(not lastCall('ConfirmCommoditiesPurchase'))''')


if __name__ == '__main__':
    unittest.main()
