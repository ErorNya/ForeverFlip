"""An item sold to a merchant and bought back returns to the stock as it left it, and its sale leaves the books."""

import unittest
from itertools import permutations

from test_addon import SETUP, run

# The merchant's buyback list, and a server that answers after the call: `ask` is what BuybackItem was called for.
SHOP = SETUP + '''local F, D, T, V = ForeverFlip, ForeverFlip.Data, ForeverFlip.Trade, ForeverFlip.Merchant
local c, DAY = F.Engine.char(), 86400
local list, ask, room = {}, nil, true
GetNumBuybackItems = function() return #list end
GetBuybackItemLink = function(i) return list[i] and list[i].link end
GetBuybackItemInfo = function(i)
    local b = list[i]
    if b then return 'item', nil, b.price, b.qty end
end
BuybackItem = function(i) ask = i end
local function stock(qty, cost, mode, exit, at)
    return D.addPosition(c, 'c:10', 'Linen Cloth', qty, cost, mode or 'flip', exit, at or now - 3 * DAY)
end
local function sold(id, qty, price)
    list[#list + 1] = { link = link(id), price = price, qty = qty }
    if #list > 12 then table.remove(list, 1) end
    money = money + price
end
local function sell(slot, price)
    local v = bags[0][slot]
    bags[0][slot] = nil
    sold(v.itemID, v.stackCount, price)
    fire('PLAYER_MONEY'); fire('MERCHANT_UPDATE'); fire('BAG_UPDATE_DELAYED')
end
local answer = {
    money = function(b) money = money - b.price; fire('PLAYER_MONEY') end,
    list = function(b, i) table.remove(list, i); fire('MERCHANT_UPDATE') end,
    bags = function(b, i, slot)
        putBag(0, slot, tonumber(b.link:match('item:(%d+)')), b.qty)
        fire('BAG_UPDATE_DELAYED')
    end,
}
local function deliver(slot, order)
    local i = ask
    local b = list[i]
    ask = nil
    for _, what in ipairs(order or { 'money', 'list', 'bags' }) do answer[what](b, i, slot) end
end
local function sales()
    local n = 0
    for _, e in ipairs(c.journal) do n = n + (e.kind == 'vendor' and 1 or 0) end
    return n
end
enableHooks()
V.hooked = nil
V.hook()
MerchantFrame:Show()
fire('MERCHANT_SHOW')
'''


class BuybackTests(unittest.TestCase):
    def test_the_units_return_as_they_left(self):
        run(SHOP + '''stock(5, 500, 'flip', 400)
        D.addCost(c, 'c:10', 50, now - DAY, 5)
        local since = c.positions['c:10'].since
        putBag(0, 1, 10, 5)
        sell(1, 300)
        assert(not c.positions['c:10'] and sales() == 1, 'the sale is booked')
        BuybackItem(1)
        assert(not c.positions['c:10'], 'not in the bags yet')
        deliver(1)
        local p = c.positions['c:10']
        assert(p and p.qty == 5 and p.cost == 550 and p.lost == 50, p and p.cost)
        assert(p.mode == 'flip' and p.exit == 400 and p.since == since and p.strategy == 'flip' and p.bought == since)
        assert(p.name == 'Linen Cloth' and D.paidEach(c, 'c:10') == 100)''')

    def test_the_sale_leaves_the_books(self):
        run(SHOP + '''stock(5, 500)
        local before = c.stats['c:10'].lastSale
        putBag(0, 1, 10, 5)
        sell(1, 300)
        BuybackItem(1); deliver(1)
        local s, d, lot = c.stats['c:10'], D.daily(c)[math.floor(now / DAY)], D.lots(c)[1]
        assert(sales() == 0, 'no sale in the journal')
        assert(s.sold == 0 and s.earned == 0 and s.profit == 0 and s.days == 0 and s.lastSale == before, s.days)
        assert(s.bought == 5 and s.spent == 500, 'it is no purchase')
        for k, v in pairs(d) do assert(v == 0, k .. ' ' .. v) end
        assert(#c.lots == 1 and lot.left == 5 and lot.sold == 0 and lot.received == 0 and not lot.soldAt)
        assert(#lot.events == 1 and lot.events[1].kind == 'buy')''')

    def test_the_answer_comes_in_any_order(self):
        for order in permutations(('money', 'list', 'bags')):
            with self.subTest(order=order):
                run(SHOP + '''stock(5, 500); putBag(0, 1, 10, 5); sell(1, 300)
                BuybackItem(1); deliver(1, { '%s', '%s', '%s' })
                assert(c.positions['c:10'].qty == 5 and sales() == 0)
                fire('MERCHANT_UPDATE'); fire('BAG_UPDATE_DELAYED'); fire('MERCHANT_CLOSED')
                assert(c.positions['c:10'].qty == 5 and sales() == 0)''' % order)

    def test_a_refused_buyback_changes_nothing(self):
        run(SHOP + '''stock(5, 500); putBag(0, 1, 10, 5); sell(1, 300)
        BuybackItem(1) -- no money or no room: the client only shows an error
        now = now + V.BUY_WAIT + 1; putBag(0, 2, 10, 5); fire('BAG_UPDATE_DELAYED')
        assert(not c.positions['c:10'] and sales() == 1, 'units that come later are other units')''')

    def test_the_row_clicked_decides_the_item(self):
        run(SHOP + '''stock(5, 500)
        D.addPosition(c, 'i:30', 'Linen Bag', 1, 1000, 'flip', nil, now - DAY)
        putBag(0, 1, 10, 5); putBag(0, 2, 30, 1)
        sell(1, 300); sell(2, 2000)
        BuybackItem(2); deliver(2)
        assert(c.positions['i:30'].qty == 1 and c.positions['i:30'].cost == 1000 and sales() == 1)
        assert(not c.positions['c:10'], 'the other one is still sold')
        BuybackItem(1); deliver(1)
        assert(c.positions['c:10'].qty == 5 and sales() == 0)''')

    def test_a_stack_sold_by_the_button_returns_too(self):
        run(SHOP + '''stock(5, 200, 'vendor')
        putBag(0, 1, 10, 5)
        C_Container.UseContainerItem = function(bag, slot)
            sold(10, bags[bag][slot].stackCount, 500); bags[bag][slot] = nil
        end
        T.sellAllToVendor()
        for _ = 1, 100 do
            fire('MERCHANT_UPDATE'); fire('BAG_UPDATE_DELAYED'); run(0.1)
            if not T.sellingToVendor() then break end
        end
        assert(not c.positions['c:10'] and sales() == 1, 'sold by the button')
        BuybackItem(1); deliver(1)
        local p = c.positions['c:10']
        assert(p and p.qty == 5 and p.cost == 200 and p.mode == 'vendor' and sales() == 0)''')

    def test_one_of_two_stacks(self):
        run(SHOP + '''stock(10, 1000)
        putBag(0, 1, 10, 4); putBag(0, 2, 10, 6)
        sell(1, 240); sell(2, 360)
        BuybackItem(1); deliver(1)
        local p, s = c.positions['c:10'], c.stats['c:10']
        assert(p.qty == 4 and p.cost == 400, p.cost)
        assert(s.sold == 6 and s.earned == 360 and s.profit == -240, s.sold .. ' ' .. s.earned .. ' ' .. s.profit)
        local units, amount = 0, 0
        for _, e in ipairs(c.journal) do
            if e.kind == 'vendor' then units, amount = units + e.qty, amount + e.amount end
        end
        assert(units == 6 and amount == 360, units .. ' for ' .. amount)
        assert(c.lots[1].left == 4 and c.lots[1].sold == 6 and c.lots[1].received == 360)''')

    def test_the_price_tells_two_sales_of_one_item_apart(self):
        # Damaged gear sells for less than the same piece in good repair.
        run(SHOP + '''D.addPosition(c, 'i:30', 'Linen Bag', 2, 1000, 'flip', nil, now - DAY)
        putBag(0, 1, 30, 1); putBag(0, 2, 30, 1)
        sell(1, 2000); sell(2, 700)
        BuybackItem(1); deliver(1)
        local e, s = c.journal[#c.journal], c.stats['i:30']
        assert(sales() == 1 and e.amount == 700 and s.earned == 700 and s.profit == 200, e.amount)
        assert(c.positions['i:30'].qty == 1 and c.positions['i:30'].cost == 500)''')

    def test_a_part_of_one_sale(self):
        # Two stacks the list did not show apart are one sale (a full list of the same stacks).
        run(SHOP + '''stock(6, 600); putBag(0, 1, 10, 6)
        for _ = 1, 12 do sold(10, 2, 120) end
        fire('MERCHANT_SHOW')
        putBag(0, 1, 10, 2); money = money + 240; fire('MERCHANT_UPDATE')
        assert(sales() == 1 and c.journal[#c.journal].qty == 4, 'one entry for four')
        BuybackItem(12); deliver(2)
        local p, s, e = c.positions['c:10'], c.stats['c:10'], c.journal[#c.journal]
        assert(p.qty == 4 and p.cost == 400 and p.since == now - 3 * DAY, p.qty)
        assert(e.kind == 'vendor' and e.qty == 2 and e.amount == 120 and e.profit == -80, e.qty .. ' ' .. e.amount)
        assert(s.sold == 2 and s.earned == 120 and s.profit == -80 and math.abs(s.days - 6) < 0.01, s.days)
        local d, lot = D.daily(c)[math.floor(now / DAY)], c.lots[1]
        assert(d.sales == 1 and d.earned == 120 and d.cost == 200 and d.profit == -80 and d.vendor == -80)
        assert(lot.left == 4 and lot.sold == 2 and lot.received == 120 and lot.soldAt)
        assert(lot.events[2].kind == 'vendor' and lot.events[2].qty == 2 and lot.events[2].amount == 120)
        BuybackItem(11); deliver(3)
        assert(p.qty == 6 and p.cost == 600 and sales() == 0 and s.sold == 0 and s.days < 0.01)''')

    def test_units_bought_in_between_keep_their_price(self):
        run(SHOP + '''stock(5, 500, 'flip', 400); putBag(0, 1, 10, 5); sell(1, 300)
        local since = now - 3 * DAY
        stock(5, 1000, 'vendor', 90, now)
        BuybackItem(1); deliver(1)
        local p = c.positions['c:10']
        assert(p.qty == 10 and p.cost == 1500 and p.mode == 'vendor' and p.exit == 90, p.cost)
        assert(p.since == since, 'the older units have waited longer')
        assert(c.lots[1].left == 5 and c.lots[2].left == 5)''')

    def test_a_purchase_split_over_two_lots(self):
        run(SHOP + '''stock(3, 300, 'flip', nil, now - 3 * DAY); stock(4, 800, 'flip', nil, now - DAY)
        putBag(0, 1, 10, 7); sell(1, 700)
        assert(c.lots[1].sold == 3 and c.lots[2].sold == 4)
        BuybackItem(1); deliver(1)
        assert(c.positions['c:10'].cost == 1100)
        assert(c.lots[1].left == 3 and c.lots[2].left == 4 and c.lots[1].received + c.lots[2].received == 0)''')

    def test_looted_units_of_the_stack_stay_out_of_the_stock(self):
        run(SHOP + '''stock(2, 200); putBag(0, 1, 10, 5); sell(1, 300)
        assert(c.journal[#c.journal].qty == 2, 'only the stock is a sale')
        BuybackItem(1); deliver(1)
        assert(c.positions['c:10'].qty == 2 and c.positions['c:10'].cost == 200 and sales() == 0)''')

    def test_a_stack_brings_back_only_what_it_took(self):
        # Six in stock: the first stack was five of them, the second one of them and two looted ones.
        run(SHOP + '''stock(6, 600); putBag(0, 1, 10, 5); putBag(0, 2, 10, 3)
        sell(1, 500); now = now + 1; sell(2, 300)
        BuybackItem(2); deliver(2)
        local p, s = c.positions['c:10'], c.stats['c:10']
        assert(p.qty == 1 and p.cost == 100 and s.sold == 5 and s.earned == 500 and c.lots[1].left == 1, p.qty)''')

    def test_the_row_clicked_decides_the_sale(self):
        run(SHOP + '''D.addPosition(c, 'i:30', 'Linen Bag', 1, 1000, 'flip', nil, now - DAY)
        putBag(0, 1, 30, 1); putBag(0, 2, 30, 1)
        sell(1, 2000); now = now + 1; sell(2, 700)
        BuybackItem(2); deliver(2)
        assert(not c.positions['i:30'] and sales() == 1 and c.stats['i:30'].earned == 2000, 'a looted one came back')''')
        # Two purchases of one item at different prices, sold for the same price each.
        run(SHOP + '''stock(2, 200); putBag(0, 1, 10, 2); sell(1, 200); now = now + 5
        stock(3, 600, 'flip', nil, now); putBag(0, 2, 10, 3); sell(2, 300)
        BuybackItem(1); deliver(1)
        local p = c.positions['c:10']
        assert(p.qty == 2 and p.cost == 200 and c.lots[1].left == 2 and c.lots[2].left == 0, p.cost)''')

    def test_equal_stacks_come_back_in_their_order(self):
        run(SHOP + '''stock(2, 200); putBag(0, 1, 10, 2); sell(1, 300); now = now + 5
        stock(2, 500, 'flip', nil, now); putBag(0, 2, 10, 2); sell(2, 300)
        BuybackItem(1); deliver(1)
        assert(c.positions['c:10'].cost == 200, c.positions['c:10'].cost)
        BuybackItem(1); deliver(2)
        assert(c.positions['c:10'].cost == 700 and sales() == 0)''')

    def test_no_sale_stays_the_last_one_after_all_came_back(self):
        for first in (1, 2):
            with self.subTest(first=first):
                run(SHOP + '''D.addPosition(c, 'i:30', 'Linen Bag', 2, 1000, 'flip', nil, now - 4 * DAY)
                putBag(0, 1, 30, 1); putBag(0, 2, 30, 1)
                sell(1, 2000); now = now + 5; sell(2, 700)
                BuybackItem(%d); deliver(1); BuybackItem(1); deliver(2)
                assert(sales() == 0 and not c.stats['i:30'].lastSale and T.staleCount() == 1)''' % first)

    def test_another_ending_of_the_item_is_no_answer(self):
        run(SHOP + '''local a, b = 'Northern Shortsword of Healing', 'Northern Shortsword of Nature Protection'
        local key = F.AH.keyFor(20, link(20, a))
        D.addPosition(c, key, a, 1, 500, 'flip', nil, now - DAY)
        putBag(0, 1, 20, 1, a)
        bags[0][1] = nil; money = money + 900; list[1] = { link = link(20, a), qty = 1, price = 900 }
        fire('PLAYER_MONEY'); fire('MERCHANT_UPDATE'); fire('BAG_UPDATE_DELAYED')
        BuybackItem(1); now = now + 1
        putBag(0, 2, 20, 1, b); fire('BAG_UPDATE_DELAYED')
        assert(not c.positions[key] and sales() == 1, 'the merchant gave nothing back yet')
        putBag(0, 3, 20, 1, a); fire('BAG_UPDATE_DELAYED')
        assert(c.positions[key].qty == 1 and sales() == 0)''')

    def test_an_item_never_in_stock_stays_out(self):
        run(SHOP + '''putBag(0, 1, 10, 5); sell(1, 300)
        BuybackItem(1); deliver(1)
        assert(not c.positions['c:10'] and #c.journal == 0 and not c.stats['c:10'])''')

    def test_sold_again_it_is_one_sale(self):
        run(SHOP + '''stock(5, 500); putBag(0, 1, 10, 5); sell(1, 300)
        BuybackItem(1); deliver(1)
        now = now + 1; sell(1, 300)
        local s = c.stats['c:10']
        assert(not c.positions['c:10'] and sales() == 1 and s.sold == 5 and s.earned == 300 and s.profit == -200)
        BuybackItem(1); deliver(1)
        assert(c.positions['c:10'].cost == 500 and sales() == 0 and c.stats['c:10'].sold == 0)''')

    def test_a_reload_keeps_the_way_back(self):
        run(SHOP + '''stock(5, 500, 'flip', 400); putBag(0, 1, 10, 5); sell(1, 300)
        fire('MERCHANT_CLOSED')
        V.buyback, V.pending = nil, {} -- /reload: the list is the server's, and stays
        fire('MERCHANT_SHOW')
        BuybackItem(1); deliver(1)
        assert(c.positions['c:10'].qty == 5 and c.positions['c:10'].exit == 400 and sales() == 0)''')

    def test_a_sale_that_left_the_list_is_final(self):
        run(SHOP + '''stock(5, 500); putBag(0, 1, 10, 5); sell(1, 300)
        fire('MERCHANT_CLOSED'); list = {}; now = now + DAY; fire('MERCHANT_SHOW')
        assert(not c.journal[#c.journal].held, 'nothing is kept for it')
        fire('MERCHANT_CLOSED'); sold(10, 5, 300) -- sold while the addon was off
        fire('MERCHANT_SHOW')
        BuybackItem(1); deliver(1)
        assert(not c.positions['c:10'] and sales() == 1, 'yesterday\\'s sale stands')''')

    def test_sales_right_after_a_buyback_are_all_seen(self):
        run(SHOP + '''stock(6, 600)
        for i = 1, 6 do putBag(0, i, 10, 1) end
        for _ = 1, 12 do sold(10, 1, 60) end
        fire('MERCHANT_SHOW')
        BuybackItem(12); deliver(7)
        assert(c.positions['c:10'].qty == 6, 'that one was never in stock')
        for i = 1, 3 do
            bags[0][i] = nil; sold(10, 1, 60)
            fire('PLAYER_MONEY'); fire('BAG_UPDATE_DELAYED'); fire('MERCHANT_UPDATE')
        end
        assert(c.stats['c:10'].sold == 3 and c.stats['c:10'].earned == 180, c.stats['c:10'].sold)''')


if __name__ == '__main__':
    unittest.main()
