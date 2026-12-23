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
-- Records of hz3 are read on first use; a comparison of every field asks for all of them.
local function readAll(history)
    for key, h in pairs(history) do assert(D.thaw(h), key) end
    return history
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
    def test_string_lengths_at_each_digit_boundary_and_truncated_fields(self):
        run(RECORD + r'''
        for _, size in ipairs({0, 1, 9, 10, 11, 99, 100, 101, 999, 1000, 10001}) do
            local text = string.rep('a:}' .. string.char(0,255), math.ceil(size / 5)):sub(1, size)
            local encoded = D.encodeValue(text)
            assert(D.decodeValue(encoded) == text, size)
            local raw = {[text]=text, extra={text, false, 9}}
            assert(same(D.decodeValue(D.encodeValue(raw)), raw), size)
            assert(D.decodeValue(encoded:sub(1, -2)) == nil)
            assert(D.decodeValue('{'..encoded..'s10:truncated}') == nil)
        end
        for _, bad in ipairs({'s', 's9', 's10', 's100', 's1a:x', 's1b0:x', '{s10:missing'}) do
            assert(D.decodeValue(bad) == nil)
        end
        ''')

    def test_legacy_and_compact_tags_keep_short_long_and_binary_fields(self):
        run(RECORD + r'''
        local raw={['']='', [false]=true, [0]=0, ['field-123']=9, ['field-1234']=10,
            ['a:}']=string.char(0,255,1), ['година']=1800000001, flag=false,
            nested={-1,0,9,10,12.5,9999999999}}
        local m=D.market(F.db,'test')
        local body=D.encodeValue(raw)
        assert(same(D.decodeValue(body),raw))
        local valid='1:s1:a'..body
        local broken={'1:s1:b{s9:short','1:s1:b{s1:xn','1:s1:b{s1:xn8','2:{s1:An5;}s1:b{A}'}
        m.hz={valid,unpack(broken)}
        assert(D.openChunks(F.db)==1 and same(m.history.a,raw))
        assert(same(m.hz,broken) and not m.history.b)
        assert(D.chunkHistories(F.db)==1 and D.openChunks(F.db)==1 and same(readAll(m.history).a,raw))
        assert(same(m.hz,broken) and not m.hz3)
        ''')

    def test_short_names_save_space_and_keep_every_field_and_byte(self):
        run(RECORD + r'''
        local m = D.market(F.db, 'test')
        local expected, old = {}, 0
        for i = 1, 200 do
            local key, h = 'g:' .. i .. ':Золото', record()
            h.notes = 'n123;s1:x{}TF:2:ABC\"\\' .. i
            h.flags = { [0]=false, [10]=true, name='sales', at=1800000010 }
            D.packHistory(h)
            expected[key] = F.Util.copy(h)
            old = old + #D.encodeValue(key) + #D.encodeValue(expected[key])
            m.history[key] = h
        end
        D.CHUNK_BYTES = 32768
        assert(D.chunkHistories(F.db) == 200 and not next(m.history))
        local size = 0
        assert(#m.hz3 > 1 and not m.hz2)
        for _, s in ipairs(m.hz3) do
            assert(#s <= D.CHUNK_BYTES)
            size = size + #s
        end
        assert(size < old * 0.94, size .. ' vs ' .. old)
        assert(D.openChunks(F.db) == 200)
        assert(same(readAll(m.history), expected))
        assert(not m.hz3, 'a string whose records were all read is not kept twice')
        D.openHistories(F.db)
        for _, h in pairs(m.history) do
            assert(not D.isOpen(h) and h.sales.hours == 4.25 and #h.days == 3)
        end
        ''')

    def test_older_builds_can_add_items_while_the_compact_history_waits(self):
        run(RECORD + '''
        local m = D.market(F.db, 'test')
        m.history.a = {scan={market=10}, lots='1:2:3', units=5}
        m.history.b = record()
        D.chunkHistories(F.db)
        m.hz = {'1:' .. D.encodeValue('a') .. D.encodeValue({scan={market=20}, units=6})
            .. D.encodeValue('c') .. D.encodeValue({hits=2})}
        m.history.a = {units=7}
        F.db.schemaVersion = 11
        D.open(F.db)
        assert(F.db.schemaVersion == D.SCHEMA_VERSION and D.SCHEMA_VERSION >= 12)
        local h = m.history.a
        assert(h.scan.market == 20 and h.lots == '1:2:3' and h.units == 7)
        assert(m.history.b.shared.m == 22376 and m.history.c.hits == 2)
        assert(not m.hz and not m.hz2 and not m.hz3)
        ''')

    def test_an_unknown_or_short_chunk_stays_intact_and_cannot_shadow_the_next_one(self):
        run(RECORD + '''
        local m = D.market(F.db, 'test')
        local broken = '2:{}s1:a{s1:xn8;}s1:b{'
        local future = '3:{data}'
        m.hz2 = {broken, future, '2:{s1:An9;}s1:a{s1:xA}'}
        assert(D.openChunks(F.db) == 1 and m.history.a.x == 9)
        assert(same(m.hz2, {broken, future}))
        assert(D.chunkHistories(F.db) == 1 and D.openChunks(F.db) == 1)
        assert(same(m.hz2, {broken, future}) and m.history.a.x == 9)
        ''')

    def test_full_dictionary_and_oversize_items_do_not_drop_unusual_values(self):
        run(RECORD + '''
        local m = D.market(F.db, 'test')
        local h = { [0]='zero', [false]=true, raw=string.rep('x', 5000) }
        for i = 1, 100 do h['k' .. i] = 1800000000 + i end
        m.history.a, m.history.b = h, {tooNew=function() end}
        D.CHUNK_BYTES = 4096
        assert(D.chunkHistories(F.db) == 1 and m.history.b.tooNew)
        assert(D.openChunks(F.db) == 1 and same(readAll(m.history).a, h))
        ''')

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

    def test_legacy_rows_use_idle_slices_and_match_an_immediate_logout(self):
        run(RECORD + r'''
        local function legacy()
            local rows = {}
            for i = 1, 25 do
                local h = record()
                h.sales.hours, h.scan.market = 1/3, 22000 + i
                rows['c:' .. i] = h
            end
            return D.open({schemaVersion=11, salesModel=D.SALES_MODEL, markets={home={history=rows}}})
        end
        local idle, immediate = legacy(), legacy()
        local history = idle.markets.home.history
        for _, h in pairs(history) do
            assert(rawget(h, 'days') and rawget(h, 'sales'), 'login must not pack synchronously')
        end
        -- Simulate one millisecond per packed item, independent of host timing.
        local ms, old = 0, F.Log.ms
        F.Log.ms = function() ms = ms + 1 return ms end
        assert(D.repackStep(idle, 25, now, 2) == 2, 'respect the frame deadline')
        F.Log.ms = old
        assert(D.repackStep(idle, 3, now) == 3, 'respect the record budget')
        assert(D.repackStep(idle, 50, now) == 20, 'finish on the first pass')
        for _, h in pairs(history) do assert(rawget(h, 'dz') and rawget(h, 'z')) end
        assert(history['c:1'].sales.hours == 1/3, 'keep full precision in play')
        history['c:1'].sales.hours, immediate.markets.home.history['c:1'].sales.hours = 1/7, 1/7
        history['c:2'].days[3].n, immediate.markets.home.history['c:2'].days[3].n = 77, 77
        assert(D.repackStep(idle, 50, now) == 0, 'records reopened in play get the normal grace period')
        local function roundTrip(db)
            assert(D.chunkHistories(db) == 25)
            local _, dropped = D.fitSave(db, nil)
            assert(dropped == 0 and D.openChunks(db) == 25)
            D.openHistories(db)
            for _, h in pairs(db.markets.home.history) do D.openHistory(h) end
            return db.markets.home.history
        end
        local back = roundTrip(idle)
        assert(same(back, roundTrip(immediate)), 'every saved field must survive either path')
        assert(back['c:1'].sales.hours == D.round4(1/7) and back['c:2'].days[3].n == 77)
        ''')

    def test_legacy_repack_leaves_unrecognised_fields_and_new_rows_alone(self):
        run(RECORD + r'''
        local unsupported = {days={{d=1, future=7}}}
        local rows = {other=unsupported, unread={dz='9:future', days={{d=2}}}}
        local db = D.open({schemaVersion=11, markets={home={history=rows}}})
        rows.fresh = record()
        local attempts, pack = 0, D.packHistory
        D.packHistory = function(...) attempts = attempts + 1 return pack(...) end
        assert(D.repackStep(db, 100, 1000) == 0)
        assert(D.repackStep(db, 100, 1001) == 0 and attempts == 1)
        assert(rows.unread.dz == '9:future' and rows.unread.days[1].d == 2)
        assert(unsupported.days[1].future == 7 and rawget(rows.fresh, 'sales'))
        ''')

    def test_unknown_packed_days_survive_new_local_rows_and_another_logout(self):
        run(RECORD + '''
        local m = D.market(F.db, 'test')
        m.history.a = {dz='2:future', days={{d=20000, m=300}}}
        m.history.b = {dz='1:bad'}
        D.openHistories(F.db)
        assert(m.history.a.dz == '2:future' and m.history.a.days[1].m == 300)
        assert(not m.history.b.days)
        m.history.b.days = {{d=20001, m=400}}
        assert(D.chunkHistories(F.db) == 2 and D.openChunks(F.db) == 2)
        D.openHistories(F.db)
        assert(m.history.a.dz == '2:future' and m.history.a.days[1].m == 300)
        assert(m.history.b.dz == '1:bad' and m.history.b.days[1].m == 400)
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
    def test_nested_reads_distinguish_a_stored_false_from_a_missing_field(self):
        run(RECORD + '''
        local h=setmetatable({z=D.Z_VERSION..':'..D.encodeValue({sales=false})},D.HISTORY_MT)
        local reads,decode=0,D.decodeField
        D.decodeField=function(...) reads=reads+1; return decode(...) end
        D.reading(function()
            assert(h.sales==false and h.flow==nil)
            D.reading(function() assert(h.flow==nil and h.sales==false) end)
            assert(reads==2 and h.z)
        end)
        assert(h.sales==false and not h.z)
        ''')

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
