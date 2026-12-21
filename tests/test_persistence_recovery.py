"""Resume interrupted upgrades and market saves from plain SavedVariables fields."""

import unittest

from test_addon import run
from test_architecture import DUMP
from test_login_import import BASE
from test_packed_history import RECORD


# Retain only fields that WoW would save, without live references or metatables.
SAVED = """
local function saved(v)
    if type(v) ~= 'table' then return v end
    local out = {}
    for k, item in pairs(v) do out[k] = saved(item) end
    return out
end
"""


class PersistenceRecoveryTests(unittest.TestCase):
    def test_idle_repack_can_stop_after_any_record_in_the_pass(self):
        run(SAVED + RECORD + """
        local backup = {schemaVersion=D.SCHEMA_VERSION, markets={home={history={}}}}
        for i=1,6 do
            local h = record()
            h.units = i
            for _, day in ipairs(h.days) do F.Util.dayPack(day) end
            backup.markets.home.history['c:'..i] = h
        end
        for stop=0,6 do
            local db = D.open(saved(backup))
            for step=1,stop do
                assert(D.repackStep(db, 1, now) == 1, step)
            end
            local restored = D.open(saved(db))
            for _, h in pairs(restored.markets.home.history) do D.openHistory(h) end
            assert(same(restored.markets, backup.markets), 'repack cursor '..stop)
        end
        """)

    def test_sync_recovers_prices_and_sales_after_each_yield(self):
        run(SAVED + BASE + DUMP + """
        local D = F.Data
        R.IMPORT_BATCH, R.RECORDS = 3, 4
        local backup = saved(F.db)
        local function body(at, units)
            local rows = {}
            for i=1,7 do
                rows[i] = 'c:'..i..','..S.enc(100+i)..','..S.enc(90+i)..','..units
            end
            return 'FF1|'..scope..'|'..S.enc(at)..'|'..table.concat(rows,';')
        end
        local pack = {generated=now, scans={body(now-600, 8), body(now-300, 3)}}
        local phases = {}
        local function attempt(stop)
            F.db, ForeverFlipShared = D.open(saved(backup)), saved(pack)
            R.startImport()
            local frames = 0
            while R.job do
                assert(frames < 100)
                phases[R.job.phase] = true
                if frames == stop then
                    R.stopImport()
                    assert(not R.merging and dump(ForeverFlipShared) == dump(pack))
                    D.chunkHistories(F.db)
                    F.db, ForeverFlipShared = D.open(saved(F.db)), saved(pack)
                    R.startImport()
                end
                R.step()
                frames = frames+1
            end
            local rows = F.db.markets[scope].history
            for i=1,7 do
                local h = D.openHistory(rows['c:'..i])
                assert(h.shared.m == 100+i and h.community.s == 5 and #h.days == 1, i)
            end
            assert(F.db.communitySignature and R.importCommunity() == 0)
            return dump(rows), frames
        end
        local expected, frames = attempt()
        assert(phases.decode and phases.merge and phases.sales)
        for i=0,frames-1 do
            local resumed = attempt(i)
            assert(resumed == expected, 'import cursor '..i)
        end
        """)

    def test_reload_before_and_after_each_migration_matches_an_uninterrupted_upgrade(self):
        run(SAVED + DUMP + """
        local D = ForeverFlip.Data
        local backup = {
            settings={vendorMargin=20, median=false, medianShare=0.2, windowScale=1.2, minProfit=777},
            salesModel=3, rules={old=true}, groupOf={ore='group'}, groupRules={group={}},
            blocked={{func='Buy', at=42}, ['c:7']='Ore'},
            chars={main={craftQueue={7}, journal={{kind='buy', price=120}}}},
            markets={home={history={['c:7']={days={{d=1,m=120,s=2}}, sales={pairs=3}}}}}
        }
        local expected = dump(D.open(saved(backup)))
        for i, step in ipairs(D.MIGRATIONS) do
            for _, apply in ipairs({false, true}) do
                local db = saved(backup)
                D.MIGRATIONS[i] = function(current)
                    if apply then step(current) end
                    error('interrupted migration')
                end
                local ok, err = pcall(D.open, db)
                D.MIGRATIONS[i] = step
                assert(not ok and err:find('interrupted migration'), i)
                assert((db.schemaVersion or 0) == i-1, i)
                local resumed = D.open(saved(db))
                assert(dump(resumed) == expected, 'resume at '..i..' applied='..tostring(apply))
                assert(dump(D.open(saved(resumed))) == expected, 'second login at '..i)
            end
        end
        assert(dump(D.open(saved(backup))) == expected, 'restore the unchanged backup')
        """)

    def test_logout_recovers_both_houses_at_every_chunk_encoder_boundary(self):
        run(SAVED + RECORD + """
        D.CHUNK_ITEMS = 2
        local function fixture()
            local db = {schemaVersion=D.SCHEMA_VERSION, markets={}}
            for n, house in ipairs({'home', 'neutral'}) do
                local rows = {}
                for i=1,5 do
                    local h = record()
                    for _, day in ipairs(h.days) do F.Util.dayPack(day) end
                    h.scan.market, h.units = n*1000+i, i
                    rows['c:'..i] = h
                end
                db.markets[house] = {history=rows}
            end
            return db
        end
        local encode = D.encodeValue
        local function attempt(stop)
            local db, calls = fixture(), 0
            D.encodeValue = function(...)
                calls = calls+1
                if calls == stop then error('logout interrupted') end
                return encode(...)
            end
            local ok, result = pcall(D.chunkHistories, db)
            D.encodeValue = encode
            if stop then
                assert(not ok and result:find('logout interrupted'), stop)
            else
                assert(ok and result == 10)
            end
            local restored = D.open(saved(db))
            for _, market in pairs(restored.markets) do
                assert(not market.hz2)
                for _, h in pairs(market.history) do D.openHistory(h) end
            end
            return restored.markets, calls
        end
        local expected, count = attempt()
        assert(count > 10 and same(expected, fixture().markets))
        for i=1,count do
            local restored = attempt(i)
            assert(same(restored, expected), 'encoder call '..i)
        end
        """)
