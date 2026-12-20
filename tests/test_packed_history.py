"""Item records packed into strings (Data.packHistory) read the same as the tables they were, and
files of an older Forever Flip, which knows no packing, keep every record in both directions."""
import unittest

from test_addon import run

RECORD = r'''
local F, D = ForeverFlip, ForeverFlip.Data
local function same(a, b)
    if type(a) ~= type(b) then return false end
    if type(a) ~= 'table' then return a == b end
    for k, v in pairs(a) do if not same(v, b[k]) then return false end end
    for k in pairs(b) do if a[k] == nil then return false end end
    return true
end
-- Files below are opened at the current schema, so the migrations (which drop older sales
-- models) do not run.
local function record()
    return {
        days = {
            {d=20000, m=500, min=450, n=3, s=2, o=4, lm=500, lmin=450},
            {d=20001, m=600, min=400, n=3, cm=700, cmin=400, lm=600, lmin=400},
            {d=20002, m=800, min=750, n=4, cm=800, cmin=750, cs=1},
        },
        scan = {at=1800000000, market=22152, above={2, 2, 2, 0}, low=22152, was=22376, wasAt=1799990000},
        sales = {hours=4.25, pairs=3, b={}, rates={0, 0.5, 0}, legacy=true, soldAt={[22000]=1799000000}},
        flow = {hours=4.5, sold={1, 0, 0, 0}, pairs=3, at=1800000000, market=22376, watched=4.625},
        hp = {at=1800000000, n=12, f={0.963, 1.073}},
        t = {b=60, w={1, 0.75}, wn={6, 1}},
        shared = {at=1800000000, n=1, min=22376, from='community', m=22376},
        community = {at=1800000000, h=23, s=2},
        lots = '22376:1:3,22152:1:2', lotsAt = 1800000000, hr = '499364:,,22376', units = 5,
    }
end
'''


class PackedHistoryTests(unittest.TestCase):
    def test_a_packed_record_reads_back_as_the_record_it_was(self):
        run(RECORD + r'''
        local h, want = record(), record()
        for _, d in ipairs(want.days) do ForeverFlip.Util.dayPack(d) end
        assert(D.packHistory(h))
        assert(type(rawget(h, 'dz')) == 'string' and type(rawget(h, 'z')) == 'string')
        for k in pairs(D.COLD_FIELDS) do assert(rawget(h, k) == nil, k) end
        assert(rawget(h, 'days') == nil and h.lots == want.lots and h.units == 5)
        assert(same(h.days, want.days))
        assert(rawget(h, 'z') ~= nil, 'the days alone open only the days')
        assert(h.sales.soldAt[22000] == 1799000000 and same(h.sales, want.sales))
        for k in pairs(D.COLD_FIELDS) do assert(same(rawget(h, k), want[k]), k) end
        assert(rawget(h, 'z') == nil)
        ''')

    def test_fractions_keep_four_digits_as_the_logout_always_did(self):
        run(RECORD + r'''
        local h = {scan={at=1}, sales={hours=1.23456789, rate=2/3}}
        assert(D.packHistory(h))
        assert(h.sales.hours == 1.235 and h.sales.rate == 0.6667 and h.scan.at == 1)
        ''')

    def test_a_field_the_format_does_not_know_keeps_its_table(self):
        run(RECORD + r'''
        local h = {days={{d=1, m=2, x=3}}, scan={at=1, f=function() end}}
        assert(not D.packHistory(h))
        assert(rawget(h, 'days')[1].x == 3 and type(rawget(h, 'scan').f) == 'function')
        assert(D.decodeDays('2:1,2') == nil and D.decodeValue('{s1:a') == nil and D.decodeValue('n1;x') == nil)
        ''')

    def test_a_saved_record_reads_back_at_load_and_saves_packed_again(self):
        run(RECORD + r'''
        local m = D.market(F.db, F.Engine.scope())
        m.history['c:1'] = record()
        local n = D.fitSave(F.db, nil)
        local h = m.history['c:1']
        assert(n > 0 and rawget(h, 'dz') and rawget(h, 'z') and rawget(h, 'days') == nil)
        -- The game hands the saved tables back without their metatables.
        local saved = {dz = rawget(h, 'dz'), z = rawget(h, 'z'), scan = h.scan, lots = h.lots}
        local db = D.open({schemaVersion = D.SCHEMA_VERSION, salesModel = D.SALES_MODEL, markets = {home = {history = {['c:1'] = saved}}}})
        local back = db.markets.home.history['c:1']
        assert(#back.days == 3 and back.days[3].cs == 1 and back.scan.market == 22152 and back.lots == h.lots)
        ''')

    def test_a_record_an_older_version_added_to_is_joined_with_its_strings(self):
        run(RECORD + r'''
        local h = record()
        assert(D.packHistory(h))
        -- An older Forever Flip saw no days nor scan: it wrote today's and a new scan beside the strings.
        local saved = {dz = rawget(h, 'dz'), z = rawget(h, 'z'), days = {{d=20003, m=900, min=850, n=2}},
            scan = {at=1800090000, market=900}}
        local db = D.open({schemaVersion = D.SCHEMA_VERSION, salesModel = D.SALES_MODEL, markets = {home = {history = {['c:1'] = saved}}}})
        local back = db.markets.home.history['c:1']
        assert(#back.days == 4 and back.days[1].d == 20000 and back.days[4].d == 20003)
        assert(back.scan.market == 900, 'the newer scan wins')
        assert(back.sales.pairs == 3 and back.flow.watched == 4.625 and rawget(back, 'z') == nil)
        ''')

    def test_the_frame_loop_packs_a_record_again_once_unused(self):
        run(RECORD + r'''
        local m = D.market(F.db, F.Engine.scope())
        m.history['c:1'] = record()
        local h = m.history['c:1']
        D.repackStep(F.db, 100, 1000)
        assert(rawget(h, 'days'), 'first seen: only timed')
        D.repackStep(F.db, 100, 1000 + D.REPACK_AFTER - 1)
        D.repackStep(F.db, 100, 1000 + D.REPACK_AFTER - 1)
        assert(rawget(h, 'days'), 'not yet')
        D.repackStep(F.db, 100, 1000 + D.REPACK_AFTER)
        D.repackStep(F.db, 100, 1000 + D.REPACK_AFTER)
        assert(rawget(h, 'dz') and rawget(h, 'days') == nil and h.days[1].d == 20000)
        ''')


    def test_an_older_version_still_sees_a_packed_item_as_seen(self):
        run(RECORD + r'''
        local h = record()
        assert(D.packHistory(h))
        -- What an older Forever Flip loads: the strings and plain tables, no metatable.
        local old = {}
        for k, v in next, h do old[k] = v end
        assert(old.scan and old.scan.at == 1800000000 and old.days == nil)
        assert(not F.Scan.stale(old, 1800000000 + 86400), 'kept, not forgotten as unseen')
        ''')


    def test_the_item_version_cache_is_saved_packed_and_read_back_on_use(self):
        run(RECORD + r'''
        local list = {{l=28, s=14320, n='pathfinder belt of arcane protection'}, {l=28, s=0}}
        F.db.itemKeys[15347] = {at=1800000000, list=list}
        F.db.itemKeys[1] = {at=1, list={{l=1, s=0}}}
        assert(D.packItemKeys(F.db) == 2 and rawget(F.db.itemKeys, 15347) == nil)
        local saved = {itemKeys = F.db.itemKeys, itemKeysZ = F.db.itemKeysZ}
        -- The game hands back plain tables; an older version added an entry of its own meanwhile.
        local keys = {[2] = {at=5, list={}}}
        local db = D.open({schemaVersion = D.SCHEMA_VERSION, salesModel = D.SALES_MODEL,
            itemKeys = keys, itemKeysZ = saved.itemKeysZ})
        assert(db.itemKeys[2].at == 5 and same(db.itemKeys[15347].list, list))
        assert(rawget(db.itemKeys, 15347) and db.itemKeysZ[15347] == nil)
        local seen = {}
        D.eachItemKey(db, function(id, at) seen[id] = at end)
        assert(seen[1] == 1 and seen[2] == 5 and seen[15347] == 1800000000)
        db.itemKeys[1] = nil
        assert(db.itemKeys[1] == nil and db.itemKeysZ[1] == nil, 'a forgotten entry stays forgotten')
        ''')

class ReadingInPlaceTests(unittest.TestCase):
    def test_a_sweep_reads_a_packed_record_and_leaves_it_packed(self):
        run(RECORD + r'''
        local h, want = record(), record()
        for _, d in ipairs(want.days) do ForeverFlip.Util.dayPack(d) end
        D.packHistory(h)
        local dz, z = rawget(h, 'dz'), rawget(h, 'z')
        local stats = D.historyStats
        local opened, inPlace = stats.decoded, stats.inPlace
        local days, sales, hp = D.reading(function()
            assert(h.days == h.days, 'one copy while the sweep is on the record')
            return h.days, h.sales, h.hp
        end)
        assert(same(days, want.days) and same(sales, want.sales) and same(hp, want.hp))
        assert(rawget(h, 'days') == nil and rawget(h, 'sales') == nil, 'still packed')
        assert(rawget(h, 'dz') == dz and rawget(h, 'z') == z)
        assert(stats.decoded == opened and stats.inPlace == inPlace + 1, 'counted once, as read in place')
        -- Only for reading: a change inside the copy is lost, a field set on the record is kept.
        D.reading(function() h.days[1].m = 1; h.units = 9 end)
        assert(D.reading(function() return h.days[1].m end) == 500 and h.units == 9)
        D.openHistory(h)
        assert(rawget(h, 'dz') == nil and same(rawget(h, 'days'), want.days), 'opened for good when asked')
        ''')

    def test_a_long_sweep_keeps_the_copies_of_a_few_records_only(self):
        run(RECORD + r'''
        local list = {}
        for i = 1, D.SCRATCH_KEEP + 5 do list[i] = record(); D.packHistory(list[i]) end
        D.reading(function()
            local first = list[1].days
            for i = 2, #list do local _ = list[i].days end
            assert(list[1].days ~= first, 'the first copy was let go and is decoded again')
            assert(same(list[1].days, first))
            local last = list[#list].days
            assert(list[#list].days == last, 'the last ones are kept')
        end)
        local ok, err = pcall(D.reading, function() error('boom') end)
        assert(not ok and tostring(err):find('boom', 1, true), 'an error goes through')
        assert(rawget(list[1], 'days') == nil and list[1].days and rawget(list[1], 'days'), 'outside a sweep a read opens the record')
        ''')

    def test_one_field_of_the_other_tables_is_read_alone(self):
        run(RECORD + r'''
        local h, want = record(), record()
        D.packHistory(h)
        local z = rawget(h, 'z')
        for _, k in ipairs({'sales', 'flow', 'hp', 't', 'shared', 'community'}) do
            assert(same(D.decodeField(z, D.Z_VERSION, k), want[k]), k)
        end
        assert(D.decodeField(z, D.Z_VERSION, 'lots') == nil, 'not among them')
        assert(D.decodeField(z, '0', 'sales') == nil and D.decodeField('1:x', D.Z_VERSION, 'sales') == nil)
        assert(D.decodeField(nil, D.Z_VERSION, 'sales') == nil)
        local tricky = D.Z_VERSION .. ':' .. D.encodeValue({ hp = { 's{}', { n = 's}' } }, sales = { pairs = 2 } })
        assert(same(D.decodeField(tricky, D.Z_VERSION, 'sales'), { pairs = 2 }), 'braces and s inside text are stepped over')
        ''')

    def test_daily_rows_read_back_as_written(self):
        run(RECORD + r'''
        local days = record().days
        for _, d in ipairs(days) do ForeverFlip.Util.dayPack(d) end
        local s = D.encodeDays(days)
        assert(same(D.decodeDays(s), days) and D.encodeDays(D.decodeDays(s)) == s)
        assert(same(D.decodeDays(D.DZ_VERSION .. ':'), {}), 'no rows')
        assert(D.decodeDays(D.DZ_VERSION .. ':1,x') == nil and D.decodeDays('9:1') == nil, 'not rows')
        assert(D.decodeDays(D.DZ_VERSION .. ':1,2,3,4,5,6,7,8,9,10,11,12,13,14') == nil, 'more fields than a row has')
        ''')


if __name__ == '__main__':
    unittest.main()
