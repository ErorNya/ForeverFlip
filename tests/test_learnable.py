"""Advisor, To learn: the recipes a character can learn now, by what a craft of each brings."""
import unittest

from test_addon import SETUP, run
from test_classic_ui import classic

LEARN = """local F = ForeverFlip
local P, C, A = F.Levelling, F.Crafting, F.Advisor
C.professions = function() return { { name = 'Alchemy', line = 171, rank = 60, maxRank = 75 } } end
local known = {}
F.Compat.spellKnown = function(id) return known[id] == true end
F.AH.keyFor = function(id) return 'c:' .. id end
C.buyCost = function(_, id) return 10, 'auction' end
F.Deals.sellPriceOf = function() return 5000 end
F.db.trainers = { A = {} }
"""


class LearnableTests(unittest.TestCase):
    def test_only_what_can_be_learned_now_is_listed(self):
        run(SETUP + LEARN + """local list = P.learnable()
        assert(#list > 3, #list)
        local seen, last = {}, math.huge
        for _, e in ipairs(list) do
            local r = P.recipe(171, e.spell)
            seen[e.spell] = e
            assert(r.learn <= 60 and r.item > 0 and e.cost and e.profit > 0 and e.profit <= last, e.spell)
            assert(e.crafts == math.ceil(e.cost / e.profit), e.crafts)
            last = e.profit
        end
        local first = list[1].spell
        known[first] = true
        for _, e in ipairs(P.learnable()) do assert(e.spell ~= first, 'learned already') end
        C.buyCost = function() return 90000, 'auction' end
        assert(#P.learnable() == 0, 'nothing to earn')
        C.professions = function() return {} end
        assert(#P.learnable() == 0)""")

    def test_a_visited_trainer_gives_his_price_and_name(self):
        run(SETUP + LEARN + """local spell
        for _, e in ipairs(P.learnable()) do if P.recipe(171, e.spell).trainer then spell = e.spell end end
        F.db.trainers.A[spell] = { cost = 90, skill = 1, name = 'Lilyssia', at = 1 }
        local function find() for _, e in ipairs(P.learnable()) do if e.spell == spell then return e end end end
        assert(find().cost == 90 and find().from == 'Lilyssia')
        F.db.trainers.A[spell].skill = 61
        assert(not find(), 'this trainer asks for more skill')""")

    def test_a_recipe_from_an_item_costs_the_cheapest_one_on_sale(self):
        run(SETUP + LEARN + """for _, e in ipairs(P.learnable()) do
            local r, p = P.recipe(171, e.spell), P.pattern(171, e.spell)
            if not r.trainer then
                assert(p and e.item == p.items[1] and e.cost == 10, e.spell)
                return
            end
        end
        error('no recipe from an item in the list')""")

    def test_a_dish_for_the_oven_waits_until_the_cook_can_build_one(self):
        run(SETUP + LEARN + """C.professions = function() return { { name = 'Cooking', line = 185, rank = 300, maxRank = 300 } } end
        local oven = 1263067
        local function dishes()
            local n = 0
            for _, e in ipairs(P.learnable()) do n = n + (F.Static.recipeStations[e.spell] == oven and 1 or 0) end
            return n
        end
        assert(#P.learnable() > 0 and dishes() == 0, 'no oven yet')
        known[oven] = true
        assert(dishes() > 5, dishes())""")

    def test_both_windows_show_the_list(self):
        code = """local UI = F.UI
        UI.show('advisor:learn'); UI.refresh()
        local t, list = UI.advisorTables.learn, P.learnable()
        assert(UI.advisorView == 'learn' and t.rows[1]:IsVisible())
        assert(t.rows[1].name:GetText():find('%S') and t.rows[1].cols[3]:GetText():find('%d'))
        assert(t.rows[1].cols[4]:GetText() ~= '')
        assert(t.rows[1].cols[5]:GetText():match('^%d+$'), 'the column says it counts crafts')
        assert(A.hideRow('learn', list[1]))
        A.cache.learnable = nil
        assert(#A.visible('learn', P.learnable()) == #list - 1, 'a recipe not wanted can be hidden')
        C.professions = function() return {} end
        A.cache.learnable = nil
        UI.refresh()
        assert(not t.rows[1]:IsShown() and t.empty:IsShown())
        assert(t.empty:GetText():find('full scan'))
        F.AH.isRetail = function() return true end
        UI.refresh()
        assert(t.empty:GetText():find('WoW Forever only'), t.empty:GetText())"""
        run(SETUP + LEARN + code)
        classic().execute(LEARN + code)


if __name__ == '__main__':
    unittest.main()
