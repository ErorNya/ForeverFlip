"""The Buy materials window of Crafting and Levelling: a long plan scrolls inside the window instead
of running past its bottom edge, and a greyed Buy materials button says why it is greyed."""

import unittest

from test_addon import run
from test_classic_ui import classic


ITEMS = """
    local F = ForeverFlip
    local items = {}
    for i = 1, 14 do
        addItem(100 + i, 'Material ' .. i, 0, 'commodity')
        items[i] = { key = 'c:' .. (100 + i), id = 100 + i, qty = i, max = 10, total = 10 * i, name = 'Material ' .. i }
    end
"""


class MaterialPopupTests(unittest.TestCase):
    def test_a_long_plan_scrolls_inside_the_window(self):
        out = run(ITEMS + """
            local w = F.UI.showMaterialPopup('level', items, { title = 'Buy materials for Enchanting' }, function() end)
            assert(w and w:IsShown())
            local shown = 0
            for _, r in ipairs(w.rows) do
                if r:IsShown() then shown = shown + 1 end
            end
            assert(shown == 6, 'six rows fit, got ' .. shown)
            assert(w.rows[1].name:GetText() == 'Material 1')
            w.scripts.OnMouseWheel(w, -3)
            assert(w.rows[1].name:GetText() == 'Material 4', w.rows[1].name:GetText())
            w.scripts.OnMouseWheel(w, -20)
            assert(w.rows[6].name:GetText() == 'Material 14', 'the last material can be reached')
            return w.offset
        """)
        self.assertEqual(out, 8)

    def test_a_short_plan_has_no_empty_rows(self):
        run(ITEMS + """
            local w = F.UI.showMaterialPopup('craft', { items[1], items[2] }, {}, function() end)
            local shown = 0
            for _, r in ipairs(w.rows) do
                if r:IsShown() then shown = shown + 1 end
            end
            assert(shown == 2)
        """)

    def test_switches_amounts_allowance_and_order_shape_the_classic_run(self):
        out = classic().execute(ITEMS + """
            F.AH.isOpen = function() return true end
            local got
            local w = F.UI.showMaterialPopup('level', { items[1], items[2], items[3] }, {}, function(apply)
                got = apply({ items[1], items[2], items[3] })
            end)
            w.rows[2].pick:SetChecked(false); w.rows[2].pick.scripts.OnClick(w.rows[2].pick)
            w.rows[3].qty:SetText('7'); w.rows[3].qty.scripts.OnTextChanged(w.rows[3].qty, true)
            w.padSeg.buttons[3]:Click()
            w.orderSeg.buttons[3]:Click()
            assert(not w.all:GetChecked(), 'one material is switched off')
            w.confirm:Click()
            assert(#got == 2, 'the switched-off material stays out')
            assert(got[1].id == 103 and got[1].qty == 7 and got[1].max == 13, 'dearest first, 7 at +25%')
            assert(got[2].id == 101 and got[2].qty == 1 and got[2].max == 13)
            assert(F.db.settings.materialPricePad == 0.25 and F.db.settings.materialOrder == 'dear', 'remembered')
            return got[1].total
        """)
        self.assertEqual(out, 88)

    def test_the_modern_window_buys_at_the_plan_price_and_asks_nothing_else(self):
        run(ITEMS + """
            F.AH.isOpen = function() return true end
            F.db.settings.materialPricePad, F.db.settings.materialOrder = 0.25, 'dear'
            local got
            local w = F.UI.showMaterialPopup('level', { items[1], items[2], items[3] }, {}, function(apply)
                got = apply({ items[1], items[2], items[3] })
            end)
            assert(not w.padSeg and not w.orderSeg, 'no price limit and no order to choose')
            w.rows[2].pick:SetChecked(false); w.rows[2].pick.scripts.OnClick(w.rows[2].pick)
            w.rows[3].qty:SetText('7'); w.rows[3].qty.scripts.OnTextChanged(w.rows[3].qty, true)
            w.confirm:Click()
            assert(#got == 2 and got[1].id == 101 and got[2].id == 103, 'in the order of the list')
            assert(got[2].qty == 7 and got[2].max == 10 and got[2].total == 70, 'what Classic saved does not count here')
        """)

    def test_the_window_is_as_tall_as_its_plan_and_keeps_the_height_while_the_number_changes(self):
        run(ITEMS + """
            local options = { title = 'Bag', quantity = 3 }
            local w = F.UI.showMaterialPopup('craft', { items[1] }, options, function() end)
            local height
            w.SetHeight = function(_, h) height = h end
            w.updateItems({ items[1] }, { quantity = 2 })
            local small = height
            w.updateItems({ items[1], items[2], items[3], items[4] }, { quantity = 4 })
            local tall = height
            assert(tall > small)
            w.updateItems({ items[1] }, { quantity = 1 })
            assert(height == tall, 'the buttons stay under the pointer')
            w = F.UI.showMaterialPopup('craft', { items[1] }, { title = 'Potion', quantity = 1 }, function() end)
            assert(height == small, 'another product starts at its own height')
        """)

    def test_max_fills_in_the_most_that_pays(self):
        run(ITEMS + """
            local most, asked = 12, nil
            local w = F.UI.showMaterialPopup('craft', { items[1] }, { title = 'Bag', quantity = 3,
                most = function() return most end, onQuantity = function(n) asked = n end }, function() end)
            assert(w.steps.most:IsEnabled())
            w.steps.most:Click()
            assert(asked == 12 and w.quantity:GetText() == '12')
            IsShiftKeyDown = function() return true end
            w.steps[1]:Click()
            assert(asked == 22, tostring(asked))
            most = nil
            w.syncRun()
            assert(not w.steps.most:IsEnabled(), 'nothing pays')
        """)

    def test_a_price_that_rose_is_shown_before_the_click(self):
        run(ITEMS + """
            F.AH.isOpen = function() return true end
            local w = F.UI.showMaterialPopup('level', { items[2], items[3] }, {}, function() end)
            local a = { key = 'c:102', id = 102, qty = 2, max = 10, total = 20, budget = 20, name = 'Material 2',
                deal = { qty = 2, cost = 34 } }
            local b = { key = 'c:103', id = 103, qty = 3, max = 10, total = 30, budget = 30, name = 'Material 3' }
            F.UI.materialRun = { owner = 'level', i = 1, items = { a, b } }
            w.syncRun()
            assert(w.rows[1].status:GetText():find('price rose'), w.rows[1].status:GetText())
            assert(w.rows[1].total:GetText() == F.Util.money(34), w.rows[1].total:GetText())
            assert(w.sums[1].value:GetText() == F.Util.money(64), w.sums[1].value:GetText())
            assert(w.status:GetText():find('1 / 2', 1, true) and w.status:GetText():find('planned'), w.status:GetText())
            assert(w.cancel:GetText() == 'Stop buying')
        """)

    def test_the_window_reads_as_the_main_tables(self):
        run(ITEMS + """
            local w = F.UI.showMaterialPopup('level', { items[1], items[2] }, {}, function() end)
            -- Rows carry the item rim and the selected wash; Status shows only while a run fills it.
            assert(rawget(w.rows[1], 'rim'), 'rim')
            assert(not w.rows[1].selected:IsShown(), 'not selected')
            assert(not w.statusHead:IsShown(), 'status head hidden')
            assert(not w.rows[1].status:IsShown(), 'status hidden')
            w.showStatus(true)
            assert(w.statusHead:IsShown() and w.rows[1].status:IsShown())
            -- What the plan costs and the gold in the bags.
            for i, label in ipairs({ 'Total', 'You have' }) do
                assert(w.sums[i].label:GetText() == label and w.sums[i].value:GetText() ~= '', label)
            end
        """)

    def test_a_greyed_buy_materials_says_why(self):
        run("""
            local F = ForeverFlip
            local UI = F.UI
            local button, stop = CreateFrame('Button'), CreateFrame('Button')
            F.AH.isOpen = function() return false end
            UI.common.materialButton('craft', button, stop, true)
            assert(not button:IsEnabled())
            assert(button.ffDisabledWhy == 'Open the auction house to buy materials.')
            F.AH.isOpen = function() return true end
            UI.common.materialButton('craft', button, stop, false)
            assert(button.ffDisabledWhy == 'Nothing to buy for this plan.')
            UI.common.materialButton('craft', button, stop, false, 'You have not learned this recipe.')
            assert(button.ffDisabledWhy == 'You have not learned this recipe.')
            UI.common.materialButton('craft', button, stop, true)
            assert(button:IsEnabled() and not rawget(button, 'ffDisabledWhy'))
        """)


if __name__ == "__main__":
    unittest.main()
