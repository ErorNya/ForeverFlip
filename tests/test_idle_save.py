"""A record packed while idle goes into the save as its text, with every change made before logout."""

import unittest

from test_addon import run
from test_packed_history import RECORD


FIXTURE = RECORD + """
local function fixture(count)
    local history = {}
    for i = 1, count do
        local h = record()
        h.units, h.sales.hours, h.days[1].o = i, 1/3, 1/11
        D.packHistory(h, true)
        history['c:' .. i] = h
    end
    return {markets={home={history=history}}}, history
end
local stats = D.historyStats
-- The first pass starts each record's wait, the second one packs it.
local function idle(db)
    for _ = 1, 2 do
        for _ = 1, 4 do D.repackStep(db, 100, now) end
        now = now + D.REPACK_AFTER + 1
    end
end
local function warm(db)
    local n = 0
    for _, h in pairs(db.markets.home.history) do if rawget(h, 'wz') then n = n + 1 end end
    return n
end
local function roundTrip(db)
    local n = D.chunkHistories(db)
    local _, lost = D.fitSave(db)
    assert(lost == 0)
    assert(D.openChunks(db) == n)
    D.openHistories(db)
    for _, m in pairs(db.markets) do
        for _, h in pairs(m.history) do D.openHistory(h) end
    end
    return db.markets.home.history
end
"""


class IdleSaveTests(unittest.TestCase):
    def test_idle_records_and_changed_records_survive_small_chunks(self):
        run(FIXTURE + """
        D.CHUNK_ITEMS, D.CHUNK_BYTES = 7, 4800
        local db, history = fixture(60)
        local control = fixture(60)
        idle(db)
        assert(warm(db) == 60, warm(db))
        assert(not db.markets.home.hz2, 'live records stay in play')
        history = db.markets.home.history
        assert(D.reading(function() return history['c:4'].sales.hours end) == 1/3)
        local function change(rows)
            rows['c:1'].scan.above[2] = 90
            rows['c:2'].scan.market = 25
            rows['c:3'].units = nil
            rows['c:4'].days[1].o = 1/7
            rows['c:5'].sales.hours = 1/9
            rows['c:6'].later = false
            rows['c:7'] = {days={{d=20000, m=567}}}
            rows['c:8'] = nil
            rows['c:61'] = {future = { left={right=321} }}
            D.setCold(rows['c:9'], 'shared', {m=789})
        end
        change(history)
        change(control.markets.home.history)
        assert(warm(db) >= 50, 'the records nobody touched are still packed')
        local opened = stats.warmOpened
        local count = D.chunkHistories(db)
        assert(stats.warmOpened == opened, 'and go into the save as they are')
        assert(D.openChunks(db) == count)
        D.openHistories(db)
        local back = roundTrip(db)
        assert(same(back, roundTrip(control)))
        assert(back['c:1'].scan.above[2]==90 and back['c:4'].days[1].o==D.round4(1/7))
        assert(back['c:5'].sales.hours==D.round4(1/9) and back['c:6'].later==false)
        assert(not back['c:8'] and back['c:9'].shared.m==789)
        """)

    def test_a_fraction_kept_exact_in_memory_is_rounded_in_the_file(self):
        run(FIXTURE + """
        local db, history = fixture(8)
        history['c:1'].units, history['c:2'].units, history['c:3'].units = 1/7, 0.25, 12.5
        history['c:4'].hr = '20000:1.23456789,5'
        idle(db)
        assert(warm(db) == 8)
        assert(D.reading(function() return db.markets.home.history['c:1'].units end) == 1/7)
        local back = roundTrip(db)
        assert(back['c:1'].units == D.round4(1/7) and back['c:2'].units == 0.25 and back['c:3'].units == 12.5)
        assert(back['c:4'].hr == '20000:1.23456789,5')
        """)

    def test_a_house_with_few_packed_records_saves_the_same(self):
        run(FIXTURE + """
        local db, history = fixture(40)
        local control = fixture(40)
        for i = 1, 3 do assert(D.packWarm(history['c:' .. i])) end
        assert(same(roundTrip(db), roundTrip(control)))
        """)

    def test_a_field_added_beside_packed_ones_is_saved_with_them(self):
        run(FIXTURE + """
        local db, history = fixture(12)
        idle(db)
        history = db.markets.home.history
        -- Written past the reader, as no code here does: the loose value wins, as on the first use.
        rawset(history['c:2'], 'units', 555)
        history['c:3'].siteHours = '499000:1,2'
        local back = roundTrip(db)
        assert(back['c:2'].units == 555 and back['c:2'].scan and back['c:2'].hr == back['c:1'].hr)
        assert(back['c:3'].siteHours == '499000:1,2' and back['c:3'].units == 3)
        """)

    def test_chunks_of_many_long_records_join_whole(self):
        run(FIXTURE + """
        local db, history = {markets={home={history={}}}}, nil
        history = db.markets.home.history
        for i = 1, 700 do history['c:' .. i] = {hr=('x'):rep(i % 97 * 20) .. i, units=i} end
        D.CHUNK_ITEMS, D.CHUNK_BYTES = 333, 200000
        local back = roundTrip(db)
        for i = 1, 700 do
            local h = back['c:' .. i]
            assert(h.hr == ('x'):rep(i % 97 * 20) .. i and h.units == i, i)
        end
        """)

    def test_census_counts_bytes_without_opening_history_and_keeps_unread_blocks(self):
        run(FIXTURE + """
        local db, rows=fixture(2)
        local m=db.markets.home
        m.hz, m.hz2={'bad'}, {'future'}
        local count=9
        for _, h in pairs(rows) do count=count+#h.z+#h.dz end
        local c=D.census(db)[1]
        assert(c.chunks==2 and c.packedBytes==count and c.open==0 and c.cold==0)
        idle(db)
        local back=roundTrip(db)
        assert(back['c:2'].units==2)
        assert(m.hz[1]=='bad' and m.hz2[1]=='future')
        """)


if __name__ == "__main__":
    unittest.main()
