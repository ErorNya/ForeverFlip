"""Thread, vials and other supplies bought in the game's own merchant window are booked, so the profit of a craft counts them."""

import unittest

from test_addon import SETUP, run

# Coarse Thread (2320) costs 10 a piece, wine is no supply.
SHOP = SETUP + '''local F, D, V = ForeverFlip, ForeverFlip.Data, ForeverFlip.Merchant
addItem(2320, 'Coarse Thread', 2, 'commodity')
addItem(2723, 'Bottle of Pinot Noir', 5, 'commodity')
merchantItems = { { id = 2320, price = 50, quantity = 5 }, { id = 2723, price = 50 }, { id = 2320, price = 50, extended = true } }
local buy = BuyMerchantItem
-- The server's answer comes after the call: the bags show the units later.
local arrived = {}
function BuyMerchantItem(i, n) arrived[#arrived + 1] = { i, n or merchantItems[i].quantity or 1 } end
local function deliver()
    for _, one in ipairs(arrived) do buy(one[1], one[2]) end
    arrived = {}
    fire('BAG_UPDATE_DELAYED')
end
enableHooks()
V.hooked = nil
V.hook()
local c = F.Engine.char()
'''


class SupplyTests(unittest.TestCase):
    def test_a_supply_bought_by_hand_is_stock_for_own_use(self):
        run(SHOP + '''BuyMerchantItem(1, 10)
        assert(not c.positions['c:2320'], 'not in the bags yet')
        deliver()
        local p, e = c.positions['c:2320'], c.journal[#c.journal]
        assert(p.qty == 10 and p.cost == 100 and p.mode == 'shop', p.cost)
        assert(e.kind == 'buy' and e.merchant and e.qty == 10 and e.amount == 100)
        BuyMerchantItem(1)
        deliver()
        assert(p.qty == 15 and p.cost == 150, 'a click without a quantity buys one bundle')''')

    def test_two_clicks_before_the_bags_change_are_counted_once_each(self):
        run(SHOP + '''BuyMerchantItem(1, 5) BuyMerchantItem(1, 5)
        buy(1, 5)
        fire('BAG_UPDATE_DELAYED')
        assert(c.positions['c:2320'].qty == 5, c.positions['c:2320'].qty)
        buy(1, 5)
        fire('BAG_UPDATE_DELAYED')
        assert(c.positions['c:2320'].qty == 10)''')

    def test_other_goods_and_goods_for_tokens_are_not_booked(self):
        run(SHOP + '''BuyMerchantItem(2, 5) BuyMerchantItem(3, 5)
        deliver()
        assert(not c.positions['c:2723'] and not c.positions['c:2320'])''')

    def test_what_forever_flip_buys_is_booked_once(self):
        run(SHOP + '''assert(V.buy({ index = 1, key = 'c:2320', link = link(2320), qty = 5, unit = 10 }))
        deliver()
        local p = c.positions['c:2320']
        assert(p.qty == 5 and p.cost == 50 and p.mode == 'flip', p.qty)
        BuyMerchantItem(1, 5)
        deliver()
        assert(p.qty == 10 and p.mode == 'flip', 'stock held for resale stays for resale')''')

    def test_the_product_carries_the_price_of_the_thread(self):
        run(SHOP + '''D.addPosition(c, 'c:10', 'Linen Cloth', 2, 200, 'flip', nil, now - 60)
        BuyMerchantItem(1, 5)
        deliver()
        c.recipes = { [900] = { out = 50, n = 1, r = { { 10, 2 }, { 2320, 1 } } } }
        addItem(50, 'Linen Bag', 100, 'commodity')
        F.Crafting.onCast(900)
        assert(c.positions['c:50'].cost == 210 and c.positions['c:2320'].qty == 4, c.positions['c:50'].cost)''')


if __name__ == '__main__':
    unittest.main()
