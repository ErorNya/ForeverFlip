"""The Buy materials window of Crafting and Levelling: a long plan scrolls inside the window instead
of running past its bottom edge, and a greyed Buy materials button says why it is greyed."""

import unittest

from test_addon import run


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

    def test_switches_amounts_allowance_and_order_shape_the_run(self):
        out = run(ITEMS + """
            F.AH.isOpen = function() return true end
            local got
            local w = F.UI.showMaterialPopup('level', { items[1], items[2], items[3] }, {}, function(apply)
                got = apply({ items[1], items[2], items[3] })
            end)
            w.rows[2].pick:SetChecked(false); w.rows[2].pick.scripts.OnClick(w.rows[2].pick)
            w.rows[3].qty:SetText('7'); w.rows[3].qty.scripts.OnTextChanged(w.rows[3].qty, true)
            w.padSeg.buttons[3]:Click()
            w.orderSeg.buttons[3]:Click()
            assert(w.status:GetText() == 'Next purchase · Material 3', w.status:GetText())
            assert(not w.all:GetChecked(), 'one material is switched off')
            w.confirm:Click()
            assert(#got == 2, 'the switched-off material stays out')
            assert(got[1].id == 103 and got[1].qty == 7 and got[1].max == 13, 'dearest first, 7 at +25%')
            assert(got[2].id == 101 and got[2].qty == 1 and got[2].max == 13)
            assert(F.db.settings.materialPricePad == 0.25 and F.db.settings.materialOrder == 'dear', 'remembered')
            return got[1].total
        """)
        self.assertEqual(out, 88)

    def test_the_window_reads_as_the_main_tables(self):
        run(ITEMS + """
            local w = F.UI.showMaterialPopup('level', { items[1], items[2] }, {}, function() end)
            -- The chosen allowance and order stand out from the other choices.
            assert(w.padSeg.buttons[1].chosen and not w.padSeg.buttons[2].chosen)
            w.orderSeg.buttons[2]:Click()
            assert(w.orderSeg.buttons[2].chosen and not w.orderSeg.buttons[1].chosen, 'order 1 plain')
            -- Rows carry the item rim and the selected wash; Status shows only while a run fills it.
            assert(rawget(w.rows[1], 'rim'), 'rim')
            assert(not w.rows[1].selected:IsShown(), 'not selected')
            assert(not w.statusHead:IsShown(), 'status head hidden')
            assert(not w.rows[1].status:IsShown(), 'status hidden')
            w.showStatus(true)
            assert(w.statusHead:IsShown() and w.rows[1].status:IsShown())
            -- What the plan costs, its most with the allowance, and the gold in the bags.
            for i, label in ipairs({ 'Total', 'Maximum', 'Available' }) do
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
