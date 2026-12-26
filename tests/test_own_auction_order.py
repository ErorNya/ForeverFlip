"""Who sells before an own auction (Trade.ahead), and an item whose posts keep coming back."""

import unittest

from test_addon import run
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
