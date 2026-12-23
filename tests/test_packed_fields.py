"""An item's loose fields and last scan wait in one string (h.wz) while the item is not used."""

import unittest

from test_addon import run
from test_packed_history import RECORD

FIELDS = RECORD + r'''
local function full()
    local h = record()
    h.hits, h.lp, h.lpAt, h.mo, h.pendingAt = 3, 21000.125, 1800000000, 1/3, 1799999999
    h.siteHours, h.siteSoldDays, h.siteSoldHours, h.sharedDays = 'a,b', '1,2', '3', '4,5'
    h.lotOwners = 'x:y'
    return h
end
local function copy(h)
    local out = {}
    for k in pairs(D.WARM_FIELDS) do
        local v = rawget(h, k)
        out[k] = type(v) == 'table' and D.decodeValue(D.encodeValue(v, true)) or v
    end
    return out
end
'''


class PackedFieldTests(unittest.TestCase):
    def test_every_field_reads_back_exactly_in_and_out_of_a_sweep(self):
        run(FIELDS + r'''
        local h = full()
        local want = copy(h)
        assert(D.packWarm(h))
        assert(type(rawget(h, 'wz')) == 'string' and type(rawget(h, 'sz')) == 'string')
        for k in pairs(D.WARM_FIELDS) do assert(rawget(h, k) == nil, k) end
        D.reading(function()
            for k, v in pairs(want) do assert(same(h[k], v), 'in a sweep: ' .. k) end
            assert(h.pending == nil)
        end)
        assert(rawget(h, 'wz'), 'a sweep leaves the record packed')
        assert(h.pending == nil and rawget(h, 'wz'), 'an absent field does not read the record back')
        for k, v in pairs(want) do assert(same(h[k], v), k) end
        assert(rawget(h, 'wz') == nil and rawget(h, 'sz') == nil and rawget(h, 'units') == 5, 'read back as fields')
        ''')

    def test_a_write_or_a_removal_reads_the_rest_back_first(self):
        run(FIELDS + r'''
        local h = full()
        D.packWarm(h)
        h.pending = 7
        assert(rawget(h, 'wz') == nil and h.pending == 7 and h.units == 5 and h.scan.market == 22152)
        D.packWarm(h)
        h.units = nil
        assert(rawget(h, 'wz') == nil and h.units == nil and h.pending == 7)
        D.packWarm(h)
        assert(h.units == nil, 'a removed field does not come back')
        h.scan = { at = 1, market = 2 }
        D.packWarm(h)
        assert(h.scan.market == 2 and h.scan.above == nil)
        D.reading(function()
            h.lots = 'new'
            assert(h.lots == 'new' and h.units == nil)
        end)
        assert(h.lots == 'new')
        ''')

    def test_the_saved_file_keeps_them_as_fields(self):
        run(FIELDS + r'''
        local packed, plain = full(), full()
        D.packHistory(packed, true)
        D.packWarm(packed)
        D.packHistory(plain)
        assert(rawget(packed, 'wz') and not rawget(plain, 'wz'), 'the logout packing leaves them alone')
        local db = { markets = { home = { history = { a = packed, b = plain } } } }
        local n = D.chunkHistories(db)
        assert(n == 2)
        for _, chunk in ipairs(db.markets.home.hz3) do assert(not chunk:find('s2:wz', 1, true) and not chunk:find('s2:sz', 1, true)) end
        assert(D.openChunks(db) == 2)
        D.openHistories(db)
        local back = db.markets.home.history
        D.openHistory(back.a)
        D.openHistory(back.b)
        for k in pairs(D.WARM_FIELDS) do
            assert(rawget(back.a, k) ~= nil or rawget(back.b, k) == nil, k)
            assert(same(rawget(back.a, k), rawget(back.b, k)), k)
        end
        assert(rawget(back.a, 'units') == 5 and rawget(back.a, 'scan').market == 22152)
        ''')

    def test_records_loaded_with_fields_are_packed_on_the_first_idle_pass(self):
        run(FIELDS + r'''
        local history = {}
        for i = 1, 20 do
            local h = full()
            D.packHistory(h)
            -- As the game loads a saved record: a plain table.
            setmetatable(h, nil)
            history['c:' .. i] = h
        end
        local db = { markets = { home = { history = history } } }
        D.openHistories(db)
        assert(not rawget(history['c:1'], 'wz'))
        D.repackStep(db, 100, now)
        assert(D.historyStats.compacted >= 20)
        for key, h in pairs(history) do
            assert(rawget(h, 'wz') and rawget(h, 'units') == nil, key)
            assert(h.units == 5 and h.scan.market == 22152, key)
        end
        ''')

    def test_a_packed_record_takes_less_memory(self):
        run(FIELDS + r'''
        local loose, packed = {}, {}
        for i = 1, 2000 do
            local a, b = full(), full()
            D.packHistory(a)
            D.packHistory(b)
            setmetatable(b, nil)
            loose[i], packed[i] = a, b
        end
        local db = { markets = { home = { history = packed } } }
        D.openHistories(db)
        D.repackStep(db, 5000, now)
        local function size(list)
            collectgarbage('collect')
            local before = collectgarbage('count')
            for i = 1, #list do list[i] = nil end
            collectgarbage('collect')
            return before - collectgarbage('count')
        end
        assert(rawget(packed[1], 'wz') and D.historyStats.compacted >= 2000)
        local a, b = size(loose), size(packed)
        assert(b < a * 0.8, string.format('%.0f KB loose, %.0f KB packed', a, b))
        ''')

    def test_letters_for_names_and_numbers_read_back_for_many_different_values(self):
        run(FIELDS + r"""
        local list = {}
        for i = 1, 300 do
            local h = full()
            h.lotsAt, h.units, h.hits, h.lp = 1800000000 + i * 7, i % 10, i, i * 1.5
            h.scan = { at = 1800000000 + i, market = i, above = { i % 10, 1800000000 + i }, low = 0 }
            list[i] = { h = h, want = copy(h) }
            assert(D.packWarm(h))
        end
        assert(#rawget(list[1].h, 'wz') < 400 and rawget(list[1].h, 'sz'), 'names are letters: ' .. #rawget(list[1].h, 'wz'))
        D.reading(function()
            for i, e in ipairs(list) do
                for k, v in pairs(e.want) do assert(same(e.h[k], v), i .. ' ' .. k) end
            end
        end)
        for i, e in ipairs(list) do
            for k, v in pairs(e.want) do assert(same(e.h[k], v), i .. ' ' .. k) end
        end
        local odd = full()
        odd.pending = { 1, 2 }
        assert(not D.packWarm(odd) and odd.pending[2] == 2, 'a table besides the scan stays loose')
        """)

    def test_a_record_without_a_scan_reads_back_without_one(self):
        run(FIELDS + r"""
        local h = full()
        h.scan = nil
        assert(D.packWarm(h) and rawget(h, 'sz') == nil)
        assert(h.scan == nil and rawget(h, 'wz'))
        assert(h.units == 5 and rawget(h, 'scan') == nil, 'opened without inventing a scan')
        local only = { scan = { at = 1, market = 2 } }
        assert(D.packWarm(only) and rawget(only, 'wz') == nil and rawget(only, 'sz'))
        assert(only.units == nil and only.scan.market == 2)
        D.packWarm(h)
        local db = { markets = { home = { history = { a = h, b = only } } } }
        D.chunkHistories(db)
        D.openChunks(db)
        local back = db.markets.home.history
        assert(rawget(back.a, 'scan') == nil and back.a.units == 5 and back.b.scan.market == 2)
        """)


if __name__ == "__main__":
    unittest.main()
