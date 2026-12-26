"""Match instead of undercutting (setting matchPrice): a post asks the cheapest seller's own price."""

import unittest

from test_addon import run
from test_selling_rules import SELL

# One other seller at 150, over the usual price of 60 but not a fake price, and no stock cost: only the rule decides.
CHECKED = SELL + '''
local s=F.db.settings
local item={key='c:10',id=10,kind='commodity'}
T.prices['c:10']={at=now,rows={{unit=150,qty=5,owner='Rival'}}}
s.minPricePercent, s.maxPricePercent = 0, 0
'''


class MatchPriceTests(unittest.TestCase):
    def test_undercutting_stays_the_default(self):
        run(CHECKED + '''assert(s.matchPrice==false)
        local price,_,_,why=T.suggest(item)
        assert(price==149 and why=='undercut',tostring(price)..' '..tostring(why))''')

    def test_a_post_asks_the_cheapest_sellers_price(self):
        run(CHECKED + '''s.matchPrice=true
        s.undercutPercent=.1
        assert(T.undercut(200)==200,'Undercut by is not used')
        local price,_,_,why=T.suggest(item)
        assert(price==150 and why=='same',tostring(price)..' '..tostring(why))
        local q=T.quote('c:10',10)
        assert(q.why=='same')
        assert(ForeverFlip.UI.quoteWhy(q):find('the cheapest seller',1,true),ForeverFlip.UI.quoteWhy(q))''')

    def test_the_reason_never_says_just_under_for_an_equal_price(self):
        run(CHECKED + '''s.matchPrice=true
        local text=ForeverFlip.UI.priceWhy(200,'undercut',200,{})
        assert(text:find('the same price',1,true) and not text:find('just under',1,true),text)
        text=ForeverFlip.UI.priceWhy(199,'undercut',200,{})
        assert(text:find('just under',1,true),text)''')

    def test_a_matched_auction_is_not_undercut_so_it_is_never_reposted_in_a_circle(self):
        run(SELL + '''F.db.settings.matchPrice=true
        owned={{auctionID=5,itemKey={itemID=10},quantity=5,buyoutAmount=200,status=0}}
        fire('OWNED_AUCTIONS_UPDATED')
        T.prices['c:10']={at=now,rows={{unit=200,qty=5,owner='Rival'}}}
        assert(T.ownedStatus(T.owned[1])=='cheapest',T.ownedStatus(T.owned[1]))
        assert(#T.undercutList()==0)''')

    def test_the_floor_still_holds(self):
        run(CHECKED + '''s.matchPrice=true
        F.Deals.usualOf=function() return 400 end
        s.minPricePercent=1
        local q=T.quote('c:10',10)
        assert(q.belowFloor and q.post>=400)''')


if __name__ == '__main__':
    unittest.main()
