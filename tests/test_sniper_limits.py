"""The sniper's own limits: the price of a unit, the units on sale and the kinds of items."""
import unittest

from test_addon import SETUP, run
from test_classic_ui import classic

LIMITS = '''local F = ForeverFlip
local S, R, s = F.Sniper, F.Rules, F.db.settings
S.threshold = function() return 100000 end
local CLASS = { [11] = 7, [12] = 0, [13] = 9, [14] = 1, [15] = 2, [16] = 7 }
F.Compat.itemClass = function(id) return CLASS[id], 0, '', true end
for id in pairs(CLASS) do addItem(id, 'Item ' .. id, 5, 'commodity') end
local function judge(id, price, qty)
    S.judged, S.candidates = {}, {}
    return S.judge('c:' .. id, id, price, {}, false, { qty = qty })
end
'''


class SniperLimitTests(unittest.TestCase):
    def test_the_price_of_a_unit_stays_in_the_range(self):
        run(SETUP + LIMITS + '''assert(judge(11, 5, 1), 'no limits: everything is looked at')
        R.apply(s, { sniperMinPrice = 100, sniperMaxPrice = 500 }, { sniperMinPrice = 'exact', sniperMaxPrice = 'exact' })
        assert(not judge(11, 99, 9) and judge(11, 100, 9) and judge(11, 500, 9) and not judge(11, 501, 9))
        F.Engine.wallet = function() return 1000 end
        R.apply(s, { sniperMaxPrice = .2, sniperMinPrice = 0 }, { sniperMaxPrice = 'percent', sniperMinPrice = 'exact' })
        assert(judge(11, 200, 9) and not judge(11, 201, 9), 'a share of the wallet')
        assert(F.Shopping.add('c:11', 100000, 5, 'Item 11'))
        assert(judge(11, 9000, 9), 'the shopping list has its own price')''')

    def test_units_count_for_goods_that_stack(self):
        run(SETUP + LIMITS + '''R.apply(s, { sniperMinUnits = 20 }, { sniperMinUnits = 'exact' })
        assert(not judge(11, 50, 19) and judge(11, 50, 20))
        assert(judge(11, 50, nil), 'the number is not known: it is looked at')
        S.judged = {}
        assert(S.judge('i:15', 15, 50, {}, false, { qty = 1 }), 'gear is sold one by one')
        F.Util.itemInfo = function() return 'x', nil, 1, 1, 1, '', '', 40 end
        R.apply(s, { sniperMinUnits = .25 }, { sniperMinUnits = 'percent' })
        assert(not judge(11, 50, 9) and judge(11, 50, 10), 'a quarter of a stack of 40')''')

    def test_each_kind_can_be_left_out(self):
        run(SETUP + LIMITS + '''for id, key in pairs({ [11] = 'sniperNoMaterials', [12] = 'sniperNoConsumables',
                [13] = 'sniperNoRecipes', [14] = 'sniperNoOther' }) do
            assert(judge(id, 50, 9), key)
            s[key] = true
            assert(not judge(id, 50, 9), key .. ' is off')
            for other in pairs(CLASS) do
                if CLASS[other] ~= CLASS[id] then assert(judge(other, 50, 9), key .. ' took ' .. other) end
            end
            s[key] = false
        end
        s.sniperNoOther = true
        assert(judge(15, 50, 9), 'weapons and armor have their own switch')''')

    def test_a_limit_drops_what_waits_for_its_check(self):
        run(SETUP + LIMITS + '''assert(judge(11, 50, 9) and #S.candidates == 1)
        S.judge('c:12', 12, 900, {}, false, { qty = 9 })
        R.apply(s, { sniperMaxPrice = 500 }, { sniperMaxPrice = 'exact' })
        S.dropSkipped()
        assert(#S.candidates == 1 and S.candidates[1].key == 'c:11', #S.candidates)
        s.sniperNoMaterials = true; S.dropSkipped()
        assert(#S.candidates == 0)''')

    def test_the_page_saves_them_in_both_windows(self):
        code = '''local F, UI = ForeverFlip, ForeverFlip.UI
        UI.show('settings:sniper')
        assert(UI.settingFrames.sniper:IsVisible() and UI.settingsBar:IsShown())
        local box = UI.common.form.byKey
        box.sniperMaxPrice:SetText('2g'); box.sniperMinUnits:SetText('20')
        UI.saveButton:Click()
        assert(F.db.settings.sniperMaxPrice == 20000 and F.db.settings.sniperMinUnits == 20)
        local found = {}
        for _, b in ipairs(UI.settingFrames.sniper.optionBoxes) do found[b.setting] = b end
        for _, key in ipairs({'sniperNoGear', 'sniperNoMaterials', 'sniperNoConsumables', 'sniperNoRecipes', 'sniperNoOther'}) do
            assert(found[key], key)
            found[key]:SetChecked(true); found[key]:Click()
            assert(F.db.settings[key] == true, key)
        end
        local pack = F.Rules.import(UI.common.form.package and UI.common.form.package() or F.Rules.export(F.db.settings))
        assert(pack and pack.settings.sniperNoRecipes == true, 'the settings package carries them')'''
        run(SETUP + code)
        classic().execute(code)


if __name__ == '__main__':
    unittest.main()
