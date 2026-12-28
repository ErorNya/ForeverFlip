"""The trade queue: stuck and late answers, one purchase on screen at a time, busy and ordered buy
ways."""

import unittest

from test_addon import QUIET_SETUP, run


class StuckStateTests(unittest.TestCase):
    def test_a_quote_nobody_confirms_ends_after_a_minute(self):
        run(QUIET_SETUP + '''fullScan(); D.verify('c:10'); answer()
        assert(T.buy('c:10')); fire('COMMODITY_PRICE_UPDATED', 60, 900)
        assert(T.op and T.op.state == 'quoted')
        run(61)
        assert(not T.op and F.Engine.message == 'quote_expired', 'searches and checks go on again')''')

    def test_a_request_the_api_keeps_refusing_ends_and_spends_no_budget(self):
        run(QUIET_SETUP + '''F.AH.search = function() error('refused') end
        T.checkPrice('c:10')
        for _ = 1, 50 do run(0.2) end
        assert(not D.pending('c:10'), 'given up after three tries')
        assert(#D.sent == 0, 'nothing was sent, so nothing counts against the 100 a minute')''')

    def test_an_error_in_one_part_does_not_stop_the_others(self):
        run(QUIET_SETUP + '''local steps = 0
        local trade = F.Trade.step
        F.Trade.step = function(...) steps = steps + 1; return trade(...) end
        F.Scan.step = function() error('scan broke') end
        run(1)
        assert(steps > 0, 'the trade step still runs')''')

class QueueTests(unittest.TestCase):
    def test_a_single_check_goes_before_a_check_all_batch(self):
        run(QUIET_SETUP + '''for i = 1, 20 do T.checkPrice('c:' .. (900 + i), function() end, true) end
        T.checkPrice('c:10')
        local next = D.search and D.search.key == 'c:10' or D.requests[1].key == 'c:10'
        assert(next, 'the click is next, not after the batch')''')

    def test_a_sniper_candidate_that_could_not_start_is_kept(self):
        run(QUIET_SETUP + '''F.Sniper.candidates = { { key = 'c:10', score = 1 } }
        F.Sniper.active = function() return true end
        D.request = function() return false end
        F.db.settings.sniper = true; D.scope = F.Engine.scope(); D.lastRequest = -10
        D.snipe()
        assert(F.Sniper.candidates[1] and F.Sniper.candidates[1].key == 'c:10', 'back in the list')''')

    def test_reading_a_scan_does_not_hold_back_checks(self):
        run(QUIET_SETUP + '''local S = F.Scan
        S.job = { state = 'reading' }
        assert(not S.blocking(), 'reading is local work')
        S.job = { state = 'waiting' }
        assert(S.blocking(), 'waiting for the answer still holds searches back')
        S.job = nil''')

class LateAnswerTests(unittest.TestCase):
    def test_answers_after_the_house_closed_check_nothing(self):
        run(QUIET_SETUP + '''fullScan()
        local called = false
        D.verifyCallback = function() called = true end
        fire('AUCTION_HOUSE_CLOSED'); AuctionHouseFrame:Hide() -- the game hides it
        D.onResults(10)
        assert(not called, 'a late answer does not mark a deal checked')''')

    def test_a_bid_check_without_an_answer_reads_no_old_results(self):
        run(QUIET_SETUP + '''fullScan()
        F.Bids.candidates = { { key = 'i:30', id = 30, count = 1, value = 100000, bid = 100, profit = 1000 } }
        local read = false
        F.Bids.read = function() read = true end
        local done = false
        F.Bids.check('i:30', function() done = true end)
        run(12)
        assert(done and not read, 'the timeout is no answer')''')

class PurchaseOnScreenTests(unittest.TestCase):
    def test_selecting_another_deal_drops_the_quote(self):
        run(QUIET_SETUP + '''fullScan(); D.verify('c:10'); answer()
        assert(T.buy('c:10')); fire('COMMODITY_PRICE_UPDATED', 60, 900)
        UI.selectDeal('i:30')
        assert(not T.op and lastCall('CancelCommoditiesPurchase'), 'Confirm cannot buy c:10 now')''')

    def test_buy_next_confirms_the_quoted_deal_and_shows_it(self):
        run(QUIET_SETUP + '''fullScan(); D.verify('c:10'); answer()
        UI.selected = 'c:10'; assert(T.buy('c:10')); fire('COMMODITY_PRICE_UPDATED', 60, 900)
        UI.selected = nil
        F.Engine.keyBuyNext()
        assert(UI.selected == 'c:10' and T.op.state == 'awaiting')''')

    def test_the_status_line_follows_the_purchase(self):
        run(QUIET_SETUP + '''fullScan(); D.verify('c:10'); answer()
        assert(T.buy('c:10')); UI.refresh()
        assert(UI.status:GetText():find('Asking'), UI.status:GetText())
        fire('COMMODITY_PRICE_UPDATED', 60, 900); UI.refresh()
        assert(UI.status:GetText():find('Confirm'), UI.status:GetText())''')

class BuyBusyTests(unittest.TestCase):
    def test_a_busy_way_is_said_on_the_click_and_cleared_for_the_next(self):
        run(QUIET_SETUP + '''fullScan(); D.verify('c:10'); answer()
        UI.selected = 'c:10'
        D.search = { key = 'c:999', item = { id = 999, kind = 'commodity' }, source = 'sniper', at = now, callbacks = {} }
        assert(T.canBuy(D.get('c:10')), 'Buy stays enabled for a ready deal')
        local ok, why = T.buy('c:10')
        assert(not ok and why == 'buy_busy' and D.holding(), 'said, and the background rests')
        D.search = nil
        assert(T.buy('c:10'), 'the next click buys')''')

    def test_buy_stays_pressable_while_only_background_work_holds_the_way(self):
        # A player missed deals: Buy went grey with every search of the sniper and the automatic checks.
        run(QUIET_SETUP + '''fullScan(); D.verify('c:10'); answer()
        local d = D.get('c:10')
        assert(T.readyToBuy(d) and select(2, UI.buyState(d)), 'a free way: Buy')
        D.search = { key = 'c:999', item = { id = 999, kind = 'commodity' }, source = 'sniper', at = now, callbacks = {} }
        local caption, ready = UI.buyState(d)
        assert(not T.readyToBuy(d) and ready and not caption:find('queued'), 'a sniper search keeps Buy on: ' .. caption)
        D.search = nil
        F.Sniper.query = {}
        assert(F.Sniper.inFlight() and select(2, UI.buyState(d)), 'so does a sniper browse on its way')
        F.Sniper.query = nil
        D.search = { key = 'c:999', item = { id = 999, kind = 'commodity' }, source = 'manual', at = now, callbacks = {} }
        caption, ready = UI.buyState(d)
        assert(not ready and caption:find('queued'), 'a search the player asked for still turns it off')
        D.search = nil''')

    def test_an_early_buy_click_is_told_when_the_auction_house_is_free(self):
        run(QUIET_SETUP + '''fullScan(); D.verify('c:10'); answer()
        UI.frame:Show(); UI.show('deals:all'); UI.selected='c:10'
        local d = D.get('c:10')
        throttleReady = false
        F.AH.ready(true)
        local ok, why = T.buy('c:10'); F.Engine.notify(why)
        assert(not ok and why == 'buy_busy' and T.buyTurn('c:10') == 'wait')
        assert(UI.buyState(d) == 'One moment…', UI.buyState(d))
        T.step()
        assert(F.Engine.message == 'buy_busy' and not T.op, 'nothing is bought without a click')
        throttleReady = true
        T.step()
        assert(T.buyTurn('c:10') == 'now' and F.Engine.message == 'way_free' and not T.op, 'told, and still not bought')
        local caption, on = UI.buyState(d)
        assert(caption == 'Buy now' and on, caption)
        assert(T.buy('c:10') and T.op and not T.early, 'the click buys')''')

    def test_a_buy_click_on_a_busy_way_rests_the_background_and_the_next_one_buys(self):
        run(QUIET_SETUP + '''fullScan(); D.verify('c:10'); answer()
        D.search = { key = 'c:999', item = { id = 999, kind = 'commodity' }, source = 'sniper', at = now, callbacks = {} }
        UI.buyDeal('c:10')
        assert(not T.op and F.Engine.message == 'buy_busy' and D.holding(), 'said, and the background rests')
        D.search = nil
        UI.buyDeal('c:10')
        assert(T.op and T.op.key == 'c:10', 'the next click buys')''')

# A bag item selected on the Selling page of the Modern window, its price read. frame() is one frame of
# the client for the posting button, `pointer` whether the pointer is on it.
SELL_SETUP = QUIET_SETUP + '''fullScan(); F.Scan.last.groups = nil
putBag(0, 1, 30, 1)
UI.frame:Show(); UI.show('sell')
for _, row in ipairs(UI.sellTable.rows) do if row.key == 'i:30' then row:Click(); break end end
run(1.1)
local b, pointer = UI.postButton, false
b.IsMouseOver = function() return pointer end
local function frame() b:GetScript('OnUpdate')(b, 0.05) end
local function frames(seconds) for _ = 1, seconds * 20 do frame(); run(0.05) end end
local function other(source)
    return { key = 'c:999', item = { id = 999, kind = 'commodity' }, source = source, at = now, callbacks = {} }
end
'''


class PostButtonTests(unittest.TestCase):
    def test_post_waits_for_the_auction_house_after_the_price_check(self):
        # The price came, the server was not ready for the next message yet, and Post was already on: the
        # click was refused and the player had to press again.
        run(SELL_SETUP + '''assert(D.search and D.search.key == 'i:30', 'the selection reads the price')
        throttleReady = false
        answer(); UI.refresh(); frame()
        assert(not D.search and UI.sellPrice:GetText() ~= '', 'the price is there')
        assert(not b:IsEnabled(), 'Post is off until the auction house takes a message')
        throttleReady = true
        frame()
        assert(b:IsEnabled(), 'and on at once, without a redraw of the page')
        b:Click()
        assert(lastCall('PostItem') and F.Engine.message == 'post_sent', tostring(F.Engine.message))''')

    # Gear of five versions, each a search of its own. The way is free from the moment the auction house takes
    # the next message until the addon's own frame sends it.
    GEAR = QUIET_SETUP + '''fullScan()
    local list = {}
    for i = 1, 5 do list[i] = { l = 10 + i, s = 1 } end
    F.db.itemKeys = { [20] = { at = now, list = list } }
    putBag(0, 1, 20, 1, 'Northern Shortsword of Healing')
    UI.frame:Show(); UI.show('sell')
    local b, lit, steps = UI.postButton, 0, 0
    local function frame()
        b:GetScript('OnUpdate')(b, 0.05)
        lit = lit + (b:IsEnabled() and 1 or 0)
    end
    local function step()
        throttleReady = false
        fire('ITEM_SEARCH_RESULTS_UPDATED', D.search.keys[D.search.keyIndex])
        for _ = 1, 10 do frame(); run(0.05) end
        assert(D.search and D.search.waitKey, 'the next version waits for the auction house')
        throttleReady = true
        frame()
        steps = steps + 1
    end
    '''

    def test_post_does_not_flash_between_the_steps_of_a_gear_check(self):
        # A player's recording: Post turned red for one frame ten times during a check of 19 seconds.
        run(self.GEAR + '''for _, row in ipairs(UI.sellTable.rows) do
            if row.key and row.key:find('^g:20') then row:Click(); break end
        end
        run(0.1); UI.refresh()
        assert(D.search and D.search.phase == 'keys' and not D.search.waitKey, 'the first version is sent')
        assert(UI.sellPrice:GetText() ~= '' and UI.common.sellQuantity(UI.sellSelected), 'ready to post but for the check')
        while D.search and D.search.keyIndex < #D.search.keys do
            step(); run(0.05)
        end
        assert(steps == 4 and lit == 0, 'Post lit up ' .. lit .. ' times in ' .. steps .. ' steps')
        fire('ITEM_SEARCH_RESULTS_UPDATED', D.search.keys[D.search.keyIndex])
        run(0.1); UI.refresh(); frame()
        assert(not D.search and b:IsEnabled(), 'the check is over')''')

    def test_post_does_not_light_up_before_a_dropped_check_is_asked_again(self):
        run(SELL_SETUP + '''answer(); UI.refresh(); frame()
        assert(b:IsEnabled())
        now = now + 60; F.Engine.input(); T.checkPrice('i:30'); run(0.1); frame()
        assert(D.search and not b:IsEnabled())
        fire('AUCTION_HOUSE_THROTTLED_MESSAGE_DROPPED'); frame()
        assert(not D.search and D.pending('i:30') and T.wayReady(), 'asked again in two seconds')
        assert(not b:IsEnabled(), 'it is still the same check')
        run(3); answer(); UI.refresh(); frame()
        assert(not D.pending('i:30') and b:IsEnabled())''')

    def test_cancel_stays_off_between_the_steps_too(self):
        run(self.GEAR + '''owned = { { auctionID = 6, itemKey = { itemID = 10 }, quantity = 20, buyoutAmount = 150, status = 0, timeLeftSeconds = 7200 } }
        fire('OWNED_AUCTIONS_UPDATED')
        UI.show('auctions'); UI.auctionTable.rows[1]:Click()
        run(1); UI.refresh()
        assert(UI.cancelAuction:IsEnabled())
        T.checkPrice(F.Util.key('gear', 20, 'Northern Shortsword of Healing')); run(0.1)
        step(); UI.refresh()
        assert(T.wayReady(), 'free for a frame')
        assert(not UI.cancelAuction:IsEnabled(), 'the check goes on')''')

    def test_a_check_the_full_scan_holds_back_leaves_post_on(self):
        run(self.GEAR + '''for _, row in ipairs(UI.sellTable.rows) do
            if row.key and row.key:find('^g:20') then row:Click(); break end
        end
        run(0.1); UI.refresh()
        step()
        D.search.click = nil -- asked for by the page, not by a click
        assert(not b:IsEnabled())
        now = now + 1000; replicateDeferred = true
        assert(F.Scan.start() and F.Scan.blocking())
        run(1); UI.refresh(); frame()
        assert(D.foreground() and b:IsEnabled(), 'nothing is sent until the scan has its answer')''')

    def test_the_pointer_on_post_rests_the_background(self):
        run(SELL_SETUP + '''answer(); UI.refresh(); run(1.1)
        assert(D.startBatch('deals', { 'c:10', 'c:901', 'c:902' }), 'Check all runs')
        run(D.SELL_REST + 1)
        assert(D.search and D.search.key ~= 'i:30', 'and goes on beside the page')
        frame()
        assert(b:IsEnabled(), 'with the pointer elsewhere Post does not blink with its searches')
        pointer = true; frame()
        assert(not b:IsEnabled(), 'on the button it says that a click has to wait')
        answer(); frames(0.5)
        assert(not D.search and b:IsEnabled(), 'the next search waits and Post is on')
        frames(3)
        assert(not D.search and b:IsEnabled(), 'and stays on')
        b:Click()
        assert(lastCall('PostItem'), 'one click posts')''')

    def test_a_pointer_left_on_post_does_not_stop_check_all(self):
        run(SELL_SETUP + '''answer(); UI.refresh(); run(1.1)
        pointer = true; frame()
        assert(D.startBatch('deals', { 'c:10', 'c:901', 'c:902' }))
        frames(UI.common.POST_HOLD - 1)
        assert(not D.search, 'held for the click')
        frames(3)
        assert(D.search, 'it goes on')''')

    def test_post_stays_on_while_the_sniper_works_and_the_pointer_is_away(self):
        run(SELL_SETUP + '''answer(); UI.refresh()
        pointerAway = true
        D.search = other('sniper'); UI.refresh(); frame()
        assert(b:IsEnabled())
        pointerAway = false; frame()
        assert(not b:IsEnabled(), 'over the window the sniper rests, so its last answer is waited for')
        D.search = nil; frame()
        assert(b:IsEnabled())''')

    def test_a_stuck_client_does_not_keep_post_off(self):
        run(SELL_SETUP + '''answer(); UI.refresh()
        T.ownedDue = now + 60
        throttleReady = false
        run(1); frame()
        assert(not b:IsEnabled())
        run(F.AH.STUCK); frame()
        assert(b:IsEnabled(), 'F.AH.ready lets one message through')
        b:Click()
        assert(lastCall('PostItem'), tostring(F.Engine.message))''')

    def test_the_simple_window_waits_with_post_too(self):
        run(QUIET_SETUP + '''fullScan(); F.Scan.last.groups = nil
        putBag(0, 1, 30, 1)
        UI.frame:Hide(); UI.setMode('simple'); UI.showSimple()
        UI.simple.tabs.sell:Click()
        local b = UI.simple.main
        local function frames(seconds) for _ = 1, seconds * 20 do b:GetScript('OnUpdate')(b, 0.05); run(0.05) end end
        frames(1)
        assert(D.search and D.search.key == 'i:30' and not b:IsEnabled(), 'the price is on its way')
        answer(); frames(1)
        assert(b:GetText() == 'Post next' and b:IsEnabled(), b:GetText())
        throttleReady = false; frames(0.2)
        assert(not b:IsEnabled())
        UI.simple.tabs.buy:Click()
        b:SetEnabled(true); b:GetScript('OnUpdate')(b, 0.05)
        assert(b:IsEnabled(), 'Buy keeps its own rules')''')

    def test_post_without_an_item_stays_off(self):
        run(SELL_SETUP + '''answer(); UI.refresh(); frame()
        assert(b:IsEnabled())
        UI.sellSelected = nil; UI.refresh(); frame()
        assert(not b:IsEnabled())''')


class BuyWayTests(unittest.TestCase):
    def test_a_busy_buy_click_holds_check_all_back(self):
        run(QUIET_SETUP + '''local D = F.Deals
        D.holdUntil = now + 5
        D.enqueue('c:10', function() end, 'x', true)
        run(1.1)
        assert(not D.search, 'a Check all search waits while the player is buying')
        now = now + 6; run(1.1)
        assert(D.search or #D.requests == 0, 'it goes on afterwards')''')

    def test_selecting_a_checked_deal_holds_check_all_only_briefly(self):
        run(QUIET_SETUP + '''local D = F.Deals
        UI.frame:Show(); UI.show('deals:all')
        D.list = {{key='c:10', kind='commodity', id=10, verified=now, cost=1, profit=1, lots={}}}
        D.byKey = nil
        local get = D.get
        D.get = function(k) if k == 'c:10' then return D.list[1] end return get(k) end
        UI.selected, UI.selectedAt = 'c:10', now
        assert(D.buyHolding('c:30'), 'another search waits while the player is about to buy')
        assert(not D.buyHolding('c:10'), 'the selected item is never held behind its own selection')
        now = now + D.SELECTED_HOLD + 1
        assert(not D.buyHolding('c:30'), 'a deal only looked at no longer holds Check all')
        D.list[1].verified = now
        assert(D.buyHolding('c:30'), 'a fresh check of it holds again, briefly')
        D.get = get''')

    def test_a_held_gear_search_of_the_selected_item_goes_on(self):
        run(QUIET_SETUP + '''local D = F.Deals
        UI.frame:Show(); UI.show('deals:all')
        local s = {key='g:20:x', item={kind='gear', id=20}, source='batch', waitKey=true, keys={{itemID=20}},
          keyIndex=1, phase='keys', at=now, callbacks={}}
        D.search = s
        local get = D.get
        D.get = function(k) if k == 'g:20:x' then return {key=k, verified=now} end return get(k) end
        UI.selected, UI.selectedAt = 'g:20:x', now
        D.step()
        assert(not s.waitKey, 'the next step of its own search is sent')
        D.get = get; D.search = nil''')

    def test_one_button_buys_and_confirms_a_commodity(self):
        run(QUIET_SETUP + '''fullScan()
        local key
        for _, d in ipairs(F.Deals.list) do if d.kind == 'commodity' then key = d.key end end
        if not key then return end
        UI.show('deals:all'); UI.selectDeal(key)
        local n = 0
        while F.Deals.pending(key) or F.Deals.search do if F.Deals.search then answer() end run(1.1); n = n + 1; assert(n < 30) end
        UI.refresh()
        assert(UI.buyButton:GetText():find('2', 1, true), UI.buyButton:GetText())
        UI.buyButton:Click()
        if F.Trade.op and F.Trade.op.state == 'quote' then fire('COMMODITY_PRICE_UPDATED', F.Trade.op.cost, F.Trade.op.cost) end
        UI.refresh()
        if F.Trade.op and F.Trade.op.state == 'quoted' then
            assert(UI.buyButton:GetText():find('Confirm', 1, true), 'the same button confirms')
            assert(not UI.confirmButton:IsShown())
        end''')


if __name__ == "__main__":
    unittest.main()
