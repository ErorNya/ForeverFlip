"""Random orders of what a player does: scan, buy, post, cancel, take mail, /reload, change house.

The long sessions of test_simulation.py always do these in the same order. Here the order is random, the
books are checked after every step, and a failing order is cut down to the few steps that still fail.
More orders: FF_ORDERS=200 python -m unittest discover -s tests -p test_action_order.py
"""

import collections
import os
import random
import unittest

from test_addon import load_lua, runtime, toc_files
from test_simulation import HERE

STEPS = {
    'scan': 'if not sim.scanned or now - sim.scanned > 901 then sim.scanned = now; fullScan() end; sim.play(3)',
    'buy': 'sim.buyDeals(3); sim.play(1)',
    'post': 'sim.post(3)',
    'cancel': """
        local a = owned[sim.rand(1, math.max(1, #owned))]
        for _, mine in ipairs(ForeverFlip.AH.owned()) do
            if a and mine.auctionID == a.auctionID then ForeverFlip.Trade.cancelClick(mine) end
        end
        sim.play(1)""",
    'mail': 'sim.mail()',
    'merchant': """
        MerchantFrame:Show(); fire('MERCHANT_SHOW')
        ForeverFlip.Trade.sellAllToVendor()
        for i = 1, 100 do if not ForeverFlip.Trade.sellingToVendor() then break end run(0.1) end
        MerchantFrame:Hide(); fire('MERCHANT_CLOSED')""",
    'market': 'sim.list(60); sim.buy(sim.rand(0, 40)); sim.expire(); now = now + 1800',
    'house': "sim.switchHouse(sim.house == 'Alliance' and 'Neutral' or 'Alliance')",
    'reload': 'reloadAddon()',
}
WEIGHTS = {'scan': 4, 'buy': 4, 'post': 4, 'cancel': 2, 'mail': 2, 'merchant': 1, 'market': 4, 'house': 1, 'reload': 1}

SETUP = """
reported = {}
local function listen()
    ForeverFlip.Engine.report = function(err) reported[#reported + 1] = tostring(err) end
    ForeverFlip.Engine.detectHouse = function() return sim.house end
end
listen()
enableBrowse(200)
enableTimeLeft()
sim.seed(%d)
sim.setup(8, 4, 3)
sim.list(400)
local s = ForeverFlip.db.settings
s.autoVerify, s.autoScan, s.sniper, s.vendorMargin = true, false, true, 0
-- Resales need a price history first.
for _ = 1, 4 do sim.list(80); sim.buy(60); now = now + 1000; fullScan() end
sim.scanned = now

-- What the game writes and reads back: plain tables, without links between them.
local function saved(v)
    if type(v) ~= 'table' then return v end
    local out = {}
    for k, item in pairs(v) do out[k] = saved(item) end
    return out
end
function reloadAddon()
    fire('AUCTION_HOUSE_CLOSED')
    fire('PLAYER_LOGOUT')
    ForeverFlipData, ForeverFlipRaw = saved(ForeverFlipData), saved(ForeverFlipRaw)
    tooltipCalls = {}
    loadAddon()
    fire('ADDON_LOADED', 'ForeverFlip')
    listen()
    ForeverFlip.Util.coins = false
    fire('AUCTION_HOUSE_SHOW')
    ForeverFlip.UI.frame:Show()
end
"""


def play(seed, order, seen=None):
    """The first broken step of an order as (its number, what broke), or None."""
    lua = runtime()
    load_lua(lua, HERE / 'sim.lua')

    def load():
        for path in toc_files():
            load_lua(lua, path)

    lua.globals().loadAddon = load
    lua.execute(SETUP % seed)
    for number, step in enumerate(order):
        try:
            lua.execute(STEPS[step])
            lua.execute("""
                fire('OWNED_AUCTIONS_UPDATED')
                for i = #owned, 1, -1 do if owned[i].status == 1 then table.remove(owned, i) end end
                broken = sim.check()
                for _, err in ipairs(reported) do broken[#broken + 1] = err end
            """)
        except Exception as error:
            return number, f'{type(error).__name__}: {error}'
        if len(lua.globals().broken):
            return number, '; '.join(lua.globals().broken.values())
    if seen is not None:
        for name in ('bought', 'posted', 'sold', 'expired', 'cancelled'):
            seen[name] += lua.globals().sim[name]
    return None


def shortest(seed, order):
    """The order without the steps the failure does not need."""
    found = play(seed, order)
    order = order[:found[0] + 1]
    at = 0
    while at < len(order):
        shorter = order[:at] + order[at + 1:]
        again = play(seed, shorter)
        if again:
            order, found = shorter[:again[0] + 1], again
        else:
            at += 1
    return order, found[1]


class ActionOrderTests(unittest.TestCase):
    def test_the_books_hold_in_any_order(self):
        seen = collections.Counter()
        for seed in range(1, int(os.environ.get('FF_ORDERS', 20)) + 1):
            chance = random.Random(seed)
            order = ['scan'] + chance.choices(list(WEIGHTS), list(WEIGHTS.values()), k=40)
            if play(seed, order, seen):
                steps, broken = shortest(seed, order)
                self.fail(f'seed {seed}, {" > ".join(steps)}: {broken}')
        for name in ('bought', 'posted', 'sold', 'expired', 'cancelled'):
            self.assertGreater(seen[name], 0, f'no order had anything {name}')


if __name__ == '__main__':
    unittest.main()
