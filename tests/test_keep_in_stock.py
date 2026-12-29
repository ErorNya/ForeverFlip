"""Keep a number of a product in stock: what is missing goes into the materials window."""
import unittest

from test_addon import run
from test_classic_ui import classic
from test_crafting import CRAFT

KEEP = CRAFT + '''local UI, C, T, E = F.UI, F.Crafting, F.Trade, F.Engine
fire('TRADE_SKILL_SHOW')
local me = E.char()
local held = {}
C.have = function(id) return held[id] or 0 end
F.Advisor.others = function(id) return id == 50 and { { 'Alt', 4 } } or {} end
'''


class KeepInStockTests(unittest.TestCase):
    def test_every_place_counts_and_only_the_rest_is_crafted(self):
        run(KEEP + '''C.keep(2963, 20)
        held[50] = 3
        local now = E.clock()
        me.ownedSnapshots = { [E.scope()] = { at = now, rows = { a = { key = 'c:50', qty = 5, price = 9, expires = now + 60 },
            b = { key = 'c:50', qty = 50, price = 9, expires = now - 1 }, c = { key = 'c:12', qty = 9, price = 9, expires = now + 60 } } } }
        local list = C.restock()
        assert(#list == 1 and list[1].id == 2963 and list[1].want == 20)
        assert(list[1].have == 12 and list[1].crafts == 8, list[1].have .. ' ' .. list[1].crafts)
        held[10] = 6
        local needs = C.restockNeeds(list)
        assert(needs[10] == 10, 'two for a craft, less what is held')
        held[50] = 11
        assert(#C.restock() == 0, 'enough')
        held[50] = 0; C.keep(2963, 0)
        assert(#C.restock() == 0 and next(me.keep) == nil)''')

    def test_a_craft_of_several_units_rounds_up(self):
        run(KEEP + '''me.recipes[2963].n = 5
        C.keep(2963, 12)
        assert(C.restock()[1].crafts == 2)
        me.recipes[2963] = nil
        assert(#C.restock() == 0, 'a recipe no longer known')''')

    WINDOW = '''C.keep(2963, 9)
        F.AH.isOpen = function() return true end
        UI.show('crafting'); UI.craftSelected = nil; UI.refresh()
        assert(UI.craftShop:GetText():find('1') and UI.craftShop:IsEnabled(), UI.craftShop:GetText())
        local before = #calls
        UI.craftShop:Click()
        local w = UI.materialPopup
        assert(w:IsShown() and w.owner == 'restock' and w.items[1].key == 'c:10' and w.items[1].qty == 10)
        assert(#calls == before, 'nothing is asked or bought before the button')
        UI.craftSelected = C.rowByID(C.profits(), 2963); UI.refresh()
        assert(not UI.craftShop:GetText():find('Restock'), 'a recipe chosen: its own materials')'''

    def test_the_materials_window_opens_with_all_of_it(self):
        run(KEEP + self.WINDOW)
        classic().execute(KEEP + self.WINDOW)

    def test_the_plan_names_it(self):
        run(KEEP + '''C.keep(2963, 9); held[50] = 2
        for _, e in ipairs(F.Advisor.plan()) do
            if e.id == 'restock' then
                assert(e.count == 1 and e.items[1].note == '6/9', e.items[1].note)
                return
            end
        end
        error('not in the plan')''')

    PANEL = '''ProfessionsFrame = CreateFrame('Frame', 'ProfessionsFrame', UIParent)
        ProfessionsFrame.rightProfessionTabs = {}
        EventRegistry:TriggerEvent('ProfessionsRecipeListMixin.Event.OnRecipeSelected', { recipeID = 2963 })
        EventRegistry:TriggerEvent('ProfessionsFrame.Show')
        local w = UI.common.professionPanel
        w.keep:SetText('15'); w.keep:GetScript('OnTextChanged')(w.keep, true)
        assert(me.keep[2963] == 15)
        w.keep:SetText(''); w.keep:GetScript('OnTextChanged')(w.keep, true)
        assert(me.keep[2963] == nil)'''

    def test_the_number_is_set_beside_the_profession_window(self):
        run(KEEP + self.PANEL)
        classic().execute(KEEP + self.PANEL)


if __name__ == '__main__':
    unittest.main()
