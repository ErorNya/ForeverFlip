"""The panel beside the game's profession window: cost, price, profit and what is missing."""
import unittest

from test_addon import run
from test_classic_ui import classic
from test_crafting import CRAFT

PANEL = CRAFT + '''local UI, C, Sh = F.UI, F.Crafting, F.Shopping
ProfessionsFrame = CreateFrame('Frame', 'ProfessionsFrame', UIParent); ProfessionsFrame:Hide()
local function pick(id) EventRegistry:TriggerEvent('ProfessionsRecipeListMixin.Event.OnRecipeSelected', { recipeID = id }) end
local function open() ProfessionsFrame:Show(); EventRegistry:TriggerEvent('ProfessionsFrame.Show') end
local function close() ProfessionsFrame:Hide(); EventRegistry:TriggerEvent('ProfessionsFrame.Hide') end
local function shown() return UI.common.professionPanel ~= nil and UI.common.professionPanel:IsVisible() end
fire('TRADE_SKILL_SHOW')
'''


class ProfessionPanelTests(unittest.TestCase):
    def test_a_craft_says_what_is_missing(self):
        run(PANEL + '''local row = C.craftCard(2963, 3)
        assert(row.profit == C.profits()[1].profit and row.cost == C.profits()[1].cost)
        assert(#row.short == 1 and row.short[1].key == 'c:10' and row.short[1].qty == 6 and row.lacks == 1)
        C.have = function(id) return id == 10 and 5 or 0 end
        assert(C.craftCard(2963, 3).short[1].qty == 1)
        assert(C.craftCard(2963, 2).lacks == 0 and #C.craftCard(2963, 2).short == 0)
        assert(C.craftCard(999, 1) == nil, 'a recipe not read yet')''')

    def test_missing_materials_join_the_shopping_list(self):
        run(PANEL + '''local row = C.craftCard(2963, 3)
        local listed, merchant = C.addMissing(row)
        assert(listed == 1 and merchant == 0 and Sh.saved('c:10').qty == 6 and Sh.saved('c:10').max == row.short[1].max)
        Sh.add('c:10', 777, 2, 'Linen')
        C.addMissing(row)
        assert(Sh.saved('c:10').max == 777 and Sh.saved('c:10').qty == 6, 'the price the player set stays')
        Sh.add('c:10', 777, nil, 'Linen'); C.addMissing(row)
        assert(Sh.saved('c:10').qty == nil, 'any number stays any number')
        Sh.remove('c:10'); C.rememberMerchantPrice(10, 1)
        listed, merchant = C.addMissing(C.craftCard(2963, 3))
        assert(listed == 1 and merchant == 1 and Sh.saved('c:10').qty == 6, listed .. ' ' .. merchant)''')

    def test_a_merchant_offers_what_he_sells_of_it(self):
        run(PANEL + '''local V = F.Merchant
        F.Engine.wallet = function() return 100000 end
        C.rememberMerchantPrice(10, 8)
        C.addMissing(C.craftCard(2963, 3))
        local function offer(price)
            merchantItems = { { id = 10, price = price } }
            for _, o in ipairs(V.offers()) do if o.shop then return o.qty end end
        end
        assert(offer(8) == 6, 'where the price was seen')
        assert(offer(10) == 6, 'a merchant without the discount of a reputation')
        assert(offer(11) == nil, 'dearer than any discount explains')''')

    WINDOW = '''assert(not shown())
        pick(2963); assert(not shown(), 'the window is closed')
        open(); assert(shown(), 'beside the window')
        local w = UI.common.professionPanel
        assert(w.anchors[1] == ProfessionsFrame)
        assert(w.title:GetText():find('Bolt') and w.values.cost:GetText() ~= '' and w.values.profit:GetText() ~= '')
        w.crafts:SetText('3'); w.crafts:GetScript('OnTextChanged')(w.crafts, true)
        w.add:Click()
        assert(Sh.saved('c:10').qty == 6 and w.note:GetText():find('1'), w.note:GetText())
        pick(12345); assert(not shown(), 'an enchant or a recipe without a product')
        pick(2963); assert(shown())
        w.close:Click(); assert(not shown())
        pick(2963); assert(not shown(), 'closed until the window opens again')
        close(); open(); assert(shown())
        close(); assert(not shown())
        F.db.settings.professionPanel = false
        open(); assert(not shown(), 'switched off')'''

    def test_it_stands_beside_the_window_in_every_look(self):
        run(PANEL + self.WINDOW)
        classic().execute(PANEL + self.WINDOW)

    ALWAYS = '''pick(2963); open()
        local w = UI.common.professionPanel
        assert(w.always:GetChecked(), 'on until the player says otherwise')
        w.always:SetChecked(false); w.always:Click()
        assert(F.db.settings.professionPanel == false, 'the same switch as in Settings')
        pick(2963); assert(shown() and not w.always:GetChecked(), 'a click by mistake can be taken back')
        close(); open(); assert(not shown(), 'gone from the next visit on')
        pick(2963); assert(not shown())
        F.db.settings.professionPanel = true
        close(); open(); assert(shown() and w.always:GetChecked())'''

    def test_the_panel_can_be_switched_off_where_it_stands(self):
        run(PANEL + self.ALWAYS)
        classic().execute(PANEL + self.ALWAYS)

    def test_the_switch_is_in_settings(self):
        code = '''UI.show('settings:tooltips')
        for _, b in ipairs(UI.settingFrames.tooltips.optionBoxes) do
            if b.setting == 'professionPanel' then
                assert(b:GetChecked()); b:SetChecked(false); b:Click()
                assert(F.db.settings.professionPanel == false)
                return
            end
        end
        error('no switch')'''
        run(PANEL + code)
        classic().execute(PANEL + code)


if __name__ == '__main__':
    unittest.main()
