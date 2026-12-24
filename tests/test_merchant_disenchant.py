"""Gear the character cannot use at a merchant: a piece whose materials bring more gets a Disenchant
button of its own and is not sold with the rest."""
import unittest

import test_selling_flow
from test_addon import SETUP, run
from test_classic_ui import classic, clean

GEAR = test_selling_flow.GearSellTests.GEAR + '''local DE = F.Disenchant
DE.canDisenchant = function() return true end
DE.value = function(id) return id == 81 and 5000 or 10 end
bags[0][1].isBound = true
'''
ROW = '''MerchantFrame:Show(); fire('MERCHANT_SHOW'); UI.merchantSelect(true)
local row, b
for _, r in ipairs(UI.merchantView.sellRows) do
    local c = rawget(r, 'keep')
    if r:IsShown() and c and rawget(c, 'toDisenchant') then row, b = r, c end
end
assert(row and row.slot == 1 and b:IsShown(), 'the axe is a row of its own')
assert(b:GetText() == 'Disenchant', b:GetText())
b:Click()
assert(#soldToVendor == 0, 'the button itself does nothing: only the secure one casts')
b.scripts.OnEnter(b)
local s = UI.disenchantShield
assert(s and s:IsShown(), 'the secure button lies over it while the pointer is there')
s.scripts.PreClick(s)
assert(s:GetAttribute('type') == 'spell' and s:GetAttribute('spell') == DE.SPELL)
assert(s:GetAttribute('target-bag') == 0 and s:GetAttribute('target-slot') == 1)
s.scripts.OnLeave(s)
assert(not s:IsShown())
b.scripts.OnEnter(b)
fire('PLAYER_REGEN_DISABLED')
if s.scripts.OnEvent then s.scripts.OnEvent(s, 'PLAYER_REGEN_DISABLED') end
assert(not s:IsShown(), 'gone before the fight, so the window can close in it')
InCombatLockdown = function() return true end
b.scripts.OnEnter(b)
assert(not s:IsShown())
InCombatLockdown = function() return false end
bags[0][1] = nil
b.scripts.OnEnter(b); s.scripts.PreClick(s)
assert(s:GetAttribute('type') == nil, 'the piece is gone: nothing is cast')
'''


class MerchantDisenchantTests(unittest.TestCase):
    def test_the_better_way_leaves_the_sale(self):
        run(GEAR + '''local sale, better = T.unusableGearList()
        assert(#sale == 1 and sale[1].id == 84, 'the vest goes to the merchant')
        assert(#better == 1 and better[1].id == 81 and better[1].disenchant == 5000)
        DE.canDisenchant = function() return false end
        sale, better = T.unusableGearList()
        assert(#sale == 2 and #better == 0, 'without the spell everything is sold')''')

    def test_a_piece_above_the_skill_goes_back_to_the_merchant(self):
        run(GEAR + '''SPELL_FAILED_CANT_BE_DISENCHANTED_SKILL = 'Your Enchanting skill is not high enough to disenchant that'
        DE.aimed = { id = 81, at = F.Engine.clock() }
        fire('UI_ERROR_MESSAGE', 1, 'Another action is in progress')
        assert(#select(2, T.unusableGearList()) == 1)
        fire('UI_ERROR_MESSAGE', 1, SPELL_FAILED_CANT_BE_DISENCHANTED_SKILL)
        local sale, better = T.unusableGearList()
        assert(#sale == 2 and #better == 0)''')

    def test_the_row_disenchants_through_a_secure_button(self):
        run(GEAR + ROW)

    def test_classic_has_the_same_row(self):
        lua = classic()
        lua.execute(GEAR[len(SETUP):] + ROW)
        clean(lua)


if __name__ == '__main__':
    unittest.main()
