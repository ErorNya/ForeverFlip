"""The player's selling limits warn and never forbid: a post beyond them reads "Approve once", its
hover names the limit, and one click posts it."""
import unittest

from test_addon import SETUP, run

BASE = SETUP + r"""
local F = ForeverFlip
local T, UI, s = F.Trade, F.UI, F.db.settings
local now = F.Engine.clock()
local c = F.Data.char(F.db, F.Engine.owner())
s.maxPricePercent = 0
C_AuctionHouse.GetAvailablePostCount = function() return 20 end
local function price(key, unit)
    T.prices[key] = { at = now, rows = { { unit = unit, qty = 100 } } }
end
-- What the hover of a posting button begins with.
local function hover(b)
    local approve = rawget(b, 'approve')
    local said = approve and approve.text or rawget(b, 'limits')
    return (tostring(said):gsub('|c%x%x%x%x%x%x%x%x', ''):gsub('|r', ''))
end
local function posted() local p = lastCall('PostCommodity') return p and p[4], p and p[5] end
"""


class LimitTests(unittest.TestCase):
    def test_every_limit_a_post_breaks_is_named(self):
        run(BASE + r"""
        putBag(0, 1, 10, 20)
        local item = F.AH.bagItems()[1]
        assert(T.overLimits(item, 20, 150) == nil, 'no limit is set')
        F.Rules.apply(s, { minPricePercent = 200, reserveShare = 5, stackShare = 10, listingCap = 1 },
            { minPricePercent = 'exact', reserveShare = 'exact', stackShare = 'exact', listingCap = 'exact' })
        assert(T.overLimits(item, 10, 200) == nil, 'all kept')
        owned = { { auctionID = 5, itemKey = { itemID = 10 }, quantity = 1, buyoutAmount = 150, status = 0 } }
        fire('OWNED_AUCTIONS_UPDATED')
        local ids = {}
        for i, limit in ipairs(T.overLimits(item, 20, 150)) do ids[i] = limit.id end
        assert(table.concat(ids, ' ') == 'floor reserve stack cap', table.concat(ids, ' '))
        assert(T.overLimits(item, 20, 150)[1].source == 'percent')
        F.Data.addPosition(c, 'c:10', 'Linen Cloth', 20, 200000, 'flip', 150, now)
        assert(T.overLimits(item, 1, 150)[1].source == 'cost', 'below what the stock cost')
        """)

    def test_a_picked_item_over_its_cap_is_posted_with_approve_once(self):
        run(BASE + r"""
        UI.show('sell:sale')
        putBag(0, 1, 10, 20)
        fire('BAG_UPDATE_DELAYED')
        price('c:10', 150)
        F.Rules.apply(s, { listingCap = 1 }, { listingCap = 'exact' })
        owned = { { auctionID = 5, itemKey = { itemID = 10 }, quantity = 1, buyoutAmount = 900, status = 0 } }
        fire('OWNED_AUCTIONS_UPDATED')
        UI.selectSell(F.AH.bagItems()[1])
        price('c:10', 150)
        UI.refresh()
        assert(UI.sellQty:GetText() == '20', UI.sellQty:GetText())
        assert(UI.postButton:GetText() == 'Approve once', UI.postButton:GetText())
        local tip = hover(UI.postButton)
        assert(tip:find('Active listing cap: 1 allowed, 1 on sale now.', 1, true), tip)
        T.wayFree = function() return true end
        T.postShown = function() return true end
        UI.refresh()
        UI.postButton:Click()
        local qty = posted()
        assert(qty == 20, tostring(qty) .. ' ' .. tostring(F.Engine.message))
        """)

    def test_a_picked_item_with_room_for_a_few_lots_still_offers_every_unit(self):
        run(BASE + r"""
        putBag(0, 1, 30, 1) putBag(0, 2, 30, 1) putBag(0, 3, 30, 1) fire('BAG_UPDATE_DELAYED')
        F.Rules.apply(s, { listingCap = 2 }, { listingCap = 'exact' })
        local item = F.AH.bagItems()[1]
        assert(item.kind == 'item'); item.count = 3 -- the Sell list's row holds every slot
        assert(UI.common.suggestQuantity(item) == '3', UI.common.suggestQuantity(item))
        assert(T.postQuantity(item, 3, 3) < 3, 'Post next and Post all still keep the cap')
        """)

    def test_a_typed_price_below_the_floor_warns_and_a_price_above_it_does_not(self):
        run(BASE + r"""
        UI.show('sell:sale')
        putBag(0, 1, 10, 20)
        fire('BAG_UPDATE_DELAYED')
        price('c:10', 500)
        F.Rules.apply(s, { minPricePercent = 300 }, { minPricePercent = 'exact' })
        UI.selectSell(F.AH.bagItems()[1])
        price('c:10', 500)
        UI.refresh()
        assert(UI.postButton:GetText() == 'Post' and not rawget(UI.postButton, 'limits'))
        UI.sellPrice:SetText('2s 50c')
        UI.refresh()
        assert(UI.postButton:GetText() == 'Approve once', UI.postButton:GetText())
        assert(hover(UI.postButton):find('Price floor: at least 3s each, this post asks 2s 50c.', 1, true),
            hover(UI.postButton))
        """)

    # The window's own Sell tab, one item of the bags in its form.
    TAB = BASE + r"""
        T.wayFree = function() return true end
        T.postShown = function() return true end
        T.wayReady = function() return true end
        putBag(0, 1, 10, 20)
        local function shown(text, kind)
            for _, w in ipairs(widgets) do
                if w.kind == kind and w:IsVisible() and w:GetText() == text then return w end
            end
        end
        local function open()
            UI.win.show('sell')
            price('c:10', 150)
            UI.selectAuctionItem(F.AH.bagItems()[1])
            local post = shown('Approve once', 'Button') or shown('Post auction', 'Button')
            local boxes = {}
            for _, w in ipairs(widgets) do
                if w.kind == 'EditBox' and w:IsVisible() then boxes[#boxes + 1] = w end
            end
            return post, boxes[4], boxes
        end
    """

    def test_the_sell_tab_posts_past_a_cap_with_approve_once(self):
        run(self.TAB + r"""
        F.Rules.apply(s, { listingCap = 1 }, { listingCap = 'exact' })
        owned = { { auctionID = 5, itemKey = { itemID = 10 }, quantity = 1, buyoutAmount = 900, status = 0 } }
        fire('OWNED_AUCTIONS_UPDATED')
        local post, quantity = open()
        assert(quantity:GetText() == '20', quantity:GetText())
        assert(post:GetText() == 'Approve once' and post:IsEnabled(), post:GetText())
        assert(hover(post):find('Active listing cap: 1 allowed, 1 on sale now.', 1, true), hover(post))
        assert(shown('Beyond your selling limits. Hover the button to see which.', 'FontString'))
        post:Click()
        assert(posted() == 20, tostring(F.Engine.message))
        """)

    def test_the_sell_tab_keeps_the_quantity_the_limits_allow(self):
        run(self.TAB + r"""
        F.Rules.apply(s, { stackShare = 5 }, { stackShare = 'exact' })
        local post, quantity = open()
        UI.refreshHousePage()
        assert(quantity:GetText() == '5', quantity:GetText())
        assert(post:GetText() == 'Post auction' and not rawget(post, 'limits'), post:GetText())
        quantity:SetText('6')
        assert(post:GetText() == 'Approve once', post:GetText())
        assert(hover(post):find('Stack size: 5 units at most.', 1, true), hover(post))
        quantity:SetText('5')
        assert(post:GetText() == 'Post auction', post:GetText())
        """)

    def test_the_sell_tab_leaves_the_reserve_in_the_bags(self):
        run(self.TAB + r"""
        for _, case in ipairs({ { 5, 0, '15', 'Post auction' }, { 0, 10, '10', 'Post auction' }, { 30, 0, '20', 'Approve once' } }) do
            F.Rules.apply(s, { reserveShare = case[1], stackShare = case[2] }, { reserveShare = 'exact', stackShare = 'exact' })
            UI.win.show('buy')
            local post, quantity = open()
            for _ = 1, 3 do
                assert(quantity:GetText() == case[3], case[1] .. ' ' .. quantity:GetText())
                assert(post:GetText() == case[4], post:GetText())
                UI.refreshHousePage()
            end
        end
        """)

    def test_the_sell_tab_names_the_floor_when_better_prices_are_waited_for(self):
        run(self.TAB + r"""
        F.Data.addPosition(c, 'c:10', 'Linen Cloth', 20, 10000, 'flip', 150, now)
        s.belowMin = 'hold'
        local post = open()
        assert(post:GetText() == 'Approve once' and post:IsEnabled(), post:GetText())
        assert(hover(post):find('this post asks 1s 49c.', 1, true), hover(post))
        post:Click()
        local qty, unit = posted()
        assert(qty == 20 and unit == 149, tostring(unit) .. ' ' .. tostring(F.Engine.message))
        """)

    def test_post_next_offers_what_only_the_limits_keep_back(self):
        run(BASE + r"""
        T.wayFree = function() return true end
        T.postShown = function() return true end
        putBag(0, 1, 10, 20)
        F.Data.addPosition(c, 'c:10', 'Linen Cloth', 20, 1000, 'flip', 150, now)
        price('c:10', 150)
        F.Rules.apply(s, { reserveShare = 30 }, { reserveShare = 'exact' })
        local ready, kept = T.toPost()
        assert(#ready == 0 and #kept == 1)
        local ok, why = T.postNext()
        assert(not ok and why == 'over_limits' and not posted(), tostring(why))
        UI.show('sell:sale')
        UI.refresh()
        assert(UI.postNext:GetText() == 'Approve once' and UI.postNext:IsEnabled(), UI.postNext:GetText())
        local tip = hover(UI.postNext)
        assert(tip:find('Keep in bags: 30 of this item stay with you.', 1, true), tip)
        UI.postNext:Click()
        assert(posted() == 20, tostring(F.Engine.message))
        """)

    def test_waiting_for_a_better_price_is_approved_at_the_market_price(self):
        run(BASE + r"""
        T.wayFree = function() return true end
        putBag(0, 1, 10, 20)
        F.Data.addPosition(c, 'c:10', 'Linen Cloth', 20, 10000, 'flip', 150, now)
        price('c:10', 150)
        s.belowMin = 'hold'
        assert(T.clickPrice(F.AH.bagItems()[1]) == nil)
        local ready, kept = T.toPost()
        local item, qty, unit, over = T.limitedPost(ready, kept)
        assert(item and item.key == 'c:10' and qty == 20 and unit == 149 and over[1].id == 'floor', tostring(unit))
        assert(not T.postNext())
        local shown = { item = item, qty = qty, price = unit }
        price('c:10', 120)
        local ok, why = T.postNext(shown)
        assert(not ok and why == 'post_changed' and posted() == nil, 'only the price the button showed: ' .. tostring(why))
        shown.price = 119
        assert(T.postNext(shown) and posted() == 20)
        """)

    def test_a_price_that_changed_under_the_button_is_shown_first(self):
        run(BASE + r"""
        T.wayFree = function() return true end
        putBag(0, 1, 10, 20)
        F.Data.addPosition(c, 'c:10', 'Linen Cloth', 20, 10000, 'flip', 150, now)
        price('c:10', 150)
        s.belowMin = 'hold'
        UI.show('sell:sale'); UI.refresh()
        assert(UI.postNext:GetText() == 'Approve once' and UI.postNext.approve.price == 149)
        T.rememberPrice('c:10', { { unit = 120, qty = 100 } })
        UI.postNext:Click()
        assert(posted() == nil and F.Engine.message == 'post_changed', tostring(F.Engine.message))
        UI.refresh()
        assert(UI.postNext.approve.price == 119)
        UI.postNext:Click()
        local qty, each = posted()
        assert(qty == 20 and each == 119, tostring(each))
        """)

    def test_the_least_price_covers_the_cut_of_the_whole_lot(self):
        # The cut is rounded down to the copper: one unit at 19 pays none of it, 26 of them pay 24.
        run(BASE + r"""
        T.wayFree = function() return true end
        s.sellMinReturn = 0
        local function floor(kind, key) return (T.floorFor({ key = key, kind = kind })) end
        F.Data.addPosition(c, 'c:10', 'Linen Cloth', 26, 26 * 19, 'flip', 40, now)
        F.Data.addPosition(c, 'i:30', 'Linen Bag', 26, 26 * 19, 'flip', 40, now)
        assert(floor('commodity', 'c:10') == 20 and F.Market.net(20, 26) == 494)
        assert(floor('item', 'i:30') == 19, 'items sell one by one')
        """)

    def test_an_item_within_the_limits_goes_first(self):
        run(BASE + r"""
        putBag(0, 1, 10, 20); putBag(0, 2, 30, 1)
        F.Data.addPosition(c, 'c:10', 'Linen Cloth', 20, 1000, 'flip', 150, now)
        F.Data.addPosition(c, 'i:30', 'Linen Bag', 1, 100, 'flip', 90000, now)
        price('c:10', 150); price('i:30', 90000)
        F.Rules.apply(s, { reserveShare = 5, stackShare = 20 }, { reserveShare = 'exact', stackShare = 'exact' })
        local ready, kept = T.toPost()
        assert(#ready == 1 and ready[1].key == 'c:10' and #kept == 1 and kept[1].key == 'i:30', #ready .. ' ' .. #kept)
        assert(T.limitedPost(ready, kept) == nil, 'the cloth can still be posted')
        assert(T.postNext({ item = kept[1], qty = 1, price = 90000 }) == false, 'a stale approval posts nothing')
        """)


class SimpleTests(unittest.TestCase):
    CODE = BASE + r"""
    T.wayFree = function() return true end
    T.postShown = function() return true end
    UI.frame:Hide()
    UI.setMode('simple')
    UI.showSimple()
    putBag(0, 1, 10, 20)
    fire('BAG_UPDATE_DELAYED')
    price('c:10', 150)
    """

    def test_a_chosen_item_posts_its_stack_without_a_typed_quantity(self):
        run(self.CODE + r"""
        UI.simple.tabs.sell:Click()
        price('c:10', 150)
        UI.refresh()
        UI.simple.rows[1]:Click()
        price('c:10', 150)
        UI.refresh()
        assert(UI.simple.main:GetText() == 'Post', UI.simple.main:GetText())
        UI.simple.main:Click()
        assert(posted() == 20, tostring(F.Engine.message))
        """)

    def test_an_item_over_the_limits_stays_listed_and_takes_a_click_not_the_wheel(self):
        run(self.CODE + r"""
        F.Rules.apply(s, { reserveShare = 30 }, { reserveShare = 'exact' })
        UI.simple.tabs.sell:Click()
        price('c:10', 150)
        UI.refresh()
        assert(UI.simple.rows[1]:IsShown() and UI.simple.main:GetText() == 'Approve once', UI.simple.main:GetText())
        UI.simple.wheelPress:Click()
        assert(not posted(), 'the wheel posts within the limits only')
        UI.simple.main:Click()
        assert(posted() == 20, tostring(F.Engine.message))
        """)

    def test_a_chosen_item_without_a_price_is_read_first_and_the_window_says_so(self):
        run(self.CODE + r"""
        UI.simple.tabs.sell:Click()
        T.prices['c:10'] = nil
        UI.refresh()
        UI.simple.rows[1]:Click()
        UI.refresh()
        assert(UI.simple.main:GetText() == 'Check price', UI.simple.main:GetText())
        assert(UI.simple.main:IsEnabled())
        local asked
        T.readPrices = function(list) asked = list[1].key end
        UI.simple.main:Click()
        UI.refresh()
        assert(asked == 'c:10', 'the click reads the price')
        local said = UI.simple.say:GetText()
        assert(said:find('Checking the current price first', 1, true), said)
        assert(not posted())
        price('c:10', 150)
        UI.refresh()
        assert(UI.simple.main:GetText() == 'Post', UI.simple.main:GetText())
        UI.simple.main:Click()
        assert(posted() == 20, tostring(F.Engine.message))
        """)

    def test_a_refused_post_says_why_in_the_simple_window(self):
        run(self.CODE + r"""
        UI.simple.tabs.sell:Click()
        T.prices['c:10'] = { at = now, rows = {} }
        T.suggest = function() return 150, nil, nil, 'vendor' end
        UI.refresh()
        UI.simple.rows[1]:Click()
        UI.simple.main:Click()
        UI.refresh()
        local said = UI.simple.say:GetText()
        assert(said:find('No price for this item yet', 1, true), said)
        T.suggest = function() return 150, nil, 151, 'undercut' end
        T.wayFree = function() return false end
        UI.simple.main:Click()
        UI.refresh()
        said = UI.simple.say:GetText()
        assert(said:find('is busy with one', 1, true), said)
        assert(not posted())
        """)


class DepositTests(unittest.TestCase):
    PURSE = BASE + r"""
        C_AuctionHouse.CalculateCommodityDeposit = function(_, d, qty) return 100 * qty end
        C_AuctionHouse.CalculateItemDeposit = function(_, d, qty) return 700 * qty end
        T.wayFree = function() return true end
        T.postShown = function() return true end
        local function plain(text) return (tostring(text):gsub('|c%x%x%x%x%x%x%x%x', ''):gsub('|r', '')) end
    """

    def test_a_deposit_over_the_purse_is_said_before_the_post(self):
        run(self.PURSE + r"""
        putBag(0, 1, 10, 20)
        local item = F.AH.bagItems()[1]
        money = 1250
        local ok, why = T.post(item, 20, 500, 3)
        assert(not ok and posted() == nil, 'nothing is sent')
        assert(plain(why) == 'The deposit is 20s and you have 12s 50c. You can post 12 at most.', plain(why))
        assert(not T.postingNow() and T.lastPost == nil, 'the buttons stay on')
        assert(T.post(item, 12, 500, 3))
        assert(posted() == 12)
        """)

    def test_no_unit_can_be_posted(self):
        run(self.PURSE + r"""
        putBag(0, 1, 10, 20)
        money = 99
        local ok, why = T.post(F.AH.bagItems()[1], 20, 500, 3)
        assert(not ok and plain(why) == 'The deposit is 20s and you have 99c.', plain(why))
        """)

    def test_separate_items_pay_a_deposit_each(self):
        run(self.PURSE + r"""
        addItem(77, 'Sealed Letter', 100, 'item')
        putBag(0, 1, 77, 5)
        local item = F.AH.bagItems()[1]
        money = 1500
        local ok, why = T.post(item, 5, 500, 3)
        assert(not ok and plain(why) == 'The deposit is 35s and you have 15s. You can post 2 at most.', plain(why))
        """)

    def test_a_deposit_the_game_does_not_say_stops_nothing(self):
        run(self.PURSE + r"""
        C_AuctionHouse.CalculateCommodityDeposit = nil
        putBag(0, 1, 10, 20)
        money = 0
        assert(T.post(F.AH.bagItems()[1], 20, 500, 3))
        assert(posted() == 20)
        """)

    def test_post_all_says_how_many_items_are_left(self):
        run(self.PURSE + r"""
        addItem(11, 'Silk Cloth', 10, 'commodity')
        putBag(0, 1, 10, 20); putBag(0, 2, 11, 5)
        price('c:10', 500); price('c:11', 500)
        money = 50
        local ok, why = T.postAll()
        assert(not ok and posted() == nil)
        assert(plain(why):find('and you have 50c. Items left to post: 2.', 1, true), plain(why))
        """)


if __name__ == "__main__":
    unittest.main()
