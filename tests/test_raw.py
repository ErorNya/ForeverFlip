"""Only a few full scans are kept in the saved file.

Scans the Sync helper shared: dropped at login and told on the Sharing page (Raw.prune, UI.refreshShare)."""

import unittest

from test_addon import SETUP, run


class KeptScanTests(unittest.TestCase):
    def test_scans_over_the_limit_go_at_login_unless_a_rebuild_needs_them(self):
        run(SETUP + '''local F=ForeverFlip
        F.db.settings.rawScans=true
        local function fill() ForeverFlipRaw={scans={}};for i=1,8 do ForeverFlipRaw.scans[i]={scope='x',at=100-i} end end
        F.db.markets={x={history={},statsVersion=0}}
        fill();assert(F.Raw.prune()==0 and #ForeverFlipRaw.scans==8)
        F.db.markets.x.statsVersion=F.Data.STATS_VERSION
        assert(F.Raw.prune()==5 and #ForeverFlipRaw.scans==3 and ForeverFlipRaw.scans[1].at==99)''')

    def test_with_keep_scans_off_none_is_kept_unless_a_rebuild_needs_it(self):
        run(SETUP + '''local F=ForeverFlip
        F.db.settings.rawScans=false
        ForeverFlipRaw={format='FFR1',scans={{scope='x',at=99,rows='1'},{scope='x',at=98,rows='1'}}}
        F.db.markets={x={history={},statsVersion=0}}
        assert(F.Raw.prune()==0 and #ForeverFlipRaw.scans==2, 'the sales are counted from them first')
        F.db.markets.x.statsVersion=F.Data.STATS_VERSION
        assert(F.Raw.prune()==2 and #ForeverFlipRaw.scans==0 and ForeverFlipRaw.format=='FFR1')''')


BASE = SETUP + '''local F, R, UI = ForeverFlip, ForeverFlip.Raw, ForeverFlip.UI
F.db.settings.rawScans = true
local scope = F.Engine.scope()
ForeverFlipRaw = { format = R.FORMAT, scans = {
    { scope = scope, at = 3000, count = 1, rows = 'x' },
    { scope = scope, at = 2000, count = 1, rows = 'x' },
    { scope = scope, at = 1000, count = 1, rows = 'x' },
} }
'''


class HistoryCacheTests(unittest.TestCase):
    def test_history_raw_parsing_is_cached_until_the_saved_snapshot_changes(self):
        run(BASE + '''
        local parses, original = 0, R.parse
        R.parse = function(line) parses = parses + 1; return original(line) end
        ForeverFlipRaw.scans[1].rows = '10,2,100,0,0,0,0,c,Cloth'
        R.clearParsedCache()
        local a = R.pricePoints(scope,10)
        local b = R.pricePoints(scope,10)
        local c = R.lots(scope,10)
        local d = R.lots(scope,10)
        assert(#a==1 and #b==1 and #c==1 and #d==1 and parses==1,parses)
        ForeverFlipRaw.scans[1].rows = '10,2,900,0,0,0,0,c,Cloth'
        assert(R.pricePoints(scope,10)[1].unit == 450)
        assert(R.lots(scope,10)[1].unit == 450 and parses == 2, parses)
        ForeverFlipRaw.scans[1].rows = ForeverFlipRaw.scans[1].rows .. '\\n10,1,100,0,0,0,0,c,Cloth'
        assert(R.pricePoints(scope,10)[1].unit == 100 and #R.lots(scope,10) == 2)
        R.parse = original
        ''')

    def test_chart_and_order_book_share_the_newest_pass_in_either_order(self):
        run(BASE + r'''
        local reads, parse = 0, R.parse
        R.parse = function(line) reads = reads + 1; return parse(line) end
        for i, scan in ipairs(ForeverFlipRaw.scans) do
            scan.rows = '10,1,' .. (i * 100) .. ',,,2,0,c,\n10,3,600,,,2,0,c,'
        end
        for _, bookFirst in ipairs({true, false}) do
            R.clearParsedCache()
            reads = 0
            if bookFirst then
                assert(#R.lots(scope,10) == 2 and reads == 2, reads)
            end
            local points = R.pricePoints(scope,10)
            local lots, stamp = R.lots(scope,10)
            assert(#points == 3 and points[1].at == 1000 and points[3].unit == 100 and points[3].n == 4)
            assert(#lots == 2 and stamp == 3000 and lots[2].unit == 200 and lots[2].qty == 3)
            assert(reads == 6, reads)
            R.pricePoints(scope,10)
            R.lots(scope,10)
            assert(reads == 6, reads)
        end
        ForeverFlipRaw.scans[1].rows = '10,1,100,,,2,1,c,'
        local lots, stamp = R.lots(scope,10)
        assert(#lots == 0 and stamp == 3000)
        assert(#R.pricePoints(scope,10) == 2 and reads == 11, reads)
        ''')

    def test_history_selection_and_duplicate_timestamps(self):
        run(BASE + r'''
        local scans = ForeverFlipRaw.scans
        scans[1].rows = '20,1,300,,,3,0,g,Blade\n20,1,700,,,3,0,g,Sword\n10,1,550,,,3,0,c,'
        scans[2].rows, scans[2].at = '20,1,900,,,3,0,g,Blade', scans[1].at
        local function check(house, id, name, unit, at)
            local points, lots, stamp = R.pricePoints(house, id, name), R.lots(house, id, name)
            assert(#points == 1 and points[1].unit == unit and points[1].at == at)
            assert(#lots == 1 and lots[1].unit == unit and stamp == at)
        end
        check(scope, 20, 'blade', 300, 3000)
        check(scope, 20, 'sword', 700, 3000)
        check(scope, 10, nil, 550, 3000)
        check(scope, 20, 'blade', 300, 3000)
        scans[1], scans[2] = scans[2], scans[1]
        check(scope, 20, 'blade', 900, 3000)
        scans[1].scope = 'Other'
        check(scope, 20, 'blade', 300, 3000)
        check('Other', 20, 'blade', 900, 3000)
        scans[1].at = 4000
        check('Other', 20, 'blade', 900, 4000)
        ForeverFlipRaw = nil
        assert(#R.pricePoints('Other', 20, 'blade') == 0)
        local lots, stamp = R.lots('Other', 20, 'blade')
        assert(#lots == 0 and not stamp)
        ''')

    def test_only_the_selected_item_is_kept_and_raw_rows_can_be_collected(self):
        run(BASE + r'''
        local function memory()
            collectgarbage('collect')
            collectgarbage('collect')
            return collectgarbage('count')
        end
        local before = memory()
        local weak = setmetatable({}, {__mode='v'})
        local scans = ForeverFlipRaw.scans
        scans[1].rows = '10,1,100,,,3,0,c,\n' .. string.rep('x', 2 * 1024 * 1024)
        weak[1], weak[2], weak[3] = scans[1], R.pricePoints(scope,10), R.lots(scope,10)
        R.pricePoints(scope, 30)
        memory()
        assert(not weak[2] and not weak[3], 'the old item should be collectible')
        assert(R.lots(scope,10)[1].unit == 100)
        table.remove(scans, 1)
        local after = memory()
        assert(not weak[1] and after - before < 512, 'removed scan retained ' .. (after - before) .. ' KiB')
        ''')

    def test_the_book_shows_the_newest_lots_in_both_layouts(self):
        from test_classic_ui import classic, clean

        scenario = '''
        local F, UI = ForeverFlip, ForeverFlip.UI
        local key = 'c:10'
        ForeverFlipRaw = { scans = { { scope = F.Engine.scope(), at = now - 900,
            rows = '10,2,100,,,3,0,c,' } } }
        UI.showHistory(key)
        local w = UI.historyFrame
        local function check(unit, qty)
            UI.fillBook(w, key)
            local first = w.book.rows[1].level
            assert(first and first.unit == unit and first.qty == qty, unit)
        end
        check(50, 2)
        F.Trade.prices[key] = { at = now, rows = { { unit = 80, qty = 4 } } }
        check(80, 4)
        now = now + 301
        check(80, 4) -- older than a posting price may be, still the newest there is
        ForeverFlipRaw.scans[1] = { scope = F.Engine.scope(), at = now, rows = '10,3,180,,,3,0,c,' }
        check(60, 3)
        '''
        run(SETUP + scenario)
        lua = classic()
        lua.execute(scenario)
        clean(lua)

    def test_the_book_has_the_last_scans_lots_when_scans_are_not_exported(self):
        from test_classic_ui import classic, clean

        scenario = '''
        local F, UI = ForeverFlip, ForeverFlip.UI
        addItem(21, 'Healing Potion', 25, 'commodity')
        addAuction(21, 87, 5) addAuction(21, 79, 2) addAuction(21, 87, 1)
        enableTimeLeft()
        F.db.settings.rawScans = false
        fullScan()
        local at = F.Scan.last.at
        assert(not next(F.Raw.lots(F.Engine.scope(), 21)), 'nothing exported')
        local function book()
            UI.showHistory('c:21')
            local rows, out = UI.historyFrame.book.rows, {}
            for _, r in ipairs(rows) do
                if r:IsShown() then out[#out + 1] = r.level.unit .. 'x' .. r.level.qty .. '/' .. r.level.total end
            end
            return table.concat(out, ' ')
        end
        assert(book() == '79x2/2 87x6/8', book())
        assert(select(2, F.Trade.lotsSeen('c:21')) == at)
        F.Trade.prices['c:21'] = { at = now, rows = { { unit = 80, qty = 4 } } }
        assert(book() == '80x4/4', 'a price check is newer')
        F.Trade.prices['c:21'].rows = {}
        assert(book() == '', 'and says so when nobody sells it now')
        now = at + 3600
        F.Scan.last, F.Trade.prices['c:21'] = nil, nil
        assert(book() == '79x2/2 87x6/8', 'and after a reload: ' .. book())
        ForeverFlipRaw = { scans = { { scope = F.Engine.scope(), at = at + 60, rows = '21,2,120,,,3,0,c,' } } }
        assert(book() == '60x2/2', 'a newer exported scan wins: ' .. book())
        assert(not next((F.Trade.lotsSeen('c:999'))) and F.Trade.lotsSeen('nonsense') == nil)
        '''
        run(scenario)
        lua = classic()
        lua.execute(scenario)
        clean(lua)

    def test_the_book_has_the_cheapest_lots_of_an_item_with_more_than_a_scan_saves(self):
        run('''
        local F, UI = ForeverFlip, ForeverFlip.UI
        addItem(21, 'Bronze Tube', 5, 'commodity')
        for i = 1, F.Market.LOTS do addAuction(21, 60, 1) end
        addAuction(21, 49, 7)
        enableTimeLeft()
        F.db.settings.rawScans = false
        fullScan()
        local rows, at, units = F.Trade.lotsSeen('c:21')
        assert(rows[1].unit == 49 and rows[1].qty == 7 and at == F.Scan.last.at and units == F.Market.LOTS + 7)
        UI.showHistory('c:21')
        assert(UI.historyFrame.book.age:GetText():find(units .. ' listed', 1, true), UI.historyFrame.book.age:GetText())
        now = at + 301
        while not F.Scan.last.packed do F.Scan.step() end
        assert(F.Trade.lotsSeen('c:21')[1].unit == 49, 'packed, not gone')
        ''')


class SharedScanTests(unittest.TestCase):
    def test_shared_scans_are_dropped_at_login(self):
        run(BASE + '''ForeverFlipShared = { generated = now, uploaded = { [scope .. '@2000'] = true, [scope .. '@1000'] = true } }
        assert(R.prune() == 2)
        assert(#R.saved() == 1 and R.saved()[1].at == 3000, 'only the scan not shared yet is kept')''')

    def test_the_sharing_page_tells_what_the_helper_shared(self):
        run(BASE + '''ForeverFlipShared = { generated = now, scans = {}, uploaded = { [scope .. '@2000'] = true } }
        R.prune()
        local count, newest = R.sharedSummary()
        assert(count == 1 and newest == 2000)
        UI.show('settings:share'); UI.refreshShare()
        local text = UI.shareStatus
        assert(text:find('Shared by the helper: 1 of your scans', 1, true), text)
        assert(text:find('Full scans waiting for the helper: 2', 1, true), text)
        ForeverFlipShared.uploaded[scope .. '@3000'] = true; ForeverFlipShared.uploaded[scope .. '@1000'] = true
        R.prune(); UI.refreshShare()
        assert(UI.shareStatus:find('all are shared', 1, true), UI.shareStatus)''')


if __name__ == '__main__':
    unittest.main()
