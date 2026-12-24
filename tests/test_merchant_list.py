"""The shopping list at a merchant: what is sold here for no more than the list's price."""
import unittest

from test_addon import SETUP, run
from test_classic_ui import classic, clean

LIST = SETUP + '''local F, UI, U, V, S = ForeverFlip, ForeverFlip.UI, ForeverFlip.Util, ForeverFlip.Merchant, ForeverFlip.Shopping
addItem(80, 'Empty Vial', 1, 'commodity'); addItem(81, 'Coarse Thread', 2, 'commodity'); addItem(82, 'Bag', 9, 'item')
merchantItems = { { id = 80, price = 20, quantity = 5 }, { id = 81, price = 10 }, { id = 82, price = 500 } }
F.Engine.wallet = function() return 100000 end
local function shop()
    local out = {}
    for _, o in ipairs(V.offers()) do if o.shop then out[o.key] = o end end
    return out
end
'''
ROW = '''S.add('c:81', 12, 7, 'Coarse Thread')
MerchantFrame:Show(); fire('MERCHANT_SHOW'); UI.merchantSelect(true)
local row = UI.offerPanel.rows[1]
assert(row:IsShown() and row.buy:GetText() == 'Buy 7', row.buy:GetText())
local said = table.concat({ row.gain:GetText() or '', row.prices:GetText() or '', row.cost:GetText() or '' }, ' ')
assert(said:find('Shopping list', 1, true) and said:find('Limit', 1, true) and said:find(U.money(12), 1, true), said)
row.buy:Click()
fire('BAG_UPDATE_DELAYED'); run(2)
assert(merchantReceived[81] == 7 and not S.saved('c:81'), 'all bought: the entry is done')
'''


class MerchantListTests(unittest.TestCase):
    def test_what_costs_no_more_than_the_list_says_is_offered(self):
        run(LIST + '''S.add('c:80', 4, 12, 'Empty Vial'); S.add('c:81', 9, 7, 'Coarse Thread'); S.add('i:82', 500, nil, 'Bag')
        local o = shop()
        assert(o['c:80'] and o['c:80'].qty == 15, 'whole lots of five: ' .. tostring(o['c:80'] and o['c:80'].qty))
        assert(o['c:81'] == nil, 'dearer than the list says')
        assert(o['i:82'] and o['i:82'].qty == 1, 'without a quantity one lot a click')''')

    def test_the_units_bought_count_the_list_down_once(self):
        run(LIST + '''S.add('c:81', 10, 30, 'Coarse Thread')
        merchantRefuses = true
        assert(V.buy(shop()['c:81']))
        assert(shop()['c:81'] == nil, 'the units on their way are not offered again')
        run(11); V.settle()
        assert(S.saved('c:81').qty == 30 and shop()['c:81'].qty == 30, 'the merchant refused: nothing is counted')
        merchantRefuses = false
        local offer = shop()['c:81']; offer.qty = 20
        assert(V.buy(offer)); V.settle()
        assert(S.saved('c:81').qty == 10)
        local c = F.Data.char(F.db, F.Engine.owner())
        local e = c.journal[#c.journal]
        assert(e.kind == 'buy' and e.mode == 'shop' and e.merchant and e.qty == 20 and e.amount == 200)
        assert(c.positions['c:81'].qty == 20 and c.positions['c:81'].mode == 'shop', 'bought to be used, not to be sold')''')

    def test_limited_goods_and_the_wallet_bound_the_offer(self):
        run(LIST + '''merchantItems[2].available = 3
        S.add('c:81', 10, 30, 'Coarse Thread')
        assert(shop()['c:81'].qty == 3)
        merchantItems[2].available = -1
        F.Engine.wallet = function() return 105 end
        assert(shop()['c:81'].qty == 10)''')

    def test_an_entry_outside_its_plan_waits_here_too(self):
        run(LIST + '''S.add('c:81', 10, 30, 'Coarse Thread')
        S.setPlan('c:81', { budget = 50 })
        assert(shop()['c:81'].qty == 5, tostring(shop()['c:81'].qty))
        S.saved('c:81').plan.spent = 50
        assert(shop()['c:81'] == nil)''')

    def test_the_tab_shows_the_row_and_buys(self):
        run(LIST + ROW)

    def test_classic_shows_it_too(self):
        lua = classic()
        lua.execute(LIST[len(SETUP):] + ROW)
        clean(lua)


if __name__ == '__main__':
    unittest.main()
