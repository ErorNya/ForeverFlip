"""Crafts with a cooldown: when each is ready again on every character, and what the next one brings."""
import unittest

from test_addon import run
from test_classic_ui import classic
from test_crafting import CRAFT

COOLDOWNS = CRAFT + '''local C, A, T = F.Crafting, F.Advisor, C_TradeSkillUI
addItem(52, 'Mooncloth', 100, 'commodity'); addItem(53, 'Gold Bar', 100, 'commodity')
local me = F.Engine.owner()
local out, left = { [2963] = 50, [18560] = 52, [11479] = 53, [17187] = 52 }, {}
T.GetAllRecipeIDs = function() return { 2963, 18560, 11479, 17187 } end
T.GetRecipeInfo = function(id) return { recipeID = id, learned = id ~= 17187 } end
T.GetRecipeSchematic = function(id) return { name = 'Recipe ' .. id, outputItemID = out[id], quantityMin = 1,
    reagentSlotSchematics = { { required = true, quantityRequired = 1, reagents = { { itemID = 10 } } } } } end
T.GetRecipeCooldown = function(id)
    local l = left[id]
    if type(l) == 'table' then return l[1], false, l[2], l[3] end
    return l, false, 0, 0
end
local worth = { [50] = 900, [52] = 5000, [53] = 3000 }
F.Deals.sellPriceOf = function(key) return worth[F.Util.parseKey(key).id] end
F.AH.keyFor = function(id) return 'c:' .. id end
local function read() run(3); fire('TRADE_SKILL_SHOW') end
local function saved() return F.Data.char(F.db, me).cooldowns end
local function line()
    for _, a in ipairs(A.plan()) do if a.id == 'cooldown' then return a end end
end
'''


class CooldownTests(unittest.TestCase):
    def test_the_time_a_craft_is_ready_is_saved(self):
        run(COOLDOWNS + '''read()
        assert(saved()[18560] == 0 and saved()[11479] == 0, 'learned, has a cooldown, never seen running')
        assert(saved()[2963] == nil and saved()[17187] == nil, 'no cooldown; not learned')
        left[18560] = 3600.4; read()
        assert(math.abs(saved()[18560] - F.Engine.clock() - 3600) <= 1, saved()[18560])
        left[2963] = 60; read()
        assert(saved()[2963], 'a cooldown the tables do not know is learned from the game')
        local was = saved()[18560]
        left[18560] = nil; read()
        assert(saved()[18560] <= F.Engine.clock() and was, 'the game says it is ready')
        left[11479] = { 500, 1, 2 }; read()
        assert(saved()[11479] == 0, 'a charge is left')''')

    def test_recipes_that_wait_together_are_one_craft(self):
        run(COOLDOWNS + '''left[18560], left[11479] = 3600, 3600; read()
        local list = C.cooldowns()
        assert(#list == 1 and list[1].id == 18560 and list[1].left > 3590, #list)
        assert(list[1].profit > 0 and list[1].who == nil, 'the best of them')
        left[11479] = 100; read()
        assert(#C.cooldowns() == 2 and C.cooldowns()[1].id == 11479, 'the first to be ready stands first')''')

    def test_the_plan_names_every_character_and_counts_only_what_is_ready(self):
        run(COOLDOWNS + '''read()
        local alt = F.Data.char(F.db, F.Engine.realmName() .. '-Crafter')
        alt.recipes = { [18560] = { name = 'Mooncloth', out = 52, n = 1, r = { { 10, 1 } } } }
        alt.cooldowns = { [18560] = F.Engine.clock() + 7200 }
        local far = F.Data.char(F.db, 'Another Realm-Far')
        far.recipes, far.cooldowns = alt.recipes, { [18560] = 0 }
        local a = line()
        assert(a and a.count == 1 and a.gold > 0 and #a.items == 2, a and #a.items)
        assert(a.items[1].name == 'Recipe 18560' and a.items[1].gold == a.gold)
        assert(a.items[2].name == 'Mooncloth, Crafter' and a.items[2].left == 7200, a.items[2].left)
        alt.cooldowns[18560] = F.Engine.clock() - 5
        assert(line().count == 2, 'his is ready too')
        alt.profile = { faction = 'Horde' }
        assert(line().count == 1, 'his craft sells at the other auction house')
        alt.profile = nil
        C.buyCost = function() return 90000, 'auction' end
        assert(line() == nil, 'nothing to earn')''')

    def test_the_row_leads_to_crafting_in_both_windows(self):
        code = '''read(); F.Engine.changed()
        local UI = F.UI
        F.Deals.list = {}
        UI.show('advisor:plan'); UI.refresh()
        local row
        for _, r in ipairs(UI.advisorTables.plan.rows) do if r:IsShown() and r.action == 'cooldown' then row = r end end
        assert(row and row.name:GetText():find('cooldown'), 'the plan has the line')
        row:Click()
        assert(UI.craftTable.rows[1]:IsVisible(), 'the Crafting page')
        assert(UI.common.planValue({ left = 7200 }) == 'ready in 2.0 h')'''
        run(COOLDOWNS + code)
        classic().execute(COOLDOWNS + code)


if __name__ == '__main__':
    unittest.main()
