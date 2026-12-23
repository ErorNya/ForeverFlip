"""Records compressed in memory while unused must read and save exactly as before."""

import unittest

from test_addon import run
from test_packed_history import RECORD


# The game's Deflate is not in the test client: a reversible stand-in exercises every path. The
# ratio check is relaxed because the stand-in does not shrink anything.
FIXTURE = RECORD + r"""
C_EncodingUtil = {
    CompressString = function(s) return 'Z' .. s:reverse() end,
    DecompressString = function(d)
        if type(d) == 'string' and d:sub(1, 1) == 'Z' then return d:sub(2):reverse() end
    end,
}
D.FREEZE_RATIO, D.FREEZE_MIN = 2, 1
local stats = D.historyStats
local FIELDS = {'dz', 'z', 'wz', 'sz'}
local function packed(i)
    local h = record()
    h.units, h.sales.hours, h.days[1].o = i, 1/3, 1/11
    D.packHistory(h, true)
    D.packWarm(h)
    return h
end
local function fixture(count)
    local history = {}
    for i = 1, count do history['c:' .. i] = packed(i) end
    return {markets={home={history=history}}}, history
end
local function texts(h)
    local t = {}
    for _, f in ipairs(FIELDS) do t[f] = rawget(h, f) end
    return t
end
-- Two passes: the first notes the record as packed, the second after the wait compresses it.
local function freezeAll(db, at)
    at = at or 1000
    D.repackStep(db, 1000, at)
    D.repackStep(db, 1000, at + D.FREEZE_AFTER)
end
"""


class FrozenHistoryTests(unittest.TestCase):
    def test_unused_record_compresses_after_the_wait_and_comes_back_byte_for_byte(self):
        run(FIXTURE + r"""
        local db, history = fixture(3)
        local before = {}
        for k, h in pairs(history) do before[k] = texts(h) end
        D.repackStep(db, 1000, 1000)
        D.repackStep(db, 1000, 1000 + D.FREEZE_AFTER - 1)
        assert(not D.frozen(history['c:1']), 'not before the wait')
        D.repackStep(db, 1000, 1000 + D.FREEZE_AFTER)
        for k, h in pairs(history) do
            assert(D.frozen(h), k)
            for _, f in ipairs(FIELDS) do assert(rawget(h, f) == nil, f) end
        end
        local c = D.census(db)[1]
        assert(c.frozen == 3 and c.frozenBytes > 0 and c.dayBytes == 0)
        local h = history['c:2']
        assert(h.sales.hours == 1/3, 'a read brings the record back')
        assert(not D.frozen(h))
        assert(same(texts(history['c:1']), {}) or D.frozen(history['c:1']))
        assert(D.thaw(history['c:1']) and same(texts(history['c:1']), before['c:1']))
        assert(D.thaw(history['c:3']) and same(texts(history['c:3']), before['c:3']))
        """)

    def test_every_field_reads_the_same_outside_and_inside_reading(self):
        run(FIXTURE + r"""
        local db, history = fixture(1)
        local plainDb, plain = fixture(1)
        freezeAll(db)
        local h, p = history['c:1'], plain['c:1']
        assert(D.frozen(h))
        local function look(r)
            return {r.days[3].cm, r.days[1].o, r.sales.hours, r.flow.watched, r.hp.f[2], r.t.w[2],
                r.shared.m, r.community.h, r.lots, r.lotsAt, r.hr, r.units, r.scan.market, r.scan.above[1]}
        end
        local inside = D.reading(look, h)
        assert(D.frozen(h), 'a sweep leaves the record compressed')
        assert(same(inside, D.reading(look, p)))
        assert(same(look(h), look(p)))
        assert(not D.frozen(h))
        """)

    def test_writes_thaw_first_and_keep_the_other_fields(self):
        run(FIXTURE + r"""
        local db, history = fixture(2)
        freezeAll(db)
        local a, b = history['c:1'], history['c:2']
        assert(D.frozen(a) and D.frozen(b))
        a.lots = '1:1:1'
        assert(not D.frozen(a) and a.lots == '1:1:1' and a.hr == '499364:,,22376' and a.units == 1)
        assert(D.setCold(b, 'shared', {m=789}))
        assert(not D.frozen(b) and b.shared.m == 789 and b.sales.hours == 1/3)
        """)

    def test_logout_writes_the_same_records_with_or_without_compression(self):
        run(FIXTURE + r"""
        local db = fixture(40)
        local control = fixture(40)
        freezeAll(db)
        D.FREEZE = false
        freezeAll(control)
        D.FREEZE = true
        local frozen = 0
        for _, h in pairs(db.markets.home.history) do if D.frozen(h) then frozen = frozen + 1 end end
        assert(frozen == 40, frozen)
        assert(D.thawAll(db) == 40)
        assert(D.chunkHistories(db) == 40 and D.chunkHistories(control) == 40)
        for _, chunk in ipairs(db.markets.home.hz3) do assert(not chunk:find('cz', 1, true)) end
        local function back(d)
            assert(D.openChunks(d) == 40)
            D.openHistories(d)
            for _, h in pairs(d.markets.home.history) do D.openHistory(h) end
            return d.markets.home.history
        end
        assert(same(back(db), back(control)))
        """)

    def test_a_save_step_alone_still_thaws(self):
        run(FIXTURE + r"""
        local db = fixture(5)
        local control = fixture(5)
        freezeAll(db)
        D.FREEZE = false
        freezeAll(control)
        D.FREEZE = true
        assert(D.chunkHistories(db) == 5 and D.chunkHistories(control) == 5)
        assert(D.openChunks(db) == 5 and D.openChunks(control) == 5)
        D.openHistories(db) D.openHistories(control)
        for _, d in ipairs({db, control}) do
            for _, h in pairs(d.markets.home.history) do D.openHistory(h) end
        end
        assert(same(db.markets.home.history, control.markets.home.history))
        """)

    def test_held_small_or_uncompressible_records_stay_as_they_are(self):
        run(FIXTURE + r"""
        local db, history = fixture(3)
        local token = D.acquire(history['c:1'], 'test')
        D.FREEZE_MIN = 1e9
        freezeAll(db)
        for _, h in pairs(history) do assert(not D.frozen(h)) end
        D.FREEZE_MIN, D.FREEZE_RATIO = 1, 0.5
        freezeAll(db, 5000)
        for _, h in pairs(history) do assert(not D.frozen(h)) end
        D.FREEZE_RATIO = 2
        freezeAll(db, 9000)
        assert(not D.frozen(history['c:1']) and D.frozen(history['c:2']))
        D.release(token, 'test')
        """)

    def test_client_without_compression_keeps_the_strings(self):
        run(FIXTURE + r"""
        C_EncodingUtil = nil
        assert(not F.Compat.canCompress() and F.Compat.deflate('x') == nil)
        local db, history = fixture(2)
        freezeAll(db)
        for _, h in pairs(history) do assert(not D.frozen(h) and rawget(h, 'dz')) end
        """)

    def test_unreadable_compressed_text_is_kept_and_not_overwritten(self):
        run(FIXTURE + r"""
        local db, history = fixture(1)
        freezeAll(db)
        local h = history['c:1']
        local cz = rawget(h, 'cz')
        rawset(h, 'cz', 'broken')
        assert(D.thaw(h) == false and stats.thawFailed == 1)
        assert(D.setCold(h, 'shared', {m=1}) == false)
        assert(rawget(h, 'cz') == 'broken')
        rawset(h, 'cz', cz)
        assert(D.thaw(h) and h.shared.m == 22376)
        """)


if __name__ == "__main__":
    unittest.main()
