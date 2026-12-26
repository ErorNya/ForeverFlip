"""My items: For sale and Hidden are the two views of Selling -> My items in the menu. No page has the
Check Sale chance bar any more: Sale chance is shown at the price each row sells at."""

import unittest

from test_addon import SETUP, run
from test_classic_ui import classic


SELL = SETUP + '''local F=ForeverFlip;local UI=F.UI;local U=F.Util
fullScan()
putBag(0,1,30,1)
UI.show('sell:sale')
local function row(key) for _,r in ipairs(UI.sellTable.rows) do if r.key==key and r:IsShown() then return r end end end
row('i:30'):Click();run(1.1);answer();UI.refresh()
'''


class MyItemsTests(unittest.TestCase):
    def test_for_sale_and_hidden_are_menu_views(self):
        run(SELL + '''local kids=UI.menuKids
        assert(kids['sell:sale'] and kids['sell:hidden'])
        assert(kids['sell:sale'].count==1, kids['sell:sale'].count)
        assert(kids['sell:sale']:IsShown() and kids['sell:sale'].selected:IsShown())
        kids['sell:hidden']:Click()
        assert(UI.sellView=='hidden' and UI.sellSelected==nil)
        UI.show('sell');assert(UI.sellView=='sale', 'My items opens For sale')''')


class NoPriceCheckBarTests(unittest.TestCase):
    def test_no_page_of_either_window_has_a_separate_price_check_bar(self):
        code = """
        for _, id in ipairs({ 'deals:all', 'deals:flip', 'deals:median', 'deals:vendor', 'bids', 'sell:sale' }) do
            UI.show(id)
            for _, w in ipairs(widgets) do
                local caption = w.kind == 'Button' and w.GetText and w:GetText()
                assert(caption ~= 'Check Sale chance', id)
            end
        end
        assert(not UI.checkDeal and not UI.checkBid and not UI.checkSell and not F.Deals.checkAt)
        """
        run(SELL + code)
        classic().execute(code)


if __name__ == '__main__':
    unittest.main()
