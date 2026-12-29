"""Posting uses the client's whole-item availability, rather than the first bag stack."""
import unittest
from test_addon import run
from test_selling_rules import SELL

# The checks below ask 150 each, above twice the usual price of cloth: without this setting the
# posting queues use the usual price, where a vendor pays more, and Post AH-worthy skips cloth.
POST = SELL + "F.db.settings.maxPricePercent=0;"


class PostingQuantityTests(unittest.TestCase):
    def test_ah_worthy_posts_all_commodity_stacks_in_one_request(self):
        run(POST + """putBag(0,1,10,10);putBag(0,2,10,10);putBag(1,1,10,20)
        C_AuctionHouse.GetAvailablePostCount=function() return 40 end
        T.prices['c:10']={at=now,rows={{unit=150,qty=100}}}
        local ok,why=T.postAll(true);assert(ok and why=='post_sent',why)
        assert(lastCall('PostCommodity')[4]==40,'all 40 units, not the first stack of 10')
        assert(T.lastPost.qty==40 and T.lastPost.auctions==1)
        """)

    def test_a_stack_the_game_is_moving_does_not_hold_the_item(self):
        run(POST + """putBag(0,1,10,10);putBag(0,2,10,10);bags[0][1].isLocked=true;fire('BAG_UPDATE_DELAYED')
        T.prices['c:10']={at=now,rows={{unit=150,qty=100}}}
        C_AuctionHouse.GetAvailablePostCount=function() return 10 end
        assert(T.toPostAll()[1].slot==2,'the free stack stands for the item')
        assert(T.postAll() and lastCall('PostCommodity')[4]==10)
        """)

    def test_an_item_the_game_is_moving_is_posted_once_it_is_free(self):
        run(POST + """putBag(0,1,10,10);bags[0][1].isLocked=true;fire('BAG_UPDATE_DELAYED')
        T.prices['c:10']={at=now,rows={{unit=150,qty=100}}}
        C_AuctionHouse.GetAvailablePostCount=function() return 10 end
        local ok,why=T.postAll()
        assert(not ok and why=='bag_locked' and not T.held['c:10'],tostring(why))
        bags[0][1].isLocked=false;fire('ITEM_LOCK_CHANGED',0,1);fire('BAG_UPDATE_DELAYED')
        assert(T.postAll() and lastCall('PostCommodity')[4]==10)
        """)

    def test_a_post_the_list_does_not_show_yet_counts_for_the_cap(self):
        run(POST + """local key='c:10'
        putBag(0,1,10,20);fire('BAG_UPDATE_DELAYED')
        F.Data.addPosition(c,key,'Linen Cloth',20,1000,'flip',150,now)
        T.prices[key]={at=now,rows={{unit=150,qty=100}}}
        F.Rules.apply(F.db.settings,{listingCap=2,stackShare=5},{listingCap='exact',stackShare='exact'})
        owned={{auctionID=11,itemKey={itemID=10},quantity=5,buyoutAmount=149,status=0,timeLeftSeconds=7200}}
        fire('OWNED_AUCTIONS_UPDATED')
        assert(T.postNext())
        fire('AUCTION_HOUSE_AUCTION_CREATED',12)
        putBag(0,1,10,15);fire('BAG_UPDATE_DELAYED');now=now+1
        local function onSale(units,lots)
            local u,l=T.onSale(key)
            assert(u==units and l==lots,u..' in '..l)
            assert(not T.postNext() and not T.postAll())
        end
        onSale(10,2)
        fire('OWNED_AUCTIONS_UPDATED') -- the answer to a request sent before the post
        onSale(10,2)
        owned[2]={auctionID=12,itemKey={itemID=10},quantity=5,buyoutAmount=149,status=0,timeLeftSeconds=7200}
        fire('OWNED_AUCTIONS_UPDATED')
        onSale(10,2)
        owned[2].status=1;fire('OWNED_AUCTIONS_UPDATED')
        assert(select(2,T.onSale(key))==1,'sold: one place is free')
        """)

    def test_posting_uses_all_available_units_across_stacks(self):
        run(POST + """putBag(0,1,10,10);putBag(0,2,10,10);putBag(1,1,10,20)
        C_AuctionHouse.GetAvailablePostCount=function() return 40 end
        T.prices['c:10']={at=now,rows={{unit=150,qty=100}}}
        assert(T.postAll(true))
        assert(lastCall('PostCommodity')[4]==40,'post the complete available stock')
        """)

    def test_client_availability_caps_quantity_and_manual_posts(self):
        run(POST + """putBag(0,1,10,10);putBag(0,2,10,20)
        C_AuctionHouse.GetAvailablePostCount=function() return 12 end
        T.prices['c:10']={at=now,rows={{unit=150,qty=100}}}
        local item=F.AH.bagItems()[1]
        local ok,why=T.post(item,13,149,3)
        assert(not ok and why=='The game lets you post 12 of 30 now.',why)
        assert(T.postAll(true));assert(lastCall('PostCommodity')[4]==12)
        """)

    def test_bought_queue_posts_all_available_units_of_its_position(self):
        run(POST + """putBag(0,1,10,10);putBag(0,2,10,20)
        C_AuctionHouse.GetAvailablePostCount=function() return 30 end
        F.Data.addPosition(c,'c:10','Linen Cloth',25,1000,'flip',150,now)
        T.prices['c:10']={at=now,rows={{unit=150,qty=100}}}
        assert(T.postNext());assert(lastCall('PostCommodity')[4]==25)
        """)

    def test_manual_post_accepts_multiple_stacks_but_not_more_than_available(self):
        run(POST + """putBag(0,1,10,10);putBag(0,2,10,20)
        C_AuctionHouse.GetAvailablePostCount=function() return 30 end
        local item=F.AH.bagItems()[1]
        local ok,why=T.post(item,31,149,3);assert(not ok and why=='values')
        assert(T.post(item,30,149,3));assert(lastCall('PostCommodity')[4]==30)
        """)

    def test_item_posts_are_capped_to_matching_bag_units(self):
        run(POST + """putBag(0,1,30,1);putBag(1,1,30,1);putBag(1,2,10,20)
        C_AuctionHouse.GetAvailablePostCount=function() return 99 end
        T.prices['i:30']={at=now,rows={{unit=30000,qty=10}}}
        assert(T.postAll(true));assert(lastCall('PostItem')[4]==2)
        assert(T.lastPost.auctions==2,'wait for both item auction confirmations')
        """)

    def test_no_second_post_before_confirmation_or_without_another_click(self):
        run(POST + """putBag(0,1,10,10);putBag(0,2,30,1)
        C_AuctionHouse.GetAvailablePostCount=function(loc) return loc.slot==1 and 10 or 1 end
        T.prices['c:10']={at=now,rows={{unit=150,qty=100}}}
        T.prices['i:30']={at=now,rows={{unit=30000,qty=1}}}
        assert(T.postAll(true));assert(not lastCall('PostItem'))
        local ok,why=T.postAll(true);assert(not ok and why=='busy')
        fire('AUCTION_HOUSE_AUCTION_CREATED',123);run(0.2)
        assert(not lastCall('PostItem'),'confirmation cannot trigger an unattended post')
        """)


class PickedItemTests(unittest.TestCase):
    """An item picked under For sale: 590 ore stood in the box, the game took fewer, and Post only said
    "Check the quantity and the price."."""

    PICK = POST + """local UI=F.UI
        local free=12
        C_AuctionHouse.GetAvailablePostCount=function() return free end
        putBag(0,1,10,10);putBag(0,2,10,20);fire('BAG_UPDATE_DELAYED')
        UI.show('sell:sale')
        T.wayFree=function() return true end
        local function pick()
            T.prices['c:10']={at=now,rows={{unit=150,qty=100}}}
            UI.selectSell(UI.common.sellItems()[1])
        end
        """

    def test_the_box_holds_what_the_game_takes(self):
        run(self.PICK + """pick()
        assert(UI.sellSelected.count==30 and UI.sellQty:GetText()=='12',UI.sellQty:GetText())
        assert(UI.common.quantityNote(UI.sellSelected)=='The game lets you post 12 of 30 now.')
        free=30;UI.refresh()
        assert(UI.sellQty:GetText()=='30','the box follows the game: '..UI.sellQty:GetText())
        assert(UI.common.quantityNote(UI.sellSelected)==nil)
        """)

    def test_the_players_limit_below_the_games_is_the_one_named(self):
        run(self.PICK + """F.Rules.apply(F.db.settings,{stackShare=5},{stackShare='exact'});pick()
        assert(UI.sellQty:GetText()=='5',UI.sellQty:GetText())
        assert(UI.common.quantityNote(UI.sellSelected)=='One post takes 5 of 30 (Settings > Selling).')
        """)

    def test_a_stack_on_the_move_says_so(self):
        run(self.PICK + """free=30;pick()
        bags[0][2].isLocked=true;fire('ITEM_LOCK_CHANGED',0,2);fire('BAG_UPDATE_DELAYED')
        local item=F.AH.bagItems()[1]
        local ok,why=T.post(item,30,149,3);assert(not ok and why=='bag_locked',why)
        bags[0][1].isLocked=true;fire('ITEM_LOCK_CHANGED',0,1);fire('BAG_UPDATE_DELAYED')
        ok,why=T.post(F.AH.bagItems()[1],10,149,3);assert(not ok and why=='bag_locked',why)
        pick();assert(UI.sellQty:GetText()=='30','nothing is free for a moment: the bags stand')
        """)


if __name__ == '__main__':
    unittest.main()
