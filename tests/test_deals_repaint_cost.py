import unittest

from test_addon import QUIET_SETUP, run


HOUSES = QUIET_SETUP + """
local A, M, E = F.Advisor, F.Market, F.Engine
local home, neutral = F.Transfer.houses('out')
local a = F.Data.market(F.db, home)
local b = F.Data.market(F.db, neutral)
local function lot(low, price)
    local h = { scan = { at = now, low = low, market = price, above = { 2, 2, 2, 2 } } }
    for i = 1, 8 do M.recordSales(h, { [price] = 4 }, 3600, now) end
    return h
end
a.history['c:10'] = lot(100, 1000)
b.history['c:10'] = lot(100, 1000)
for i = 1, 100 do
    a.history['c:' .. (100 + i)] = lot(1000, 1000)
    b.history['c:' .. (300 + i)] = lot(1000, 1000)
end
F.AH.freeBagSlots = function() return 20 end
F.db.settings.minProfit = 0
F.Market.postDeposit = function() return 0 end
F.Market.unitDeposit = function() return 0 end
local t = 0
debugprofilestop = function() t = t + 5 return t end
"""


class DealsRepaintCostTests(unittest.TestCase):
    def test_visible_pages_share_the_in_progress_house_comparison(self):
        run(HOUSES + """
        A.compareHouses = function() error("a page blocked on both houses") end
        UI.show("analytics")
        assert(not A.housesJob and UI.transferCount() == nil)
        A.requestHouses("manual")
        local job=assert(A.housesJob)
        UI.show("advisor:plan")
        assert(A.housesJob==job and not UI.advisorCounts.houses, "the first visit waits for no comparison")
        UI.show("advisor:houses")
        assert(A.housesJob==job)
        UI.show("transfer")
        local s=UI.transferState
        assert(A.housesJob==job and not s.take:IsEnabled())
        assert(s.table.empty:GetText():find("Comparing auction houses"))
        while A.housesJob do A.housesStep() end
        UI.refresh()
        assert(s.take:IsEnabled() and s.table.rows[1]:IsVisible())
        UI.show("advisor:plan")
        assert(UI.advisorCounts.houses==#A.houses("count"), "and shows the count once it is there")
        """)


    def test_house_comparison_waits_for_a_real_shared_import(self):
        run(HOUSES + """
        local S = F.Share
        A.requestHouses('manual')
        assert(A.housesJob)
        ForeverFlipShared = { scans = { 'FF1|' .. home .. '|' .. S.enc(now - 300) .. '|c:10,' .. S.enc(100) .. ',' .. S.enc(90) .. ',5' } }
        F.Raw.startImport()
        assert(F.Raw.importing() and F.Raw.job)
        A.housesStep()
        assert(A.houses('count') == nil and not A.housesJob, 'the import releases a competing sweep')
        while F.Raw.job do F.Raw.step() end
        assert(not F.Raw.importing())
        assert(not A.houses('count') and not A.housesJob, 'the import waits for an eligible refresh')
        assert(A.housesStatus().pending)
        assert(A.requestHouses('manual') and A.housesJob)
        """)

    def test_house_comparison_is_released_while_a_full_scan_runs(self):
        run(HOUSES + """
        assert(A.requestHouses('manual'))
        local job = A.housesJob
        assert(F.Scan.start())
        assert(A.houses('count') == nil)
        E.update(0.016)
        assert(F.Scan.busy() and not A.housesJob, 'the frame loop releases the existing comparison')
        local list, count = A.houses()
        assert(not list and count == 2 and not A.housesJob, 'no result while waiting')
        local plan = F.Transfer.plan('out', nil, nil, true)
        assert(not plan and not A.housesJob, 'a paused comparison has no count yet')
        fire('REPLICATE_ITEM_LIST_UPDATE')
        while F.Scan.busy() do F.Scan.step() end
        assert(not A.housesJob, 'no page shows it')
        UI.show('transfer')
        assert(A.housesJob and A.housesJob ~= job, 'the comparison resumes for its page')
        while A.housesJob do A.housesStep() end
        local cached = A.houses()
        assert(cached and not A.housesJob)
        F.Scan.last.at = F.Scan.last.at + 1
        assert(A.houses('count') == cached and not A.housesJob, 'the badge only reads the last comparison')
        F.Analytics.onFullScan(home)
        UI.refresh()
        assert(A.houses('count') == cached and A.housesJob, 'an open page starts the next comparison after a scan')
        """)

    def test_an_open_page_gets_its_rows_while_the_scan_is_still_packed(self):
        # Packing 30,000 items after a full scan used up every frame, and the page said "Comparing" for minutes.
        run(HOUSES + """
        F.Scan.stepDue = function() return true end
        F.Scan.step = function() t = t + 1000 end
        A.requestHouses('manual')
        UI.show('transfer')
        assert(A.housesJob)
        for _ = 1, 2000 do
            now = now + 0.016
            E.update(0.016)
        end
        assert(not A.housesJob, 'compared')
        UI.refresh()
        assert(UI.transferState.table.rows[1]:IsVisible())
        """)

    def test_only_a_page_that_waits_takes_more_of_the_frame(self):
        run(HOUSES + """
        debugprofilestop = function() return t end
        local given
        A.housesStep = function() given = E.workSlice(99) end
        local function frame()
            for _ = 1, 40 do now = now + 0.01; E.update(0.01) end
            return given
        end
        UI.show('deals:all')
        assert(not A.housesJob)
        A.requestHouses('manual')
        assert(not A.housesJob.waited)
        local count = frame()
        UI.show('transfer')
        assert(frame() > 3 * count, given .. ' against ' .. count)
        """)

    def test_explicit_comparison_slices_both_peer_sets_and_both_directions(self):
        run(HOUSES + """
        local synchronous, compare = 0, A.compareHouses
        A.compareHouses = function()
            synchronous = synchronous + 1
            return compare()
        end
        UI.show('deals:all')
        assert(not A.housesJob)
        A.requestHouses('manual')
        local job = assert(A.housesJob)
        assert(UI.transferCount() == nil and not A.cache.houses)
        UI.refresh()
        assert(A.housesJob == job and synchronous == 0)
        local steps, version = 0, E.version
        while A.housesJob do
            assert(UI.transferCount() == nil and not A.cache.houses)
            A.housesStep()
            steps = steps + 1
            assert(steps < 400)
        end
        assert(steps > 20 and E.version > version and synchronous == 0, steps)
        local result = A.houses()
        assert(#result == 2 and result[1].from ~= result[2].from)
        assert(UI.transferCount() == 1 and #UI.transferOffers() == 1)
        local expected = compare()
        for i, row in ipairs(expected) do
            for k, v in pairs(row) do assert(result[i][k] == v, k) end
        end
        assert(#result == #expected)
        """)

    def test_pending_badge_does_not_restart_when_new_data_arrives(self):
        run(HOUSES + """
        assert(UI.transferCount() == nil and not A.housesJob)
        A.requestHouses('manual')
        local job = assert(A.housesJob)
        A.housesStep()
        b.siteAt = now + 1
        assert(UI.transferCount() == nil and job == A.housesJob)
        A.requestHouses('manual')
        while A.housesJob do A.housesStep() end
        local available = assert(F.Transfer.plan('out', 100000, 20))
        assert(#available.lines == 1 and not A.housesJob)
        b.siteAt = now + 2
        assert(UI.transferCount() == 1 and not A.housesJob)
        A.requestHouses('manual')
        E.house = 'Neutral'
        A.housesStep()
        assert(not A.housesJob and UI.transferCount() == nil)
        """)

    def test_badge_updates_on_another_page_in_the_same_group(self):
        run(HOUSES + """
        UI.show('crafting')
        local badge
        for _, chip in ipairs(UI.chips) do
            if chip.row.id == 'transfer' then badge = chip.row end
        end
        assert(badge and rawget(badge, 'count') == nil and not A.housesJob)
        assert(A.requestHouses('manual'))
        while A.housesJob do A.housesStep() end
        UI.refresh()
        assert(badge.count == 1 and not UI.awaitingTransfer)
        F.AH.freeBagSlots = function() return 0 end
        assert(UI.transferCount() == 0 and #UI.transferOffers() == 0)
        """)

    def test_a_flat_history_does_not_read_other_items_for_listing_falls(self):
        run(QUIET_SETUP + """
        local market = F.Data.market(F.db, F.Engine.scope())
        local day = math.floor(now / 86400)
        market.history['c:10'] = { days = { {d=day-2, n=2}, {d=day, n=2} } }
        market.history['c:20'] = { scan = { above = { 1 } }, days = {} }
        local visits, falls = 0, F.Market.listingFalls
        F.Market.listingFalls = function(h, ...)
            if h == market.history['c:20'] then visits = visits + 1 end
            return falls(h, ...)
        end
        assert(D.churnEstimate('c:10', 100, 1, now).perDay == 0 and visits == 0)
        F.Scan.last = { at = now + 1 }
        market.history['c:10'].days[2].n = 1
        assert(D.churnEstimate('c:10', 100, 1, now + 1) and visits == 1)
        """)

    def test_crafting_badge_counts_unknown_and_unpriced_recipes_without_pricing(self):
        run(QUIET_SETUP + """
        fullScan()
        local C = F.Crafting
        F.Engine.char().recipes = {
            [1] = { out = 10, n = 1, learned = false, r = { { 999, 1 } } },
            [2] = { out = 30, n = 1, r = { { 998, 1 } } },
            [3] = { out = 10, n = 1, learned = true, r = { { 30, 2 } } },
        }
        local checked, compute, count = 0, C.computeProfits
        C.computeProfits = function(...) checked = checked + 1 return compute(...) end
        local paint = UI.theme.chipCount
        UI.theme.chipCount = function(row, value)
            if row.id == 'crafting' then count = value end
            return paint(row, value)
        end
        UI.show('deals:all')
        for i = 1, 5 do F.Engine.changed() UI.refresh() end
        assert(count == 3 and checked == 0, tostring(count))
        F.db.settings.hideUnlearned = true
        UI.refresh()
        assert(count == 2 and checked == 0)
        assert(#C.profits() == count and checked == 1)
        F.Compat.spellKnown = function(id) return id == 1 end
        F.Engine.changed()
        UI.refresh()
        assert(count == 1 and checked == 1 and #C.profits() == count)
        """)

    def test_all_prices_no_recipe_and_plans_the_trip_once_a_redraw(self):
        run(QUIET_SETUP + """
        fullScan()
        local C, P = F.Crafting, F.Transfer
        F.Engine.char().recipes = { [3] = { out = 10, n = 1, learned = true, r = { { 30, 2 } } } }
        local priced, profits, planned, plan = 0, C.profits, 0, P.plan
        C.profits = function(...) priced = priced + 1 return profits(...) end
        P.plan = function(...) planned = planned + 1 return plan(...) end
        local from, to = P.houses('out')
        for _, scope in ipairs({ from, to }) do
            F.db.markets[scope] = F.db.markets[scope] or { history = {} }
            F.db.markets[scope].history['c:10'] = F.db.markets[scope].history['c:10'] or {}
        end
        F.Advisor.houses = function() return {} end
        F.Analytics.opened('houses') -- the page was opened since the scan, so All and the menu plan the trip
        UI.show('deals:all')
        planned = 0
        for i = 1, 20 do F.Engine.changed() UI.refresh() end
        -- Once for the rows of All, once for the count of the Between houses tab.
        assert(priced == 0 and planned > 0 and planned <= 40, priced .. ' ' .. planned)
        """)

    def test_page_menu_and_toolbar_share_one_review_walk(self):
        run(QUIET_SETUP + """
        fullScan()
        local reviews = { flip = {}, vendor = {}, disenchant = {} }
        F.Scan.last.reviews = reviews
        local function lead(key, mode)
            reviews[mode][key] = { key = key, id = 30, mode = mode, review = true, qty = 1,
                cost = 100, profit = 50, exit = 300, kind = 'item' }
        end
        for i = 1, 100 do lead('i:' .. (200 + i), 'vendor') end
        lead('i:201', 'flip')
        lead('c:10', 'vendor')
        lead('c:10', 'flip')
        local counts = {}
        D.appendReviews('all', {}, ForeverFlip.DealAll.shows, counts)
        assert(counts.vendor == 100 and counts.flip == 2)
        assert(counts.vendor == D.appendReviews('vendor') and counts.flip == D.appendReviews('flip'))
        F.db.settings.allVendor = false
        UI.show('deals:all')
        local visits, allowed = 0, F.Sellers.allowed
        F.Sellers.allowed = function(row, ...)
            if row.review then visits = visits + 1 end
            return allowed(row, ...)
        end
        UI.refresh()
        assert(visits == 102, visits)
        for i = 1, 3 do UI.refreshTimers() end
        assert(visits == 102)
        local old = UI.dealCount('all')
        F.db.settings.allVendor = true
        assert(UI.dealCount('all') > old)
        UI.refresh()
        assert(#UI.dealSorted == UI.dealCount('all'))
        UI.show('deals:vendor')
        visits = 0
        UI.refresh()
        assert(visits == 102, visits)
        assert(#UI.dealSorted == UI.dealCount('vendor'))
        """)

    def test_background_miss_leaves_visible_rows_alone_and_a_hit_repaints(self):
        run(QUIET_SETUP + """
        fullScan()
        UI.show('deals:all')
        local E = F.Engine
        local version = E.version
        E.dirty, E.urgent = false, false
        addItem(600, 'Coin', 1, 'commodity')
        assert(D.request('c:600', D.verifyCallback, 'sniper', true))
        assert(not E.dirty and E.version == version)
        answer()
        assert(not D.search and not E.dirty and E.version == version)
        now = now + 2
        D.remove('c:10')
        E.dirty = false
        assert(D.request('c:10', D.verifyCallback, 'sniper', true))
        answer()
        assert(E.dirty and D.get('c:10').verified)
        now = now + 2
        E.dirty = false
        assert(D.request('c:600', D.verifyCallback, 'sniper', true))
        assert(not E.dirty)
        UI.selected = 'c:10'
        answer()
        assert(E.dirty)
        """)

    def test_deferred_refresh_skips_an_unchanged_page_revision(self):
        run(QUIET_SETUP + """
        fullScan()
        local UI, E = F.UI, F.Engine
        UI.show('deals:all')
        local old, paints = UI.refreshDeals, 0
        UI.refreshDeals = function(...)
            paints = paints + 1
            return old(...)
        end
        local before = paints
        assert(UI.refreshDeferred() == false, 'the unchanged revision only refreshes status')
        assert(paints == before, 'the page was not repainted')
        E.changed()
        assert(UI.refreshDeferred() == true, 'a new revision repaints the page')
        assert(paints == before + 1, 'the changed page was repainted once')
        """)

    def test_a_slow_page_leaves_most_of_the_time_to_the_game(self):
        run(QUIET_SETUP + """
        fullScan()
        UI.show('deals:all')
        local E, clock = F.Engine, 0
        debugprofilestop = function() return clock end
        local cost, paints = 300, 0
        UI.refresh = function() paints = paints + 1 clock = clock + cost end
        UI.refreshDeferred = UI.refresh
        local function play(seconds)
            local from, before, last = now, paints, 0
            while now - from < seconds do
                E.changed()
                local t = clock
                E.update(last > 0 and last or 0.016)
                last = 0.016 + (clock - t) / 1000
                now = now + last
            end
            return paints - before
        end
        play(10)
        local slow = play(60)
        -- A redraw of 300 ms used to be due again in the very next frame.
        assert(slow >= 8 and slow <= 13, 'about a twentieth of the time: ' .. slow)
        E.input()
        local before = paints
        E.update(0.016)
        assert(paints == before + 1, 'a click is answered at once')
        cost = 2
        play(10)
        local quick = play(10)
        assert(quick >= 35, 'a quick page keeps its pace: ' .. quick)
        """)

    def test_an_item_price_that_changes_no_figure_leaves_the_page_revision(self):
        run(QUIET_SETUP + """
        fullScan()
        local E, last = F.Engine, F.Scan.last
        local lead = { key = 'i:30', id = 30, kind = 'item', mode = 'flip', review = true, qty = 1, cost = 100,
            profit = 50, exit = 300, risk = 2000 }
        last.reviews = { flip = { ['i:30'] = lead }, vendor = {}, disenchant = {} }
        E.lateDirty = false
        local version = E.version
        D.priceDeposits('i:30', 2000, 2000, last, {})
        assert(lead.vendor == 2000 and lead.profit == 50 and E.version == version, 'no figure changed')
        assert(E.lateDirty, 'the vendor price is shown with the next second')
        lead.vendor, lead.risk = nil, 1000
        D.priceDeposits('i:30', 2000, 2000, last, {})
        assert(E.version > version and lead.profit < 50, 'a lower profit repaints')
        """)
