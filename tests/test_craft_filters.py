"""Crafting by profession, and without the recipes that wait for their cooldown."""

import unittest

from test_addon import run
from test_classic_ui import classic
from test_cooldowns import COOLDOWNS
from test_crafting import MaterialListTests

# A lute of carpentry (made up) and two products of alchemy and tailoring, each with a profit.
PAGE = MaterialListTests.LUTE + """
addItem(91, 'Plain Potion', 9000, 'item'); addItem(92, 'Plain Robe', 9000, 'item')
addAuction(91, 20000, 1); addAuction(92, 20000, 1); now = now + 901; F.db.lastScan = 0; fullScan()
GetProfessions = function() return 1, 2 end
GetProfessionInfo = function(i)
    if i == 1 then return 'Alchemy', nil, 200, 300, 0, 0, 171 end
    return 'Tailoring', nil, 100, 300, 0, 0, 197
end
local me = F.Engine.char()
me.recipes = {
    [8] = { name = 'Potion', out = 91, n = 1, r = { { 4470, 1 } }, line = 171 },
    [9] = { name = 'Robe', out = 92, n = 1, r = { { 4470, 1 } }, line = 197 },
    [18560] = { name = 'Mooncloth', out = 92, n = 1, r = { { 4470, 1 } }, line = 197 },
}
me.cooldowns = { [18560] = F.Engine.clock() + 7200 }
F.Engine.changed()
UI.show('crafting')
local function shown()
    local out = {}
    for _, r in ipairs(UI.craftTable.rows) do
        if r:IsShown() then out[#out + 1] = r.recipe.id end
    end
    table.sort(out)
    return table.concat(out, ' ')
end
local function pick(words)
    UI.craftFilter:Click()
    assert(UI.craftFilterMenu:IsShown(), 'the menu opens')
    for _, b in ipairs(UI.craftFilterMenu.rows) do
        if b:IsShown() and b:GetText():find(words, 1, true) then return b:Click() end
    end
    error('no ' .. words)
end
"""


def both(code):
    for name, start in (('Modern', run), ('Classic', classic)):
        with unittest.TestCase().subTest(look=name):
            start(code)


class ProfessionTests(unittest.TestCase):
    def test_the_page_shows_one_profession(self):
        both(PAGE + """F.db.settings.craftHideCooldown = false; F.Engine.changed(); UI.refresh()
        assert(shown() == '8 9 18560', shown())
        pick('Alchemy')
        assert(shown() == '8' and C.visibleCount() == 1 and not UI.craftFilterMenu:IsShown(), shown())
        assert(UI.craftFilter:GetText():find('Alchemy', 1, true), UI.craftFilter:GetText())
        pick('Tailoring'); assert(shown() == '9 18560', shown())
        pick('All professions'); assert(shown() == '8 9 18560' and C.visibleCount() == 3, shown())""")

    def test_each_character_has_a_choice_of_its_own(self):
        run(PAGE + """pick('Alchemy')
        assert(me.craftLine == 171)
        me.recipes[8] = nil; F.Engine.changed(); UI.refresh()
        assert(shown() == '9', 'a profession without recipes filters nothing: ' .. shown())""")

    def test_the_game_says_whose_recipe_it_is(self):
        run(COOLDOWNS + """T.GetProfessionInfoByRecipeID = function(id)
            if id == 2963 then return { professionID = 2911, professionName = 'Classic Tailoring', parentProfessionID = 197 } end
            return { professionID = 171, professionName = 'Alchemy' }
        end
        read()
        local r = F.Engine.char().recipes
        assert(r[2963].line == 197 and r[18560].line == 171, tostring(r[2963].line))""")

    def test_a_recipe_saved_before_is_found_in_the_recipe_list(self):
        run("""local F = ForeverFlip; local C = F.Crafting
        assert(C.lineOf(3275, { out = 1251 }) == 129, tostring(C.lineOf(3275, { out = 1251 })))
        assert(C.lineOf(999999, { out = 1251 }) == nil)""")


class CooldownTests(unittest.TestCase):
    def test_a_recipe_on_cooldown_is_left_out_until_it_is_ready(self):
        both(PAGE + """assert(shown() == '8 9' and C.visibleCount() == 2, shown())
        now = now + 7300; F.Engine.changed(); UI.refresh()
        assert(shown() == '8 9 18560' and C.visibleCount() == 3, 'ready again: ' .. shown())""")

    def test_the_menu_shows_them_with_the_time_left(self):
        both(PAGE + """pick('on cooldown')
        assert(F.db.settings.craftHideCooldown == false and shown() == '8 9 18560', shown())
        local found
        for _, r in ipairs(UI.craftTable.rows) do
            if r:IsShown() and r.recipe.id == 18560 then found = r.name:GetText() end
        end
        assert(found:find('ready in 2.0 h', 1, true), found)""")

    def test_an_empty_page_says_why(self):
        both(PAGE + """me.recipes[8], me.recipes[9] = nil, nil; F.Engine.changed(); UI.refresh()
        assert(shown() == '' and UI.craftTable.empty:GetText():find('cooldown', 1, true), UI.craftTable.empty:GetText())""")

    def test_a_craft_starts_its_cooldown(self):
        run(PAGE + """me.cooldowns = { [18560] = 0 }; F.Engine.changed(); UI.refresh()
        assert(shown() == '8 9 18560')
        C.onCast(18560)
        assert(C.waits(18560) and C.waits(18560) > 3600 and me.cooldowns[8] == nil, tostring(C.waits(18560)))""")


if __name__ == '__main__':
    unittest.main()
