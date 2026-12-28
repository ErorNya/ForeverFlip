"""Selecting stock of which only a part goes to the merchant: its Best line was built from a craft's figures."""

import unittest

from test_addon import run
from test_open_choice import CHITIN


class MixedStockTests(unittest.TestCase):
    def test_the_row_can_be_selected(self):
        run(CHITIN + '''bought(6,'vendor');auctionPrice(1100)
        T.sellWay=function() return 'vendor',nil,{vendor=1000,net=900,best='vendor'} end
        local w={name='vendor',count=26,vendorUnits=6,quote={vendor=1000,net=900,best='vendor'}}
        assert(UI.common.craftShare(w)~='' and UI.common.craftShareLine(w)==nil)
        assert(#UI.bestLines(w)>0)''')


if __name__ == '__main__':
    unittest.main()
