"""Analytics work is explicit, scan-driven and keeps an old result while pending."""

import unittest

from test_addon import SETUP, run, runtime
from test_classic_ui import classic
from test_deals_repaint_cost import HOUSES
from test_quick_pipeline import QUICK


class AnalyticsRefreshTests(unittest.TestCase):
    def test_idle_market_read_does_not_start_a_comparison(self):
        run(SETUP + """
        local F = ForeverFlip
        local A, h = F.Analytics, F.Data.market(F.db, F.Engine.scope()).history
        for i = 1, 400 do h['i:' .. i] = { scan = { at = now, market = 1000 } } end
        local m, working = A.market(now)
        assert(not m and not working and not A.stepDue(), 'idle page read did work')
        """)

    def test_manual_refresh_uses_history_without_a_scan(self):
        run(SETUP + """
        local F = ForeverFlip
        local A, h = F.Analytics, F.Data.market(F.db, F.Engine.scope()).history
        h['c:10'] = { scan = { at = now, market = 1000 }, units = 4 }
        assert(not F.Scan.last)
        assert(A.refresh('manual'))
        assert(A.build())
        local m = assert(A.market(now))
        assert(m.items == 1 and A.status().reason == 'manual')
        """)

    def test_full_scan_request_is_calculated_and_timestamps_the_result(self):
        run(SETUP + """
        local F = ForeverFlip
        local A, h = F.Analytics, F.Data.market(F.db, F.Engine.scope()).history
        h['c:10'] = { scan = { at = now, market = 1000 }, units = 4 }
        assert(A.onFullScan(F.Engine.scope()))
        assert(not A.stepDue() and A.status().pending, 'nobody has the lists open')
        assert(A.opened('market'))
        assert(A.build())
        local m = assert(A.market(now))
        assert(m.items == 1 and A.status().at == now)
        """)

    def test_a_full_scan_leaves_both_reports_to_their_pages(self):
        # They took 6 of the 23.5 seconds of work after every full scan, whether or not anyone looked.
        run(HOUSES + """
        local reports = F.Analytics
        reports.onFullScan(home)
        for _, page in ipairs({ 'deals:all', 'analytics', 'advisor:plan', 'sell' }) do
            UI.show(page) UI.refresh()
            assert(not A.housesJob and not reports.stepDue(), page .. ' started a report')
        end
        assert(reports.status().pending and A.housesStatus().pending)
        """)

    def test_each_page_starts_its_own_report_once(self):
        run(HOUSES + """
        local reports = F.Analytics
        reports.onFullScan(home)
        UI.show('transfer')
        local job = assert(A.housesJob, 'the page compares the houses')
        assert(not reports.stepDue(), 'the market lists wait for their own page')
        UI.refresh()
        assert(A.housesJob == job, 'a redraw does not start it again')
        while A.housesJob do A.housesStep() end
        UI.refresh() UI.show('advisor:houses')
        assert(#A.houses() == 2 and not A.housesJob and not A.housesStatus().pending)
        UI.show('stats') UI.setMarketPanel(true) UI.refresh()
        assert(reports.stepDue() and not A.housesJob)
        while reports.stepDue() do reports.step() end
        UI.refresh()
        assert(reports.status().calculated and not reports.stepDue() and not reports.status().pending)
        """)

    def test_my_results_need_no_market_lists(self):
        run(HOUSES + """
        F.Analytics.onFullScan(home)
        UI.show('stats') UI.setMarketPanel(true)
        UI.marketView = 'results'
        while F.Analytics.stepDue() do F.Analytics.step() end
        F.Analytics.onFullScan(home)
        UI.refresh()
        assert(not F.Analytics.stepDue())
        """)

    def test_an_empty_market_page_takes_more_of_the_frame(self):
        # At 2 ms a frame the first lists took 42 to 52 seconds on 55,000 items, with the player looking at an empty page.
        run(HOUSES + """
        debugprofilestop = function() return t end
        local reports, given = F.Analytics, nil
        reports.build = function() given = E.workSlice(99) end
        local function frame()
            for _ = 1, 40 do now = now + 0.01; E.update(0.01) end
            return given
        end
        UI.show('deals:all')
        reports.refresh('manual')
        local hidden = frame()
        UI.show('stats') UI.setMarketPanel(true) UI.refresh()
        assert(frame() > 3 * hidden, given .. ' against ' .. hidden)
        """)

    def test_old_market_lists_are_replaced_without_hurry(self):
        run(HOUSES + """
        local reports = F.Analytics
        reports.refresh('manual') reports.build()
        reports.onFullScan(home)
        UI.show('stats') UI.setMarketPanel(true) UI.refresh()
        assert(reports.stepDue() and not reports.awaited(), 'the page has rows to read meanwhile')
        """)

    def test_an_open_page_follows_a_new_scan(self):
        run(HOUSES + """
        UI.show('transfer')
        assert(not A.housesJob)
        F.Analytics.onFullScan(home)
        assert(E.dirty, 'the page is drawn again')
        UI.refresh()
        assert(A.housesJob)
        """)

    def test_a_page_opened_during_a_scan_waits_for_its_end(self):
        run(HOUSES + """
        F.Analytics.onFullScan(home)
        assert(F.Scan.start())
        UI.show('transfer')
        assert(F.Scan.busy() and not A.housesJob and A.housesStatus().pending)
        fire('REPLICATE_ITEM_LIST_UPDATE')
        while F.Scan.busy() do F.Scan.step() end
        UI.refresh()
        assert(A.housesJob, 'one comparison, of the newest prices')
        """)

    def test_prices_confirmed_before_the_page_opens_are_kept(self):
        run(HOUSES + """
        local reports = F.Analytics
        reports.onFullScan(home)
        reports.onQuickConfirmed(home, { ['c:10'] = { at = now, low = 234 } })
        assert(not A.housesJob and not reports.stepDue())
        reports.opened('houses')
        while A.housesJob do A.housesStep() end
        for _, row in ipairs(A.houses()) do
            assert(row.buy == (row.from == home and 234 or 100), row.buy)
        end
        reports.opened('market')
        while reports.stepDue() do reports.step() end
        local found
        for _, row in ipairs(reports.market().gaps) do
            if row.key == 'c:10' then found = row end
        end
        assert(found and found.cheap == 234)
        """)

    def test_all_and_the_menu_leave_out_trips_from_before_the_scan(self):
        run(HOUSES + """
        A.requestHouses('manual')
        while A.housesJob do A.housesStep() end
        local function trips()
            local n = 0
            for _, d in ipairs(UI.dealsForView('all')) do n = n + (d.info == 'transfer' and 1 or 0) end
            return n
        end
        E.changed()
        assert(trips() == 1 and UI.transferCount() == 1)
        F.Analytics.onFullScan(home)
        assert(trips() == 0 and UI.transferCount() == nil, 'their prices are from the scan before')
        UI.show('analytics') UI.refresh()
        for _, col in ipairs(UI.overview.strategies) do
            if col.id == 'transfer' then assert(col.value:GetText() == '—', col.value:GetText()) end
        end
        UI.show('transfer')
        while A.housesJob do A.housesStep() end
        assert(trips() == 1 and UI.transferCount() == 1)
        """)

    def test_settings_do_not_compare_houses_a_page_has_yet_to_ask_for(self):
        run(HOUSES + """
        A.requestHouses('manual')
        while A.housesJob do A.housesStep() end
        F.Analytics.onFullScan(home)
        UI.common.setDuration(F.db.settings.duration == 2 and 1 or 2)
        assert(not A.housesJob)
        """)

    def test_classic_pages_start_their_reports_too(self):
        lua = classic()
        lua.execute("""
        local F, UI = ForeverFlip, ForeverFlip.UI
        local scope = F.Engine.scope()
        F.Data.market(F.db, scope).history['c:10'] = {scan={at=now, low=100, market=1000}}
        F.Analytics.onFullScan(scope)
        UI.show('deals') UI.refresh()
        assert(not F.Analytics.stepDue() and not F.Advisor.housesJob)
        UI.show('analytics') UI.refresh()
        assert(F.Analytics.stepDue() and not F.Advisor.housesJob)
        UI.show('transfer')
        assert(F.Advisor.housesJob)
        while F.Advisor.housesJob do F.Advisor.housesStep() end
        F.Analytics.onFullScan(scope)
        UI.show('advisor:houses') UI.refresh()
        assert(F.Advisor.housesJob)
        """)

    def test_quick_changes_wait_for_a_baseline_and_exact_confirmation(self):
        run(SETUP + """
        local F = ForeverFlip
        local A, h, scope = F.Analytics, F.Data.market(F.db, F.Engine.scope()).history, F.Engine.scope()
        h['c:10'] = { scan = { at = now, market = 1000 }, units = 4 }
        assert(not A.onQuickConfirmed(scope, { ['c:10'] = true }))
        assert(A.status().pending and not A.status().working)
        assert(A.refresh('manual'))
        assert(A.build())
        assert(A.onQuickConfirmed(scope, { ['c:10'] = true }))
        assert(A.build())
        assert(A.status().reason == 'quick scan')
        """)

    def test_exact_answer_replaces_a_browse_minimum_only_for_the_checked_item(self):
        run(QUICK + """
        addItem(10,'Linen Cloth',100,'commodity')
        addAuction(10,60,5)
        local scope, reports = F.Engine.scope(), F.Analytics
        local h = F.Data.market(F.db,scope).history
        local today = math.floor(now / 86400)
        for i = 1, 120 do
            h['c:'..i] = { scan = { at=now, market=1000, low=100 },
                days={{d=today,m=1000,min=100,n=4}},
                flow={hours=24, sold={1,1,1,1}, pairs=3, at=now, market=1000} }
        end
        reports.refresh()
        assert(reports.build())
        local first = reports.market()
        local count, saleability = 0, F.Market.saleability
        F.Market.saleability = function(...)
            count = count + 1
            return saleability(...)
        end
        assert(S.startQuick())
        S.step()
        browseAnswer()
        S.step()
        assert(reports.market() == first and not reports.stepDue(), 'browse is not a confirmed price')
        run(0.5)
        assert(D.search and D.search.key == 'c:10')
        auctions[1].buyout = 70 * auctions[1].count
        answer()
        count = 0
        S.step()
        assert(not S.quick)
        reports.build()
        local nextReport = reports.market()
        assert(nextReport.items == 120 and count <= 1, count)
        assert(nextReport.gaps[1].key == 'c:10' and nextReport.gaps[1].cheap == 70, nextReport.gaps[1].cheap)
        assert(h['c:10'].scan.low == 100, 'the full scan is unchanged')
        """)

    def test_quick_changes_preserve_top_fifty_and_merge_pending_shared_keys(self):
        run(SETUP + """
        local F = ForeverFlip
        local A, scope = F.Analytics, F.Engine.scope()
        local h = F.Data.market(F.db,scope).history
        for i=1,100 do
            h['c:'..i] = {scan={at=now, market=1000},
                flow={hours=24, sold={i,i,i,i}, pairs=3, at=now, market=1000}}
        end
        A.refresh()
        assert(A.build())
        local before = A.market()
        assert(before.liquid[50].key == 'c:51')
        local seen, real = {}, F.Market.saleability
        F.Market.saleability = function(record,...)
            seen[record] = true
            return real(record,...)
        end
        F.Share.noteChange(h,'c:22')
        A.onShared(scope)
        assert(A.status().pending and not A.status().working and not A.stepDue())
        assert(A.market() == before and not select(2,A.market()))
        A.onQuickConfirmed(scope, { ['c:100'] = {at=now} })
        A.onQuickConfirmed(scope, { ['c:35'] = {at=now,low=55} })
        while A.stepDue() do A.step() end
        local after = A.market()
        assert(#after.liquid==50 and after.liquid[50].key=='c:50')
        assert(after.items==100 and not A.status().pending)
        assert(seen[h['c:22']] and seen[h['c:35']] and not seen[h['c:12']])
        """)

    def test_exhausted_replacements_flag_the_list_without_a_full_sweep(self):
        run(SETUP + """
        local F=ForeverFlip
        local A,scope=F.Analytics,F.Engine.scope()
        local h=F.Data.market(F.db,scope).history
        local changes={}
        for i=1,151 do
            local key='c:'..i
            h[key]={scan={at=now,market=1000},
                flow={hours=24,sold={i,i,i,i},pairs=3,at=now,market=1000}}
            if i>100 then changes[key]={at=now} end
        end
        A.refresh()
        assert(A.build() and not A.status().pending)
        A.onQuickConfirmed(scope,changes)
        while A.stepDue() do A.step() end
        assert(#A.market().liquid==49 and A.status().pending and not A.stepDue())
        A.refresh()
        assert(A.build() and #A.market().liquid==50 and not A.status().pending)
        """)

    def test_sync_snapshot_waits_for_a_full_update_even_after_a_shared_item(self):
        run(HOUSES + """
        local reports, S = F.Analytics, F.Share
        local function finish()
            while A.housesJob do A.housesStep() end
            while reports.stepDue() do reports.step() end
        end
        reports.refresh()
        finish()
        local rows = A.houses()
        reports.onShared(home, true)
        A.onShared(home, true)
        S.noteChange(a.history, 'c:10')
        reports.onShared(home)
        A.onShared(home)
        assert(A.houses() == rows and not A.housesJob and not reports.stepDue())
        reports.onQuickConfirmed(home, { ['c:10'] = {at=now,low=113} })
        finish()
        assert(A.housesStatus().pending and reports.status().pending)
        reports.refresh()
        finish()
        assert(not A.housesStatus().pending and not reports.status().pending)
        E.house='Neutral'
        assert(not reports.market() and not A.houses('count'))
        assert(not reports.status().calculated and not A.housesStatus().calculated)
        """)

    def test_confirmed_prices_and_duration_update_only_the_right_house(self):
        run(HOUSES + """
        A.requestHouses('manual')
        while A.housesJob do A.housesStep() end
        local first = A.houses()
        assert(#first==2)
        A.requestHouses('manual')
        F.Analytics.onQuickConfirmed(home, { ['c:10'] = {at=now,low=234} })
        F.Analytics.onQuickConfirmed(home, { ['c:11'] = {at=now,low=345} })
        while A.housesJob do A.housesStep() end
        for _, row in ipairs(A.houses()) do
            assert(row.buy==(row.from==home and 234 or 100),row.buy)
        end
        F.Analytics.onQuickConfirmed(home, { ['c:10'] = {at=now} })
        while A.housesJob do A.housesStep() end
        assert(#A.houses()==1 and A.houses()[1].from==neutral)
        UI.common.setDuration(F.db.settings.duration==2 and 1 or 2)
        assert(A.housesJob and #A.houses()==1)
        while A.housesJob do A.housesStep() end
        assert(#A.houses()==2)
        """)

    def test_history_button_works_locally_in_both_windows(self):
        for layout in (runtime, classic):
            with self.subTest(layout=layout.__name__):
                lua = layout()
                if layout is runtime:
                    lua.execute(SETUP)
                lua.execute("""
                local F, UI = ForeverFlip, ForeverFlip.UI
                local scope = F.Engine.scope()
                local h = F.Data.market(F.db,scope).history
                h['c:10'] = {scan={at=now, low=100, market=1000}}
                if UI.classic then UI.show('analytics')
                else UI.show('stats') UI.setMarketPanel(true) UI.refresh() end
                local function forbidden() error('history update queried the auction house') end
                F.Scan.start, F.Deals.request, F.Sniper.startQuick = forbidden, forbidden, forbidden
                assert(UI.marketRefresh:IsVisible())
                assert(not F.Analytics.stepDue() and not F.Advisor.housesJob)
                UI.marketRefresh:Click()
                assert(F.Analytics.stepDue() and F.Advisor.housesJob)
                while F.Analytics.stepDue() do F.Analytics.step() end
                while F.Advisor.housesJob do F.Advisor.housesStep() end
                UI.refresh()
                assert(F.Analytics.status().items == 1 and F.Advisor.housesStatus().rows == 0)
                assert(not F.Scan.last and not F.Deals.search and not F.Sniper.quick)
                local text = UI.marketText:GetText()
                assert(text:find('Last calculated') and not text:find('ago ago'),text)
                """)


if __name__ == "__main__":
    unittest.main()
