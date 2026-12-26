"""T16: the Crafting row hover in the look of Forever Flip's item tooltips.

Before, a recipe row listed its table columns again under the name (Materials, Product, Profit,
Est./day, Sell to). Now it has the Forever Flip header, a Materials section (each material, its
price for the craft and where it is bought), a Product section (what it sells for, how fast) and
the profit of one craft, money through U.money, each figure once."""

import unittest

from test_addon import clean, run
from test_classic_ui import classic
from test_crafting import CRAFT


HOVER = CRAFT + '''fire('TRADE_SKILL_SHOW');local UI=F.UI;UI.show('crafting')
local function hover()
    tooltipLines={}
    local r=UI.craftTable.rows[1]
    r.scripts.OnEnter(r)
    return GameTooltip:GetText()..' ## '..table.concat(tooltipLines,' ## ')
end
'''


class CraftTooltipTests(unittest.TestCase):
    def test_the_hover_has_the_header_and_sections(self):
        text = clean(run(HOVER + 'return hover()'))
        self.assertTrue(text.startswith('Bolt of Linen Cloth ## Forever Flip  Crafting'), text)
        for part in ('Materials', '2 x Linen Cloth (auction) = ', 'Materials of one craft = ', 'Product',
                     '1 x Bolt of Linen Cloth', 'Sells for (after the cut and the deposit) = ',
                     'Bought a day = ', 'Profit per craft = ',
                     "Material prices: the cheapest of the auction house, a merchant and your own recipes."):
            self.assertIn(part, text)

    def test_the_figures_are_the_rows_and_are_not_repeated(self):
        text = clean(run(HOVER + '''local e=UI.craftTable.rows[1].recipe
        local U=F.Util
        assert(e.reagents and e.reagents[1][1]==10)
        local t=hover()
        assert(t:find(U.money(e.cost),1,true) and t:find(U.money(e.value),1,true))
        return t'''))
        # The old hover repeated the table columns by their header names.
        for column in ('Est./day =', 'Sell to =', 'Product = '):
            self.assertNotIn(column, text)

    def test_a_merchant_material_and_a_missing_price(self):
        text = clean(run(HOVER + '''F.Crafting.rememberMerchantPrice(10,10);UI.refresh()
        return hover()'''))
        self.assertIn('2 x Linen Cloth (merchant) = 20c', text)
        text = clean(run(CRAFT + '''C_TradeSkillUI.GetRecipeSchematic=function() return {name='X',outputItemID=50,quantityMin=1,
          reagentSlotSchematics={{quantityRequired=1,reagents={{itemID=51}}}}} end
        fire('TRADE_SKILL_SHOW');local UI=F.UI;UI.show('crafting')
        tooltipLines={};local r=UI.craftTable.rows[1];r.scripts.OnEnter(r)
        return table.concat(tooltipLines,' ## ')'''))
        self.assertIn('1 x Coarse Thread = no price', text)
        self.assertIn('has no price yet', text)
        self.assertNotIn('Profit per craft', text)


# The product of a learned recipe: Bolt of Linen Cloth from two Linen Cloth.
ITEM_TIP = '''fire('TRADE_SKILL_SHOW')
local F, UI, U = ForeverFlip, ForeverFlip.UI, ForeverFlip.Util
local function tip(id)
    tooltipLines, UI.tipCache = {}, nil
    GameTooltip.GetItem = function() return 'x', link(id) end
    UI.tooltipLines(GameTooltip)
    return table.concat(tooltipLines, ' ## ')
end
'''


class CostToMakeTests(unittest.TestCase):
    CHECK = '''local row = F.Crafting.profits()[1]
        row.n, row.cost, row.profit = 4, 1000, 600
        local function cost()
            local text = tip(row.out)
            for line in (text .. ' ## '):gmatch('(.-) ## ') do
                if line:find('Cost to make', 1, true) then return line end
            end
            error(text)
        end
        assert(cost():find(U.money(250), 1, true) and cost():find('profit ' .. U.money(150), 1, true), cost())
        row.profit = -400
        assert(cost():find('loss ' .. U.money(100), 1, true), cost())
        row.profit = nil
        assert(not cost():find('profit', 1, true) and not cost():find('loss', 1, true), cost())
        row.learned = false
        assert(not tip(row.out):find('Cost to make', 1, true), 'a recipe the character does not know')
        row.learned, row.missing = true, 10
        assert(not tip(row.out):find('Cost to make', 1, true), 'a material without a price')
        assert(not tip(10):find('Cost to make', 1, true), 'nothing makes Linen Cloth')
        '''

    def test_the_tooltip_of_a_product_says_what_one_costs_to_make(self):
        run(CRAFT + ITEM_TIP.replace('local F, UI, U', 'local UI, U', 1).replace('ForeverFlip, ForeverFlip.UI', 'ForeverFlip.UI', 1)
            + self.CHECK)

    def test_classic_says_it_too_and_the_selling_switch_hides_it(self):
        lua = classic()
        lua.execute(CRAFT.replace('local F=ForeverFlip', '', 1) + ITEM_TIP + self.CHECK + '''row.missing, row.profit = nil, 600
        F.db.settings.tooltipSelling = false
        assert(not tip(row.out):find('Cost to make', 1, true))''')

    def test_the_cheapest_of_two_recipes_counts(self):
        run(CRAFT + '''fire('TRADE_SKILL_SHOW')
        local C = F.Crafting
        C.rememberMerchantPrice(10, 10)
        F.Engine.char().recipes = {
            [1] = { name = 'Dear', out = 50, n = 1, r = { { 10, 9 } }, learned = true },
            [2] = { name = 'Batch', out = 50, n = 5, r = { { 10, 20 } }, learned = true },
            [3] = { name = 'Unknown', out = 50, n = 1, r = { { 10, 1 } }, learned = false },
        }
        F.Engine.changed()
        local each, profit = C.costToMake(50)
        assert(each == 40 and profit == C.rowByID(C.profits(), 2).profit / 5, tostring(each))
        assert(C.costToMake(10) == nil)''')


if __name__ == '__main__':
    unittest.main()
