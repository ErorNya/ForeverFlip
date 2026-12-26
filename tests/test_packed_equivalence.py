"""Item records packed into strings (Data.packHistory) must give the player exactly what open records
give. The same simulated market is played twice: once with every record packed before each look,
once with packing switched off. Deals, their Sale chance, every item's prices, the shared scan text and
every page drawn must not tell the two apart.

Reading a packed record with pairs or rawget skips the fields stored in its strings.
See design rule 9 in docs/architecture.md."""

import unittest

from test_addon import HERE, load_lua, runtime

PLAY = '''
local F, D = ForeverFlip, ForeverFlip.Data
reported = {}
F.Engine.report = function(err) reported[#reported + 1] = tostring(err) end
F.db.settings.autoVerify = true
F.db.settings.autoScan = false
F.db.settings.sniper = true
F.db.settings.vendorMargin = 0
enableBrowse(200)
enableTimeLeft()
local packing = %(packing)s
if not packing then
    D.packHistory = function() return false end
else
    local function check(t)
        if getmetatable(t) == D.HISTORY_MT and (rawget(t, 'z') or rawget(t, 'dz')) then
            error('walking a packed item record', 3)
        end
    end
    local iterate, advance = pairs, next
    pairs = function(t) check(t); return iterate(t) end
    next = function(t, k) check(t); return advance(t, k) end
end
local function packAll()
    if not packing then
        return
    end
    for _, m in pairs(F.db.markets) do
        for _, h in pairs(type(m) == 'table' and m.history or {}) do
            if type(h) == 'table' then
                D.packHistory(h, true)
            end
        end
    end
end
local function num(v)
    return type(v) == 'number' and string.format('%%.6f', v) or tostring(v)
end
-- What the player is shown of the house, read once through the lazy records and once in place.
local function look()
    local out, now = {}, F.Engine.clock()
    local rows = {}
    -- The scan already asked for the Sale chance of some deals. Packing lets go of what was kept then, and one
    -- worked out again is seconds newer.
    F.Deals.chanceCache = {}
    for _, d in ipairs(F.Deals.list) do
        rows[#rows + 1] = table.concat({ d.key, d.mode, num(d.qty), num(d.exit), num(d.unit or d.price),
            num(d.profit), num(F.Deals.dealSaleChance(d, now)) }, '|')
    end
    table.sort(rows)
    out[#out + 1] = table.concat(rows, '\\n')
    local hist = D.market(F.db, F.Engine.scope()).history
    local keys = {}
    for k in pairs(hist) do keys[#keys + 1] = k end
    table.sort(keys)
    local function prices(k, h)
        local usual = F.Market.usual(h)
        local sale = usual and F.Deals.rateOf(k, h, usual, now, 1)
        return table.concat({ k, num(usual), num(F.Market.salePrice(h)),
            num(usual and F.Deals.saleChanceAt(k, usual, now)), num(sale and sale.perDay) }, ',')
    end
    D.reading(function()
        for _, k in ipairs(keys) do out[#out + 1] = 'in place ' .. prices(k, hist[k]) end
    end)
    packAll()
    for _, k in ipairs(keys) do out[#out + 1] = 'lazy ' .. prices(k, hist[k]) end
    packAll()
    local snap = F.Share.snapshot()
    out[#out + 1] = snap and F.Share.encode(snap) or 'no snapshot'
    return table.concat(out, '\\n')
end
sim.seed(%(seed)d)
sim.setup(12, 6, 5)
sim.list(400)
looks = {}
for tick = 1, %(ticks)d do
    sim.list(70); sim.buy(50); sim.expire()
    now = now + 901
    packAll()
    fullScan()
    packAll()
    sim.play(20)
    packAll()
    looks[#looks + 1] = look()
    sim.buyDeals(3)
    sim.play(2)
    sim.post(4)
    fire('OWNED_AUCTIONS_UPDATED')
    packAll()
    sim.drawAll()
end
'''


def play(packing, seed=11, ticks=6):
    lua = runtime()
    load_lua(lua, HERE / 'sim.lua')
    lua.execute(PLAY % dict(packing='true' if packing else 'false', seed=seed, ticks=ticks))
    g = lua.globals()
    looks = [g.looks[i] for i in range(1, len(g.looks) + 1)]
    reported = [g.reported[i] for i in range(1, len(g.reported) + 1)]
    return looks, reported


class PackedEquivalenceTests(unittest.TestCase):
    def test_packed_and_open_records_show_the_player_the_same(self):
        open_looks, open_errors = play(False)
        packed_looks, packed_errors = play(True)
        self.assertEqual(open_errors, [])
        self.assertEqual(packed_errors, [])
        self.assertEqual(len(open_looks), len(packed_looks))
        self.assertIn('|flip|', ''.join(open_looks), 'the market gave resale deals to compare')
        for tick, (a, b) in enumerate(zip(open_looks, packed_looks), 1):
            if a != b:
                for x, y in zip(a.split('\n'), b.split('\n')):
                    self.assertEqual(x, y, f'tick {tick}: open vs packed')
            self.assertEqual(a, b, f'tick {tick}')


if __name__ == '__main__':
    unittest.main()
