"""Exact pages sort only out-of-order answers, and lots at one price keep the game's order."""

import unittest

from test_addon import run


class ExactPageOrderTests(unittest.TestCase):
    def test_equal_prices_keep_their_listed_order(self):
        run(r"""
        local A = ForeverFlip.AH
        local rows = {}
        local units = {300, 100, 200, 100, 200, 100, 300, 100}
        for i, unit in ipairs(units) do
            rows[i] = {auctionID = 1000 + i, unitPrice = unit, quantity = 1, owners = {'S' .. i}}
        end
        C_AuctionHouse.GetNumCommoditySearchResults = function() return #rows end
        C_AuctionHouse.GetCommoditySearchResultInfo = function(_, i) return rows[i] end
        local got = A.rows({kind = 'commodity', id = 5})
        local ids = {}
        for i, r in ipairs(got) do ids[i] = r.auctionID end
        assert(table.concat(ids, ',') == '1002,1004,1006,1008,1003,1005,1001,1007', table.concat(ids, ','))
        -- An answer already in order is returned as listed.
        table.sort(rows, function(a, b) return a.auctionID > b.auctionID end)
        for i = 1, #rows do rows[i].unitPrice = 100 end
        got = A.rows({kind = 'commodity', id = 5})
        assert(got[1].auctionID == 1008 and got[8].auctionID == 1001)
        """)


if __name__ == "__main__":
    unittest.main()
