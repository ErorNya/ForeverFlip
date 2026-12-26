"""On Retail a craft enters the stock from TRADE_SKILL_ITEM_CRAFTED_RESULT. The event carries one table
(CraftingItemResultData) that names the item made and not the recipe."""

import unittest

from test_addon import run
from test_craft_sales import BARS, SMELT

# 10 copper bars held at 100 each; one smelt takes one bar and usually gives two bronze bars.
RETAIL = SMELT + BARS + r'''
F.AH.isRetail = function() return true end
local op = 0
local function cast() fire('UNIT_SPELLCAST_SUCCEEDED', 'player', 'g', 2659) end
local function result(fields)
    op = op + 1
    local data = { itemID = 2841, quantity = 2, multicraft = 0, operationID = op, firstCraftReward = false,
        isEnchant = false, itemGUID = 'Item-1-' .. op }
    for k, v in pairs(fields or {}) do data[k] = v end
    data.hyperlink = data.hyperlink or link(data.itemID)
    fire('TRADE_SKILL_ITEM_CRAFTED_RESULT', data)
end
local function bronze() return c.positions['c:2841'] or { qty = 0, cost = 0 } end
local function copper() return c.positions['c:2770'].qty end
'''


class CraftResultTests(unittest.TestCase):
    def test_a_craft_enters_the_stock_with_the_units_it_gave(self):
        run(RETAIL + r'''cast()
        result({ quantity = 5, multicraft = 3 })
        run(1)
        assert(bronze().qty == 5 and bronze().cost == 100, 'units ' .. bronze().qty)
        assert(bronze().name == 'Bronze Bar' and copper() == 9 and #c.chains == 1)''')

    def test_crafts_in_a_row_are_one_chain(self):
        run(RETAIL + r'''cast() cast() cast()
        result({ quantity = 2 }) result({ quantity = 4 }) result({ quantity = 2 })
        run(1)
        assert(bronze().qty == 8 and bronze().cost == 300 and copper() == 7, bronze().qty)
        assert(#c.chains == 1 and c.chains[1].outputs[1].qty == 8 and c.chains[1].cost == 300)''')

    def test_several_results_of_one_craft_spend_its_materials_once(self):
        run(RETAIL + r'''addItem(9000, 'Artisan Token', 0, 'item')
        cast() cast()
        result({ quantity = 2, operationID = 70 })
        result({ quantity = 1, operationID = 70 })
        result({ itemID = 9000, quantity = 5, operationID = 70, firstCraftReward = true })
        run(1)
        assert(bronze().qty == 3 and bronze().cost == 100 and copper() == 9, bronze().qty)
        assert(#c.chains == 1 and #c.chains[1].outputs == 1 and not c.positions['i:9000'])
        result({ quantity = 2, operationID = 71 })
        run(1)
        assert(bronze().qty == 5 and copper() == 8 and c.chains[1].cost == 200, 'the second craft still waited')''')

    def test_results_without_an_operation_are_crafts_of_their_own(self):
        run(RETAIL + r'''cast() cast()
        result({ operationID = 0 }) result({ operationID = 0 })
        run(1)
        assert(bronze().qty == 4 and copper() == 8 and c.chains[1].inputs[1].qty == 2)''')

    def test_a_better_quality_is_booked_as_the_item_it_is(self):
        run(RETAIL + r'''addItem(2842, 'Fine Bronze Bar', 80, 'commodity')
        C_TradeSkillUI.GetRecipeQualityItemIDs = function(id) return id == 2659 and { 2841, 2842 } or nil end
        cast()
        result({ itemID = 2842, quantity = 1, operationID = 70 })
        result({ itemID = 2841, quantity = 1, operationID = 70 })
        run(1)
        local fine = c.positions['c:2842']
        assert(fine and fine.qty == 1 and fine.name == 'Fine Bronze Bar' and bronze().qty == 1)
        assert(fine.cost + bronze().cost == 100 and copper() == 9 and #c.chains == 1)''')

    def test_crafted_gear_is_booked_under_the_key_its_bag_item_has(self):
        run(RETAIL + r'''addItem(2850, 'Bronze Ring', 50, 'gear')
        C_TradeSkillUI.GetRecipeSchematic = function() return { name = 'Ring', outputItemID = 2850, quantityMin = 1,
            reagentSlotSchematics = { { required = true, quantityRequired = 1, reagents = { { itemID = 2770 } } } } } end
        F.Crafting.learn()
        local made = link(2850, 'Bronze Ring |A:Professions-ChatIcon-Quality-Tier5:17:17::1|a')
        cast()
        result({ itemID = 2850, quantity = 1, hyperlink = made })
        run(1)
        local p = c.positions[F.AH.keyFor(2850, made)]
        assert(p and p.qty == 1 and p.cost == 100 and p.name == 'Bronze Ring')''')

    def test_a_result_that_fits_no_cast_books_nothing(self):
        run(RETAIL + r'''addItem(9001, 'Shadowgem', 100, 'commodity')
        cast()
        result({ itemID = 9001, quantity = 1 })
        run(1)
        assert(not c.positions['c:9001'] and copper() == 10 and not c.chains)
        result()
        run(1)
        assert(bronze().qty == 2 and copper() == 9, 'the craft still waited for its own result')''')

    def test_a_craft_without_a_result_is_forgotten(self):
        run(RETAIL + r'''cast()
        run(12)
        result()
        run(1)
        assert(bronze().qty == 0 and copper() == 10 and not c.chains)
        cast() result() run(1)
        assert(bronze().qty == 2 and copper() == 9)''')

    def test_the_result_can_come_before_the_end_of_the_cast(self):
        run(RETAIL + r'''result()
        cast()
        run(1)
        assert(bronze().qty == 2 and copper() == 9)''')

    def test_a_logout_right_after_the_craft_keeps_it(self):
        run(RETAIL + r'''cast()
        result()
        fire('PLAYER_LOGOUT')
        assert(bronze().qty == 2 and copper() == 9)''')

    def test_an_item_enchanted_in_place_is_not_stock(self):
        run(RETAIL + r'''cast()
        result({ isEnchant = true })
        run(1)
        assert(bronze().qty == 0 and copper() == 10)''')

    def test_an_enchant_put_on_an_item_uses_its_materials_up(self):
        run(RETAIL + r'''local r = c.recipes[2659]
        r.enchant = true -- its recipe also makes a scroll, the item it is saved with
        cast()
        result({ itemID = 10, isEnchant = true })
        run(1)
        assert(copper() == 9 and bronze().qty == 0 and #c.chains == 1 and #c.chains[1].outputs == 0)
        cast()
        result()
        run(1)
        assert(copper() == 8 and bronze().qty == 2, 'a scroll is stock')''')

    def test_a_craft_for_an_order_goes_to_the_customer(self):
        run(RETAIL + r'''local order = { orderID = 1, spellID = 2659 }
        C_CraftingOrders = { GetClaimedOrder = function() return order end }
        cast()
        result()
        run(1)
        assert(bronze().qty == 0 and copper() == 10)
        order = nil
        cast()
        result()
        run(1)
        assert(bronze().qty == 2 and copper() == 9)''')

    # Three bars of either quality for one craft, and a flux the player can add.
    QUALITIES = RETAIL + r'''addItem(2771, 'Fine Copper Bar', 5, 'commodity')
        addItem(2999, 'Flux', 5, 'commodity')
        C_TradeSkillUI.GetRecipeSchematic = function() return { name = 'Smelt Bronze', outputItemID = 2841, quantityMin = 2,
            reagentSlotSchematics = {
                { required = true, quantityRequired = 3, reagents = { { itemID = 2770 }, { itemID = 2771 } } },
                { required = false, quantityRequired = 1, reagents = { { itemID = 2999 } } } } } end
        F.Crafting.learn()
        D.addPosition(c, 'c:2771', 'Fine Copper Bar', 10, 5000, 'flip', nil, now - 60)
        D.addPosition(c, 'c:2999', 'Flux', 2, 60, 'flip', nil, now - 60)
        C_TradeSkillUI.CraftRecipe = function() end
        enableHooks()
        F.Crafting.watchCrafts()
        local function craft(...)
            local used = {}
            for i, one in ipairs({ ... }) do
                used[i] = { reagent = { itemID = one[1] }, dataSlotIndex = i, quantity = one[2] }
            end
            C_TradeSkillUI.CraftRecipe(2659, 1, used)
        end
        local function left(id) return c.positions['c:' .. id] and c.positions['c:' .. id].qty or 0 end
    '''

    def test_the_materials_the_player_chose_are_the_ones_spent(self):
        run(self.QUALITIES + r'''craft({ 2770, 1 }, { 2771, 2 }, { 2999, 1 })
        cast() result() run(1)
        assert(left(2770) == 9 and left(2771) == 8 and left(2999) == 1, left(2771))
        assert(bronze().cost == 100 + 1000 + 30, bronze().cost)''')

    def test_each_craft_of_a_row_spends_the_materials_it_was_started_with(self):
        run(self.QUALITIES + r'''craft({ 2771, 3 })
        cast() cast()
        craft({ 2770, 3 })
        cast()
        result() result() result() run(1)
        assert(left(2771) == 4 and left(2770) == 7, left(2771) .. ' ' .. left(2770))''')

    def test_a_craft_nobody_saw_start_counts_the_first_quality(self):
        run(self.QUALITIES + r'''cast() result() run(1)
        assert(left(2770) == 7 and left(2771) == 10 and left(2999) == 2)''')

    def test_wow_forever_books_the_cast_and_not_its_result(self):
        run(RETAIL + r'''F.AH.isRetail = function() return false end
        cast()
        assert(bronze().qty == 2 and copper() == 9)
        result({ quantity = 5 })
        run(1)
        assert(bronze().qty == 2 and copper() == 9 and #c.chains == 1, 'booked once')''')


if __name__ == '__main__':
    unittest.main()
