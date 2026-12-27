"""Away from the auction house the import of new prices takes less of a frame, and once it ends every
record is compressed at once (Engine.restPass) instead of after a quarter of an hour unread. At the open
auction house the same pass runs a minute after a full scan."""

import unittest

from test_addon import run
from test_frozen_history import FIXTURE


BASE = FIXTURE + r"""
local E = F.Engine
local up, t, atHouse, window, GetTime_ = GetTime(), 0, false, false, GetTime
GetTime = function() return up end
debugprofilestop = function() return t end
F.AH.isOpen = function() return atHouse end
F.UI = F.UI or {}
if F.UI.simple then F.UI.simple:Hide() end
if F.UI.win and F.UI.win.frame then F.UI.win.frame:Hide() end
F.UI.frame = { IsVisible = function() return window end, IsShown = function() return window end }
F.UI.refresh, F.UI.refreshTimers, F.UI.highlightBrowse = nil, nil, nil
local function frames(n, fps)
    for _ = 1, n do
        up = up + 1 / (fps or 50)
        E.update(1 / (fps or 50))
    end
end
up = GetTime_() + 5 frames(50) -- the login tasks and the first pass
assert(not E.rest.due and not F.Raw.job)
local db, history = fixture(30)
F.db.markets = db.markets
local function frozen()
    local n = 0
    for _, h in pairs(history) do n = n + (D.frozen(h) and 1 or 0) end
    return n
end
local slice
local function import() -- a job of the import's kind: it only notes the time it is given
    F.Raw.job = { phase = 'merge', resume = function() slice = E.workSlice(F.Raw.BUDGET, 3) end }
end
"""


class AwayFromHouseTests(unittest.TestCase):
    def test_the_import_takes_a_tenth_of_the_frame_until_the_player_wants_the_prices(self):
        run(BASE + r"""
        import() frames(1)
        assert(math.abs(slice - 2) < 0.01, 'a tenth of 20 ms, got ' .. slice)
        window = true frames(1)
        assert(slice == 4, 'the window is open: ' .. slice)
        window, atHouse = false, true frames(1)
        assert(slice == 4, 'at the auction house: ' .. slice)
        atHouse = false frames(60, 200)
        assert(slice == E.BACKGROUND_FLOOR, 'never under the floor: ' .. slice)
        InCombatLockdown = function() return true end
        frames(60)
        assert(slice <= 2, 'a fight comes first: ' .. slice)
        """)

    def test_records_are_compressed_as_soon_as_the_import_ends(self):
        run(BASE + r"""
        local before = {}
        for k, h in pairs(history) do before[k] = texts(h) end
        import() frames(20)
        assert(frozen() == 0, 'not while it runs')
        F.Raw.job = nil
        frames(20)
        assert(frozen() == 30 and not E.rest.due, frozen())
        for k, h in pairs(history) do
            D.thaw(h)
            for _, f in ipairs(FIELDS) do assert(rawget(h, f) == before[k][f], k .. f) end
        end
        frames(100)
        assert(frozen() == 0, 'one pass: a record read since waits its quarter of an hour')
        """)

    def test_loose_and_open_records_of_the_pass(self):
        run(BASE + r"""
        local loose = D.openHistory(history['c:1'])
        D.packHistory(loose, true) -- its scan and rings stay fields, as after a load
        local read = history['c:2'].days
        assert(read and D.isOpen(history['c:2']))
        import() frames(1) F.Raw.job = nil frames(20)
        assert(D.frozen(history['c:1']), 'packed and compressed in one visit')
        assert(not D.frozen(history['c:2']) and history['c:2'].days == read, 'a record in use is left alone')
        """)

    def test_opening_the_auction_house_or_the_window_holds_the_pass(self):
        run(BASE + r"""
        import() frames(1) F.Raw.job = nil
        window = true frames(20)
        assert(frozen() == 0 and E.rest.due, 'its pages may read them')
        atHouse, window = true, false frames(1)
        atHouse = false frames(20)
        assert(frozen() == 0 and not E.rest.due, 'the visit ends the pass')
        """)

    def test_the_records_of_a_visit_are_put_away_soon_after_it(self):
        run(BASE + r"""
        atHouse = true frames(5)
        atHouse = false frames(math.floor((E.REST_AFTER - 1) * 50))
        assert(frozen() == 0 and not E.rest.due, 'the player may be back at once')
        frames(100)
        assert(frozen() == 30 and not E.rest.due, frozen())
        for _, h in pairs(history) do D.thaw(h) end
        frames(50 * 60)
        assert(frozen() == 0, 'one pass a visit')
        """)

    def test_a_fight_or_a_failing_record_does_not_end_the_pass(self):
        run(BASE + r"""
        import() frames(1) F.Raw.job = nil
        local fighting = true
        InCombatLockdown = function() return fighting end
        frames(20)
        assert(frozen() == 0 and E.rest.due)
        fighting = false
        local deflate, failed = F.Compat.deflate, false
        F.Compat.deflate = function(s)
            if not failed then failed = true error('no memory') end
            return deflate(s)
        end
        local clock = now
        for _ = 1, 40 do now = now + 1 frames(1) end
        now = clock
        assert(failed and not E.rest.due and frozen() >= 29, frozen())
        """)

    def test_the_collector_runs_once_after_the_pass(self):
        run(BASE + r"""
        local real, steps = collectgarbage, 0
        collectgarbage = function(what, n)
            if what == 'count' then return 90000 end
            if what == 'step' then steps = steps + 1 return steps % 3 == 0 end
            return real(what, n)
        end
        E.gc.low, E.gc.on, E.gc.asked = 90000, nil, nil
        frames(120)
        assert(steps == 0, 'no growth, nothing asked')
        import() frames(1) F.Raw.job = nil frames(200)
        assert(steps == 3, 'one cycle, got ' .. steps)
        """)


SCANNED = BASE + r"""
atHouse = true frames(5)
local function scanned() F.Scan.last = { at = E.clock(), scope = E.scope(), saleBooks = {} } end
local function later(seconds) now = now + seconds frames(100) end
"""


class AfterAScanTests(unittest.TestCase):
    """A player who stays at the auction house kept every record of the scan in memory till they left."""

    def test_the_records_are_put_away_a_minute_after_each_scan(self):
        run(SCANNED + r"""
        local before = {}
        for k, h in pairs(history) do before[k] = texts(h) end
        scanned() later(E.REST_SCAN - 1)
        assert(frozen() == 0 and not E.rest.due, 'the player is reading the new list')
        later(1)
        assert(frozen() == 30 and not E.rest.due, frozen())
        for k, h in pairs(history) do
            D.thaw(h)
            for _, f in ipairs(FIELDS) do assert(rawget(h, f) == before[k][f], k .. f) end
        end
        later(5 * 60)
        assert(frozen() == 0, 'one pass a scan')
        scanned() later(E.REST_SCAN)
        assert(frozen() == 30, 'the next scan has a pass of its own')
        """)

    def test_a_scan_from_before_this_visit_starts_no_pass(self):
        run(SCANNED + r"""
        scanned()
        F.Scan.last.at = F.Scan.last.at - 3600
        later(E.REST_SCAN)
        assert(frozen() == 0 and not E.rest.due, 'its records were put away when that visit ended')
        """)

    def test_a_short_walk_away_does_not_lose_the_pass(self):
        run(SCANNED + r"""
        scanned() later(10)
        atHouse = false frames(50) atHouse = true
        later(E.REST_SCAN)
        assert(frozen() == 30, frozen())
        """)

    def test_another_scan_or_a_trade_comes_first(self):
        run(SCANNED + r"""
        local busy, trading, seal = true, false, D.repackStep
        F.Scan.busy, F.Trade.busy = function() return busy end, function() return trading end
        scanned() later(E.REST_SCAN)
        assert(frozen() == 0 and not E.rest.due)
        busy, trading = false, true frames(20)
        assert(frozen() == 0 and E.rest.due, 'a purchase only holds it')
        trading = false
        D.repackStep = function(db, _, at, ms, resting) return seal(db, 7, at, ms, resting) end
        frames(1)
        assert(frozen() == 7, frozen())
        busy = true frames(20)
        assert(frozen() == 7 and not E.rest.due, 'the new scan reads the records')
        busy = false frames(50)
        assert(frozen() == 30, 'a scan that was stopped leaves them to be put away')
        """)

    def test_it_takes_no_more_of_a_frame_than_other_upkeep(self):
        run(SCANNED + r"""
        local seal, longest, share = D.repackStep, 0
        D.repackStep = function(db, budget, at, ms, resting)
            if resting then longest, share = math.max(longest, ms), E.workSlice(100, 100) end
            return seal(db, budget, at, ms, resting)
        end
        scanned() later(E.REST_SCAN)
        assert(longest > 0 and longest <= 2, longest)
        assert(share == E.backgroundMs, 'the share of an idle game is for the time away')
        """)

    def test_leaving_in_the_middle_of_it_does_not_stop_it(self):
        run(SCANNED + r"""
        local seal = D.repackStep
        D.repackStep = function(db, _, at, ms, resting) return seal(db, 7, at, ms, resting) end
        scanned() now = now + E.REST_SCAN frames(1)
        assert(frozen() == 7, frozen())
        atHouse = false frames(20)
        assert(frozen() == 30, frozen())
        """)


if __name__ == "__main__":
    unittest.main()
