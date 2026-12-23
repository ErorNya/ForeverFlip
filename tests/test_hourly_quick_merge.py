"""The hourly pack is merged into the packed text of a record (Share.mergeSome's quick path, Data.hourOpen
and Data.hourWrite). Every record must end as the plain merge leaves it, in play and in the saved file."""

import unittest

from test_addon import run


# A house of made-up items, then several packs in a row. Every number comes from one seeded generator,
# so the two runs of a test get the same packs.
HOUSE = r"""
local F, D, S, R, M = ForeverFlip, ForeverFlip.Data, ForeverFlip.Share, ForeverFlip.Raw, ForeverFlip.Market
now = math.floor(now / 86400) * 86400 + 20 * 3600 + 600
F.db.markets, F.db.settings.shareReceive, F.db.sharedSeen = {}, false, {}
local home = F.Engine.realm() .. '-Alliance'
local m = D.market(F.db, home)
local seed = @SEED@
local function rnd(n)
    seed = (seed * 16807) % 2147483647
    return seed % n
end
S.MERGE_HOUR, S.MERGE_VIEW = @QUICK@, @QUICK@
wrote, opened = 0, 0
local write, open = D.hourWrite, D.hourOpen
D.hourWrite = function(...) local r = write(...) wrote = wrote + (r and 1 or 0) return r end
D.hourOpen = function(...) local r = open(...) opened = opened + (r and 1 or 0) return r end

local enc, items = S.enc, {}
for i = 1, 120 do
    local price = 10 ^ (1 + rnd(5)) * (1 + rnd(900) / 100)
    items[i] = {
        key = i % 5 == 0 and 'g:' .. i .. ':#143' .. 10 + i or i % 7 == 0 and 'i:' .. i or 'c:' .. i,
        price = math.floor(price), n = i % 3 == 0 and 1 + rnd(9) or 10 + rnd(3000), sells = i % 4 ~= 0,
    }
end
local function near(price, spread)
    return math.max(1, math.floor(price * (100 - spread + rnd(2 * spread + 1)) / 100))
end
local function cell(offset, p, n)
    local price = near(p, 8)
    return enc(offset) .. '.' .. enc(near(price, 3)) .. '.' .. enc(price) .. '.' .. enc(n) .. '.' .. enc(rnd(5))
end
local function pack(at, revision)
    local out, sales = {}, {}
    for i, it in ipairs(items) do
        local roll = rnd(100)
        if roll < 8 then
            it.price = it.price * (i % 2 == 0 and 60 or 9) -- a spike the usual price does not trust
        elseif roll < 40 then
            it.price = near(it.price, 6)
        end
        if roll ~= 99 then -- now and then an item is not listed
            local days, hours, tail = {}, {}, {}
            for offset = 0, 12 do
                if offset < 2 or rnd(3) > 0 then days[#days + 1] = cell(offset, it.price, it.n) end
            end
            for offset = 0, 23 do
                if offset == 0 or rnd(6) > 0 then hours[#hours + 1] = enc(offset) .. '.' .. enc(near(it.price, 5)) end
            end
            tail[#tail + 1] = 'fc.' .. enc(rnd(90000)) .. '.' .. enc(rnd(1000000)) .. '.' .. enc(1 + rnd(200))
            if it.sells then
                local hp = {}
                for h = 1, 24 do hp[h] = enc(850 + rnd(300)) end
                tail[#tail + 1] = 'hp.' .. enc(1 + rnd(14)) .. '.' .. table.concat(hp, '.')
                for offset = 0, 5 do
                    if rnd(3) == 0 then tail[#tail + 1] = 'sh.' .. enc(offset) .. '.' .. enc(1 + rnd(40)) end
                end
                sales[#sales + 1] = it.key .. ',' .. enc(rnd(50)) .. ',' .. enc(1 + rnd(168))
            end
            out[#out + 1] = it.key .. ',' .. enc(it.price) .. ',' .. enc(near(it.price, 4)) .. ',' .. enc(it.n)
                .. ',' .. table.concat(days, '/') .. '//' .. table.concat(tail, '/') .. '/' .. table.concat(hours, '/')
        end
    end
    ForeverFlipShared = {
        scans = { 'FF3|' .. home .. '|' .. enc(at) .. '|' .. table.concat(out, ';') },
        official = { [home] = at }, revisions = { [home] = revision },
        sales = (@SALES@ or not m.siteAt) and { [home] = table.concat(sales, ';') } or nil,
    }
end
local function ser(v, out)
    if type(v) == 'table' then
        local keys = {}
        for k in pairs(v) do keys[#keys + 1] = k end
        table.sort(keys, function(a, b) return type(a) .. tostring(a) < type(b) .. tostring(b) end)
        out[#out + 1] = '{'
        for _, k in ipairs(keys) do ser(k, out) out[#out + 1] = '=' ser(v[k], out) out[#out + 1] = ',' end
        out[#out + 1] = '}'
    else
        out[#out + 1] = type(v) == 'number' and string.format('%.17g', v) or tostring(v)
    end
end
function dump(history)
    local keys, out = {}, {}
    for k in pairs(history) do keys[#keys + 1] = k end
    table.sort(keys)
    for _, k in ipairs(keys) do
        -- A copy is opened: the record itself stays packed for the next pack.
        local copy, plain = setmetatable({}, D.HISTORY_MT), {}
        for f, x in pairs(history[k]) do copy[f] = x end
        for f, x in pairs(D.openHistory(copy)) do plain[f] = x end
        out[#out + 1] = '\n' .. k .. ' '
        ser(plain, out)
    end
    return table.concat(out)
end
-- The player's own scan of a third of the items: newer than the site's last price, or older and at a
-- price the house has left since.
function own(at)
    for i, it in ipairs(items) do
        local h = m.history[it.key]
        if h and i % 3 == 1 then
            local left = i % 9 == 4
            local price = near(it.price, 5) * (left and 60 or 1)
            h.scan = { at = left and at - 1000 or at, market = price, min = near(price, 2), units = 5 }
            S.mergeDay(h, math.floor(at / 86400), { m = price, min = price - 1, n = 5, s = 1 }, true, true)
            M.recordTiming(h, price, at)
        end
    end
end
function pass(hours, n)
    now = now + hours * 3600
    pack(now - 300, string.rep(string.format('%x', n), 24) .. '.' .. string.rep('0', 24))
    assert(R.importCommunity() == 1)
    for _, h in pairs(m.history) do D.packHistory(h, true) end
end
pass(1, 1)
own(now - 100)
for _, h in pairs(m.history) do D.packHistory(h, true) D.packWarm(h) end
"""

STEPS = HOUSE + r"""
local texts = {}
for n, hours in ipairs({ @GAPS@ }) do
    pass(hours, n + 1)
    texts[n] = dump(m.history)
end
return wrote, opened, table.concat(texts, '\n--\n')
"""

SAVED = HOUSE + r"""
for n, hours in ipairs({ 1, 2, 9, 30 }) do pass(hours, n + 1) end
fire('PLAYER_LOGOUT')
assert(D.openChunks(ForeverFlipData) == 120)
D.openHistories(ForeverFlipData)
return wrote, opened, dump(ForeverFlipData.markets[home].history)
"""


def merged(script, quick, seed, gaps="", sales="true"):
    return run(
        script.replace("@QUICK@", "true" if quick else "false")
        .replace("@SEED@", str(seed))
        .replace("@GAPS@", gaps)
        .replace("@SALES@", sales)
    )


class HourlyQuickMergeTests(unittest.TestCase):
    left = 0

    def compare(self, script, seed, least, **given):
        slow_writes, _, slow = merged(script, False, seed, **given)
        writes, opened, quick = merged(script, True, seed, **given)
        self.assertEqual(slow_writes, 0)
        self.assertGreater(writes, least, "the quick path took the usual rows")
        self.assertGreaterEqual(opened, writes)
        self.left += opened - writes
        for a, b in zip(slow.split("\n"), quick.split("\n")):
            self.assertEqual(a, b)
        self.assertEqual(slow, quick)

    def test_hour_after_hour_and_over_midnight_the_records_end_the_same(self):
        for seed in (7, 1234, 99991):
            with self.subTest(seed=seed):
                self.compare(STEPS, seed, 150, gaps="1, 1, 1, 2, 1")
        self.assertGreater(self.left, 0, "a spike goes to the plain merge")

    def test_after_a_night_or_days_away_the_records_end_the_same(self):
        for seed in (21, 4321):
            with self.subTest(seed=seed):
                self.compare(STEPS, seed, 100, gaps="9, 24, 40, 24 * 6")

    def test_a_pack_without_sales_keeps_those_the_items_have(self):
        self.compare(STEPS, 5, 60, gaps="1, 6", sales="false")

    def test_the_saved_file_is_the_same(self):
        self.compare(SAVED, 77, 100)


if __name__ == "__main__":
    unittest.main()
