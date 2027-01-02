"""Sales added up from the packed daily rows, and the packed fields and lots that are found once."""

import unittest

from test_addon import run

SUMS = r'''
local F = ForeverFlip
local D, M = F.Data, F.Market
local today = math.floor(now / 86400)
local function same(a, b)
    if type(a) ~= 'table' or type(b) ~= 'table' then return a == b end
    for k, v in pairs(a) do if not same(v, b[k]) then return false end end
    for k in pairs(b) do if a[k] == nil then return false end end
    return true
end
-- The answer over the decoded rows, and whether the packed text gave one of its own.
local function both(text, span, site, extra)
    local function record()
        local h = { dz = text }
        for k, v in pairs(extra or {}) do h[k] = v end
        return setmetatable(h, D.HISTORY_MT)
    end
    local packedSum = M.env.soldDays
    M.env.soldDays = function() end
    local rows = D.reading(M.dailySales, record(), now, span, site)
    M.env.soldDays = packedSum
    local used
    M.env.soldDays = function(...)
        local units, covered, last, oldest = packedSum(...)
        used = units ~= nil
        return units, covered, last, oldest
    end
    local sum = D.reading(M.dailySales, record(), now, span, site)
    M.env.soldDays = packedSum
    return rows, sum, used
end
'''


class PackedSumTests(unittest.TestCase):
    def test_every_kind_of_daily_row_adds_up_as_the_decoded_rows_do(self):
        run(SUMS + r'''
        -- Own sales, a row of the site, one both sources wrote, packed flags 1 to 3, sales below zero.
        local kinds = {
            {m=500,min=400,s=3}, {m=500}, {cm=500,cmin=400,s=4}, {m=500,cm=480,lm=500,ls=2,cs=7},
            {m=500,lm=500,ls=5}, {m=500,s=6,[1]=1}, {m=500,s=6,[1]=2}, {m=500,s=6,[1]=3}, {m=500,s=-1},
            {lm=500,lmin=400}, {m=500,s=1/3}, {s=2},
        }
        local checked = 0
        for i, a in ipairs(kinds) do
            for j, b in ipairs(kinds) do
                local first, second = {d=today-40+i}, {d=today-j%5}
                for k, v in pairs(a) do first[k] = v end
                for k, v in pairs(b) do second[k] = v end
                local text = D.encodeDays({first, second})
                assert(text, i .. ',' .. j)
                for _, site in ipairs({false, true}) do
                    for _, span in ipairs({1, 7, 30, 90}) do
                        local rows, sum, used = both(text, span, site)
                        assert(used == not text:find('-', 1, true), 'read from the text: ' .. text)
                        assert(same(rows, sum), text .. ' ' .. span .. ' ' .. tostring(site))
                        checked = checked + (rows and 1 or 0)
                    end
                end
            end
        end
        assert(checked > 300, tostring(checked))
        ''')

    def test_the_days_kept_after_the_rows_are_gone_count_the_same(self):
        run(SUMS + r'''
        local text = D.encodeDays({{d=today-2,m=500,s=3},{d=today,m=510,s=1}})
        for _, site in ipairs({false, true}) do
            for _, fd in ipairs({false, today - 3}) do
                -- One sale on a day the rows still hold, which must not count twice, and one before them.
                local kept = M.ringAdd(M.ringAdd(nil, today - 9, 5, 30), today - 2, 3, 30)
                local rows, sum, used = both(text, 30, site, {fd=fd or nil, localSoldDays=kept, siteSoldDays=kept})
                assert(used and same(rows, sum))
                assert((rows and rows.units) == (not site and 9 or not fd and 5 or nil), tostring(rows and rows.units))
            end
        end
        -- No text at all, and rows already open: the decoded rows answer as before.
        assert(both(nil, 30, false) == nil)
        local open = setmetatable({days={{d=today,m=500,s=4}}}, D.HISTORY_MT)
        assert(M.dailySales(open, now).units == 4)
        assert(D.reading(D.soldDays, open, today - 29, today, false) == nil)
        assert(D.soldDays(setmetatable({dz=text}, D.HISTORY_MT), today - 29, today, false) == nil,
            'outside a sweep the record is opened as before')
        ''')

    def test_a_damaged_text_adds_up_to_what_the_decoded_rows_give(self):
        run(SUMS + r'''
        local text = D.encodeDays({{d=today-3,m=8265,min=2500,s=6,[1]=1},{d=today-2,m=9405,min=9090,s=10,
            n=2,lmin=4,ls=3},{d=today-1,m=8938,min=8584,s=12},{d=today,m=7615,min=7496,s=6,cs=2}})
        for i = #D.DZ_VERSION + 2, #text do
            for _, cut in ipairs({text:sub(1, i), text:sub(1, i) .. text:sub(i + 2), text:sub(1, i) .. 'x' .. text:sub(i + 1),
                text:sub(1, i) .. ';' .. text:sub(i + 1), text:sub(1, i) .. ',' .. text:sub(i + 1)}) do
                for _, site in ipairs({false, true}) do
                    local rows, sum = both(cut, 30, site)
                    assert(same(rows, sum), cut)
                end
            end
        end
        ''')


class FoundOnceTests(unittest.TestCase):
    def test_fields_read_in_any_order_are_the_fields_that_were_packed(self):
        run(SUMS + r'''
        local z = D.Z_VERSION .. ':' .. D.encodeValue({sales={n=7}, flow={a=3}, hp=false, t='x'})
        for _, order in ipairs({{'hp','flow','sales','t','shared'}, {'t','shared','sales','hp','flow'}}) do
            local h = setmetatable({z=z}, D.HISTORY_MT)
            D.reading(function()
                for _, k in ipairs(order) do assert(same(h[k], D.decodeField(z, D.Z_VERSION, k)), k) end
            end)
        end
        ''')

    def test_a_new_text_or_none_is_not_answered_from_the_last_one(self):
        run(SUMS + r'''
        local function text(n) return D.Z_VERSION .. ':' .. D.encodeValue({flow={a=1}, hp={n=n}}) end
        local h = setmetatable({z=text(1)}, D.HISTORY_MT)
        D.reading(function() assert(h.hp.n == 1) end)
        h = setmetatable({z=text(22)}, D.HISTORY_MT)
        D.reading(function() assert(h.hp.n == 22 and h.flow.a == 1) end)
        for _, bad in ipairs({'', 'x', '9:{s2:hpn1;}', D.Z_VERSION .. ':{s2:hp'}) do
            local b = setmetatable({z=bad}, D.HISTORY_MT)
            D.reading(function() assert(b.hp == nil and b.flow == nil, bad) end)
        end
        D.reading(function() assert(setmetatable({units=1}, D.HISTORY_MT).hp == nil) end)
        ''')

    def test_lots_of_several_items_are_unpacked_once_and_not_kept_forever(self):
        run(SUMS + r'''
        local unpack, reads = M.unpackLots, 0
        M.unpackLots = function(...) reads = reads + 1; return unpack(...) end
        local function item(units) return {lots=M.packLots({100,units,0,200,1,0}), lotsAt=now, scan={at=now,market=200}} end
        local items = {}
        for i = 1, M.LOTS_KEPT do items[i] = item(i) end
        for _ = 1, 3 do
            for i, h in ipairs(items) do assert(M.listedBelow(h, 150, now) == i) end
        end
        assert(reads == M.LOTS_KEPT, tostring(reads))
        assert(M.listedBelow(item(9999), 150, now) == 9999 and M.listedBelow(items[1], 150, now) == 1)
        assert(reads == M.LOTS_KEPT + 2, 'the full list starts over')
        items[1].lots = nil
        assert(M.listedBelow(items[1], 150, now) == 0)
        ''')


if __name__ == "__main__":
    unittest.main()
