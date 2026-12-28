"""The auction house's own notices: a sale, an outbid, a won and an expired auction. The current client
sends them as events and writes the chat line itself, so no CHAT_MSG_SYSTEM comes with them."""

import unittest

from test_addon import SETUP, run

BASE = SETUP + """local F = ForeverFlip
local T, c = F.Trade, F.Data.char(F.db, F.Engine.owner())
ERR_AUCTION_WON_S = 'You won an auction for %s'
ERR_AUCTION_SOLD_S = 'A buyer has been found for your auction of %s.'
ERR_AUCTION_OUTBID_S = 'You have been outbid on %s.'
ERR_AUCTION_EXPIRED_S = 'Your auction of %s has expired.'
Enum.AuctionHouseNotification = { BidPlaced = 0, AuctionRemoved = 1, AuctionWon = 2, AuctionOutbid = 3, AuctionSold = 4,
    AuctionExpired = 5 }
local N = Enum.AuctionHouseNotification
local heard = {}
F.Log.sound = function(name) heard[#heard + 1] = name end
local function sounds() return table.concat(heard, ' ') end
local function notice(kind, text, id)
    if text == nil then
        fire('AUCTION_HOUSE_SHOW_NOTIFICATION', kind)
    else
        fire('AUCTION_HOUSE_SHOW_FORMATTED_NOTIFICATION', kind, text, id)
    end
end
local function chat(text) fire('CHAT_MSG_SYSTEM', text) end
local function bid(id)
    c.bids = c.bids or {}
    c.bids[id] = { key = 'i:30', name = 'Linen Bag', qty = 1, amount = 500, value = 2000, at = now }
end
"""


class SaleTests(unittest.TestCase):
    def test_a_sale_sounds_and_asks_for_the_own_auctions(self):
        run(BASE + """T.ownedDue = now + 50
        notice(N.AuctionSold, 'Linen Cloth', 77)
        assert(sounds() == 'sold' and T.ownedDue == 0, sounds())""")

    def test_the_same_sale_told_both_ways_counts_once(self):
        event = "notice(N.AuctionSold, 'Linen Cloth', 77)"
        line = "chat('A buyer has been found for your auction of Linen Cloth.')"
        for first, second in ((event, line), (line, event)):
            with self.subTest(first=first):
                run(BASE + f"""{first}; {second}
                assert(sounds() == 'sold', sounds())
                {first}
                assert(sounds() == 'sold sold', 'a second sale of the item: ' .. sounds())""")

    def test_two_sales_told_the_same_way_are_two(self):
        run(BASE + """notice(N.AuctionSold, 'Linen Cloth', 77); notice(N.AuctionSold, 'Linen Cloth', 78)
        assert(sounds() == 'sold sold', sounds())""")

    def test_the_other_way_is_not_waited_for_longer_than_two_seconds(self):
        run(BASE + """notice(N.AuctionSold, 'Linen Cloth', 77)
        now = now + 3
        chat('A buyer has been found for your auction of Linen Cloth.')
        assert(sounds() == 'sold sold', sounds())""")

    def test_a_sale_without_a_text_still_sounds(self):
        run(BASE + """T.ownedDue = now + 50
        notice(N.AuctionSold)
        assert(sounds() == 'sold' and T.ownedDue == 0)""")

    def test_an_expired_auction_sounds_and_refreshes_the_list(self):
        for line in ("notice(N.AuctionExpired, 'Linen Cloth', 77)", "chat('Your auction of Linen Cloth has expired.')"):
            with self.subTest(line=line):
                run(BASE + "T.ownedDue = now + 50\n" + line + """
                assert(T.ownedDue == 0 and sounds() == 'expired', sounds())""")

    def test_other_notices_and_secret_values_do_nothing(self):
        run(BASE + """T.ownedDue = now + 50
        notice(N.BidPlaced); notice(N.AuctionRemoved)
        local hidden = {}
        local secret = F.Util.secret
        F.Util.secret = function(v) return v == hidden or secret(v) end
        notice(hidden, 'Linen Cloth', 77)
        assert(sounds() == '' and T.ownedDue == now + 50)
        notice(N.AuctionSold, hidden, hidden)
        assert(sounds() == 'sold', 'the kind of notice is enough for a sale')
        bid(77)
        notice(N.AuctionOutbid, hidden, hidden)
        assert(not c.bids[77].outbid and sounds() == 'sold', 'nobody says which bid')
        assert(F.Bids.liveDue == 0, 'so the list of bids is asked for')""")


class OutbidTests(unittest.TestCase):
    def test_an_outbid_finds_its_bid_by_the_auction(self):
        run(BASE + """bid(77); bid(78)
        notice(N.AuctionOutbid, 'Linen Bag', 78)
        assert(c.bids[78].outbid and not c.bids[77].outbid and sounds() == 'outbid', sounds())
        notice(N.AuctionOutbid, 'Linen Bag', 99)
        assert(not c.bids[77].outbid and sounds() == 'outbid', 'an auction we hold no bid on')""")

    def test_without_the_auction_the_name_tells(self):
        run(BASE + """bid(77)
        notice(N.AuctionOutbid, 'Linen Bag')
        assert(c.bids[77].outbid and sounds() == 'outbid')
        chat('You have been outbid on Linen Bag.')
        assert(sounds() == 'outbid', 'told both ways')""")


class WonTests(unittest.TestCase):
    BUY = """addAuction(30, 1000, 1)
        fullScan(); F.Deals.verify('i:30'); answer(); run(1.2)
        """

    def test_a_won_notice_confirms_the_purchase_once(self):
        run(BASE + self.BUY + """assert(T.buy('i:30'))
        local id = T.op.auctionID
        notice(N.AuctionWon, 'Linen Bag', id)
        assert(not T.op and c.positions['i:30'].qty == 1)
        chat('You won an auction for Linen Bag')
        assert(c.positions['i:30'].qty == 1)""")

    def test_a_won_notice_of_another_auction_leaves_the_purchase_waiting(self):
        run(BASE + self.BUY + """assert(T.buy('i:30'))
        notice(N.AuctionWon, 'Linen Bag', T.op.auctionID + 1000)
        assert(T.op and T.op.state == 'awaiting' and not c.positions['i:30'])""")

    def test_a_won_bid_is_found_by_its_auction(self):
        run(BASE + """bid(77); c.bids[77].seen = now -- the last Bids list still showed it running
        notice(N.AuctionWon, 'Linen Bag', 99)
        assert(c.bids[77] and not c.positions['i:30'], 'a lot bought out in the game: its mail books it')
        notice(N.AuctionWon, 'Linen Bag', 77)
        assert(not c.bids[77] and c.positions['i:30'].qty == 1)""")

    def test_a_commodity_notice_settles_the_purchase_of_that_many(self):
        run(BASE + """c.unknown = { { at = now, key = 'c:10', name = 'Linen Cloth', qty = 15, cost = 900, mode = 'vendor' } }
        fire('AUCTION_HOUSE_SHOW_COMMODITY_WON_NOTIFICATION', 'Linen Cloth', 20)
        assert(#c.unknown == 1, 'another count')
        fire('AUCTION_HOUSE_SHOW_COMMODITY_WON_NOTIFICATION', 'Linen Cloth', 15)
        assert(#c.unknown == 0 and c.positions['c:10'].qty == 15)
        chat('You won an auction for Linen Cloth (x15)')
        assert(c.positions['c:10'].qty == 15)""")


class WiringTests(unittest.TestCase):
    def test_the_frame_listens_to_the_three_events(self):
        run(BASE + """for _, event in ipairs({ 'AUCTION_HOUSE_SHOW_FORMATTED_NOTIFICATION',
            'AUCTION_HOUSE_SHOW_NOTIFICATION', 'AUCTION_HOUSE_SHOW_COMMODITY_WON_NOTIFICATION' }) do
            assert(F.frame.events[event], event)
        end""")


if __name__ == "__main__":
    unittest.main()
