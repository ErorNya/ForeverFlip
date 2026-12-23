"""An hourly price update edits an item's packed text in place, with the result the plain way gives."""

import time
import unittest

from test_addon import run

# The plain way: every slot of the ring read as a number and written again.
RINGS = r"""
local M = ForeverFlip.Market
local seed = 11
local function rnd(n) seed = seed * 16807 % 2147483647 return seed % n + 1 end
local function plain(text, slot, offsets, size)
    local last, held, n = nil, {}, 0
    if text then
        last = tonumber(text:match('^(%d+):'))
        for piece in (text:match(':(.*)$') .. ','):gmatch('([^,]*),') do n = n + 1 held[n] = piece end
    end
    local top, out = math.max(last or slot, slot), {}
    for s = top - size + 1, top do
        local v = offsets[slot - s]
        if v == nil and last and s <= last then v = held[s - last + n] end
        out[#out + 1] = tostring(v or '')
    end
    return top .. ':' .. table.concat(out, ',')
end
for _ = 1, 4000 do
    local size = rnd(2) == 1 and 24 or 30
    local t = {}
    for i = 1, rnd(8) == 1 and rnd(size) or size do t[i] = rnd(4) == 1 and '' or tostring(rnd(1e6)) end
    local text = rnd(20) > 1 and 5000 + rnd(3) .. ':' .. table.concat(t, ',') or nil
    local offsets = {}
    for _ = 1, rnd(4) do offsets[rnd(rnd(6) == 1 and 30 or 4) - 1] = rnd(1e6) end
    local slot = 4998 + rnd(rnd(9) == 1 and 45 or 7)
    local want, got = plain(text, slot, offsets, size), M.ringMerge(text, slot, offsets, size)
    assert(got == want, tostring(text) .. ' at ' .. slot .. '\n' .. got .. '\n' .. want)
end
"""

WALK = r"""
local D = ForeverFlip.Data
local function set(text)
    local h = setmetatable({z = text}, D.HISTORY_MT)
    return D.setCold(h, 'community', {s = 5}), rawget(h, 'z')
end
local hours = 's2:hp{s1:f{n1;n0.75;n2;n1.25;n3;n0.5;n4;n1.5;n5;n1;n6;n0.25;}}'
local ok, z = set('1:{' .. hours .. 's9:community{s1:sn9;}}')
assert(ok and z == '1:{' .. hours .. 's9:community{s1:sn5;}}', z)
-- A key without its value, a number that is none, and one past what a number holds.
for _, bad in ipairs({
    's2:hp{s1:f{n1;n0.75;n2;n1.25;n3;n0.5;n4;n1.5;n5;}}',
    's2:hp{s1:f{n1;n0.75;n2;n1.25;n3;n0.5;n4;n1.5.5;}}',
    's2:hp{s1:f{n1;n-;}}',
    's2:hp{s1:f{n1;n' .. ('9'):rep(400) .. ';}}',
    's2:hp{s1:f{n1;s9:short;}}',
}) do
    local text = '1:{' .. bad .. 's9:community{s1:sn9;}}'
    ok, z = set(text)
    assert(not ok and z == text, bad)
end
"""


class TextUpdateTests(unittest.TestCase):
    def test_a_ring_updated_in_place_reads_as_one_written_again(self):
        run(RINGS)

    def test_the_walk_over_packed_tables_still_refuses_broken_ones(self):
        run(WALK)

    def test_a_row_of_long_numbers_does_not_hold_the_client(self):
        # Eight ten-digit times in a row once cost every way to split their digits: seconds an item.
        start = time.perf_counter()
        run(r"""
        local times = {}
        for i = 1, 40 do times[i] = 'n179791572' .. i % 10 .. ';' end
        local text = '1:{s5:sales{' .. table.concat(times) .. '}s9:community{s1:sn9;}}'
        for _ = 1, 50 do
            local h = setmetatable({z = text}, ForeverFlip.Data.HISTORY_MT)
            assert(ForeverFlip.Data.setCold(h, 'community', {s = 5}))
        end
        """)
        self.assertLess(time.perf_counter() - start, 5)


if __name__ == "__main__":
    unittest.main()
