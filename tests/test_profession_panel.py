"""The panel beside the game's profession window: cost, price, profit and what is missing."""
import unittest

from test_addon import run
from test_classic_ui import classic
from test_crafting import CRAFT

PANEL = CRAFT + '''local UI, C, Sh = F.UI, F.Crafting, F.Shopping
ProfessionsFrame = CreateFrame('Frame', 'ProfessionsFrame', UIParent); ProfessionsFrame:Hide()
ProfessionsFrame.rightProfessionTabs = {}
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

    # Frames with a place on the screen, in units of their own scale.
    PLACE = '''local at
        local function put(frame, left, right, top, scale)
            frame.GetLeft = function() return left end
            frame.GetRight = function() return right end
            frame.GetTop = function() return top end
            frame.GetEffectiveScale = function() return scale or 1 end
        end
        put(ProfessionsFrame, 16, 689, 900)
        pick(2963); open()
        local w = UI.common.professionPanel
        w.SetPoint = function(_, point, frame, corner, x, y)
            assert(frame == ProfessionsFrame); at = table.concat({ point, corner, x, y }, ' ')
        end
        local function again() close(); open(); return at end
        local function drag(left, top)
            w.head:GetScript('OnDragStart')(w.head)
            put(w, left, left + 262, top)
            at = nil; UI.common.refreshProfession(); assert(at == nil, 'under the mouse')
            w.head:GetScript('OnDragStop')(w.head)
            return at
        end'''

    def test_it_leaves_the_profession_tabs_free(self):
        code = self.PLACE + '''
        put(w, 0, 262, 0)
        assert(again() == 'TOPLEFT TOPRIGHT 4 0', at)
        local tab, other = CreateFrame('Button'), CreateFrame('Button')
        put(tab, 689, 744, 800); put(other, 689, 750, 700); other:Hide()
        ProfessionsFrame.ProfessionsOverviewTab = tab
        ProfessionsFrame.rightProfessionTabs = { other }
        assert(again() == 'TOPLEFT TOPRIGHT 59 0', at)
        other:Show(); assert(again() == 'TOPLEFT TOPRIGHT 65 0', at)
        put(ProfessionsFrame, 16, 689, 900, 0.5)
        assert(again() == 'TOPLEFT TOPRIGHT 34.5 0', 'a window of another scale: ' .. at)'''
        run(PANEL + code)
        classic().execute(PANEL + code)

    def test_it_stays_where_the_player_drags_it(self):
        code = self.PLACE + '''
        put(ProfessionsFrame, 400, 1073, 900)
        assert(drag(130, 880) == 'TOPRIGHT TOPLEFT -8 -20', at)
        assert(again() == 'TOPRIGHT TOPLEFT -8 -20', at)
        assert(drag(1140, 910) == 'TOPLEFT TOPRIGHT 67 10', at)
        assert(again() == 'TOPLEFT TOPRIGHT 67 10', at)
        put(ProfessionsFrame, 400, 1073, 900, 2)
        assert(drag(500, 1800) == 'TOPRIGHT TOPLEFT -38 0', 'a window of another scale: ' .. at)
        w.head:GetScript('OnMouseUp')(w.head, 'RightButton')
        assert(at == 'TOPLEFT TOPRIGHT 4 0' and F.db.settings.professionPanelAt == nil, at)'''
        run(PANEL + code)
        classic().execute(PANEL + code)

    AMOUNT = '''local function text(name) return w.values[name]:GetText() end
        local function type(n) w.crafts:SetText(n); w.crafts:GetScript('OnTextChanged')(w.crafts, true) end
        pick(2963); open(); w = UI.common.professionPanel
        local row = C.craftCard(2963, 1)
        assert(text('cost') == U.money(row.cost) and text('price') == U.money(row.exit))
        assert(text('profit') == UI.signed(row.profit))
        type('4')
        assert(text('cost') == U.money(4 * row.cost), text('cost'))
        assert(text('price') == '4 x ' .. U.money(row.exit), text('price'))
        assert(text('profit') == UI.signed(4 * row.profit), text('profit'))
        type(''); assert(text('cost') == U.money(row.cost), 'an empty box counts one')'''

    def test_the_numbers_follow_the_amount(self):
        code = 'local w; local U = F.Util\n' + self.AMOUNT
        run(PANEL + code)
        classic().execute(PANEL + code)

    def test_it_can_count_with_the_lowest_price_now(self):
        code = 'local w; local U = F.Util\n' + self.AMOUNT + '''
        local low, at = 700, F.Engine.clock() - 120
        UI.lowestFor = function(_, key, id) assert(key == 'c:50' and id == 50); return low, at end
        type('2'); assert(text('price') == '2 x ' .. U.money(row.exit), 'the usual price until it is switched on')
        w.lowest:SetChecked(true); w.lowest:Click()
        assert(F.db.settings.professionLowest == true)
        local left = F.Market.auctionNet(50, 'commodity', 'c:50', 700, 1) - row.cost
        assert(text('price') == '2 x ' .. U.money(700) and text('profit') == UI.signed(2 * left), text('profit'))
        assert(w.lowestLabel:GetText():find('2 min ago', 1, true), w.lowestLabel:GetText())
        low, at = nil, nil; UI.common.refreshProfession()
        assert(text('price') == '-' and text('profit') == '-', 'no price is made up')
        w.lowest:SetChecked(false); w.lowest:Click()
        assert(text('price') == '2 x ' .. U.money(row.exit) and w.lowestLabel:GetText() == 'Use the lowest price now')'''
        run(PANEL + code)
        classic().execute(PANEL + code)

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
