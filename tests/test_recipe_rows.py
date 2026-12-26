"""A tooltip and a row of Selling work out the recipes of their item, not every saved one."""

import unittest

from test_addon import run
from test_material_index import SETUP

# 40 more recipes that neither make nor use items 61 to 67.
MANY = SETUP + """
for i = 1, 40 do
    local id = 10000 + i
    addItem(id, 'Other ' .. id, 0, 'commodity')
    history['c:' .. id] = { scan = { market = 50, low = 50, at = now } }
    recipes[300 + i] = { name = 'Other ' .. i, out = 68, n = 1, r = { { id, 1 } }, learned = true }
end
local asked, buy = {}, C.buyCost
C.buyCost = function(h, id) asked[#asked + 1] = id return buy(h, id) end
local function reset() asked = {} C.kept, C.few = nil, nil F.Engine.changed() end
local function other()
    local n = 0
    for _, id in ipairs(asked) do if id > 10000 then n = n + 1 end end
    return n
end
"""


class FewRecipesTests(unittest.TestCase):
    def test_an_item_no_recipe_makes_or_uses_prices_nothing(self):
        run(MANY + """
        reset()
        assert(C.costToMake(70) == nil and #C.materialRoutes(70) == 0 and C.materialRoute(70) == nil)
        assert(#asked == 0, #asked .. ' prices were asked for')
        """)

    def test_only_the_recipes_of_the_item_are_priced(self):
        run(MANY + """
        reset()
        assert(C.costToMake(66) == 400 and #C.materialRoutes(61) == 2)
        assert(other() == 0, other() .. ' prices of other recipes were asked for')
        """)

    def test_the_answers_are_those_of_a_full_pass(self):
        run(MANY + """
        recipes[203] = { name = 'Parent', out = 69, n = 1, r = { { 66, 1 } }, learned = true }
        history['c:69'].scan.market = 15000
        local function answers()
            local out = {}
            for id = 61, 69 do
                local each, profit = C.costToMake(id)
                out[#out + 1] = id .. ':' .. tostring(each) .. '/' .. tostring(profit) .. ' ' .. indexed(id)
            end
            return table.concat(out, ' ')
        end
        reset()
        local few = answers()
        reset()
        C.profits()
        assert(few == answers(), few .. ' / ' .. answers())
        for id = 61, 64 do assert(full(id) == indexed(id), full(id) .. ' / ' .. indexed(id)) end
        assert(few:find('Parent', 1, true))
        """)

    def test_a_new_price_and_a_new_recipe_are_seen_at_once(self):
        run(MANY + """
        reset()
        assert(C.costToMake(66) == 400)
        C.rememberMerchantPrice(62, 5)
        assert(C.costToMake(66) == 305, C.costToMake(66))
        recipes[204] = { name = 'Cheap', out = 66, n = 1, r = { { 62, 1 } }, learned = true }
        F.Engine.changed()
        assert(C.costToMake(66) == 5, C.costToMake(66))
        """)


class KeptRowsTests(unittest.TestCase):
    def test_the_rows_outlive_five_seconds_while_the_spell_book_is_the_same(self):
        run(MANY + """
        reset()
        local rows = C.profits()
        now = now + 6
        assert(C.profits() == rows, 'nothing changed')
        now = now + 60
        assert(C.profits() ~= rows, 'the age of a price is looked at again within a minute')
        """)

    def test_a_spell_learned_unseen_is_noticed_after_five_seconds(self):
        run(MANY + """
        reset()
        assert(C.costToMake(67) == 100 + 400, C.costToMake(67))
        local rows = C.profits()
        F.Compat.spellKnown = function(id) return id ~= 201 end
        now = now + 6
        assert(C.profits() ~= rows and C.costToMake(67) == 100, tostring(C.costToMake(67)))
        """)

    def test_bags_gold_and_casts_leave_the_recipe_rows(self):
        run(MANY + """
        reset()
        local rows, version = C.profits(), F.Engine.version
        putBag(0, 1, 61, 5)
        fire('BAG_UPDATE', 0)
        fire('BAG_UPDATE_DELAYED')
        fire('PLAYER_MONEY')
        fire('UNIT_SPELLCAST_SUCCEEDED', 'player', 'cast', 1)
        assert(F.Engine.version > version and F.Engine.dirty, 'the pages count the bags again')
        local prices = F.Engine.prices
        F.Advisor.snapshot()
        putBag(0, 1, 61, 6)
        fire('BAG_UPDATE', 0)
        fire('BAG_UPDATE_DELAYED')
        F.Advisor.flushBags()
        assert(F.Engine.char().stock.bags[61] == 6 and F.Engine.prices == prices, 'nor does the count of the bags')
        assert(C.profits() == rows, 'no price moved')
        F.Engine.changed()
        assert(C.profits() ~= rows)
        """)

    def test_what_can_be_made_is_asked_again_once_the_bags_change(self):
        run(MANY + """
        reset()
        local plans, output = 0, 3
        C.plan = function() plans = plans + 1 return { output = output } end
        local row = C.rowByID(C.profits(), 201)
        row.value = row.value or 1
        assert(C.canMake(row) == 3 and C.canMake(row) == 3 and plans == 1, 'kept for the redraws')
        output = 8
        putBag(0, 1, 61, 5)
        fire('BAG_UPDATE', 0)
        fire('BAG_UPDATE_DELAYED')
        assert(C.rowByID(C.profits(), 201) == row and C.canMake(row) == 8, 'the materials just bought count')
        """)


if __name__ == '__main__':
    unittest.main()
