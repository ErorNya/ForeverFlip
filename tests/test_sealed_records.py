"""Idle records go into the save's strings while the game runs, so the logout writes only what was read
since (History.lua: "Sealed while idle"). What the next login finds must not change."""

import unittest

from test_unread_records import FIXTURE, client


SEAL = FIXTURE + r'''
D.CHUNK_ITEMS, D.SEAL_ITEMS, D.SEAL_MIN, D.CHUNK_BYTES = 60, 10, 1, 1e6
local function pass(db, resting)
    D.repackRestart()
    for _ = 1, 1000 do
        D.repackStep(db, 5, now, nil, resting ~= false)
        if D.repackDone() then return end
    end
    error('the pass did not end')
end
-- The packed fields' letters are learned first: a new one ends the string that is being filled.
for i = 1, 120 do
    local h = item(i)
    D.packHistory(h, true)
    D.packWarm(h)
end
local function use(history, from, to)
    for i = from, to do local h = history['c:' .. i] if h then assert(D.thaw(h)) end end
end
'''


class SealedRecordTests(unittest.TestCase):
    def check(self, code, compression=True):
        client(compression).execute((SEAL + code).encode())

    def test_records_in_use_go_back_into_strings_and_nothing_changes(self):
        self.check(r'''
        local db, history, m = relog(file(120))
        local want = opened(house(120))
        opened(history)
        history['c:2'].units, want['c:2'].units = 777, 777
        for _, h in pairs(history) do D.packHistory(h, true) end
        assert(count(history, D.unread) == 0 and not m.hz3)
        pass(db)
        assert(stats.sealed == 120 and count(history, D.unread) == 120, stats.sealed)
        assert(#m.hz3 == 12, #m.hz3)
        local same_ = {}
        for _, text in ipairs(m.hz3) do same_[text] = true end
        local read = stats.read
        local _, last, m2 = relog(db)
        assert(stats.read == read and #m2.hz3 == 12)
        for _, text in ipairs(m2.hz3) do assert(same_[text], 'the logout wrote it again') end
        assert(same(opened(last), want))
        ''')

    def test_a_string_that_lost_records_is_cut_into_short_ones(self):
        self.check(r'''
        local db, history, m = relog(file(120))
        local want = opened(house(120))
        assert(#m.hz3 == 2)
        use(history, 1, 12)
        local h = history['c:100']
        pass(db)
        assert(count(history, D.unread) == 120 and history['c:100'] == h, 'whoever holds the record keeps it')
        assert(#m.hz3 > 6 and stats.moved > 40)
        for _, text in ipairs(m.hz3) do assert(tonumber(text:match('^3:n(%d+);')) <= 60) end
        assert(h.units == 100)
        local _, last = relog(db)
        assert(same(opened(last), want))
        ''')

    def test_a_session_without_its_logout_steps_keeps_the_newer_record(self):
        self.check(r'''
        local db, history = relog(file(120))
        local want = opened(house(120))
        for i = 2, 60, 2 do
            local key = 'c:' .. i
            history[key].units, want[key].units = 1000 + i, 1000 + i
            history[key].scan.market, want[key].scan.market = 5 + i, 5 + i
        end
        D.repackStep(db, 1, now, nil, true) -- the pass stops among the strings it is cutting
        D.repackStep(db, 1, now, nil, true)
        local early = saved(db)
        pass(db)
        assert(count(history, D.unread) == 120)
        for _, file in ipairs({ early, saved(db) }) do
            D.openChunks(file)
            D.openHistories(file)
            local back = file.markets.home.history
            assert(count(back) == 120 and same(opened(back), want))
        end
        ''')

    def test_a_record_changed_while_its_string_waits_keeps_the_change(self):
        self.check(r'''
        local db, history = relog(file(24))
        local want = opened(house(24))
        opened(history)
        for _, h in pairs(history) do D.packHistory(h, true) end
        D.SEAL_ITEMS = 100
        D.repackRestart()
        D.repackStep(db, 1000, now, nil, true) -- every record is queued, no string is written
        assert(stats.sealed == 0)
        history['c:2'].units, want['c:2'].units = 5, 5
        history['c:4'].scan = {at=now, market=9} want['c:4'].scan = {at=now, market=9}
        local held = D.acquire(history['c:6'], 'test')
        history['c:8'], want['c:8'] = nil, nil
        for _ = 1, 10 do if not D.repackDone() then D.repackStep(db, 1000, now, nil, true) end end
        assert(D.repackDone() and stats.sealed > 0)
        for _, key in ipairs({ 'c:2', 'c:4', 'c:6' }) do assert(not D.unread(history[key]), key) end
        assert(history['c:8'] == nil)
        D.release(held, 'test')
        local _, last = relog(db)
        assert(same(opened(last), want))
        ''')

    def test_the_first_records_of_the_next_visit_share_a_string(self):
        self.check(r'''
        local made = file(120)
        made.markets.home.last = {
            at = now, deals = { { key = 'c:2' }, { key = 'g:57:Меч' }, { key = 'c:9999' } },
            hot = { 'c:80', 'c:2' }, reviews = { flip = { ['c:118'] = {} }, vendor = {} },
        }
        local db, history, m = relog(made)
        local function strings()
            local seen, n = {}, 0
            for _, key in ipairs({ 'c:2', 'g:57:Меч', 'c:80', 'c:118' }) do
                local c = math.floor(rawget(history[key], 1) / 2 ^ 27)
                n, seen[c] = n + (seen[c] and 0 or 1), true
            end
            return n
        end
        assert(#m.hz3 == 3 and strings() == 1, strings())
        opened(history)
        for _, h in pairs(history) do D.packHistory(h, true) end
        pass(db)
        assert(not D.unread(history['c:2']) and D.unread(history['c:4']), 'they stay out of the pass')
        db, history = relog(db)
        assert(strings() == 1 and same(opened(history), opened(house(120))))
        ''')

    def test_an_idle_record_at_the_auction_house_waits_first(self):
        self.check(r'''
        local db, history = relog(file(120))
        opened(history)
        for _, h in pairs(history) do D.packHistory(h, true) end
        pass(db, false)
        now = now + D.REPACK_AFTER + 1
        pass(db, false)
        assert(stats.sealed == 0)
        now = now + D.FREEZE_AFTER - 1
        pass(db, false)
        assert(stats.sealed == 0)
        now = now + D.FREEZE_AFTER + 1
        pass(db, false)
        assert(stats.sealed == 120, stats.sealed)
        ''')

    def test_a_few_left_over_are_compressed_on_their_own(self):
        self.check(r'''
        D.SEAL_MIN, D.FREEZE_MIN, D.FREEZE_RATIO = 4, 1, 2
        local db, history = relog(file(26)) -- 13 of each kind: a string of ten and three more
        opened(history)
        for _, h in pairs(history) do D.packHistory(h, true) end
        pass(db)
        assert(stats.sealed == 20 and count(history, D.frozen) == 6, stats.sealed)
        local _, last = relog(db)
        assert(same(opened(last), opened(house(26))))
        ''')

    def test_a_client_that_cannot_compress_keeps_its_records(self):
        self.check(r'''
        local db, history = relog(file(120))
        opened(history)
        pass(db)
        assert(stats.sealed == 0 and stats.moved == 0 and count(history, D.unread) == 0)
        local _, last = relog(db)
        assert(same(opened(last), opened(house(120))))
        ''', compression=False)

    def test_a_damaged_string_is_left_as_it_is(self):
        self.check(r'''
        local db, history, m = relog(file(120))
        opened(history)
        for _, h in pairs(history) do D.packHistory(h, true) end
        local real = F.Compat.unpackText
        F.Compat.unpackText = function() return nil end
        pass(db)
        F.Compat.unpackText = real
        local _, last = relog(db)
        assert(same(opened(last), opened(house(120))))
        ''')


if __name__ == '__main__':
    unittest.main()
