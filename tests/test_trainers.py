"""What a profession trainer asks: read when the trainer's window opens, used by the levelling plan."""
import unittest

from test_addon import SETUP, run
from test_classic_ui import classic, clean

# Alchemy: 7183 Elixir of Minor Defense (item 5997, no price in the shipped table), Enchanting: 7418.
TRAINER = """
local F = ForeverFlip
local P = F.Levelling
services = {}
trades = true
local tradesOnly = function() return trades end
IsTradeskillTrainer = tradesOnly
GetNumTrainerServices = function() return #services end
GetTrainerServiceInfo = function(i) return services[i].name, services[i].kind or 'available' end
GetTrainerServiceCost = function(i) return services[i].cost, false end
GetTrainerServiceSkillReq = function(i) return 'Alchemy', services[i].skill, true end
GetTrainerServiceItemLink = function(i)
    return services[i].item and '|Hitem:' .. services[i].item .. '::::::::60:::::|h[x]|h' or nil
end
UnitName = function(unit) return unit == 'npc' and 'Lilyssia' or 'Me' end
C_Spell = { GetSpellName = function(id) return ({ [7418] = 'Enchant Bracer - Minor Health' })[id] end }
"""


class TrainerTests(unittest.TestCase):
    def test_a_visit_saves_what_each_recipe_costs_and_who_teaches_it(self):
        run(SETUP + TRAINER + """
        services = { { name = 'Elixir of Minor Defense', cost = 90, skill = 1, item = 5997 },
            { name = 'Enchant Bracer - Minor Health', cost = 45, skill = 1 },
            { name = 'Journeyman Alchemist', cost = 500, skill = 50 },
            { name = 'Nothing we know', cost = 5, skill = 1, item = 999999 } }
        fire('TRAINER_SHOW')
        local t = F.db.trainers.A
        assert(t[7183].cost == 90 and t[7183].skill == 1 and t[7183].name == 'Lilyssia')
        assert(t[7418].cost == 45)
        local n = 0
        for _ in pairs(t) do n = n + 1 end
        assert(n == 2, n)
        services[1].cost = 81 -- better reputation
        fire('TRAINER_UPDATE')
        assert(F.db.trainers.A[7183].cost == 81)""")

    def test_a_class_trainer_and_a_client_without_the_calls_teach_nothing(self):
        run(SETUP + TRAINER + """
        services = { { name = 'Elixir of Minor Defense', cost = 90, skill = 1, item = 5997 } }
        trades = false
        fire('TRAINER_SHOW')
        assert(not F.db.trainers)
        IsTradeskillTrainer, GetNumTrainerServices = nil, nil
        fire('TRAINER_SHOW')
        assert(not F.db.trainers)""")

    def test_the_plan_counts_the_price_seen_and_names_the_trainer(self):
        run(SETUP + TRAINER + """
        local function plan(trained)
            return P.plan({ line = 171, skill = 1, target = 30, trained = trained,
                price = function(item) return (item == 765 or item == 2447 or item == 3371) and 1 or 90000 end })
        end
        local function step(p) for _, s in ipairs(p.steps) do if s.spell == 7183 then return s end end end
        local before = plan()
        assert(step(before) and not step(before).learn.cost and before.unknownTraining)
        local after = plan(function(spell) return spell == 7183 and { cost = 90, skill = 1, name = 'Lilyssia' } or nil end)
        assert(step(after).learn.cost == 90 and step(after).learn.name == 'Lilyssia' and not step(after).learn.pattern)
        assert(after.training >= 90)""")

    def test_a_recipe_no_list_names_a_source_for_counts_once_a_trainer_offers_it(self):
        run(SETUP + TRAINER + """
        local spell
        for _, id in ipairs(P.spells(185)) do
            local r = P.recipe(185, id)
            if r.unknown and r.learn and r.grey > r.learn + 10 and not F.Static.recipeStations[id] then spell = r end
        end
        local mine = {}
        for _, one in ipairs(spell.reagents) do mine[one[1]] = 1 end
        local function uses(trained)
            local p = P.plan({ line = 185, skill = spell.learn, target = spell.learn + 5, trained = trained,
                price = function(item) return mine[item] or 90000 end, patternPrice = function(id) return id ~= spell.spell and 1 or nil end })
            for _, s in ipairs(p.steps) do if s.spell == spell.spell then return s end end
        end
        assert(not uses())
        local s = uses(function(id) return id == spell.spell and { cost = 10, skill = spell.learn, name = 'Cook' } or nil end)
        assert(s and s.learn.cost == 10 and not s.learn.pattern)""")

    PAGE = """
        F.db.trainers = { A = { [7183] = { cost = 90, skill = 1, name = 'Lilyssia', at = now } } }
        F.Levelling.price = function(item) return (item == 765 or item == 2447 or item == 3371) and 1 or 90000 end
        UI.show('levelling')
        UI.levelling.line = 171
        UI.levelFrom:SetText('1')
        UI.levelTo:SetText('30')
        UI.levelPlan:Click()
        local step
        for _, s in ipairs(UI.levelling.plan.steps) do if s.spell == 7183 then step = s end end
        assert(step.learn.name == 'Lilyssia')
    """

    def test_the_page_names_the_trainer(self):
        run(SETUP + "local F, UI = ForeverFlip, ForeverFlip.UI" + self.PAGE + """
        UI.levelling.step = step
        UI.refresh()
        assert(UI.levelling.detail.lines.full():find('Lilyssia', 1, true), UI.levelling.detail.lines.full())""")

    def test_classic_names_the_trainer(self):
        lua = classic()
        lua.execute(self.PAGE + """
        local found
        for _, r in ipairs(UI.levelTable.rows) do
            found = found or r:IsShown() and tostring(r.name:GetText()):find('Lilyssia', 1, true)
        end
        assert(found)""")
        clean(lua)


if __name__ == "__main__":
    unittest.main()
