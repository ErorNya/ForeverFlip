"""Exercise the actual Sell, Auctions and Bids controls and their async server replies."""

import unittest

from test_addon import SETUP, run


BASE = SETUP + """
local F = ForeverFlip
local T, UI = F.Trade, F.UI
local function visible(text, kind)
    for _, w in ipairs(widgets) do
        if w:GetText() == text and w:IsVisible() and (not kind or w.kind == kind) then return w end
    end
end
local function row()
    for _, w in ipairs(widgets) do
        local entry = rawget(w, 'entry')
        if type(entry) == 'table' and entry.auction and w:IsVisible() then return w end
    end
end
-- Opens or closes the bags under the Items in bags field, whose caption is the item for sale.
local function openBags()
    local box = visible('Items in bags', 'FontString').parent
    for _, w in ipairs(widgets) do
        if w.kind == 'Button' and w.parent == box and rawget(w, 'caption') then return w:Click() end
    end
end
-- What the hover of the item for sale says about the bags.
local function held(text)
    local found
    local tip = GameTooltip
    GameTooltip = setmetatable({}, { __index = function() return function() end end })
    local show = UI.showTooltip
    UI.showTooltip = function() end
    function GameTooltip:AddLine(line) if line == text then found = true end end
    for _, w in ipairs(widgets) do
        if w.kind == 'Button' and w:IsVisible() and w.scripts.OnEnter and w.parent == visible('Post auction', 'Button').parent then
            pcall(w.scripts.OnEnter, w)
        end
    end
    GameTooltip, UI.showTooltip = tip, show
    return found
end
local function sell()
    putBag(0, 1, 10, 3)
    T.clickPrice = function() return 40506 end
    UI.win.show('sell')
    UI.selectAuctionItem(F.AH.readBags()[1])
    local fields = {}
    for _, w in ipairs(widgets) do
        if w.kind == 'EditBox' and w:IsVisible() then fields[#fields + 1] = w end
    end
    assert(#fields == 4)
    -- Quantity first, then gold, silver and copper.
    return visible('Post auction', 'Button'), { fields[4], fields[1], fields[2], fields[3] }
end
"""


class SellFormTests(unittest.TestCase):
    def test_right_click_both_bag_views_prepares_only_the_available_stock(self):
        run(BASE + """
        enableHooks()
        function ContainerFrameItemButton_OnClick() end
        local modified = false
        IsModifierKeyDown=function() return modified end
        putBag(0,1,10,20)
        putBag(1,2,10,15)
        putBag(1,3,10,3)
        bags[0][1].isLocked=true
        bags[1][3].isBound=true
        UI.win.show('sell')
        openBags()
        local grid, quantity
        for _,w in ipairs(widgets) do
            if w:IsVisible() and rawget(w,'bagItem') and w.bagItem.slot==2 then grid=w end
            if w.kind=='EditBox' and w:IsVisible() then quantity=w end
        end
        assert(grid and grid.clicks[2]=='RightButtonUp')
        grid.scripts.OnClick(grid, 'RightButton')
        assert(held('In bags 35  •  Available 15') and quantity:GetText()=='15')
        bags[0][1].isLocked=false
        fire('ITEM_LOCK_CHANGED',0,1)
        UI.refreshHousePage()
        assert(held('In your bags • 35') and quantity:GetText()=='35')
        quantity:SetText('9')
        C_AuctionHouse.GetAvailablePostCount=function() return 12 end
        UI.refreshHousePage()
        assert(held('In bags 35  •  Available 12') and quantity:GetText()=='9')
        local cell={GetBagID=function() return 1 end,GetID=function() return 2 end}
        modified=true
        ContainerFrameItemButton_OnClick(cell,'RightButton')
        modified=false
        ContainerFrameItemButton_OnClick(cell,'LeftButton')
        assert(quantity:GetText()=='9')
        ContainerFrameItemButton_OnClick(cell,'RightButton')
        assert(quantity:GetText()=='12' and not lastCall('PostCommodity'))
        assert(#soldToVendor==0 and bags[1][2].stackCount==15)
        """)

    def test_hidden_native_form_releases_only_its_own_selection(self):
        run(BASE + """
        enableHooks()
        putBag(0,1,10,20)
        putBag(1,2,10,15)
        local loc={GetBagAndSlot=function() return 0,1 end}
        local house=AuctionHouseFrame
        house.CommoditiesSellFrame={GetItem=function(self) return self.item end,
            SetItem=function(self,item) assert(self.item==loc and item==nil);self.item=nil end}
        function house:SetPostItem(item)
            self.CommoditiesSellFrame.item=item
            bags[0][1].isLocked=true
        end
        UI.win.show('sell')
        house:SetPostItem(loc)
        assert(not house.CommoditiesSellFrame.item)
        bags[0][1].isLocked=false
        fire('ITEM_LOCK_CHANGED',0,1)
        UI.refreshHousePage()
        assert(held('In your bags • 35') and not lastCall('PostCommodity'))
        UI.win.show('buy')
        house:SetPostItem(loc)
        assert(house.CommoditiesSellFrame.item==loc)
        """)

    # The game tells a page about the text it put into a box itself one frame later.
    LATE = BASE + """
        function ContainerFrameItemButton_OnClick() end
        enableHooks()
        putBag(0,1,10,3)
        putBag(0,2,10,20)
        UI.win.show('sell')
        UI.selectAuctionItem(F.AH.readBags()[1])
        local boxes={}
        for _,w in ipairs(widgets) do
            if w.kind=='EditBox' and w:IsVisible() then boxes[#boxes+1]=w end
        end
        local gold,silver,copper,quantity=unpack(boxes)
        local post=visible('Post auction','Button')
        local function price()
            return (tonumber(gold:GetText()) or 0)*10000+(tonumber(silver:GetText()) or 0)*100
                +(tonumber(copper:GetText()) or 0)
        end
        local function typed(box,text) box.text=text; box.scripts.OnTextChanged(box,true) end
        local function rightClick(slot)
            ContainerFrameItemButton_OnClick({GetBagID=function() return 0 end,GetID=function() return slot end},
                'RightButton')
        end
        T.prices={}
        F.Deals.search=nil
        deferText=true
        now=now+1
    """

    def test_the_first_right_click_shows_the_price(self):
        run(self.LATE + """
        rightClick(2)
        assert(F.Deals.search and F.Deals.search.key=='c:10','the click asks for the price')
        assert(price()==0)
        nextFrame()
        answer()
        nextFrame()
        UI.refreshHousePage()
        assert(price()==T.clickPrice(F.AH.readBags()[1]) and price()>0,'price '..price())
        assert(post:IsEnabled())
        """)

    def test_a_price_typed_while_the_search_runs_stays(self):
        run(self.LATE + """
        rightClick(2)
        nextFrame()
        typed(silver,'77')
        answer()
        nextFrame()
        assert(price()==7700,'price '..price())
        """)

    def test_the_quantity_the_page_chose_follows_the_bags_and_a_typed_one_stays(self):
        run(self.LATE + """
        C_AuctionHouse.GetAvailablePostCount=function() return 3 end
        rightClick(2)
        nextFrame()
        assert(quantity:GetText()=='3')
        C_AuctionHouse.GetAvailablePostCount=function() return 23 end
        UI.refreshHousePage()
        assert(quantity:GetText()=='23',quantity:GetText())
        nextFrame()
        typed(quantity,'5')
        typed(quantity,'23')
        typed(quantity,'5')
        UI.refreshHousePage()
        assert(quantity:GetText()=='5')
        """)

    def test_bag_grid_checks_the_slot_and_keeps_user_prices_after_a_late_search(self):
        run(BASE + """
        putBag(0,1,10,3)
        putBag(0,2,10,2)
        putBag(0,3,10,6)
        bags[0][2].isLocked=true
        bags[0][3].isBound=true
        C_AuctionHouse.GetAvailablePostCount=function() return 11 end
        UI.win.show('sell')
        openBags()
        local cells,fields={},{}
        for _,w in ipairs(widgets) do
            if w:IsVisible() and rawget(w,'bagItem') then cells[w.bagItem.slot]=w end
            if w.kind=='EditBox' and w:IsVisible() then fields[#fields+1]=w end
        end
        fields={fields[4],fields[1],fields[2],fields[3]}
        local post=visible('Post auction','Button')
        assert(cells[1] and cells[2] and not cells[2]:IsEnabled() and not cells[3])
        cells[1]:Click()
        assert(fields[1]:GetText()=='3' and not post:IsEnabled())
        assert(F.Deals.search and F.Deals.search.key=='c:10')
        fields[4]:SetText('77')
        answer()
        UI.refreshHousePage()
        assert(fields[4]:GetText()=='77' and post:IsEnabled())
        fields[1]:SetText('4')
        assert(not post:IsEnabled())
        fields[1]:SetText('2')
        post:Click()
        local sent=assert(lastCall('PostCommodity'))
        assert(sent[4]==2 and sent[5]%100==77)
        fire('AUCTION_HOUSE_AUCTION_CREATED',816)
        F.Engine.message='scan_done'
        UI.refreshHousePage()
        assert(fields[1]:GetText()=='' and not post:IsEnabled())
        """)

    def test_scroll_to_next_bag_page_and_revalidate_before_selecting(self):
        run(BASE + """
        for i=1,30 do putBag(math.floor((i-1)/16),1+(i-1)%16,10,i) end
        T.clickPrice=function() return 40506 end
        UI.win.show('sell')
        openBags()
        local first
        for _,w in ipairs(widgets) do
            if rawget(w,'bagItem') and w:IsVisible() then first=w;break end
        end
        assert(first and first.bagItem.count==1 and visible('1 / 2'))
        first.parent.scripts.OnMouseWheel(first.parent,-1)
        assert(first.bagItem.count==29 and visible('2 / 2'))
        putBag(1,13,30,1)
        first:Click()
        assert(not F.Deals.searching() and first:IsVisible(), 'another item stands in that slot now')
        """)

    def test_forever_keeps_edited_copper_and_quantity_after_a_delayed_warning(self):
        run(BASE + """
        local confirmed
        C_AuctionHouse.ConfirmPostCommodity = function(_, duration, qty, price)
            assert(not confirmed and duration == 3 and qty == 2 and price == 40507)
            confirmed = true
        end
        local post, fields = sell()
        fields[1]:SetText('2')
        fields[4]:SetText('7')
        post:Click()
        assert(lastCall('PostCommodity')[5] == 40507 and not post:IsEnabled())
        fire('AUCTION_HOUSE_POST_WARNING')
        UI.refreshHousePage()
        assert(T.pendingPost and visible('Confirm') and post:IsEnabled())
        assert(not confirmed and fields[1]:GetText() == '2' and fields[4]:GetText() == '7')
        post:Click()
        assert(confirmed and not T.pendingPost)
        fire('AUCTION_HOUSE_AUCTION_CREATED', 801)
        UI.refreshHousePage()
        assert(not post:IsEnabled() and fields[1]:GetText() == '')
        local c = F.Engine.char()
        local e = c.journal[#c.journal]
        assert(e.kind == 'post' and e.amount == 81014 and e.qty == 2 and e.hours == 24)
        """)

    def test_lock_or_slot_replacement_before_click_prevents_a_post(self):
        run(BASE + """
        local post = sell()
        assert(post:IsEnabled())
        bags[0][1].isLocked = true
        post:Click()
        assert(not lastCall('PostCommodity') and not post:IsEnabled())
        bags[0][1].isLocked = false
        now = now + 1
        UI.refreshHousePage()
        assert(post:IsEnabled())
        putBag(0, 1, 30, 1)
        now = now + 1
        UI.refreshHousePage()
        assert(not post:IsEnabled() and not lastCall('PostItem'))
        """)

    def test_late_creation_is_booked_even_after_the_window_closes(self):
        run(BASE + """
        local post = sell()
        post:Click()
        fire('AUCTION_HOUSE_CLOSED')
        fire('AUCTION_HOUSE_AUCTION_CREATED', 801)
        local c = F.Engine.char()
        assert(#c.journal == 1 and c.journal[1].amount == 3 * 40506)
        assert(c.listings[1].ids[1] == 801)
        """)

    def test_editing_after_a_warning_requires_a_new_request_even_if_reverted(self):
        run(BASE + """
        local post, fields = sell()
        postNeedsConfirm = true
        post:Click()
        assert(T.pendingPost and visible('Confirm'))
        fields[1]:SetText('2')
        UI.refreshHousePage()
        assert(not T.pendingPost and not visible('Confirm'))
        fields[1]:SetText('3')
        UI.refreshHousePage()
        C_AuctionHouse.ConfirmPostCommodity = function() error('unreviewed post') end
        post:Click()
        assert(T.pendingPost and visible('Confirm'))
        """)

    def test_reopening_the_house_never_confirms_an_earlier_request(self):
        run(BASE + """
        putBag(0, 1, 30, 1)
        local item = F.AH.bagItems()[1]
        postNeedsConfirm = true
        assert(select(2, T.post(item, 1, 29900, 3)) == 'confirm')
        fire('AUCTION_HOUSE_CLOSED')
        fire('AUCTION_HOUSE_SHOW')
        assert(select(2, T.post(item, 1, 29900, 3)) == 'confirm')
        assert(not lastCall('ConfirmPostItem'))
        """)

    def test_missing_confirmation_api_never_records_or_repeats_a_post(self):
        run(BASE + """
        sell()
        postNeedsConfirm = true
        local item = F.AH.bagItems()[1]
        local first, firstWhy = T.post(item, 3, 40506, 3)
        assert(first and firstWhy == 'confirm' and T.pendingPost)
        C_AuctionHouse.ConfirmPostCommodity = nil
        local sent = assert(lastCall('PostCommodity'))
        local ok, why = T.post(item, 3, 40506, 3)
        assert(not ok and why == 'post_unavailable')
        assert(lastCall('PostCommodity') == sent)
        assert(not T.pendingPost and not T.lastItem and not T.lastPost)
        assert(not (F.db.lastPosted and F.db.lastPosted['c:10']))
        """)

    def test_missing_or_broken_item_confirmation_never_sends_a_second_post(self):
        run(BASE + """
        putBag(0, 1, 30, 1)
        local item = F.AH.bagItems()[1]
        postNeedsConfirm = true
        for _, reason in ipairs({'post_unavailable', 'error'}) do
            assert(select(2, T.post(item, 1, 29900, 3)) == 'confirm')
            local sent = assert(lastCall('PostItem'))
            C_AuctionHouse.ConfirmPostItem = nil
            if reason == 'error' then C_AuctionHouse.ConfirmPostItem = function() error('declined') end end
            local ok, why = T.post(item, 1, 29900, 3)
            assert(not ok and why == reason)
            assert(not T.pendingPost and not T.lastItem and not T.lastPost and lastCall('PostItem') == sent)
        end
        """)

    def test_rejection_revokes_the_warning_without_overwriting_a_known_price(self):
        run(BASE + """
        local post = sell()
        F.db.lastPosted = {['c:10'] = 30000}
        post:Click()
        fire('AUCTION_HOUSE_POST_ERROR')
        UI.refreshHousePage()
        assert(F.Engine.message == 'post_rejected' and post:IsEnabled())
        assert(not T.pendingPost and not T.lastItem and not T.lastPost)
        fire('AUCTION_HOUSE_POST_WARNING')
        assert(not T.pendingPost and F.db.lastPosted['c:10'] == 30000)
        postNeedsConfirm = true
        post:Click()
        assert(T.pendingPost)
        fire('AUCTION_HOUSE_POST_ERROR')
        UI.refreshHousePage()
        assert(not T.pendingPost and not visible('Confirm'))
        assert(#F.Engine.char().journal == 0 and F.db.lastPosted['c:10'] == 30000)
        """)

    def test_events_during_post_are_never_lost_or_treated_as_another_post(self):
        run(BASE + """
        sell()
        local item = F.AH.bagItems()[1]
        C_AuctionHouse.PostCommodity = function() fire('AUCTION_HOUSE_POST_ERROR') return true end
        local ok, why = T.post(item, 3, 40506, 3)
        assert(not ok and why == 'post_rejected' and not T.pendingPost and not T.postingNow())
        C_AuctionHouse.PostCommodity = function() fire('AUCTION_HOUSE_POST_WARNING') return false end
        assert(select(2, T.post(item, 3, 40506, 3)) == 'confirm' and T.pendingPost)
        C_AuctionHouse.ConfirmPostCommodity = function() fire('AUCTION_HOUSE_AUCTION_CREATED', 812) end
        assert(select(2, T.post(item, 3, 40506, 3)) == 'post_sent')
        fire('AUCTION_HOUSE_POST_ERROR')
        assert(T.lastItem.completed and not T.pendingPost and not T.lastPost)
        assert(#F.Engine.char().journal == 1 and F.db.lastPosted['c:10'] == 40506)
        """)

    def test_repeated_or_malformed_creation_ids_do_not_complete_two_auctions(self):
        run(BASE + """
        putBag(0, 1, 30, 1)
        putBag(0, 2, 30, 1)
        C_AuctionHouse.GetAvailablePostCount=function() return 2 end
        assert(T.post(F.AH.bagItems()[1], 2, 29900, 3))
        for _, id in ipairs({0, -3, 2.5, 'x', 0/0}) do fire('AUCTION_HOUSE_AUCTION_CREATED', id) end
        assert(#F.Engine.char().journal == 0)
        fire('AUCTION_HOUSE_AUCTION_CREATED', 777)
        fire('AUCTION_HOUSE_AUCTION_CREATED', 777)
        fire('AUCTION_HOUSE_POST_ERROR')
        assert(T.postingNow() and #T.lastPost.ids == 1)
        fire('AUCTION_HOUSE_AUCTION_CREATED', 778)
        assert(not T.postingNow() and #F.Engine.char().journal == 1 and T.lastItem.completed)
        """)

    def test_a_warning_for_a_closed_form_never_confirms_a_new_listing(self):
        run(BASE + """
        local post = sell()
        post:Click()
        UI.win.show('buy')
        fire('AUCTION_HOUSE_POST_WARNING')
        assert(not T.pendingPost and not T.postingNow())
        UI.win.show('sell')
        UI.refreshHousePage()
        assert(post:GetText()=='Post auction' and not visible('Confirm'), 'the first item of the bags, not the old request')
        """)

    DEPOSIT = """
        local rate = 2500
        local asked
        C_AuctionHouse.CalculateItemDeposit = function(loc, duration, qty)
            asked = duration
            return rate and rate * duration * qty
        end
        C_AuctionHouse.CalculateCommodityDeposit = function(_, duration, qty)
            return rate and rate * duration * qty
        end
        local function shown()
            for _, w in ipairs(widgets) do
                if w:GetText() == 'Deposit' and w:IsVisible() then
                    local after
                    for _, v in ipairs(widgets) do
                        if v == w then after = true
                        elseif after and (v:GetText() or '') ~= '' and v:IsVisible() then return v:GetText() end
                    end
                end
            end
        end
        local function open(id, count)
            putBag(0, 1, id, count)
            UI.win.show('sell')
            UI.selectAuctionItem(F.AH.readBags()[1])
            UI.refreshHousePage()
        end
    """

    def test_an_item_never_posted_before_shows_the_deposit_of_the_game(self):
        run(BASE + self.DEPOSIT + """
        open(30, 1)
        assert(not next(F.db.deposits or {}), 'nothing learned yet')
        assert(shown() == F.Util.exactMoney(2500 * (asked or 3), true), tostring(shown()))
        """)

    def test_a_commodity_shows_the_deposit_of_its_whole_stack(self):
        run(BASE + self.DEPOSIT + """
        rate = 7
        F.db.settings.duration = 3
        open(10, 3)
        assert(shown() == F.Util.exactMoney(7 * 3 * 3, true), tostring(shown()))
        """)

    def test_an_unknown_deposit_is_not_shown_as_zero(self):
        run(BASE + self.DEPOSIT + """
        rate = nil
        open(30, 1)
        assert(shown() == '—', tostring(shown()))
        """)

    def test_retail_shows_actual_hours_and_accepts_only_whole_silver(self):
        run(BASE + """
        GetBuildInfo = function() return '12.0.1','1','Nov 1 2026',120001 end
        fire('AUCTION_HOUSE_CLOSED')
        fire('AUCTION_HOUSE_SHOW')
        local post, fields = sell()
        assert(visible('48 h', 'Button') and not fields[4]:IsEnabled())
        assert(fields[4]:GetText() == '0')
        visible('48 h', 'Button'):Click()
        visible('12 h', 'Button'):Click()
        post:Click()
        local call = lastCall('PostCommodity')
        assert(call and call[3] == 1 and call[5] == 40500)
        assert(T.lastPost.hours == 12)
        """)


class OwnedAuctionTests(unittest.TestCase):
    def test_live_fee_requires_two_matching_clicks_and_checks_the_auction_again(self):
        run(BASE + """
        local fee=80
        C_AuctionHouse.GetCancelCost=function() return fee end
        owned={{auctionID=710,itemKey={itemID=30},quantity=1,buyoutAmount=220,timeLeftSeconds=3600}}
        UI.win.show('mine')
        assert(lastCall('QueryOwnedAuctions'))
        fire('OWNED_AUCTIONS_UPDATED')
        UI.refreshHousePage()
        row():Click()
        local cancel=assert(visible('Cancel auction','Button'))
        cancel:Click()
        assert(not lastCall('CancelAuction') and cancel:GetText()=='Confirm')
        fee=125
        cancel:Click()
        assert(not lastCall('CancelAuction') and cancel:GetText()=='Confirm')
        owned[1].status=1
        cancel:Click()
        assert(not lastCall('CancelAuction') and not cancel:IsEnabled())
        owned[1].status=0
        UI.refreshHousePage()
        row():Click()
        cancel:Click()
        assert(not lastCall('CancelAuction'))
        cancel:Click()
        assert(lastCall('CancelAuction')[2]==710 and not cancel:IsEnabled())
        """)

    def test_a_busy_way_keeps_the_chosen_auction_for_the_next_click(self):
        # The button was on while a search was out, and its click did nothing and said nothing.
        run(BASE + """
        C_AuctionHouse.GetCancelCost=function() return 0 end
        owned={{auctionID=712,itemKey={itemID=30},quantity=1,buyoutAmount=220,timeLeftSeconds=3600}}
        UI.win.show('mine')
        fire('OWNED_AUCTIONS_UPDATED')
        UI.refreshHousePage()
        row():Click()
        F.Deals.search={key='c:999',item={id=999,kind='commodity'},source='sniper',at=now,callbacks={}}
        UI.refreshHousePage()
        local cancel=assert(visible('Cancel auction','Button'))
        assert(cancel:IsEnabled(), 'a sniper search keeps Cancel on')
        cancel:Click()
        assert(not lastCall('CancelAuction') and (F.Deals.holdUntil or 0) > F.Engine.clock(), 'the background rests')
        assert(visible('The auction house is busy. Try again in a moment.'), 'and the page says so')
        F.Deals.search=nil
        cancel:Click()
        assert(lastCall('CancelAuction')[2]==712, 'the next click cancels the same auction')
        """)

    def test_unavailable_cancel_fee_or_explicit_refusal_does_not_record_a_cancellation(self):
        run(BASE + """
        owned={{auctionID=711,itemKey={itemID=30},quantity=1,buyoutAmount=220,timeLeftSeconds=3600}}
        C_AuctionHouse.GetCancelCost=function() error('late') end
        UI.win.show('mine')
        row():Click()
        local cancel=visible('Cancel auction','Button')
        assert(not cancel:IsEnabled())
        C_AuctionHouse.GetCancelCost=function() return 0 end
        C_AuctionHouse.CancelAuction=function() return false end
        UI.refreshHousePage()
        assert(cancel:IsEnabled())
        cancel:Click()
        assert(not T.cancelled[711] and T.canCancel(row().entry.auction))
        """)

    def test_unavailable_bids_never_show_owned_listings(self):
        run(BASE + """
        owned = {{ auctionID=701, itemKey={itemID=30}, quantity=1, buyoutAmount=220, timeLeftSeconds=3600 }}
        fire('OWNED_AUCTIONS_UPDATED')
        UI.win.show('mine')
        assert(row() and row().entry.auction.auctionID == 701)
        C_AuctionHouse.GetBidInfo = nil
        visible('Bids').parent:Click()
        assert(not row() and not visible('Cancel auction', 'Button'))
        """)

    def test_bid_again_asks_the_same_rule_as_my_bids(self):
        run(BASE + """
        local answered
        F.Bids.answer = function(id, answer, shown) answered = { id, answer, shown } return true end
        F.Bids.mine = function() return {{ auctionID=703, canBid=can, next=140 }} end
        F.Trade.wayShown = function() return true end
        F.AH.bids = function()
            return {{ id=30, key='c:30', auctionID=703, qty=1, bid=130, minBid=140, buyout=900, timeLeft=3600 }}
        end
        UI.win.show('mine')
        visible('Bids').parent:Click()
        local r = assert(row(), 'the bid is listed')
        r:Click()
        local again = assert(visible('Bid again', 'Button'))
        assert(not visible('Cancel auction', 'Button') and not again:IsEnabled(), 'the rule says no')
        can = true
        UI.refresh()
        r:Click(); r:Click()
        again:Click()
        assert(answered and answered[1]==703 and answered[2]=='rebid' and answered[3]==140, 'the amount its hint names')
        """)

    def test_bid_only_owned_listing_has_no_buyout(self):
        run(BASE + """
        owned = {{ auctionID=702, itemKey={itemID=30}, quantity=1, bidAmount=130, timeLeftSeconds=3600 }}
        fire('OWNED_AUCTIONS_UPDATED')
        UI.win.show('mine')
        assert(row().cells[3]:GetText() ~= '—' and row().cells[4]:GetText() == '—' and row().cells[2]:GetText() == '1')
        """)

    def test_tab_switch_drops_cancel_selection_and_a_new_click_cancels_once(self):
        run(BASE + """
        owned = {}
        for i = 1, 2 do
            owned[i] = { auctionID=702+i, itemKey={itemID=30}, quantity=1, buyoutAmount=220, timeLeftSeconds=3600 }
        end
        fire('OWNED_AUCTIONS_UPDATED')
        -- The table asks its card how many rows it has room for.
        local create = CreateFrame
        CreateFrame = function(...)
            local f = create(...)
            function f:GetHeight() return rawget(self, 'height') end
            return f
        end
        UI.win.show('mine')
        local cancel = visible('Cancel auction', 'Button')
        local function other()
            for _, w in ipairs(widgets) do
                local entry = rawget(w, 'entry')
                if type(entry) == 'table' and entry.auction and entry.auction.auctionID == 704 and w:IsVisible() then return w end
            end
        end
        other():Click()
        assert(cancel:IsEnabled() and other().bar:IsShown() and not row().bar:IsShown())
        UI.win.show('buy')
        UI.win.show('mine')
        assert(row().bar:IsShown() and not other().bar:IsShown(), 'the first one again')
        assert(not lastCall('CancelAuction'))
        cancel:Click()
        assert(lastCall('CancelAuction')[2] == 703 and not cancel:IsEnabled())
        """)


class AuctionPageTests(unittest.TestCase):
    # `n` auctions, 8 to a page, with the IDs on the screen and the two page arrows.
    MINE = BASE + """
    local function list(n)
        C_AuctionHouse.GetCancelCost=function() return 0 end
        owned={}
        for i=1,n do
            owned[i]={auctionID=i,itemKey={itemID=30},quantity=1,buyoutAmount=220,timeLeftSeconds=3600}
        end
        local create=CreateFrame
        CreateFrame=function(...)
            local f=create(...)
            function f:GetHeight() return rawget(self,'height') end
            return f
        end
        UI.win.show('mine')
        fire('OWNED_AUCTIONS_UPDATED')
        UI.refreshHousePage()
    end
    local function ids()
        local out={}
        for _,w in ipairs(widgets) do
            local entry=rawget(w,'entry')
            if type(entry)=='table' and entry.auction and w:IsVisible() then out[#out+1]=entry.auction.auctionID end
        end
        return out
    end
    local function pages()
        for _,w in ipairs(widgets) do
            if rawget(w,'pages') and rawget(w,'prev') and rawget(w,'next') and w:IsVisible() then return w end
        end
    end
    """

    def test_an_auction_off_the_screen_is_never_cancelled(self):
        run(self.MINE + """
        list(21)
        local function gone(why)
            local cancel=visible('Cancel auction','Button')
            assert(not cancel:IsEnabled(), why)
            cancel.scripts.OnClick(cancel)
            assert(not lastCall('CancelAuction'), why)
        end
        local foot=pages()
        local size=#ids()
        assert(size > 1 and size < 11, size)
        row():Click()
        assert(visible('Cancel auction','Button'):IsEnabled())
        foot.next:Click()
        assert(ids()[1]==size+1, ids()[1])
        gone('the next page')
        foot.prev:Click()
        gone('back on its page it is chosen again only by a click')
        row():Click()
        local card=row().parent
        card.scripts.OnMouseWheel(card,-1)
        gone('scrolled away')
        card.scripts.OnMouseWheel(card,1)
        row():Click()
        visible('Cancel auction','Button'):Click()
        assert(lastCall('CancelAuction')[2]==1)
        """)

    def test_a_page_has_the_same_rows_from_either_side(self):
        run(self.MINE + """
        list(21)
        local foot=pages()
        local size=#ids()
        local last=math.ceil(21/size)
        local there={}
        for i=1,last do
            there[i]=table.concat(ids(),' ')
            if i<last then foot.next:Click() end
        end
        assert(not foot.next:IsEnabled() and ids()[#ids()]==21)
        for i=last-1,1,-1 do
            foot.prev:Click()
            assert(table.concat(ids(),' ')==there[i], i..': '..table.concat(ids(),' ')..' / '..there[i])
        end
        for _,total in ipairs({8,9,16,17,21,24}) do
            local offset,seen=0,{}
            for i=1,math.ceil(total/8) do
                seen[i]=offset
                offset=UI.pageStart(offset,8,total,1)
            end
            assert(offset==math.max(0,total-8), total)
            for i=#seen-1,1,-1 do
                offset=UI.pageStart(offset,8,total,-1)
                assert(offset==(i-1)*8 and offset==seen[i], total..' '..i..' '..offset)
            end
        end
        """)

    def test_auto_duration_explains_itself_for_the_item_on_the_form(self):
        # It read the item chosen on the Selling page, so here it always asked for one.
        run(BASE + """
        F.db.settings.duration = 0
        local asked
        T.durationCosts = function(key, qty, price)
            asked = { key, qty, price }
            return { 1, 2, 3 }, 2, 5, 'market', 0
        end
        local post, fields = sell()
        local auto
        for _, w in ipairs(widgets) do
            if w.kind == 'Button' and w.value == 0 and w.parent == post.parent and w:IsVisible() then auto = w end
        end
        local function hover()
            local lines = {}
            asked = nil
            for _, name in ipairs({ 'SetText', 'AddLine' }) do
                GameTooltip[name] = function(_, line) lines[#lines + 1] = tostring(line) end
            end
            auto.scripts.OnEnter(auto)
            return table.concat(lines, ' ## ')
        end
        local text = hover()
        assert(text:find('Best will post for 8 hours.', 1, true), text)
        assert(asked[1] == 'c:10' and asked[2] == 3 and asked[3] == 40506, tostring(asked[2]) .. ' ' .. tostring(asked[3]))
        fields[1]:SetText('2')
        hover()
        assert(asked[2] == 2, 'the quantity typed')
        fields[1]:SetText('0')
        text = hover()
        assert(not asked and text:find('Select an item and quantity', 1, true), 'nothing to post')
        -- An item chosen on the Selling page is not the one on this form.
        fields[1]:SetText('3')
        UI.sellSelected = { key = 'i:30', id = 30, count = 1 }
        hover()
        assert(asked[1] == 'c:10', asked[1])
        """)

    def test_choosing_a_price_takes_the_request_for_one_away(self):
        run(BASE + """
        putBag(0,1,10,3)
        T.clickPrice=function() end
        T.checkPrice=function(_,_,done) return false end
        UI.win.show('sell')
        T.checkPrice=function(key,done) T.prices[key]={at=now,rows={{unit=547,qty=3}}} done(true,T.prices[key].rows) return true end
        UI.selectAuctionItem(F.AH.readBags()[1])
        local ask='Enter a buyout price per item.'
        local post=visible('Post auction','Button') or visible('Approve once','Button')
        assert(visible(ask) and not post:IsEnabled())
        local lot
        for _,w in ipairs(widgets) do
            local entry=rawget(w,'entry')
            if type(entry)=='table' and entry.price==547 and w:IsVisible() then lot=w end
        end
        assert(lot,'the listing is shown'):Click()
        assert(not visible(ask) and post:IsEnabled(), 'a price is chosen')
        local boxes={}
        for _,w in ipairs(widgets) do if w.kind=='EditBox' and w:IsVisible() then boxes[#boxes+1]=w end end
        for i=1,3 do boxes[i]:SetText('0') end
        assert(visible(ask) and not post:IsEnabled(), 'zero again')
        """)

    def test_an_answer_after_the_wait_takes_the_error_off_the_page(self):
        run(BASE + """
        owned={{auctionID=713,itemKey={itemID=30},quantity=4,buyoutAmount=220,timeLeftSeconds=3600}}
        UI.win.show('mine')
        now=now+F.Shopping.LOOKUP_TIMEOUT+1
        UI.refreshHousePage()
        local error='Auction data unavailable. Try Refresh.'
        assert(visible(error))
        fire('OWNED_AUCTIONS_UPDATED')
        UI.refreshHousePage()
        assert(row() and not visible(error))
        """)

    def test_the_tooltip_of_an_own_auction_tells_its_units(self):
        run(BASE + """
        owned={{auctionID=714,itemKey={itemID=30},quantity=4,buyoutAmount=220,timeLeftSeconds=3600}}
        UI.win.show('mine')
        fire('OWNED_AUCTIONS_UPDATED')
        UI.refreshHousePage()
        local r=row()
        assert(r.entry.count==4,tostring(r.entry.count))
        r.scripts.OnEnter(r)
        for _,line in ipairs(tooltipLines) do assert(not tostring(line):find('nil',1,true),line) end
        """)


if __name__ == '__main__':
    unittest.main()
