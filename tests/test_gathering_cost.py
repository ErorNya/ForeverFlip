"""Advisor, Gathering reads the usual price of the group's materials and forecasts no sales for them."""

import unittest

from test_addon import run
from test_material_index import SETUP

GROUP = SETUP + """
local A = F.Advisor
A.GATHER.mining = { 61 }
recipes[300] = { name = 'Unpriced', out = 67, n = 1, r = { { 61, 1 }, { 999, 1 } }, learned = true }
recipes[301] = { name = 'Another group', out = 67, n = 1, r = { { 63, 1 }, { 64, 1 } }, learned = true }
"""


class ProcessingTests(unittest.TestCase):
    def test_the_rows_and_their_gains(self):
        run(GROUP + """
        local rows, names = A.processing('mining'), {}
        for _, p in ipairs(rows) do names[#names + 1] = p.name .. ' ' .. p.mats end
        -- Linen for 100 each: three of them for Twice, five for Shared and one for Unlearned.
        local text = table.concat(names, ', ')
        assert(text == 'Unlearned 100, Shared 500, Twice 300', text)
        local net = F.Market.unitNet(67, 'commodity', 'c:67', 9000)
        assert(rows[1].value == net and rows[1].gain == (net - 100) / 100)
        """)

    def test_no_sales_are_forecast(self):
        run(GROUP + """
        local asked, sales = 0, F.Deals.saleability
        F.Deals.saleability = function(...) asked = asked + 1 return sales(...) end
        assert(#A.processing('mining') == 3 and asked == 0, asked)
        """)

    def test_a_material_is_priced_once(self):
        run(GROUP + """
        local asked, usual = {}, F.Market.usual
        F.Market.usual = function(h, ...)
            for id = 61, 64 do if h == history['c:' .. id] then asked[id] = (asked[id] or 0) + 1 end end
            return usual(h, ...)
        end
        A.processing('mining')
        assert(asked[61] == 1 and asked[63] == 1 and not asked[64], 'recipes of other groups are left alone')
        """)


if __name__ == '__main__':
    unittest.main()
