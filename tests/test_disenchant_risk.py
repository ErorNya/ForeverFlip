"""A disenchant deal says before the purchase that one item can bring less than its price."""

import unittest

from test_addon import SETUP, run
from test_classic_ui import classic, clean

DEAL = r'''
local F, UI = ForeverFlip, ForeverFlip.UI
local function deal(qty)
    return { key = 'g:20', id = 20, mode = 'disenchant', qty = qty, cost = qty * 1000, exit = 1300,
        profit = qty * 200, kind = 'gear' }
end
local function joined(lines)
    local out = {}
    for _, line in ipairs(lines) do out[#out + 1] = tostring(line) end
    return table.concat(out, '|')
end
'''

CHECK = r'''
local one = joined(UI.dealDetail(deal(1), nil, nil, now))
assert(one:find('average over many disenchants', 1, true), one)
local many = joined(UI.dealDetail(deal(8), nil, nil, now))
assert(not many:find('average over many disenchants', 1, true), 'eight items come close to the average')
-- The player's own lowest result, when it is under the price, is named.
F.Disenchant.observedRange = function() return 400, 2500, 6 end
local low = joined(UI.dealDetail(deal(8), nil, nil, now))
assert(low:find('brought only', 1, true) and low:find('costs', 1, true), low)
'''


class DisenchantRiskTests(unittest.TestCase):
    def test_modern_detail_warns_before_the_purchase(self):
        run(SETUP + DEAL + CHECK)

    def test_classic_detail_warns_too(self):
        lua = classic()
        lua.execute(DEAL + CHECK)
        clean(lua)


if __name__ == "__main__":
    unittest.main()
