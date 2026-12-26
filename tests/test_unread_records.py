"""Records of a saved house are read on first use: every field, write, logout and accident has to end
the same as when the whole house was read at login."""
import base64
import unittest
import zlib

import lupa.lua51 as lupa

from test_addon import HERE, load_lua, toc_files
from test_packed_history import RECORD
from test_persistence_recovery import SAVED
from test_save_limit import WRITE


FIXTURE = SAVED + RECORD + r'''
local stats = D.historyStats
D.CHUNK_ITEMS = 10
local function item(i)
    local h = record()
    for _, d in ipairs(h.days) do F.Util.dayPack(d) end
    h.units, h.sales.hours, h.scan.market = i, i / 4, 1000 + i
    if i % 3 > 0 then h.community = nil end
    if i % 4 == 0 then h.days = nil end
    if i % 5 == 0 then h.sales, h.flow, h.hp, h.t, h.shared, h.community = nil end
    if i % 7 == 0 then h.name = 'Золота руда ' .. i end
    return h
end
local function house(count)
    local rows = {}
    for i = 1, count do rows[i % 2 == 0 and 'c:' .. i or 'g:' .. i .. ':Меч'] = item(i) end
    return rows
end
local function file(count)
    return {schemaVersion=D.SCHEMA_VERSION, salesModel=D.SALES_MODEL, markets={home={history=house(count)}}}
end
-- What the next login finds.
local function relog(db)
    D.chunkHistories(db)
    local back = saved(db)
    D.openChunks(back)
    D.openHistories(back)
    return back, back.markets.home.history, back.markets.home
end
local function opened(history)
    for key, h in pairs(history) do
        assert(D.thaw(h), key)
        D.openHistory(h)
    end
    return history
end
local function count(history, test)
    local n = 0
    for _, h in pairs(history) do if not test or test(h) then n = n + 1 end end
    return n
end
'''


def client(compression):
    lua = lupa.LuaRuntime(unpack_returned_tuples=True, encoding=None)
    load_lua(lua, HERE / 'mock.lua')
    for path in toc_files():
        load_lua(lua, path)
    lua.execute(b"fire('ADDON_LOADED','ForeverFlip')")

    def inflate(data, *_):
        return zlib.decompress(data, -15)

    def deflate(data, *_):
        return zlib.compress(data, 1, -15)
    # The addon asks for functions; a Python callable is userdata to Lua.
    wrap = lua.eval(b'function(f) return function(...) return f(...) end end')
    calls = lua.table_from({b'CompressString': wrap(deflate), b'DecompressString': wrap(inflate),
                            b'EncodeBase64': wrap(lambda s, *_: base64.b64encode(s)),
                            b'DecodeBase64': wrap(lambda s, *_: base64.b64decode(s, validate=True))})
    lua.globals()[b'GAME_ENCODING'] = calls
    lua.globals()[b'C_EncodingUtil'] = calls if compression else None
    return lua


def compressed(save):
    """The text of a saved file as a game that compresses the history writes it at logout."""
    lua = client(True)
    lua.execute(WRITE.encode())
    lua.execute(save)
    return lua.execute(b"""local D = ForeverFlip.Data
        D.chunkHistories(ForeverFlipData)
        for _, m in pairs(ForeverFlipData.markets) do
            -- A deal's few records have a string of their own, too short to compress.
            assert(not next(m.history) and m.hz3[#m.hz3]:find('Z', 1, true))
        end
        return savedText(ForeverFlipData)""")


class UnreadRecordTests(unittest.TestCase):
    def both(self, code):
        """The same checks on a file with plain strings and on one with compressed strings."""
        for compression in (False, True):
            with self.subTest(compression=compression):
                client(compression).execute((FIXTURE + 'local PACKED = ' + str(compression).lower() + '\n'
                                             + code).encode())

    def test_a_login_reads_no_record_and_every_field_is_there_when_asked(self):
        self.both(r'''
        local db, history, m = relog(file(60))
        assert(#m.hz3 == 6)
        for _, text in ipairs(m.hz3) do assert((text:find('Z', 1, true) ~= nil) == PACKED) end
        assert(count(history) == 60 and count(history, D.unread) == 60 and stats.read == 0)
        local want = opened(house(60))
        local fields = {}
        for _, h in pairs(want) do for k in pairs(h) do fields[k] = true end end
        fields.nothing = true
        D.reading(function()
            for key, h in pairs(history) do
                for k in pairs(fields) do assert(same(h[k], want[key][k]), key .. ' ' .. k) end
            end
        end)
        assert(count(history, D.unread) == 60 and stats.read == 0, 'a sweep reads in place')
        for key, h in pairs(history) do
            for k in pairs(fields) do assert(same(h[k], want[key][k]), key .. ' ' .. k) end
            assert(not D.unread(h))
        end
        assert(same(opened(history), want))
        assert(not m.hz3, 'the strings go with their last record')
        ''')

    def test_a_write_reads_the_record_first_and_clearing_nothing_reads_none(self):
        self.both(r'''
        local db, history = relog(file(40))
        local want = opened(house(40))
        for key, h in pairs(history) do
            assert(D.setCold(h, 'community', nil))
            want[key].community = nil
        end
        assert(stats.read > 0 and stats.read < 14, 'only the records that had some: ' .. stats.read)
        history['c:2'].lots, want['c:2'].lots = '5:1:1', '5:1:1'
        assert(D.setCold(history['c:4'], 'shared', {m=9}))
        want['c:4'].shared = {m=9}
        history['c:8'].units, want['c:8'].units = nil, nil
        assert(same(opened(history), want))
        ''')

    def test_logout_keeps_untouched_strings_and_every_change(self):
        self.both(r'''
        local db, history, m = relog(file(60))
        local before = {}
        for i, text in ipairs(m.hz3) do before[text] = i end
        local back, again, house2 = relog(db)
        assert(stats.read == 0 and #house2.hz3 == 6)
        for _, text in ipairs(house2.hz3) do assert(before[text], 'the same string') end
        local want = opened(house(60))
        -- One record changed, one gone, one new, one under another key.
        again['c:2'].units, want['c:2'].units = 777, 777
        again['c:4'], want['c:4'] = nil, nil
        again['c:900'], want['c:900'] = item(9), opened({item(9)})[1]
        again['c:901'], again['c:6'] = again['c:6'], nil
        want['c:901'], want['c:6'] = want['c:6'], nil
        local read = stats.read
        local _, last, m3 = relog(back)
        assert(stats.read - read < 30, 'the other strings are not read')
        assert(count(last) == 60 and same(opened(last), want))
        ''')

    def test_a_large_string_that_lost_a_few_records_is_cut_from_its_text(self):
        self.both(r'''
        D.CHUNK_ITEMS = 1000
        local db, history = relog(file(400))
        local want = opened(house(400))
        for i = 2, 20, 2 do history['c:' .. i], want['c:' .. i] = nil, nil end
        history['c:22'].units, want['c:22'].units = 5, 5
        local read = stats.read
        local _, last, m = relog(db)
        assert(stats.read == read and #m.hz3 == 2, stats.read .. ' ' .. #m.hz3)
        assert(same(opened(last), want))
        ''')

    def test_a_session_without_its_logout_steps_loses_nothing(self):
        self.both(r'''
        local db, history = relog(file(60))
        local want = opened(house(60))
        for i = 2, 30, 2 do
            local key = 'c:' .. i
            history[key].units, want[key].units = 100 + i, 100 + i
        end
        -- The game saves the tables as they are; the numbers of unread records come back as tables.
        local crashed = saved(db)
        D.openChunks(crashed)
        D.openHistories(crashed)
        local back = crashed.markets.home.history
        assert(count(back) == 60 and same(opened(back), want))
        ''')

    def test_a_logout_that_fails_leaves_strings_for_the_next_login(self):
        self.both(r'''
        local db, history = relog(file(60))
        history['c:2'].units = 777
        local pack = D.packHistory
        D.packHistory = function() error('stopped') end
        assert(not pcall(D.chunkHistories, db))
        D.packHistory = pack
        D.packHistories(db)
        local crashed = saved(db)
        D.openChunks(crashed)
        D.openHistories(crashed)
        local want = opened(house(60))
        want['c:2'].units = 777
        assert(same(opened(crashed.markets.home.history), want))
        ''')

    def test_a_client_that_cannot_unpack_keeps_the_strings(self):
        client(True).execute((FIXTURE + r'''
        local db = file(30)
        D.chunkHistories(db)
        local kept = saved(db)
        C_EncodingUtil = nil
        assert(D.openChunks(db) == 0 and #db.markets.home.hz3 == 3 and D.unreadChunks(db.markets.home) == 3)
        db.markets.home.history = {['c:2']={units=4}, ['c:500']={units=5}}
        assert(D.chunkHistories(db) == 2)
        local list = db.markets.home.hz3
        for i, text in ipairs(kept.markets.home.hz3) do assert(list[i + 1] == text) end
        assert(#list == 4)
        C_EncodingUtil = GAME_ENCODING
        local back = saved(db)
        D.openChunks(back)
        D.openHistories(back)
        local want = opened(house(30))
        want['c:500'], want['c:2'].units = {units=5}, 4
        assert(same(opened(back.markets.home.history), want))
        ''').encode())

    def test_a_damaged_string_reads_as_nothing_and_goes_back_as_it_was(self):
        client(True).execute((FIXTURE + r'''
        local db = file(30)
        D.chunkHistories(db)
        local list = db.markets.home.hz3
        local whole = list[1]
        local at = whole:find('Z', 1, true)
        list[1] = whole:sub(1, at) .. GAME_ENCODING.EncodeBase64('not a compressed text')
        local broken = list[1]
        D.openChunks(db)
        local history, failed = db.markets.home.history, nil
        for key, h in pairs(history) do
            if h.scan == nil then
                failed = failed or key
                assert(h.lots == nil and D.unread(h))
                assert(D.setCold(h, 'community', nil))
            end
        end
        assert(failed and count(history, D.unread) == 10 and count(history) == 30)
        history[failed].units = 4242
        local _, back, m = relog(db)
        local found
        for _, text in ipairs(m.hz3) do found = found or text == broken end
        assert(found, 'the damaged string is still in the file')
        assert(count(back) >= 21 and back[failed].units == 4242)
        -- With the string whole again its records are back, the later value kept.
        D.chunkHistories(db)
        for i, text in ipairs(db.markets.home.hz3) do
            if text == broken then db.markets.home.hz3[i] = whole end
        end
        D.openChunks(db)
        D.openHistories(db)
        local want = opened(house(30))
        want[failed].units = 4242
        assert(same(opened(db.markets.home.history), want))
        ''').encode())

    def test_a_file_too_large_is_trimmed_after_a_logout_that_left_records_unread(self):
        self.both(r'''
        local db, history, m = relog(file(60))
        assert(count(history, D.unread) == 60)
        assert(D.setCold(history['c:2'], 'community', nil))
        history['c:2'].units = 4242
        for i = 1, 200 do history['c:' .. 1000 + i] = {scan={at=i, market=5000 + i}, lotsAt=i} end
        -- What D.chunkHistories leaves when it stops half way: the records in the history, their text in m.hz3.
        local all = D.countConstants(db)
        local n, dropped = D.fitSave(db, nil, all - 20)
        assert(n <= all - 20 and dropped == 0, n .. ' of ' .. all .. ', ' .. dropped .. ' dropped')
        assert(count(history, D.unread) == 0 and count(history) == 201, count(history))
        local back = saved(db)
        D.openChunks(back)
        D.openHistories(back)
        local found = opened(back.markets.home.history)
        assert(count(found) == 260 and found['c:2'].units == 4242 and found['c:4'].units == 4, count(found))
        -- Still too large: the items seen longest ago go, as ever.
        n, dropped = D.fitSave(db, nil, n - 1, n - 100)
        assert(dropped > 0 and history['c:1200'] and not history['c:1001'], dropped)
        ''')

    def test_records_of_an_older_build_join_the_waiting_ones(self):
        self.both(r'''
        local db = file(30)
        D.chunkHistories(db)
        local m = db.markets.home
        m.hz2 = {'2:{s1:As5:units}' .. D.encodeValue('c:2') .. '{A' .. D.encodeValue(77) .. '}'
            .. D.encodeValue('c:800') .. '{A' .. D.encodeValue(8) .. '}'}
        assert(D.openChunks(db) == 32)
        D.openHistories(db)
        local want = opened(house(30))
        want['c:2'].units, want['c:800'] = 77, {units=8}
        assert(count(m.history, D.unread) == 29 and same(opened(m.history), want))
        ''')

    def test_two_houses_joined_under_one_name_keep_their_unread_records(self):
        self.both(r'''
        local db = file(30)
        db.markets.old = {history={['c:2']={units=1}, ['c:700']=item(7), ['c:701']=item(8)}}
        db.markets['New-Alliance'], db.markets['Old-Alliance'] = db.markets.home, db.markets.old
        db.markets.home, db.markets.old = nil, nil
        D.chunkHistories(db)
        D.openChunks(db)
        assert(D.rehome(db, {'Old'}, 'New') and not db.markets['Old-Alliance'])
        D.chunkHistories(db)
        local back = saved(db)
        D.openChunks(back)
        D.openHistories(back)
        local want = opened(house(30))
        want['c:700'], want['c:701'] = opened({item(7)})[1], opened({item(8)})[1]
        assert(same(opened(back.markets['New-Alliance'].history), want))
        ''')

    def test_unpacked_text_is_let_go_and_unpacked_again(self):
        client(True).execute((FIXTURE + r'''
        local db, history = relog(file(30))
        local unpack, n = GAME_ENCODING.DecompressString, 0
        C_EncodingUtil = setmetatable({DecompressString=function(...) n = n + 1 return unpack(...) end}, {__index=GAME_ENCODING})
        assert(history['c:2'].units == 2 and n == 1)
        assert(D.census(db)[1].unread == 29)
        D.restChunks()
        D.reading(function() assert(history['c:4'].units == 4) end)
        D.restChunks() D.restChunks()
        local at = n
        for i = 2, 30, 2 do assert(history['c:' .. i].units == i) end
        assert(n > at and n <= at + 3, n)
        ''').encode())

    def test_a_sample_reads_one_string_after_another(self):
        client(True).execute((FIXTURE + r'''
        local db, history = relog(file(60))
        local unpack, n = GAME_ENCODING.DecompressString, 0
        C_EncodingUtil = setmetatable({DecompressString=function(...) n = n + 1 return unpack(...) end}, {__index=GAME_ENCODING})
        local keys, seen = D.sampleKeys(history, 'c:'), {}
        assert(#keys == 30)
        D.reading(function()
            for i, key in ipairs(keys) do
                assert(not seen[key] and history[key].units)
                seen[key] = true
                if i == 5 then assert(n <= 3, n) end
            end
        end)
        for i = 2, 40, 2 do D.thaw(history['c:' .. i]) end
        keys = D.sampleKeys(history, 'c:')
        assert(#keys == 30 and not D.unread(history[keys[1]]) and D.unread(history[keys[30]]))
        ''').encode())

    def test_the_memory_report_counts_them(self):
        client(False).execute((FIXTURE + r'''
        local db, history = relog(file(30))
        F.db = db
        assert(history['c:2'].units == 2)
        local text = table.concat(F.Log.memoryLines(), '\n')
        assert(text:find('Not read yet: 29 items.', 1, true), text)
        ''').encode())

    def test_keys_the_index_cannot_hold_stay_in_the_file(self):
        self.both(r'''
        local db = file(4)
        db.markets.home.history[77] = {units=1}
        db.markets.home.history['odd\nkey'] = {units=2}
        db.markets.home.history['5'] = {units=3}
        db.markets.home.history[''] = {units=4}
        local back, history = relog(db)
        assert(history[77].units == 1 and history['odd\nkey'].units == 2 and history['5'].units == 3 and history[''].units == 4)
        ''')


if __name__ == '__main__':
    unittest.main()
