"""Review fixes in Deals.lua: the exact-search queue, deal fitting and checks after a purchase.

Review fixes in Deals.lua, AH.lua and Core.lua (second pass): result pages told apart by the
results the answer holds, and a new browse list learned from its first row."""

import unittest

from test_addon import CHECK_SETUP, SETUP, run
from test_buy_run import RUN


BASE = SETUP + '''local F = ForeverFlip
local D, T, U, UI, S = F.Deals, F.Trade, F.Util, F.UI, F.Scan
local function searches()
    local n = 0
    for _, c in ipairs(calls) do
        if c[1] == 'SendSearchQuery' or c[1] == 'SendSellSearchQuery' or c[1] == 'SendBrowseQuery' then n = n + 1 end
    end
    return n
end
local nature = U.key('gear', 20, 'Northern Shortsword of Nature Protection')
local healing = U.key('gear', 20, 'Northern Shortsword of Healing')
'''


class ScanWaitTests(unittest.TestCase):
    """V12-a: only the player's clicks may search while a full scan waits for its answer."""

    WAIT = BASE + '''fullScan()
    UI.show('deals:all'); UI.refresh()
    now = now + 1000; run(0.1)
    assert(S.start() and S.blocking())
    '''

    def test_buy_hover_waits_and_a_click_goes_first(self):
        run(self.WAIT + '''UI.selected, UI.selectedAt = 'c:10', now
        local before = searches()
        UI.buyButton.scripts.OnEnter(UI.buyButton) -- the pointer on Buy: no click
        run(1)
        assert(searches() == before and D.pending('c:10'), 'a hover waits for the scan')
        UI.selectDeal(nature) -- a click on another deal's row
        run(0.1)
        assert(D.search and D.search.key == nature, 'the click goes, before the hovered check')''')

    def test_the_buy_run_frame_step_waits(self):
        run(self.WAIT + '''UI.show('deals:vendor'); UI.refresh()
        T.run = { route = 'vendor', skipped = {}, bought = 0, clicked = now } -- a run, then only frames
        local before = searches()
        run(0.5)
        assert(T.run and T.run.key, 'the run goes on')
        assert(searches() == before and not D.search, 'no check of the run from a frame')''')

    def test_check_all_promoted_without_a_click_still_waits(self):
        run(self.WAIT + '''F.Engine.input(); D.startBatch(F.Engine.scope(), { 'c:10' }, true) -- the click on Check all
        run(1)
        assert(not D.search and D.pending('c:10'), 'Check all waits for the scan')
        D.verify('c:10') -- promoted by the run's frame step: no click
        run(0.5)
        assert(not D.search, 'still waits')''')

    def test_a_gear_search_between_versions_waits_unless_clicked(self):
        run(BASE + '''fullScan()
        F.db.itemKeys = { [20] = { at = now, list = { { l = 18, s = 1 }, { l = 18, s = 2 } } } }
        D.verify(nature) -- from a hover: no click
        assert(D.search and D.search.phase == 'keys' and not D.search.waitKey, 'first version sent')
        throttleReady = false
        fire('ITEM_SEARCH_RESULTS_UPDATED', D.search.keys[D.search.keyIndex])
        assert(D.search and D.search.waitKey, 'the second version waits')
        throttleReady = true; now = now + 1000
        assert(S.start() and S.blocking())
        local before = searches()
        run(1)
        assert(searches() == before, 'not sent while the scan waits')
        F.Engine.input(); D.verify(nature) -- the player clicks it
        run(0.1)
        assert(searches() == before + 1, 'a click continues it')''')


class OnlyYoursTests(unittest.TestCase):
    """V12-b: a search without an answer is "nobody else sells it" only for the player's own items."""

    LATE = BASE + '''addItem(50, 'Moonberry Juice', 2000, 'item')
    fullScan()
    for i = 1, 3 do addAuction(50, 1000 + i, 1) end -- listed after the scan
    D.verify('i:50'); answer()
    assert(D.get('i:50') and D.get('i:50').verified)
    now = now + 600; run(0.1)
    local why
    local function check() why = nil; D.verify('i:50', function(_, reason) why = reason end); run(12) end
    '''

    def test_no_answer_for_a_deal_listed_after_the_scan_keeps_the_deal(self):
        run(self.LATE + '''check()
        assert(D.get('i:50') and why == 'search_failed', tostring(why))''')

    def test_a_deal_checked_after_the_scan_proves_another_seller(self):
        run(self.LATE + '''T.owned = { { auctionID = 99, id = 50, key = 'i:50', qty = 1, price = 5000 } }
        check()
        assert(D.get('i:50') and why == 'search_failed', tostring(why))''')


class FitWalletTests(unittest.TestCase):
    """V12-e, V12-f, V26-e: a vendor deal fits the money (and the visit's limit) without losing units."""

    def test_the_deal_grows_back_when_the_money_does(self):
        run(BASE + '''fullScan(); D.verify('c:10'); answer()
        money = 500
        local d = D.fitWallet(D.get('c:10'))
        assert(d.qty == 8 and d.cost == 480, d.qty)
        money = 1000000
        d = D.fitWallet(D.get('c:10'))
        assert(d.qty == 15 and d.cost == 900 and d.profit == 600, d.qty)''')

    def test_a_bucket_of_identical_auctions_fits_in_part(self):
        run(BASE + '''addItem(40, 'Moon Gem', 2000, 'item')
        for i = 1, 5 do addAuction(40, 1000, 1) end
        addAuction(40, 9000, 1)
        fullScan(); D.verify('i:40'); answer()
        money = 3000
        local d = D.fitWallet(D.get('i:40'))
        assert(d.qty == 3 and d.cost == 3000 and d.lots[1].qty == 3, d.qty)
        assert(D.best() and D.best().key == 'i:40', 'Buy next takes it')''')

    def test_the_visit_spending_limit_fits_the_deal_too(self):
        run(BASE + '''fullScan()
        F.db.settings.spendLimit = 1; F.Engine.spent = 9500 -- 5s left of 1g
        D.verify('c:10'); answer()
        local d = D.fitWallet(D.get('c:10'))
        assert(d.qty == 8 and d.cost == 480, d.qty)
        F.Engine.spent = 0
        assert(D.fitWallet(d).qty == 15)''')


class ThrottleTests(unittest.TestCase):
    """V19-a, V19-e: a stuck throttle's one message is not spent by a check that then waits."""

    def test_a_sniper_candidate_is_searched_with_a_stuck_throttle(self):
        run(BASE + '''enableBrowse(2)
        fullScan()
        F.db.settings.sniper = true; T.ownedDue = now + 1000
        local Sn, guard = F.Sniper, 0
        while guard < 400 do
            run(0.1)
            if D.search and not D.search.waitKey then answer()
            elseif browsePendingNow() then browseAnswer()
            elseif not Sn.query and #Sn.candidates == 0 and not D.search and #D.requests == 0 then break end
            guard = guard + 1
        end
        table.insert(Sn.candidates, { key = 'c:10', score = 1 })
        throttleReady = false
        local before = #calls
        run(30)
        local sent = false
        for i = before + 1, #calls do
            if calls[i][1] == 'SendSearchQuery' and calls[i][2] == 10 then sent = true end
        end
        assert(sent, 'the candidate got the message the stuck throttle lets through')''')

    def test_a_held_gear_version_leaves_the_stuck_throttle_to_buy(self):
        run(BASE + '''fullScan(); T.ownedDue = now + 1000
        UI.show('deals:all')
        D.verify('c:10'); answer()
        F.db.itemKeys = { [20] = { at = now, list = { { l = 18, s = 14320 }, { l = 19, s = 14321 } } } }
        run(0.5)
        D.startBatch(F.Engine.scope(), { nature }, true)
        local guard = 0
        while not (D.search and D.search.key == nature and not D.search.waitKey) and guard < 100 do
            run(0.05); guard = guard + 1
        end
        UI.selected, UI.buyHoverKey = 'c:10', 'c:10' -- the pointer on Buy: Check all is held
        fire('ITEM_SEARCH_RESULTS_UPDATED', D.search.keys[D.search.keyIndex])
        assert(D.search and D.search.waitKey)
        throttleReady = false
        local free = false
        for _ = 1, 200 do
            run(0.05)
            if F.AH.available() then free = true; break end
        end
        assert(free and D.search.waitKey, 'the held version did not take it')''')


class DroppedBrowseTests(unittest.TestCase):
    """V19-b, V20-c: a browse left without its answer is foreign to other items only."""

    def test_the_retry_of_a_dropped_browse_can_be_complete(self):
        run(BASE + '''enableBrowse()
        fullScan(); F.db.itemKeys = {}; T.ownedDue = now + 1000
        local got
        D.verify(nature, function(d) got = d end)
        assert(D.search and D.search.phase == 'browse')
        fire('AUCTION_HOUSE_THROTTLED_MESSAGE_DROPPED')
        local waited = 0
        while not (D.search and D.search.phase == 'browse') and waited < 30 do run(0.05); waited = waited + 0.05 end
        assert(D.search and not D.search.foreign, 'its own retry is not foreign')
        answer()
        local guard = 0
        while D.search and guard < 200 do
            run(0.05)
            if D.search and not D.search.waitKey then answer() end
            guard = guard + 1
        end
        assert(got and D.get(nature).verified, 'the retry verified the deal')''')

    def test_stop_during_a_browse_keeps_its_late_answer_from_the_next_item(self):
        run(BASE + '''addItem(40, 'Ironwood Staff', 3000, 'gear')
        addAuction(40, 1000, 1, 'Seller', 'Ironwood Staff of the Owl')
        fullScan()
        F.db.itemKeys = {}
        local staff = U.key('gear', 40, 'Ironwood Staff of the Owl')
        assert(D.get(healing) and D.get(staff))
        local shown = {}
        C_AuctionHouse.SendBrowseQuery = function() shown = {} end
        C_AuctionHouse.GetBrowseResults = function() return shown end
        C_AuctionHouse.HasFullBrowseResults = function() return true end
        C_AuctionHouse.RequestMoreBrowseResults = function() end
        C_AuctionHouse.SearchForItemKeys = function() end
        D.verify(healing)
        assert(D.search and D.search.phase == 'browse')
        D.stopAll() -- Stop while the sword's browse is on the wire
        run(0.3)
        D.verify(staff); run(0.1)
        assert(D.search and D.search.key == staff and D.search.foreign, 'the staff search knows')
        -- the sword's late answer arrives: complete, without the staff
        shown = { { itemKey = { itemID = 20, itemLevel = 0, itemSuffix = 0 }, minPrice = 400, totalQuantity = 4 } }
        fire('AUCTION_HOUSE_BROWSE_RESULTS_UPDATED')
        assert(D.get(staff), 'not removed as nobody sells it')''')


class InfoWaitTests(unittest.TestCase):
    """V20-a: the wait for an item's auction house data ends for automatic checks too."""

    def test_no_automatic_check_after_the_item_data_wait(self):
        run(BASE + '''fullScan()
        local idx
        for i, d in ipairs(D.list) do if d.key == 'c:10' then idx = i end end
        table.insert(D.list, 1, table.remove(D.list, idx))
        items[10].cached = false -- its item key data never comes
        F.db.settings.autoVerify = true
        local before = #calls
        run(5)
        local sent = 0
        for i = before + 1, #calls do
            if calls[i][1] == 'SendSearchQuery' and calls[i][2] == 10 then sent = sent + 1 end
        end
        assert(sent == 0, 'unloaded items must not start a search on their own')''')


GEAR_VERSIONS = BASE + '''fullScan()
-- Two item-key versions of the sword. s=1 holds another seller's Healing lot, s=2 only the player's
-- own: WoW Forever never answers a search that only the player's own lots match.
local sword = link(20, 'Northern Shortsword of Healing')
local byVersion = {
    [1] = { { itemKey = { itemID = 20, itemLevel = 18, itemSuffix = 1 }, itemLink = sword,
        quantity = 1, buyoutAmount = 400, auctionID = 501 } },
    [2] = { { itemKey = { itemID = 20, itemLevel = 18, itemSuffix = 2 }, itemLink = sword,
        quantity = 1, buyoutAmount = 700, auctionID = 502, containsOwnerItem = true } },
}
C_AuctionHouse.GetNumItemSearchResults = function(key) return #(byVersion[key.itemSuffix] or {}) end
C_AuctionHouse.GetItemSearchResultInfo = function(key, i) return (byVersion[key.itemSuffix] or {})[i] end
F.db.itemKeys = { [20] = { at = now, list = { { l = 18, s = 1 }, { l = 18, s = 2 } } } }
local function own() -- the player's auction under s=2
    T.owned = { { auctionID = 502, id = 20, itemKey = { itemID = 20, itemLevel = 18, itemSuffix = 2 }, key = healing,
        qty = 1, price = 700 } }
end
local function check()
    local got
    D.enqueue(healing, function(_, rows, complete) got = { rows = rows, complete = complete } end, nil, true)
    for _ = 1, 400 do
        local s = D.search
        if s and s.phase == 'keys' and not s.waitKey and s.keys[s.keyIndex].itemSuffix ~= 2 and not s.served then
            s.served = true
            fire('ITEM_SEARCH_RESULTS_UPDATED', s.keys[s.keyIndex])
            if D.search == s then s.served = nil end
        end
        run(0.05)
        if got then break end
    end
    return got
end
'''


class GearVersionTimeoutTests(unittest.TestCase):
    """V20-b: one version without an answer does not throw away the others' lots."""

    def test_a_version_with_only_the_players_lot_is_passed_over(self):
        run(GEAR_VERSIONS + '''own()
        local got = check()
        assert(got and got.rows and #got.rows == 1 and got.rows[1].unit == 400 and got.complete,
            got and tostring(got.rows))''')

    def test_an_unexplained_silent_version_keeps_the_lots_found(self):
        run(GEAR_VERSIONS + '''T.owned = {}
        local got = check()
        assert(got and got.rows and #got.rows == 1 and not got.complete, 'found, but maybe not the cheapest')''')

    def test_a_silent_version_is_asked_once_more_and_the_walk_goes_on(self):
        run(GEAR_VERSIONS + '''T.owned = {}
        byVersion[2][1].containsOwnerItem = nil
        local sent, search = 0, F.AH.searchKey
        F.AH.searchKey = function(key)
            local r = search(key)
            if key.itemSuffix == 2 then
                sent = sent + 1
                if sent == 2 then fire('ITEM_SEARCH_RESULTS_UPDATED', key) end -- answered the second time
            end
            return r
        end
        local got = check()
        F.AH.searchKey = search
        assert(sent == 2, 'asked twice: ' .. sent)
        assert(got and got.rows and #got.rows == 2 and got.complete, got and tostring(got.complete))''')

    def test_rows_found_are_never_answered_as_nobody_else_sells_it(self):
        run(GEAR_VERSIONS + '''own()
        S.last.listed[healing] = nil -- the scan saw no other seller: one listed since, under s=1
        local got = check()
        assert(got and got.rows and #got.rows == 1, got and got.rows and #got.rows)''')


class VersionPriceTests(unittest.TestCase):
    """A deal check of gear searches only the versions priced within the deal's reach."""

    SETUP = GEAR_VERSIONS + """T.owned = {}
    local list = {}
    for i = 1, 6 do list[i] = { l = 18, s = i } end
    F.db.itemKeys = { [20] = { at = now, list = list } }
    local get = D.get
    D.get = function(k) if k == healing then return { exit = 500 } end return get(k) end
    local asked = 0
    F.AH.searchVersions = function(keys) asked = #keys end
    F.AH.browseFull = function() return true end
    D.enqueue(healing, function() end, nil, true, nil, nil, "batch")
    for _ = 1, 20 do if D.search and D.search.key == healing then break end run(0.05) end
    assert(D.search and D.search.phase == 'prices' and asked == 6, 'priced first: ' .. asked)
    """

    def test_only_the_versions_within_reach_are_searched(self):
        run(self.SETUP + """F.AH.versionPrices = function() return { ['18:1'] = 400, ['18:4'] = 900, ['18:5'] = 590 } end
        D.onBrowse()
        local s = D.search
        assert(s.phase == 'keys' and #s.keys == 2 and s.keys[1].itemSuffix == 1 and s.keys[2].itemSuffix == 5, #s.keys)""")

    def test_without_a_price_answer_every_version_is_searched(self):
        run(self.SETUP + """run(D.VERSION_WAIT + 1)
        local s = D.search
        assert(s and s.key == healing and s.phase == 'keys' and #s.keys == 6, s and s.phase)""")

    def test_a_price_check_reads_only_the_versions_listed(self):
        # My auctions' Check prices of a ring of 35 versions went through all of them, 25 s.
        run(GEAR_VERSIONS + """T.owned = {}
        local list = {}
        for i = 1, 6 do list[i] = { l = 18, s = i } end
        F.db.itemKeys = { [20] = { at = now, list = list } }
        local asked = 0
        F.AH.searchVersions = function(keys) asked = #keys end
        F.AH.browseFull = function() return true end
        local got
        D.enqueue(healing, function(_, rows) got = rows end, nil, true)
        for _ = 1, 20 do if D.search and D.search.key == healing then break end run(0.05) end
        assert(D.search and D.search.phase == 'prices' and asked == 6, 'priced first: ' .. asked)
        F.AH.versionPrices = function() return { ['18:2'] = 99999, ['18:3'] = 700 } end
        D.onBrowse()
        local s = D.search
        assert(s.phase == 'keys' and #s.keys == 2 and s.keys[1].itemSuffix == 2, #s.keys)
        -- Asked again when no version of it is listed: answered at once, nothing searched.
        F.AH.versionPrices = function() return { ['18:9'] = 700 } end
        local keys = {}
        for i = 1, 6 do keys[i] = { itemID = 20, itemLevel = 18, itemSuffix = i } end
        s.phase, s.keys, s.keyIndex, s.pruned = 'prices', keys, 0, nil
        D.onBrowse()
        assert(got and #got == 0, 'none of its versions listed: nobody sells it')""")


class ChanceCacheTests(unittest.TestCase):
    """V24-e: one Sale chance for an item and a price, kept between the tooltip's questions."""

    def test_each_price_reuses_the_same_quantity_and_time(self):
        run(BASE + '''fullScan()
        local n, conf = 0, F.Market.saleChance
        F.Market.saleChance = function(...) n = n + 1; return conf(...) end
        for _ = 1, 3 do D.saleChanceAt('c:10', 100, now); D.saleChanceAt('c:10', 100, now) end
        assert(n == 1, n)
        D.saleChanceAt('c:10', 100, now + D.CHANCE_KEEP)
        assert(n == 2, 'still expires')''')

    def test_cached_sale_chance_does_not_replay_the_sales_log(self):
        run(BASE + '''local M, key, h = F.Market, 'c:10', {}
        F.Data.market(F.db, F.Engine.scope()).history[key] = h
        M.recordSales(h, {[90]=1, [100]=2, [120]=3}, 3600, now-21600)
        h.sales.log = {'0:90:1:p', '0:100:2:l', '0:120:3:p'}
        local first, original = D.saleChanceAt(key, 120, now)
        local count = D.chanceComputed
        for i = 1, 10 do
            local actual, detail = D.saleChanceAt(key, 120, now+i)
            assert(actual == first and detail == original)
        end
        assert(D.chanceComputed == count and original.age == 21600)
        local refreshed = D.saleChanceAt(key, 120, now + D.CHANCE_KEEP)
        assert(D.chanceComputed == count + 1 and refreshed < first)''')

    def test_queue_and_own_stock_expire_even_while_the_price_is_cached(self):
        run(BASE + '''local M, key, h = F.Market, 'c:10', {lots='80:4:1'}
        F.Data.market(F.db, F.Engine.scope()).history[key] = h
        h.lotsAt = now - M.LISTED_AGE
        M.recordSales(h, {[100]=3}, 3600, now)
        local first = D.saleChanceAt(key, 100, now)
        local clear = D.saleChanceAt(key, 100, now+1)
        assert(clear > first and clear == M.saleChance(h, 100, 1, now+1, 1))
        local c = F.Engine.char()
        c.positions[key] = {qty=1, since=now+1-86400}
        local held = D.saleChanceAt(key, 100, now+2)
        assert(held < clear and held == M.saleChance(h, 100, 1, now+2, 0.5))
        c.stats[key] = {lastSale=now+2}
        assert(math.abs(D.saleChanceAt(key, 100, now+2) - clear) < 1e-6)''')

    def test_the_site_rate_and_the_quantity_of_similar_items_can_change_between_draws(self):
        run(BASE + '''local M, key, h = F.Market, 'c:10', {}
        local m = F.Data.market(F.db, F.Engine.scope())
        m.history[key], m.siteAt = h, now - 7*3600
        h.lots, h.lotsAt = '80:3:1', now
        h.community = {at=m.siteAt, s=2, h=24}
        local old = D.siteChance(key, 100, 1, now)
        local current = D.siteChance(key, 100, 1, now+1)
        assert(old == current, 'site Sale chance stays cached for its short keep')
        h.community.s, h.community.at, m.siteAt = 4, now, now
        local changed = D.siteChance(key, 100, 1, now+1)
        assert(changed ~= old and changed == M.rateSaleChance(h, 4 * D.SITE_SHARE.c, 24, 100, 1, now+1, now, 1))
        D.peerRate = function() return 2, 5 end
        local single = D.otherEstimate(key, 100, 1, now)
        local stack = D.otherEstimate(key, 100, 20, now)
        assert(single.saleChance > stack.saleChance and single.perDay == stack.perDay)''')

    def test_prices_run_out_at_different_times_within_the_keep(self):
        run(BASE + '''fullScan()
        local n, conf = 0, F.Market.saleChance
        F.Market.saleChance = function(...) n = n + 1; return conf(...) end
        local life = {}
        for _, price in ipairs({100, 137, 251, 999}) do
            D.chanceCache = {}
            n = 0
            D.saleChanceAt('c:10', price, now)
            local t = 0
            while n == 1 and t <= D.CHANCE_KEEP do t = t + 1; D.saleChanceAt('c:10', price, now + t) end
            assert(t >= D.CHANCE_KEEP * (1 - D.CHANCE_SPREAD) and t <= D.CHANCE_KEEP, price .. ' kept ' .. t)
            life[t] = true
        end
        local kinds = 0
        for _ in pairs(life) do kinds = kinds + 1 end
        assert(kinds > 1, 'a page of deals no longer runs out all at once')''')

    def test_equal_time_corrections_and_clock_rollback_invalidate_cached_sale_chance(self):
        run(BASE + '''local h = {sales = {pairs=2, at=now, watched=1}, lotsAt=now, lots="99:1:0"}
        F.Data.market(F.db, F.Engine.scope()).history["c:10"] = h
        local n = 0
        F.Market.saleChance = function() n = n + 1; return n/10 end
        local function read(t) return D.saleChanceAt("c:10",100,t or now) end
        assert(read() == 0.1 and read() == 0.1)
        h.sales = {pairs=2, at=now, watched=1}
        assert(read() == 0.2)
        h.lots = "99:5:0"
        assert(read() == 0.3)
        h.sales.watched = 2
        assert(read() == 0.4)
        assert(read(now-1) == 0.5 and read() == 0.5)
        assert(D.saleChanceAt("c:10",nil,now) == nil)
        D.clear()
        assert(not next(D.chanceCache))''')


class LearnTests(unittest.TestCase):
    """V24-f: a search of the game's Buy tab does not parse the whole price history."""

    def test_only_the_items_own_gear_keys_are_read(self):
        run(BASE + '''fullScan()
        local history = F.Data.market(F.db, F.Engine.scope()).history
        for i = 1, 2000 do history['c:' .. (400000 + i)] = { scan = { at = now, market = 5000 } } end
        history['g:200:northern shortsword of x'] = { scan = { at = now, market = 3000 } }
        local parses, read, pk, rows = 0, {}, U.parseKey, F.AH.rows
        U.parseKey = function(k) parses = parses + 1; return pk(k) end
        F.AH.rows = function(item, key)
            read[#read + 1] = item.id .. ':' .. tostring(item.name)
            return rows(item, key)
        end
        fire('ITEM_SEARCH_RESULTS_UPDATED', { itemID = 20, itemLevel = 18, itemSuffix = 14320 })
        U.parseKey, F.AH.rows = pk, rows
        assert(parses < 100, parses)
        assert(#read == 2, #read)
        for _, r in ipairs(read) do assert(r:find('^20:northern shortsword of '), r) end''')


class ShopTests(unittest.TestCase):
    """V25-d: a disenchant bucket does not replace a shopping list deal."""

    def test_a_shopping_deal_stays_a_shopping_deal(self):
        run(BASE + '''F.Shopping.add(healing, 100000, nil, 'Northern Shortsword of Healing')
        F.Disenchant.active = function() return true end
        F.Disenchant.evaluate = function(rows)
            return { mode = 'disenchant', qty = #rows, cost = 50000 * #rows, profit = 10000 * #rows, lots = {} }
        end
        local rows = {}
        for i = 1, 6 do rows[i] = { unit = 50000, qty = 1, auctionID = 1000 + i } end
        local d = D.evaluate({ key = healing, kind = 'gear', id = 20, rows = rows, link = link(20) }, 1070, nil, now)
        assert(d and d.mode == 'shop' and d.qty == 1, d and d.mode)''')


class PendingTests(unittest.TestCase):
    """V25-e: the per-frame pending test makes no garbage."""

    def test_pending_without_owned_checks_allocates_nothing(self):
        run(BASE + '''T.checkQueue = nil
        D.pending()
        collectgarbage('collect'); collectgarbage('stop')
        local before = collectgarbage('count')
        for _ = 1, 10000 do D.pending(); D.pending('c:10') end
        local grown = collectgarbage('count') - before
        collectgarbage('restart')
        assert(grown < 16, grown .. ' KB')''')


class StopTests(unittest.TestCase):
    """V18-d, V27-e: Stop ends the own-auction checks and the Buy first run."""

    def test_stop_ends_the_own_auction_checks(self):
        run(BASE + '''owned = {}
        for i = 1, 5 do
            addItem(100 + i, 'Thing ' .. i, 10, 'commodity'); addAuction(100 + i, 200, 1)
            owned[i] = { auctionID = 1000 + i, itemKey = { itemID = 100 + i }, quantity = 1, buyoutAmount = 400,
                status = 0 }
        end
        fire('OWNED_AUCTIONS_UPDATED')
        assert(T.checkOwned() == 5)
        run(0.05)
        D.stopAll()
        assert(T.checksRemaining() == 0, 'nothing left shown as checking')
        assert(T.checkOwned() == 5, 'Check prices starts again')''')

    def test_stop_ends_buy_all_to_vendor(self):
        run(RUN + '''T.runStart(); assert(T.run)
        D.stopAll()
        assert(not T.run, 'the run ended')
        run(1)
        assert(not D.search and not D.pending(), 'no check of the run after Stop')''')


class VersionsTests(unittest.TestCase):
    """V13-b: callbacks read an answer under the keys it came under (D.versions)."""

    def test_a_plain_search_answered_under_its_exact_key(self):
        run(BASE + '''local versions
        D.enqueue('i:30', function() versions = D.versions end)
        assert(D.search and D.search.key == 'i:30')
        fire('ITEM_SEARCH_RESULTS_UPDATED', { itemID = 30, itemLevel = 5, itemSuffix = 0 })
        assert(versions and #versions == 1 and versions[1].itemLevel == 5)''')

    def test_a_request_answered_from_another_endings_sweep(self):
        run(BASE + '''fullScan()
        -- Search results per exact version, one ending each.
        local ending = { [1] = 'northern shortsword of healing', [2] = 'northern shortsword of nature protection' }
        local answered = {}
        local function rowsFor(key)
            local out = {}
            if not answered[key.itemSuffix] then return out end
            for _, r in ipairs(itemRows(key.itemID)) do
                if string.lower(U.linkName(r.itemLink) or '') == ending[key.itemSuffix] then out[#out + 1] = r end
            end
            return out
        end
        C_AuctionHouse.GetNumItemSearchResults = function(key) return #rowsFor(key) end
        C_AuctionHouse.GetItemSearchResultInfo = function(key, i) return rowsFor(key)[i] end
        F.db.itemKeys = { [20] = { at = now, list = { { l = 18, s = 1 }, { l = 18, s = 2 } } } }
        local versions
        D.enqueue(healing, function() end)
        D.enqueue(nature, function() versions = D.versions end)
        local guard = 0
        while D.search and guard < 40 do
            local s = D.search
            if s.waitKey then run(0.05) else
                answered[s.keys[s.keyIndex].itemSuffix] = true
                fire('ITEM_SEARCH_RESULTS_UPDATED', s.keys[s.keyIndex])
            end
            guard = guard + 1
        end
        assert(not D.queued[nature], 'answered from the sweep')
        assert(versions and #versions == 2, 'the versions searched')''')


class AfterPurchaseTests(unittest.TestCase):
    """V27-d: buying one auction of a bucket leaves its other auctions in the deal."""

    def test_the_rest_of_a_bucket_stays_and_is_read_again(self):
        run(BASE + '''addItem(40, 'Heavy Box', 2000, 'item')
        for _ = 1, 3 do addAuction(40, 1000, 1) end
        fullScan(); D.verify('i:40'); answer()
        assert(D.get('i:40').qty == 3 and #D.get('i:40').rows == 1, 'one row of three auctions')
        assert(T.buy('i:40'))
        local bought = lastCall('PlaceBid')[2]
        for i, a in ipairs(auctions) do if a.id == bought then table.remove(auctions, i) break end end
        money = money - 1000; fire('PLAYER_MONEY')
        local d = D.get('i:40')
        assert(d and d.qty == 2 and not d.lots[1].auctionID, 'two left, their auctions not known yet')
        assert(D.pending('i:40'), 'read again')
        run(0.3); answer()
        d = D.get('i:40')
        assert(d and d.qty == 2 and d.lots[1].auctionID and d.lots[1].auctionID ~= bought)''')


# Searches answered in pages of two results: `shown` of them have arrived, `asked` counts the next
# pages requested. No deal is listed, so only a complete answer ends a search before three pages.
PAGES = SETUP + '''local F = ForeverFlip
local D, T, U = F.Deals, F.Trade, F.Util
fullScan()
T.ownedDue = now + 1000 -- no own-auction refresh in between
D.list = {}
local AH = C_AuctionHouse
local results, shown, asked, got = {}, 0, 0, nil
local function done(_, rows, complete) got = { rows = rows and #rows, complete = complete } end
'''


ITEM = PAGES + '''local function lot(price, id, extra)
    local r = { itemKey = { itemID = 30 }, itemLink = link(30), quantity = 1, buyoutAmount = price, auctionID = id }
    for k, v in pairs(extra or {}) do r[k] = v end
    results[#results + 1] = r
end
local num, info, full = AH.GetNumItemSearchResults, AH.GetItemSearchResultInfo, AH.HasFullItemSearchResults
AH.GetNumItemSearchResults = function(key) if key.itemID == 30 then return shown end return num(key) end
AH.GetItemSearchResultInfo = function(key, i) if key.itemID == 30 then return results[i] end return info(key, i) end
AH.HasFullItemSearchResults = function(key) if key.itemID == 30 then return shown >= #results end return full(key) end
AH.RequestMoreItemSearchResults = function() asked = asked + 1 end
'''


COMMODITY = PAGES + '''local function lot(price, id, own)
    results[#results + 1] =
        { itemID = 10, unitPrice = price, quantity = 5, numOwnerItems = own and 5 or 0, auctionID = id }
end
local num, info = AH.GetNumCommoditySearchResults, AH.GetCommoditySearchResultInfo
local full = AH.HasFullCommoditySearchResults
AH.GetNumCommoditySearchResults = function(id) if id == 10 then return shown end return num(id) end
AH.GetCommoditySearchResultInfo = function(id, i) if id == 10 then return results[i] end return info(id, i) end
AH.HasFullCommoditySearchResults = function(id) if id == 10 then return shown >= #results end return full(id) end
AH.RequestMoreCommoditySearchResults = function() asked = asked + 1 end
'''


GEAR = PAGES + '''local key = U.key('gear', 20, 'Northern Shortsword of Nature Protection')
local version = { itemID = 20, itemLevel = 18, itemSuffix = 14320, battlePetSpeciesID = 0 }
F.db.itemKeys = { [20] = { at = F.Engine.clock(), list = { { l = 18, s = 14320 } } } } -- its ending not known yet
local function lot(price, id, name)
    results[#results + 1] =
        { itemKey = version, itemLink = link(20, name), quantity = 1, buyoutAmount = price, auctionID = id }
end
local num, info, full = AH.GetNumItemSearchResults, AH.GetItemSearchResultInfo, AH.HasFullItemSearchResults
AH.GetNumItemSearchResults = function(k) if k.itemID == 20 then return shown end return num(k) end
AH.GetItemSearchResultInfo = function(k, i) if k.itemID == 20 then return results[i] end return info(k, i) end
AH.HasFullItemSearchResults = function(k) if k.itemID == 20 then return shown >= #results end return full(k) end
AH.RequestMoreItemSearchResults = function() asked = asked + 1 end
'''


class PageTests(unittest.TestCase):
    """V19-d: a next page whose results are all left out (own lots, bids, other endings) is a page."""

    def test_a_page_of_only_own_lots_and_bids_is_a_page(self):
        run(ITEM + '''lot(20001, 101); lot(20002, 102)
        lot(21001, 201, { containsOwnerItem = true }); lot(21002, 202, { buyoutAmount = 0, minBid = 21002 })
        lot(22001, 301); lot(22002, 302)
        T.checkPrice('i:30', done)
        assert(D.search and D.search.key == 'i:30' and not D.search.phase)
        shown = 2; fire('ITEM_SEARCH_RESULTS_UPDATED', { itemID = 30 })
        assert(asked == 1, 'page 2 asked')
        fire('ITEM_SEARCH_RESULTS_UPDATED', { itemID = 30 })
        assert(asked == 1 and not got, 'the same results again are no page')
        shown = 4; fire('ITEM_SEARCH_RESULTS_ADDED', { itemID = 30 })
        assert(asked == 2, 'page 2 came, of the player\\'s lot and a bid only: page 3 asked, not the timeout')
        shown = 6; fire('ITEM_SEARCH_RESULTS_ADDED', { itemID = 30 })
        assert(got and got.rows == 4 and got.complete and not D.search, 'answered complete at once')
        assert(not D.byName[30], 'no search by name for an item that answered')''')

    def test_price_checks_do_not_report_a_deal_cutoff_as_complete(self):
        for join in (True, False):
            with self.subTest(join=join):
                run(COMMODITY + f"local join={str(join).lower()} " + '''
                D.list={{key='c:10',kind='commodity',id=10,mode='vendor',exit=100}}
                lot(60,1); lot(121,2); lot(140,3)
                if join then D.verify('c:10') end
                assert(T.checkPrice('c:10',done))
                shown=2; fire('COMMODITY_SEARCH_RESULTS_UPDATED',10)
                assert(not got and asked==1)
                shown=3; fire('COMMODITY_SEARCH_RESULTS_ADDED',10)
                assert(got and got.rows==3 and got.complete)
                assert(#T.prices['c:10'].rows==3)
                ''')

    def test_a_commodity_page_of_only_own_units_is_a_page(self):
        run(COMMODITY + '''lot(60, 1); lot(61, 2); lot(62, 3, true); lot(63, 4, true); lot(64, 5); lot(65, 6)
        T.checkPrice('c:10', done)
        assert(D.search and D.search.key == 'c:10')
        shown = 2; fire('COMMODITY_SEARCH_RESULTS_UPDATED', 10)
        assert(asked == 1, 'page 2 asked')
        shown = 4; fire('COMMODITY_SEARCH_RESULTS_ADDED', 10)
        assert(asked == 2, 'a page of the player\\'s own units: page 3 asked')
        shown = 6; fire('COMMODITY_SEARCH_RESULTS_ADDED', 10)
        assert(got and got.rows == 4 and got.complete and not D.search)''')

    def test_a_gear_version_page_of_another_ending_is_a_page(self):
        run(GEAR + '''local NP, HE = 'Northern Shortsword of Nature Protection', 'Northern Shortsword of Healing'
        lot(801, 101, NP); lot(802, 102, NP)
        lot(901, 201, HE); lot(902, 202, HE) -- page 2: another ending only
        lot(1001, 301, NP); lot(1002, 302, NP)
        T.checkPrice(key, done)
        assert(D.search and D.search.phase == 'keys' and not D.search.waitKey, 'the cached version is searched')
        shown = 2; fire('ITEM_SEARCH_RESULTS_UPDATED', version)
        assert(asked == 1, 'page 2 of the version asked')
        shown = 4; fire('ITEM_SEARCH_RESULTS_ADDED', version)
        assert(asked == 2, 'a page of another ending only: page 3 asked')
        shown = 6; fire('ITEM_SEARCH_RESULTS_ADDED', version)
        assert(got and got.rows == 4 and got.complete and not D.search, 'answered complete at once')
        assert(F.db.itemKeys[20], 'the version is kept: it answered')''')


class BrowseLearnTests(unittest.TestCase):
    """The Core part of V20-f: AUCTION_HOUSE_BROWSE_RESULTS_UPDATED is a new list for AH.browseAnswer."""

    def test_a_new_browse_list_is_learned_from_its_first_row(self):
        run(SETUP + '''local F = ForeverFlip
        local list = {}
        local function fill(first)
            list = {}
            for i = 1, 3 do list[i] = { itemKey = { itemID = first + i, itemLevel = 0, itemSuffix = 0 } } end
        end
        C_AuctionHouse.GetBrowseResults = function() return list end
        fill(1000); fire('AUCTION_HOUSE_BROWSE_RESULTS_UPDATED')
        assert(F.db.itemKeys[1001] and F.db.itemKeys[1003])
        -- A list as long as the last one, of a browse no hook told about (the tests have no hooks).
        fill(2000); fire('AUCTION_HOUSE_BROWSE_RESULTS_UPDATED')
        assert(F.db.itemKeys[2001] and F.db.itemKeys[2003], 'a new list is read from its first row')''')


class LateAnswerTests(unittest.TestCase):
    STOPPED = CHECK_SETUP + '''fullScan()
    local function check(key)
        T.checkSelection(key)
        assert(D.search and D.search.key == key)
    end
    local function late()
        fire('COMMODITY_SEARCH_RESULTS_UPDATED', 10)
        local d = D.get('c:10')
        return d and d.verified
    end
    '''

    def test_the_answer_of_a_stopped_check_checks_nothing(self):
        run(self.STOPPED + '''check('c:10'); D.stopAll(); run(0.35)
        assert(not late())
        check('i:30'); D.stopAll(); run(0.35)
        assert(not late(), 'a second stopped check does not free the first')
        now = now + 60
        assert(not late(), 'however late it comes')''')

    def test_the_next_search_of_the_item_counts_again(self):
        run(self.STOPPED + '''check('c:10'); D.stopAll(); run(0.35)
        F.AH.noteItemSearch({ itemID = 10 }) -- the player's search in the game's Buy tab (A.hookBrowse)
        assert(late() == math.floor(now), tostring(late()))''')

    def test_an_answer_from_another_house_checks_nothing(self):
        run(self.STOPPED + '''F.AH.noteItemSearch({ itemID = 10 })
        fire('AUCTION_HOUSE_CLOSED'); now = now + 75
        F.Engine.detectHouse = function() return 'Neutral' end
        fire('AUCTION_HOUSE_SHOW')
        assert(not late() and not D.get('c:10'))''')


if __name__ == '__main__':
    unittest.main()
