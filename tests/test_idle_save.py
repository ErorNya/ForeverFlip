"""Reusing packed history must preserve every change made between idle work and logout."""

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
    def test_idle_records_and_fallback_records_survive_small_chunks(self):
        run(FIXTURE + """
        D.CHUNK_ITEMS, D.CHUNK_BYTES = 7, 4800
        local db, history = fixture(60)
        local control = fixture(60)
        D.repackStep(db, 100, now)
        assert(stats.prepared == 60 and stats.preparedBytes > 0)
        assert(not db.markets.home.hz2 and next(history), 'live records stay in play')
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
        local back = roundTrip(db)
        assert(stats.reused==51 and stats.prepared==0 and stats.preparedBytes==0, stats.reused)
        assert(same(back, roundTrip(control)))
        assert(back['c:1'].scan.above[2]==90 and back['c:4'].days[1].o==D.round4(1/7))
        assert(back['c:5'].sales.hours==D.round4(1/9) and back['c:6'].later==false)
        assert(not back['c:8'] and back['c:9'].shared.m==789)
        """)

    def test_idle_work_stops_at_time_count_and_byte_limits_and_can_expire(self):
        run(FIXTURE + """
        local db = fixture(70)
        local ms, clock = 0, F.Log.ms
        F.Log.ms = function() ms=ms+1 return ms end
        D.repackStep(db, 20, now, 2)
        F.Log.ms = clock
        assert(stats.prepared==2, stats.prepared)
        D.repackStep(db, 5, now)
        assert(stats.prepared==7)
        D.PREPARE_ITEMS=8
        D.repackStep(db, 40, now)
        assert(stats.prepared==8)
        now = now+D.PREPARE_AGE
        D.PREPARE_BYTES=50
        D.repackStep(db, 10, now)
        assert(stats.prepared==0 and stats.preparedBytes==0)
        D.PREPARE_BYTES=9000
        now=now+D.PREPARE_AGE
        D.repackStep(db, 3, now)
        assert(stats.prepared==3 and stats.preparedBytes<=9000)
        now=now+D.PREPARE_AGE
        assert(D.chunkHistories(db)==70 and stats.reused==0, 'logout after the deadline')
        """)

    def test_abandoned_market_and_old_scan_are_collectible(self):
        run(FIXTURE + """
        local weak=setmetatable({}, {__mode='v'})
        local db, history=fixture(100)
        weak[1], weak[2], weak[3]=history,history['c:1'],history['c:1'].scan
        D.repackStep(db, 110, now)
        assert(stats.prepared==100)
        history, db.markets.home.history=nil, {}
        collectgarbage('collect')
        collectgarbage('collect')
        assert(not next(weak), 'the prepared text must not retain any of the market tables')
        db.markets.home.history['c:1']={units=77}
        assert(roundTrip(db)['c:1'].units==77 and stats.reused==0)
        """)

    def test_new_scan_or_corrected_site_revision_prepares_only_the_new_values(self):
        run(FIXTURE + """
        local db, history=fixture(20)
        local m=db.markets.home
        m.siteAt, m.siteRevision=100, 'old'
        D.repackStep(db,30,now)
        assert(stats.prepared==20)
        m.last={at=now}
        for _, h in pairs(history) do h.scan.market=222 end
        D.repackStep(db,8,now)
        assert(stats.prepared==8)
        m.siteRevision='corrected'
        for _, h in pairs(history) do h.units=1000 end
        D.repackStep(db,4,now)
        assert(stats.prepared==4)
        local back = roundTrip(db)
        assert(stats.reused==4)
        for _, h in pairs(back) do assert(h.scan.market==222 and h.units==1000) end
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
        D.repackStep(db,10,now)
        local back=roundTrip(db)
        assert(stats.reused==2 and back['c:2'].units==2)
        assert(m.hz[1]=='bad' and m.hz2[1]=='future')
        """)

    def test_long_ordinary_reads_and_nested_reads_keep_their_own_days(self):
        run(FIXTURE + """
        local rows = {}
        for i=1,300 do
            rows[i] = {days={{d=20000,m=i}}}
            D.packHistory(rows[i])
        end
        local function sweep()
            for i=1,300 do assert(rows[i].days[1].m==i) end
        end
        local first=D.reading(function()
            local keep=rows[1].days
            sweep()
            assert(keep[1].m==1)
            return keep
        end)
        local nested
        D.borrowDays(function()
            local _=rows[2].days
            nested=D.reading(function() return rows[2].days[1] end)
            sweep()
            assert(nested.m==2)
        end)
        local ok=pcall(D.borrowDays, function() error('abort') end)
        assert(not ok)
        for i=1,3 do D.borrowDays(sweep) end
        assert(first[1].m==1 and nested.m==2)
        """)
