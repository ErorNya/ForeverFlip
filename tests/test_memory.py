"""Saved data kept small in memory: packed daily records read the same as full ones."""
import unittest

from test_addon import SETUP, run


class PackedDayTests(unittest.TestCase):
    def test_logout_packs_shared_records_and_keeps_the_others(self):
        run("""
        local F, U = ForeverFlip, ForeverFlip.Util
        local m = F.Data.market(F.db, F.Engine.scope())
        local shared = {d=20000, m=500, min=450, n=3, cm=500, cmin=450}
        local mixed = {d=20001, m=600, min=400, n=3, cm=700, cmin=400, lm=600, lmin=400}
        local own = {d=20002, m=800, min=750, n=4, lm=800, lmin=750}
        m.history["c:2589"] = {days={shared, mixed, own}}
        F.Data.fitSave(F.db, nil)
        -- Packed at logout (Data.packHistory): the days come back as new tables.
        shared, mixed, own = unpack(m.history["c:2589"].days)
        assert(shared[1] == 1 and shared.cm == nil and shared.cmin == nil)
        assert(U.dayShared(shared) and U.dayCm(shared) == 500 and U.dayField(shared, 'cmin') == 450)
        assert(mixed[1] == 2 and mixed.cm == 700 and mixed.cmin == 400 and U.dayLm(mixed) == 600)
        assert(own[1] == 2 and own.lm == nil and not U.dayShared(own) and U.dayLm(own) == 800 and U.dayLmin(own) == 750)
        assert(U.dayLm(shared) == nil and U.dayCm(own) == nil)
        local both = {d=20003, m=5, min=4, n=1, cm=5, cmin=4, lm=5, lmin=4}
        U.dayPack(both)
        assert(both[1] == 3 and U.dayCm(both) == 5 and U.dayLmin(both) == 4)
        U.dayOpen(both)
        assert(both[1] == nil and both.cm == 5 and both.cmin == 4 and both.lm == 5 and both.lmin == 4)
        assert(F.Data.daySales(shared) == nil)
        local p = F.Market.dayPrices(m.history["c:2589"].days, 20003 * 86400, 30, "cm")
        assert(#p == 2 and p[1].v == 500 and p[2].v == 700)
        p = F.Market.dayPrices(m.history["c:2589"].days, 20003 * 86400, 30, "lm")
        assert(#p == 2 and p[1].v == 600 and p[2].v == 800)
        """)

    def test_a_scan_opens_a_packed_record_before_changing_its_prices(self):
        run("""
        local U = ForeverFlip.Util
        local d = {1, d=20000, m=500, min=450, n=3}
        U.dayOpen(d)
        assert(d[1] == nil and d.cm == 500 and d.cmin == 450)
        d.m, d.min = 300, 200
        assert(U.dayCm(d) == 500 and U.dayField(d, 'cmin') == 450)
        """)

    def test_a_shared_scan_merges_into_a_packed_record(self):
        run("""
        local F, U = ForeverFlip, ForeverFlip.Util
        local h = {days={{1, d=20000, m=500, min=450, n=3}}}
        F.Share.mergeDay(h, 20000, {m=520, min=300, n=5}, true)
        local d = h.days[1]
        assert(d.cm == 500 and d.cmin == 450 and d.min == 300 and d.lm == 520 and d.lmin == 300)
        """)


    def test_own_scan_reopens_a_packed_own_record(self):
        run("""
        local U = ForeverFlip.Util
        local d = {2, d=20000, m=500, min=450, n=3}
        U.dayOpen(d)
        assert(d[1] == nil and d.lm == 500 and d.lmin == 450 and d.cm == nil)
        """)


class JoinTests(unittest.TestCase):
    def test_concat_matches_table_concat(self):
        run("""
        local U = ForeverFlip.Util
        local NL = string.char(10)
        assert(U.concat({}, ",") == "" and U.concat({"a"}, ",") == "a" and U.concat({7}) == "7")
        for _, n in ipairs({2, 31, 32, 33, 63, 64, 65, 1023, 1024, 1025, 4096, 40000}) do
            local list = {}
            for i = 1, n do
                list[i] = i % 7 == 0 and "" or tostring(i * 37)
            end
            assert(U.concat(list, NL) == table.concat(list, NL), n)
            assert(U.concat(list) == table.concat(list), n)
            assert(#list == n)
        end
        """)

    def test_joining_a_scan_leaves_little_garbage(self):
        run("""
        local U = ForeverFlip.Util
        local NL = string.char(10)
        local list = {}
        for i = 1, 4096 do
            list[i] = "12345," .. i .. ",250000,0,0,3,0,c,"
        end
        local function garbage(join)
            collectgarbage("collect")
            collectgarbage("stop")
            local before = collectgarbage("count")
            local text = join(list, NL)
            local made = collectgarbage("count") - before
            collectgarbage("restart")
            return made, #text
        end
        garbage(U.concat) -- the first call grows the list it keeps
        local mine, size = garbage(U.concat)
        -- table.concat is not the yardstick: its buffer is the C library's BUFSIZ, 512 bytes on Windows
        -- (620 KB of garbage here) and 8 KB on Linux (436 KB), while U.concat makes 434 KB on both.
        assert(mine < 4 * size / 1024, mine .. " KB for " .. size / 1024 .. " KB of text")
        """)


if __name__ == "__main__":
    unittest.main()

class CollectorAssistTests(unittest.TestCase):
    def test_garbage_past_the_growth_is_collected_in_slices_and_then_rests(self):
        run("""
        local E = ForeverFlip.Engine
        local ticks = 0
        debugprofilestop = function() ticks = ticks + 0.25; return ticks end
        collectgarbage('collect')
        E.GC_GROWTH = 2048
        assert(not E.collectStep(100), 'nothing grew yet')
        local junk = {}
        for i = 1, 60000 do junk[i] = { i, tostring(i) } end
        junk = nil
        local before = collectgarbage('count')
        E.gc.asked = true
        assert(not E.collectStep(100.5), 'checked at most once a second')
        E.gc.asked = nil
        assert(not E.collectStep(102) and not E.gc.on, 'what another addon leaves behind is not ours to collect')
        E.gc.asked = true
        local done, frames = false, 0
        local t = 104
        while not done and frames < 10000 do
            frames = frames + 1
            done = E.collectStep(t, 1)
            t = t + 0.02
        end
        assert(done and frames > 1, 'a cycle ends over several frames: ' .. frames)
        assert(collectgarbage('count') < before - 1024, 'the garbage went')
        assert(not E.gc.on and not E.collectStep(t + 2), 'rests until it grows again')
        """)

    def test_a_scan_asks_for_its_memory_back_when_it_packs_and_when_it_drops_its_rows(self):
        run(SETUP + """
        local F = ForeverFlip
        local E, S = F.Engine, F.Scan
        E.collectStep = function() end
        fullScan()
        E.gc.asked = nil
        S.loose = { history = {}, keys = {}, at = 1, items = 0, groups = {}, group = 1, rows = 0 }
        S.step()
        assert(not S.loose and E.gc.asked == 'rest', 'the rows are packed')
        E.gc.asked = nil
        run(1)
        assert(S.last.groups and not E.gc.asked, 'asked once')
        now = S.last.at + 301
        S.step()
        assert(not S.last.groups and E.gc.asked == 'rest', 'the rows are gone')
        E.gc.asked = nil
        S.step()
        assert(not E.gc.asked, 'asked once')
        """)

    def test_idle_work_waits_for_the_end_of_a_fight(self):
        run("""
        local E, D = ForeverFlip.Engine, ForeverFlip.Data
        local packs, helped = 0, 0
        D.repackStep = function() packs = packs + 1 return 0 end
        E.collectStep = function() helped = helped + 1 end
        local fighting = true
        InCombatLockdown = function() return fighting end
        for _ = 1, 100 do now = now + 0.1 E.update(0.1) end
        assert(packs == 0 and helped == 0, packs .. ' ' .. helped)
        fighting = false
        for _ = 1, 100 do now = now + 0.1 E.update(0.1) end
        assert(packs >= 8 and packs <= 12 and helped >= 8, packs .. ' ' .. helped)
        """)

    def test_the_trade_step_rests_between_purchases_and_runs_every_frame_during_one(self):
        run("""
        local E, T = ForeverFlip.Engine, ForeverFlip.Trade
        local steps, step = 0, T.step
        T.step = function() steps = steps + 1 step() end
        for _ = 1, 160 do now = now + 1 / 160 E.update(1 / 160) end
        assert(steps >= 9 and steps <= 12, steps)
        steps = 0
        T.op = { state = 'awaiting', at = now, key = 'c:1', id = 1, qty = 1, cost = 1 }
        for _ = 1, 160 do now = now + 1 / 160 E.update(1 / 160) end
        assert(steps == 160, steps)
        """)

    def test_the_collector_gets_its_turn_while_a_scan_fills_the_frame(self):
        run("""
        local F = ForeverFlip
        local E, S = F.Engine, F.Scan
        local ticks, turns = 0, 0
        debugprofilestop = function() return ticks end
        E.collectStep = function() turns = turns + 1 end
        -- A scan's step, and the lists worked out after it, take all the time the frame gives them.
        local function fill() ticks = ticks + 100 end
        S.stepDue, S.step = function() return true end, fill
        for _, state in ipairs({ 'busy', 'packing', 'rebuilding' }) do
            local real = S[state]
            S[state] = function() return true end
            turns = 0
            for _ = 1, 30 do now = now + 0.1 E.update(0.1) end
            if state == 'rebuilding' then
                assert(turns == 0, 'a rebuild keeps the collector out: ' .. turns)
            else
                assert(turns >= 2, state .. ' left the collector no turn: ' .. turns)
            end
            S[state] = real
        end
        turns = 0
        for _ = 1, 30 do now = now + 0.1 E.update(0.1) end
        assert(turns >= 2, 'the work after a scan left the collector no turn: ' .. turns)
        """)

    def test_a_scan_leaves_most_of_the_frame_to_the_game(self):
        run("""
        local F = ForeverFlip
        local E, S = F.Engine, F.Scan
        local ticks, given = 0, nil
        debugprofilestop = function() return ticks end
        E.collectStep, E.interacting = function() end, function() return false end
        F.AH.isOpen, S.reading = function() return true end, function() return true end
        S.stepDue, S.step = function() return true end, function() given = E.workSlice(100) end
        for _ = 1, 60 do now = now + 0.01 E.update(0.01) end
        assert(given >= 5 and given <= 6.5, 'of a frame of 10 ms the scan got ' .. tostring(given))
        """)


class PooledDayTests(unittest.TestCase):
    def test_in_place_days_read_the_same_reuse_tables_and_spare_recent_ones(self):
        run("""
        local D = ForeverFlip.Data
        local records, want = {}, {}
        for r = 1, 120 do
            local days = {}
            for i = 1, 20 do days[i] = { d = 20000 + i, m = r * 100 + i, n = i } end
            local h = { days = days }
            D.packHistory(h, true)
            assert(h.dz and not rawget(h, 'days'))
            records[r], want[r] = h, r * 2000 + 210
        end
        local function sum(days)
            local t = 0
            for _, d in ipairs(days) do t = t + d.m end
            return t
        end
        local seen, reused = {}, false
        for pass = 1, 3 do
            D.borrowDays(function()
                local held = records[1].days
                for r = 1, 120 do
                    local days = records[r].days
                    assert(sum(days) == want[r], 'record ' .. r .. ' reads its own rows')
                    if r <= 20 then
                        assert(sum(held) == want[1], 'a list read 20 records ago is untouched')
                    end
                    for _, d in ipairs(days) do
                        if seen[d] then reused = true end
                        seen[d] = true
                    end
                end
            end)
        end
        assert(reused, 'later reads take the tables of earlier ones')
        for r = 1, 120 do assert(records[r].dz and not rawget(records[r], 'days')) end
        """)
