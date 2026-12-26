"""Bids and Hidden act on a row the player sees: a selection does not outlive its page."""

import unittest

from test_addon import SETUP, run
from test_bids import BIDS
from test_classic_ui import classic, clean
from test_shopping import SHOP

RINGS = '''
enableTimeLeft()
local F=ForeverFlip
local UI,Sh=F.UI,F.Shopping
for i=101,127 do
    addItem(i,'RING '..i,i*100,'item')
    local a=addAuction(i,0,1);a.buyout=0;a.minBid=500;a.timeLeft=1
end
fullScan()
'''
SELECT = '''UI.show('bids')
UI.bidTable.rows[1]:Click();run(0.1);answer();UI.refresh()
local first=UI.bidTable.rows[1].key
assert(UI.bidSelected==first and UI.bidButton:IsEnabled())
'''


class BidSelectionTests(unittest.TestCase):
    def test_another_page_drops_the_selected_bid(self):
        run(SETUP + RINGS + SELECT + '''
        UI.bidKpis.next:Click()
        assert(UI.bidTable.rows[1].key~=first and UI.bidSelected==nil)
        assert(not UI.bidButton:IsEnabled() and not UI.bidCheck:IsEnabled())
        UI.bidKpis.prev:Click()
        assert(UI.bidSelected==nil and not UI.bidButton:IsEnabled(), 'the way back selects nothing')
        assert(not lastCall('PlaceBid'))''')

    def test_a_late_answer_does_not_select_again(self):
        run(SETUP + RINGS + '''UI.show('bids');UI.bidTable.rows[1]:Click();run(0.1)
        UI.bidKpis.next:Click();assert(UI.bidSelected==nil)
        answer();UI.refresh()
        assert(UI.bidSelected==nil and not UI.bidButton:IsEnabled())''')

    def test_a_row_chosen_on_the_next_page_is_the_one_bid_on(self):
        run(SETUP + RINGS + SELECT + '''UI.bidKpis.next:Click()
        UI.bidTable.rows[1]:Click()
        for _=1,30 do run(0.1);if F.Deals.search then break end end
        answer();UI.refresh()
        local key=UI.bidSelected;local offer=assert(F.Bids.offer(key));assert(key~=first)
        UI.bidButton:Click();assert(lastCall('PlaceBid')[2]==offer.auctionID)''')

    def test_a_bid_opened_from_all_is_selected_on_its_page(self):
        run(SETUP + RINGS + '''local target
        for _,row in ipairs(F.DealAll.info(UI.common.allView(),now)) do if row.info=='bids' then target=row end end
        assert(target);UI.common.openInfo(target)
        assert(UI.section=='bids' and UI.bidSelected==target.target, tostring(UI.bidSelected))
        local seen=false
        for _,r in ipairs(UI.bidTable.rows) do seen=seen or r:IsShown() and r.key==target.target end
        assert(seen, 'on the page shown')''')

    def test_a_bid_in_all_has_the_sales_of_its_own_page(self):
        run(SETUP + RINGS + '''F.db.settings.allBids,F.db.settings.allReadyOnly=true,false
        F.db.settings.allMinSaleChance,F.db.settings.allHideWeak=0,false
        local figures=F.Bids.figures
        local way='auction'
        F.Bids.figures=function(c) local r=figures(c);r.route,r.exit=way,r.exit or 9000;return r end
        F.Deals.rateOf=function() return {known=true,perDay=3.2} end
        local function cell()
            F.Engine.changed();now=now+2;UI.show('deals:all');UI.refresh()
            for _,r in ipairs(UI.dealTable.rows) do
                local i=rawget(r,'ffInfo');if r:IsShown() and type(i)=='table' and i.info=='bids' then return r.cols[5]:GetText() end
            end
        end
        assert(cell()=='3.2', tostring(cell()))
        way='vendor'
        assert(cell()=='vendor', tostring(cell()))''')

    def test_classic_drops_it_too(self):
        lua = classic()
        lua.execute(RINGS + SELECT + '''UI.bidTable.offset=UI.bidTable.size;UI.refresh()
        assert(UI.bidTable.rows[1].key~=first and UI.bidSelected==nil and not UI.bidButton:IsEnabled())''')
        clean(lua)


class IgnoredBidTests(unittest.TestCase):
    def test_an_ignored_item_leaves_bids_and_all_and_takes_no_bid(self):
        run(BIDS + '''local UI,Sh=F.UI,F.Shopping
        B.check('i:30');run(0.1);answer();local offer=assert(B.offer('i:30'))
        Sh.block('i:30','Linen Bag')
        assert(#B.current()==0 and not B.get('i:30') and not B.offer('i:30'))
        for _,row in ipairs(F.DealAll.info(UI.common.allView(),now)) do assert(row.itemKey~='i:30') end
        B.offers['i:30']=offer
        local ok,why=B.place('i:30');assert(not ok and why=='ignored', tostring(why))
        assert(not lastCall('PlaceBid'))
        B.offers['i:30']=nil
        Sh.unblock('i:30')
        assert(#B.current()==1 and not B.offer('i:30'), 'back on the list, to be checked first')
        assert(not B.place('i:30'))''')

    def test_an_answer_that_comes_after_ignore_leaves_no_price(self):
        run(BIDS + '''B.check('i:30');run(0.1);F.Shopping.block('i:30','Linen Bag');answer()
        F.Shopping.unblock('i:30');assert(not B.offer('i:30') and B.get('i:30'))''')

    def test_bids_already_placed_stay_in_my_bids(self):
        run(BIDS + '''B.check('i:30');run(0.1);answer();assert(B.place('i:30'))
        F.Shopping.block('i:30','Linen Bag');assert(#B.mine()==1)''')


class HiddenSelectionTests(unittest.TestCase):
    HIDDEN = '''for i=101,127 do addItem(i,'XX'..i,2000,'item');Sh.block('i:'..i,'XX'..i) end
    UI.show('shop:hidden')
    '''

    def test_show_again_acts_on_the_row_chosen_on_this_page(self):
        run(SHOP + 'local UI=F.UI\n' + self.HIDDEN + '''local r=UI.hiddenTable.rows[1]
        local first=r.key;r:Click();UI.refresh();assert(UI.shopShow:IsEnabled())
        UI.shopFoot.next:Click()
        assert(UI.shopSelected==nil and not UI.shopShow:IsEnabled() and Sh.blocked(first))
        local second=r.key;assert(second~=first)
        r:Click();UI.refresh();UI.shopShow:Click()
        assert(Sh.blocked(first) and not Sh.blocked(second))''')

    def test_a_shorter_list_or_another_order_drops_it(self):
        run(SHOP + 'local UI=F.UI\n' + self.HIDDEN + '''UI.hiddenTable.rows[1]:Click();UI.refresh()
        local first=UI.shopSelected
        UI.hiddenTable.headers[1]:Click();UI.hiddenTable.headers[1]:Click();UI.refresh()
        local seen=false
        for _,r in ipairs(UI.hiddenTable.rows) do seen=seen or r:IsShown() and r.key==first end
        assert((UI.shopSelected==first)==seen)''')

    def test_an_item_of_the_list_keeps_its_selection_on_every_page(self):
        run(SHOP + '''local UI=F.UI
        for i=101,127 do addItem(i,'XX'..i,2000,'item');Sh.add('i:'..i,1000,1,'XX'..i) end
        UI.show('shop');UI.shopTable.rows[1]:Click();UI.refresh()
        local first=assert(UI.shopSelected);UI.shopFoot.next:Click()
        assert(UI.shopSelected==first, 'its card names it')''')


if __name__ == '__main__':
    unittest.main()
