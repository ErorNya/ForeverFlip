"""Simple mode's Buy list: what it lists, checks and buys goes through the filters of Settings > Buying."""
import unittest

from test_addon import runtime
from test_offer_expiry import BID_SCAN
from test_page_filters import BASE, WINDOWS

# In the Classic window the mock leaves our tab shown behind the Buy tab. The game hides it.
SIMPLE = BASE + r'''
local state
local function simple()
    UI.setMode('simple')
    if UI.classic then UI.frame:Hide() end
    F.Engine.changed(); UI.refresh()
    state = UI.simpleState
    assert(UI.simple:IsShown() and F.Engine.screen().simple, 'Simple is not the window in use')
end
local function listed()
    local out = {}
    for _, key in ipairs(state.visible) do out[#out + 1] = tostring(key) end
    return table.concat(out, ' ')
end
-- A vendor offer of five and a resale of one, on the same lot.
local function twoWays(first, second)
    local routes = {}
    addItem(1, 'Item 1', 10400, 'commodity')
    for _, mode in ipairs({ first, second }) do
        local n = mode == 'vendor' and 5 or 1
        routes[mode] = { key = 'c:1', id = 1, kind = 'commodity', link = link(1), mode = mode, qty = n,
            cost = 10000 * n, profit = 400 * n, maxUnit = 10000, exit = mode == 'vendor' and 10400 or 20000,
            verified = now, lots = { { unit = 10000, qty = n } } }
    end
    routes[first].alt = routes[second]
    D.list[#D.list + 1] = routes[first]
    chance['c:1'] = .9
    return routes
end
'''


class SimpleBuyTests(unittest.TestCase):
    def each(self, body, setup=SIMPLE):
        for build in WINDOWS:
            with self.subTest(window=build.__name__):
                build().execute(setup + body)

    def test_the_buy_next_key_passes_over_a_hidden_deal(self):
        self.each(r'''
        deal(1, 'flip', { cost = 90000, profit = 9000, maxUnit = 90000, exit = 200000,
            lots = { { unit = 90000, qty = 1 } } })
        deal(2, 'flip')
        cap(5)
        simple()
        assert(listed() == 'c:2', listed())
        F.Engine.keyBuyNext()
        assert(T.op and T.op.key == 'c:2' and state.selected == 'c:2', tostring(T.op and T.op.key))''')

    def test_buy_takes_the_route_the_row_shows(self):
        self.each(r'''
        twoWays('vendor', 'flip')
        s.allVendor = false
        simple()
        state.selected = 'c:1'; UI.refresh()
        UI.simple.main:Click()
        assert(T.op and T.op.route == 'flip' and T.op.qty == 1, tostring(T.op and T.op.route))
        assert(#D.get('c:1', 'all').lots == 1 and D.get('c:1', 'all').mode == 'vendor',
            'the entry itself is still the whole one')''')

    def test_a_quote_keeps_the_route_it_was_asked_for(self):
        # The row turned into the resale the Sale chance hides, and the next click cancelled the purchase.
        body = r'''
        twoWays('flip', 'vendor')
        chance['c:1'], s.allMinSaleChance = .1, .6
        F.AH.vendorPrice = function() return 10400 end
        %s
        T.op.state, T.op.quotedAt = 'quoted', -10
        F.Engine.changed(); UI.refresh()
        assert(T.op and T.op.route == 'vendor' and T.matchesQuote('c:1', %s), 'the quote lost its row')'''
        self.each(body % ("""simple(); state.selected = 'c:1'; UI.refresh()
        UI.buyDeal('c:1', 'all')""", "'all'"))
        self.each(body % ("""UI.show('deals:all'); UI.selected = 'c:1'; UI.refresh()
        UI.buyDeal('c:1')""", "nil"))

    def test_a_clicked_row_stays_while_it_is_checked(self):
        self.each(r'''
        deal(1, 'flip')
        s.allReadyOnly = true
        simple()
        UI.simple.rows[1]:Click()
        UI.refresh()
        assert(D.pending('c:1') and state.selected == 'c:1' and UI.simple.rows[1].key == 'c:1')''')

    def test_a_quote_waits_for_confirm_past_a_new_sale_chance(self):
        self.each(r'''
        deal(1, 'flip')
        s.allMinSaleChance = .6
        simple()
        state.selected = 'c:1'; UI.refresh()
        UI.buyDeal('c:1', 'all')
        assert(T.op and T.op.state == 'quote')
        chance['c:1'], D.list[1].checkedAt = .1, now
        F.Engine.changed(); UI.refresh()
        assert(T.op and state.selected == 'c:1', 'the quote was cancelled')''')

    def test_check_all_reaches_the_offers_only_ready_hides(self):
        self.each(r'''
        deal(1, 'flip'); deal(2, 'flip'); deal(3, 'flip', { cost = 90000 })
        for _, d in ipairs(D.list) do d.verified = nil end
        s.allReadyOnly = true
        cap(5)
        simple()
        assert(not UI.simple.rows[1] or not UI.simple.rows[1]:IsShown())
        assert(listed() == 'c:1 c:2', 'an offer over the cost is not worth a check: ' .. listed())
        assert(UI.simple.second:IsEnabled(), 'nothing can become ready')
        UI.simple.second:Click()
        assert(D.batch and D.batch.active and D.batch.keySet['c:1'] and D.batch.keySet['c:2'])''')

    def test_expert_all_still_checks_only_what_it_lists(self):
        self.each(r'''
        deal(1, 'flip'); deal(2, 'flip'); D.list[2].verified = nil
        s.allReadyOnly = true
        UI.show('deals:all'); F.Engine.changed(); UI.refresh()
        local _, asked = UI.statusTargets()
        assert(#asked == 1 and asked[1] == 'c:1', #asked)''')

    def test_the_empty_list_names_the_filter(self):
        self.each(r'''
        simple()
        assert(UI.simple.empty:GetText():find('No deals yet', 1, true), UI.simple.empty:GetText())
        deal(1, 'flip', { cost = 90000 })
        cap(5)
        F.Engine.changed(); UI.refresh()
        local why = UI.simple.empty:GetText()
        assert(why:find('1 over Maximum deal cost', 1, true), why)
        D.list = {}
        deal(2, 'flip'); D.list[1].verified = nil
        s.allReadyOnly = true
        F.Engine.changed(); UI.refresh()
        why = UI.simple.empty:GetText()
        assert(why:find('Waiting for a check: 1', 1, true), why)
        for _, name in ipairs({ 'Flip', 'Median', 'Vendor', 'Disenchant', 'Shop', 'Transfer', 'Bids' }) do
            s['all' .. name] = false
        end
        F.Engine.changed(); UI.refresh()
        why = UI.simple.empty:GetText()
        assert(why:find('Every strategy is off', 1, true), why)''')

    def test_a_lot_of_a_trip_is_listed_itself(self):
        self.each(r'''
        local resale = deal(1, 'flip')
        deal(2, 'flip')
        D.list[1] = { key = 'c:1', id = 1, kind = 'commodity', link = resale.link, mode = 'shop', transfer = true,
            qty = 1, cost = 10000, profit = 300, exit = 20000, verified = now, lots = resale.lots, alt = resale }
        simple()
        assert(listed() == 'c:1 c:2', listed())
        assert(D.forPurchase('c:1', 'all').transfer, 'and bought as one')
        s.allTransfer = false
        F.Engine.changed(); UI.refresh()
        assert(listed() == 'c:1 c:2' and D.forPurchase('c:1', 'all') == resale, 'else it is a resale')''')

    def test_an_auction_without_a_name_is_told_by_its_id(self):
        self.each(r'''
        addItem(77, 'Thing', 500, 'commodity')
        T.owned = { { id = 77, auctionID = 5, qty = 1, price = 100, timeLeft = 1000 } }
        simple()
        state.tab = 'auctions'; UI.refresh()
        assert(#state.visible == 1 and state.visible[1] == 77, listed())
        UI.simple.second:Click()
        assert(not D.queued['i:77'] and not (D.search and D.search.key == 'i:77'), 'a made-up key was searched')''')

    def test_the_scroll_position_outlives_the_window_but_not_its_offers(self):
        self.each(r'''
        for i = 1, 40 do deal(i, 'flip') end
        D.scope = F.Engine.scope()
        simple()
        state.offset = 5; UI.refresh()
        UI.setMode('expert'); UI.setMode('simple'); UI.refresh()
        assert(state.offset == 5, state.offset)
        UI.common.expireDeals(D.scope)
        assert(state.offset == 0)''')

    def test_a_second_on_the_clock_does_not_filter_the_offers_again(self):
        self.each(r'''
        for i = 1, 3 do deal(i, 'flip') end
        simple()
        local list, walks = A.list, 0
        A.list = function(...) walks = walks + 1 return list(...) end
        local function tick(seconds)
            walks, now = 0, now + (seconds or 1)
            UI.refreshTimers()
            return walks
        end
        assert(tick() == 0 and tick() == 0 and listed() == 'c:1 c:2 c:3', walks .. ' ' .. listed())
        D.remove('c:3')
        assert(tick() == 1 and tick() == 0 and listed() == 'c:1 c:2', 'the list changed: ' .. listed())
        state.selected = 'c:2'
        assert(tick() == 1 and tick() == 0, 'the chosen offer stays past the filters')
        assert(tick(10) == 1, 'a Sale chance runs out by itself')
        walks = 0
        UI.refresh()
        assert(walks == 1, 'a click redraws the window')
        T.run = { key = 'c:1' }
        assert(tick() == 1 and tick() == 1, 'Buy first moves on without a change')
        T.run = nil
        s.allReadyOnly = true
        assert(tick() == 1 and tick() == 1, 'an offer is ready while the way to the server is free')''')

    def test_the_kept_offers_do_not_outlive_the_buy_list(self):
        self.each(r'''
        for _, leave in ipairs({
            function() state.tab = 'auctions'; UI.refresh() end,
            function() UI.setMode('expert') end,
            function() UI.common.expireDeals(D.scope) end,
        }) do
            D.list, D.scope = {}, F.Engine.scope()
            deal(1, 'flip')
            simple()
            state.tab = 'buy'; UI.refresh(); UI.refreshTimers()
            assert(listed() == 'c:1', listed())
            local held = setmetatable({ D.list[1] }, { __mode = 'v' })
            D.list = {}
            leave()
            UI.common.releaseDealView()
            collectgarbage('collect'); collectgarbage('collect')
            assert(not held[1], 'the old scan stays in memory')
        end''')


class LeavingDealsTests(unittest.TestCase):
    def test_a_queued_sale_chance_is_asked_again(self):
        for build in WINDOWS:
            with self.subTest(window=build.__name__):
                build().execute(BASE + r'''
                deal(1, 'flip'); s.allMinSaleChance = .6
                UI.show('deals:all'); UI.refresh()
                assert(keys('all') == 'c:1')
                now = now + 30; F.Engine.changed(); UI.refresh()
                assert(A.due and #A.due == 1)
                UI.common.releaseDealView()
                assert(not A.due, 'the queue holds the deals of the page')
                chance['c:1'] = .1
                F.Engine.changed(); keys('all')
                assert(A.due and #A.due == 1, 'the old answer stays for good')
                A.step()
                assert(keys('all') == '')''')

    def test_a_look_at_the_buy_tab_keeps_the_place_in_deals(self):
        runtime().execute(BASE + r'''
        for i = 1, 40 do deal(i, 'flip') end
        UI.win.show('codex'); UI.show('deals:all'); UI.refresh()
        local t = UI.dealTable
        t.offset = 12; UI.refresh()
        local row = t.rows[3]
        local key = row.key
        UI.selectDeal(key)
        UI.win.show('buy')
        assert(not UI.dealSorted and not rawget(row, 'key'), 'the hidden page holds its deals')
        UI.win.show('codex'); UI.refresh()
        assert(UI.selected == key and t.offset == 12 and row.key == key, tostring(UI.selected) .. ' ' .. t.offset)''')

    def test_the_chosen_bid_stays_and_goes_with_its_offers(self):
        for build in WINDOWS:
            with self.subTest(window=build.__name__):
                build().execute(BID_SCAN + r'''
                UI.show('bids'); UI.refresh()
                UI.bidTable.rows[1]:Click()
                assert(UI.bidSelected == 'i:30')
                UI.common.releaseDealView()
                UI.refresh()
                assert(UI.bidSelected == 'i:30')
                UI.common.releaseDealView()
                UI.common.expireDeals(home)
                assert(not UI.bidSelected, 'an expired bid stayed chosen')''')


if __name__ == "__main__":
    unittest.main()
