"""A merchant with two of a herb is no supplier of a hundred: his price is not a material's price."""

import unittest

from test_addon import SETUP, run

SHOP = SETUP + """local F = ForeverFlip
addItem(11, 'Peacebloom', 5, 'commodity')
fullScan()
merchantItems = { { id = 10, price = 40, quantity = 1, available = 2 }, { id = 11, price = 30, quantity = 1 } }
F.Merchant.offers()
"""


class LimitedGoodsTests(unittest.TestCase):
    def test_only_goods_without_a_limit_set_a_material_price(self):
        run(SHOP + """assert(F.Crafting.merchantPrice(10) == nil, tostring(F.Crafting.merchantPrice(10)))
        assert(F.Crafting.merchantPrice(11) == 30)
        F.Merchant.learnLimited()
        assert(F.db.limited[10].price == 40, 'Advisor still knows him')""")

    def test_a_price_without_a_limit_is_kept_after_a_visit_to_a_limited_merchant(self):
        run(SHOP + """merchantItems[1].available = nil; merchantItems[1].price = 60
        F.Merchant.offers()
        assert(F.Crafting.merchantPrice(10) == 60)
        merchantItems[1].available = 2; merchantItems[1].price = 40
        F.Merchant.offers()
        assert(F.Crafting.merchantPrice(10) == 60)""")

    def test_a_merchant_whose_name_the_game_hides_is_saved_without_it(self):
        run(SHOP + """local hidden = {}
        issecretvalue = function(v) return v == hidden end
        UnitName = function() return hidden end
        F.Compat.playerSpot = function() return 1, 0.5, 0.5 end
        assert(F.Compat.npcName() == nil)
        F.Merchant.learnLimited()
        F.Merchant.learnSellers()
        F.Merchant.learnDiscount()
        assert(F.db.limited[10].price == 40 and F.db.limited[10].npc == nil)
        for _, by in pairs(F.db.sellers or {}) do assert(by[hidden] == nil) end
        UnitName = function() return 'Innkeeper' end
        assert(F.Compat.npcName() == 'Innkeeper')""")

    def test_an_update_forgets_the_prices_learned_from_limited_goods(self):
        run(SETUP + """local D = ForeverFlip.Data
        local db = D.open({ schemaVersion = 16, merchantPrices = { [10] = 40, [11] = 30 }, limited = { [10] = { price = 40 } } })
        assert(db.merchantPrices[10] == nil and db.merchantPrices[11] == 30 and db.limited[10].price == 40)
        assert(db.schemaVersion >= 17)
        assert(D.open({ schemaVersion = 16 }).schemaVersion >= 17, 'a file without either table')""")


if __name__ == "__main__":
    unittest.main()
