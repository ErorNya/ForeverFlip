"""The index of a house's keys by item ID: a tooltip must not read the whole price history."""

import unittest

from test_addon import run


# A house of 6,000 priced items and gear nobody has a price for, as what a character wears.
HOUSE = """
local F = ForeverFlip
local D, T = F.Data, F.Trade
local history = D.market(F.db, F.Engine.scope()).history
for id = 20001, 26000 do
    history[(id % 2 == 0 and 'c:' or 'g:') .. id .. (id % 2 == 0 and '' or ':#0')] = { scan = { at = now, market = 500 } }
end
local function worn(id)
    return { id = id, key = 'g:' .. id .. ':#0', kind = 'gear' }
end
-- Thousands of steps of the Lua machine: the same on every computer.
local function steps(fn, ...)
    local n = 0
    debug.sethook(function() n = n + 1 end, '', 1000)
    fn(...)
    debug.sethook()
    return n
end
local function frames(n)
    for _ = 1, n do now = now + 0.02 F.Engine.update(0.02) end
end
"""


class KeyIndexTests(unittest.TestCase):
    def test_gear_without_a_price_does_not_read_the_whole_history_again(self):
        run(HOUSE + """
        frames(400)
        local most = 0
        for i = 1, 5 do
            now = now + 61
            local key = 'c:' .. (30000 + i)
            history[key] = { scan = { at = now, market = 700 } }
            F.Share.historyChanged(history, key)
            F.Util.itemRevision = F.Util.itemRevision + 1
            most = math.max(most, steps(T.fallbackPrice, worn(900000 + i)))
        end
        assert(most <= 5, 'thousand steps for one item: ' .. most)
        """)

    def test_the_first_reading_is_spread_over_frames(self):
        run(HOUSE + """
        local whole = steps(D.keysOf, history)
        D.keyAdded(history)
        local t = 0
        debugprofilestop = function() t = t + 0.05 return t end
        local most = 0
        for _ = 1, 600 do most = math.max(most, steps(frames, 1)) end
        assert(steps(D.keysOf, history) == 0, 'the frames read all of it')
        assert(most < whole / 3, most .. ' thousand steps in one frame of ' .. whole)
        """)

    def test_the_first_cells_of_a_login_wait_for_the_keys(self):
        run(HOUSE + """
        local whole = steps(D.keysOf, history)
        D.keyAdded(history)
        F.Deals.clearEstimates()
        local first = steps(function() assert(F.Deals.readCellsAhead() == false, 'asked again in a second') end)
        assert(first < whole / 10, first .. ' thousand steps in the login frame of ' .. whole)
        frames(400)
        assert(not D.keysDue() and F.Deals.readCellsAhead() == true)
        """)

    def test_an_item_asked_about_before_the_reading_ends_still_gets_its_price(self):
        run(HOUSE + """
        F.db.gearEndings = { [81] = { [1] = 'axe of strength', [2] = 'axe of the owl' } }
        F.Util.endingsChanged()
        history['g:81:#1'] = { scan = { at = now, market = 2400 } }
        frames(1)
        local price, source = T.fallbackPrice({ id = 81, key = 'g:81:#2', kind = 'gear' })
        assert(price == 2400 and source == 'similar', tostring(price) .. ' ' .. tostring(source))
        """)

    def test_keys_added_and_forgotten_later_are_followed(self):
        run(HOUSE + """
        F.db.gearEndings = { [81] = { [1] = 'axe of strength', [2] = 'axe of the owl', [3] = 'axe of the bear' } }
        F.Util.endingsChanged()
        local item = { id = 81, key = 'g:81:#3', kind = 'gear' }
        frames(400)
        assert(select(2, T.fallbackPrice(item)) ~= 'similar')
        local function set(key, price)
            history[key] = price and { scan = { at = now, market = price } } or nil
            F.Share.historyChanged(history, key)
        end
        set('g:81:#1', 1000)
        assert(T.fallbackPrice(item) == 1000)
        set('g:81:#2', 3000)
        assert(T.fallbackPrice(item) == 2000)
        set('g:81:#2')
        assert(T.fallbackPrice(item) == 1000)
        -- Back again, it counts once: the middle of 1000 and 3000, not of 1000, 3000 and 3000.
        set('g:81:#2', 3000)
        assert(T.fallbackPrice(item) == 2000)
        """)

    def test_an_ending_named_later_counts_from_then_on(self):
        run(HOUSE + """
        F.db.gearEndings = { [81] = { [3] = 'axe of the bear' } }
        F.Util.endingsChanged()
        history['g:81:#1'] = { scan = { at = now, market = 1000 } }
        F.Share.historyChanged(history, 'g:81:#1')
        local item = { id = 81, key = 'g:81:#3', kind = 'gear' }
        assert(select(2, T.fallbackPrice(item)) ~= 'similar', 'its name in this language is not known')
        F.Util.learnEnding(81, 1, 'Axe of Strength')
        assert(T.fallbackPrice(item) == 1000)
        """)

    def test_the_estimates_of_gear_and_items_start_without_reading_every_key(self):
        run(HOUSE + """
        frames(900)
        local key = 'c:40000'
        history[key] = { scan = { at = now, market = 700 } }
        F.Share.historyChanged(history, key)
        local n = steps(function()
            F.Deals.siblingEstimate('g:20001:#0', now)
        end)
        -- The first 300 records are about 80; the walk over all keys before them was 70 more.
        assert(n <= 100, 'thousand steps for the first slice: ' .. n)
        """)

    def test_the_first_plain_item_of_a_session_does_not_read_the_whole_house(self):
        run(HOUSE + """
        for _, h in pairs(history) do h.scan.above = { 2, 2, 2, 2 } end
        local key = 'c:20002'
        F.Scan.last = nil
        frames(900) -- 18 seconds after the login
        local n = steps(F.Deals.peerRate, key, history[key])
        assert(n <= 5, 'thousand steps for one item: ' .. n)
        """)


if __name__ == '__main__':
    unittest.main()
