"""Who sells before an own auction (Trade.ahead), and an item whose posts keep coming back."""

import unittest

from test_addon import run, runtime
from test_classic_ui import classic
from test_selling_rules import SELL

OWN = SELL + '''local UI=ForeverFlip.UI
owned={{auctionID=5,itemKey={itemID=10},quantity=5,buyoutAmount=200,status=0}}
fire('OWNED_AUCTIONS_UPDATED')
local a=T.owned[1]
local function others(...)
    local rows={}
    for i=1,select('#',...),2 do rows[#rows+1]={unit=(select(i,...)),qty=(select(i+1,...))} end
    T.prices['c:10']={at=now,rows=rows}
end
'''

FAILS = SELL + '''local common=ForeverFlip.UI.common
c.journal={}
local function log(kind,amount,extra)
    local e={at=now-3600,kind=kind,key='c:10',qty=5,amount=amount}
    for k,v in pairs(extra or {}) do e[k]=v end
    c.journal[#c.journal+1]=e
end
'''


class AheadTests(unittest.TestCase):
    def test_cheaper_units_are_ahead_and_equal_ones_may_be(self):
        run(OWN + '''others(150,3,200,40,250,9)
        local low,high=T.ahead(a)
        assert(low==3 and high==43,tostring(low)..' '..tostring(high))
        local text=UI.common.aheadNote(a)
        assert(text:find('3 to 43',1,true) and text:find('40',1,true),text)''')

    def test_nobody_ahead_says_nothing(self):
        run(OWN + '''others(250,9)
        local low,high=T.ahead(a)
        assert(low==0 and high==0 and UI.common.aheadNote(a)==nil and not UI.common.samePrice(a))''')

    def test_an_old_or_missing_check_tells_nothing(self):
        run(OWN + '''T.prices['c:10']=nil
        assert(T.ahead(a)==nil and UI.common.aheadNote(a)==nil)
        others(150,3);T.prices['c:10'].at=now-601
        assert(T.ahead(a)==nil)''')

    def test_a_shared_lowest_price_is_not_called_lowest(self):
        run(OWN + '''others(200,40)
        assert(T.ownedStatus(a)=='cheapest','nobody undercut it')
        local word,saleChance=UI.common.ownedWord(a)
        assert(word=='same price' and not saleChance,word)
        others(201,40)
        assert(UI.common.ownedWord(a)=='cheapest')''')


PART = SELL + '''local UI=ForeverFlip.UI
local REST={auctionID=7,itemKey={itemID=10},quantity=6,buyoutAmount=200,status=0,timeLeftSeconds=7200}
local SOLD={auctionID=7,itemKey={itemID=10},quantity=4,buyoutAmount=800,status=1}
c.journal,c.cancels,c.booked={},{},{}
c.listings={{key='c:10',name='Linen Cloth',scope=F.Engine.scope(),price=200,qty=10,open=10,auctions=1,ids={7},at=now-60}}
local l=c.listings[1]
local function list(...) owned={...};F.Trade.ownedAsked=now;fire('OWNED_AUCTIONS_UPDATED') end
local function kinds(kind) local n=0 for _,e in ipairs(c.journal) do n=n+(e.kind==kind and 1 or 0) end return n end
'''


class PartSoldTests(unittest.TestCase):
    """A stack that sold in part can stand in the list twice under one number: the sold part and the rest."""

    ORDERS = ('REST,SOLD', 'SOLD,REST')

    def test_the_rest_can_be_selected_and_cancelled_in_any_order(self):
        for order in self.ORDERS:
            for client in (runtime, classic):
                with self.subTest(order=order, client=client.__name__):
                    client().execute(PART + f"list({order})" + '''
                    UI.show('auctions');UI.ownedSelected=7;UI.refreshAuctions()
                    assert(T.ownedAuction(7).qty==6 and T.ownedAuction(8)==nil)
                    assert(UI.cancelAuction:IsEnabled(),'the rest is still for sale')
                    local marked
                    for _,r in ipairs(UI.auctionTable.rows) do
                        if r:IsShown() and r.selected:IsShown() then
                            assert(not marked,'one row is selected')
                            marked=r.auction
                        end
                    end
                    assert(marked and not marked.sold,'the row that can be cancelled')
                    UI.cancelAuction:Click()
                    assert(lastCall('CancelAuction')[2]==7 and c.cancels[7].qty==6,'the rest alone is cancelled')''')

    def test_the_sold_part_is_booked_once_and_the_rest_stays_on_sale(self):
        for order in self.ORDERS:
            with self.subTest(order=order):
                run(PART + f"list({order})" + '''
                assert(l.open==6 and l.awaiting==4 and kinds('sell')==1,l.open)
                T.onInvoice({item='Linen Cloth',count=4,bid=800,cut=40})
                assert(l.open==6 and l.awaiting==0 and kinds('sell')==1,'its letter books nothing again')
                T.onInvoice({item='Linen Cloth',count=2,bid=400,cut=20})
                assert(l.open==4 and kinds('sell')==2,'the next part comes by mail')''')

    def test_a_cancel_of_the_rest_is_not_undone_by_the_part_sold_before(self):
        run(PART + '''list(REST,SOLD)
        now=now+30
        assert(T.cancelAuction(T.ownedAuction(7)))
        now=now+5
        list(SOLD)
        assert(c.cancels[7] and c.cancels[7].booked and kinds('cancel')==1,'the rest is gone')
        assert(l.open==0 and kinds('sell')==1,l.open)''')

    def test_a_cancel_that_came_too_late_is_still_undone(self):
        run(PART + '''local LIVE={auctionID=7,itemKey={itemID=10},quantity=10,buyoutAmount=200,status=0,timeLeftSeconds=7200}
        list(LIVE)
        assert(T.cancelAuction(T.ownedAuction(7)))
        now=now+5
        list({auctionID=7,itemKey={itemID=10},quantity=10,buyoutAmount=2000,status=1})
        assert(not c.cancels[7] and kinds('sell')==1 and kinds('cancel')==0 and l.open==0)''')


class FailTests(unittest.TestCase):
    def test_posts_since_the_last_sale_are_counted_with_their_cost(self):
        run(FAILS + '''log('expired',100,{lossQty=5});log('sell',900)
        log('expired',10,{lossQty=5});log('cancel',20)
        assert(common.failsNote('c:10')==nil,'two are not a habit')
        log('expired',30,{lossQty=5})
        local n,lost=T.failsInARow('c:10')
        assert(n==3 and lost==60,n..' '..lost)
        assert(common.failsNote('c:10'):find('last 3 posts',1,true))''')

    def test_a_cancel_is_not_counted_again_by_its_mail(self):
        run(FAILS + '''log('cancel',20);log('expired',0,{lossQty=0})
        assert(T.failsInARow('c:10')==1)''')

    def test_other_items_and_old_posts_do_not_count(self):
        run(FAILS + '''log('expired',10,{lossQty=5,at=now-40*86400});log('expired',10,{lossQty=5,key='c:11'})
        assert(T.failsInARow('c:10')==0)''')


if __name__ == '__main__':
    unittest.main()
