"""T21: journal chains, purchase -> craft or disenchant -> sale.

Held units made into other items leave their lots at what those lots cost, so a lot that was used up
ends at a profit of zero. The products become a lot of their own that carries the cost. A run of the
same craft is one lot, one chain and one journal entry. A material used in a craft reads as used and
never as unsold, and its history follows the chain down to the item that is sold."""

import unittest

from test_addon import SETUP, clean, run
from test_classic_ui import classic, clean as classic_clean
from test_crafting import CRAFT


BASE = SETUP + '''local F, D = ForeverFlip, ForeverFlip.Data
local c = D.char(F.db, F.Engine.owner())
local function lotOf(key)
    for _, lot in ipairs(D.lots(c)) do if lot.key == key then return lot end end
end
local function bolt(cloth, bolts, at)
    return D.convert(c, 'craft', { { key = 'c:10', qty = cloth } },
        { { key = 'c:50', name = 'Bolt of Linen Cloth', qty = bolts } }, at)
end
'''


class ConvertTests(unittest.TestCase):
    def test_the_products_carry_the_cost_and_the_sale_shows_the_chain_profit(self):
        run(BASE + '''D.addPosition(c, 'c:10', 'Linen Cloth', 5, 1000, 'flip', nil, now - 60)
        local chain = assert(D.convert(c, 'craft', { { key = 'c:10', qty = 2 } },
            { { key = 'c:50', name = 'Bolt of Linen Cloth', qty = 1 } }, now))
        assert(chain.cost == 400 and chain.inputs[1].qty == 2)
        local cloth = lotOf('c:10')
        assert(cloth.left == 3 and cloth.converted == 2 and cloth.convertedCost == 400 and cloth.sold == 0)
        assert(cloth.events[#cloth.events].kind == 'craft' and cloth.events[#cloth.events].chain == chain.id)
        assert(c.positions['c:10'].qty == 3 and c.positions['c:10'].cost == 600)
        local bolt = lotOf('c:50')
        assert(bolt.chain == chain.id and bolt.cost == 400 and bolt.left == 1)
        assert(c.positions['c:50'].cost == 400)
        assert(not c.stats['c:50'] or c.stats['c:50'].spent == 0, 'no purchase of the product')
        local e = c.journal[#c.journal]
        assert(e.kind == 'craft' and e.chain == chain.id and e.amount == 400 and e.key == 'c:10')
        local p = D.chainProfit(c, chain.id)
        assert(p.left == 1 and not p.done and p.profit == -400)
        D.sale(c, 'c:50', 'Bolt of Linen Cloth', 1, 900, now + 60)
        p = D.chainProfit(c, chain.id)
        assert(p.done and p.received == 900 and p.profit == 500, p.profit)''')

    def test_cost_is_shared_by_worth_and_nothing_joins_a_chain_lot(self):
        run(BASE + '''D.addPosition(c, 'c:40', 'Boots', 1, 3000, 'flip', nil, now - 60)
        local chain = assert(D.convert(c, 'disenchant', { { key = 'c:40', qty = 1 } }, {
            { key = 'c:1', qty = 2, value = 100 }, { key = 'c:2', qty = 1, value = 400 } }, now))
        assert(chain.outputs[1].cost == 1000 and chain.outputs[2].cost == 2000)
        D.addPosition(c, 'c:1', 'Dust', 3, 300, 'flip', nil, now + 30)
        local n = 0
        for _, lot in ipairs(D.lots(c)) do if lot.key == 'c:1' then n = n + 1 end end
        assert(n == 2, 'a purchase right after does not join the chain lot')''')

    def test_nothing_held_no_chain_and_old_lots_have_none(self):
        run(BASE + '''D.addPosition(c, 'c:10', 'Linen Cloth', 5, 1000, 'flip', nil, now - 60)
        assert(D.convert(c, 'craft', { { key = 'c:11', qty = 2 } }, { { key = 'c:50', qty = 1 } }, now) == nil)
        assert(c.chainSeq == nil and c.positions['c:10'].qty == 5)
        assert(D.chainProfit(c, nil) == nil and D.chainProfit(c, 7) == nil)
        local text = table.concat(F.UI.lotHistory(lotOf('c:10')), ' ## ')
        assert(not text:find('Chain'), text)''')

    def test_the_lot_history_shows_the_chain(self):
        text = clean(run(BASE + '''D.addPosition(c, 'c:10', 'Linen Cloth', 2, 1000, 'flip', nil, now - 60)
        D.convert(c, 'craft', { { key = 'c:10', qty = 2 } }, { { key = 'c:50', name = 'Bolt', qty = 1 } }, now)
        local closed = F.UI.lotRow(lotOf('c:10'))
        assert(closed.closed and closed.profit == 0, 'the cost went on with the chain')
        return table.concat(F.UI.lotHistory(lotOf('c:10')), ' ## ') .. ' || '
            .. table.concat(F.UI.lotHistory(lotOf('c:50')), ' ## ')'''))
        self.assertIn('Used in a craft', text)
        self.assertIn('Made by crafting', text)
        self.assertIn('Chain (craft): cost ', text)
        self.assertIn('(1 unsold)', text)


class BookTests(unittest.TestCase):
    """The books of a craft: nothing is lost or invented between the material and the product."""

    def test_lots_of_different_prices_end_at_zero_when_used_up(self):
        run(BASE + '''D.addPosition(c, 'c:10', 'Linen Cloth', 3, 100, 'flip', nil, now - 9000)
        D.addPosition(c, 'c:10', 'Linen Cloth', 3, 1000, 'flip', nil, now - 60)
        for i = 1, 3 do bolt(2, 1, now + i) end
        local lots = D.lots(c)
        for i = 1, 2 do
            local row = F.UI.lotRow(lots[i])
            assert(lots[i].left == 0 and lots[i].convertedCost == lots[i].cost, i .. ': ' .. lots[i].convertedCost)
            assert(row.used and row.profit == 0, row.profit)
        end
        assert(lotOf('c:50').cost == 1100 and c.positions['c:50'].cost == 1100 and not c.positions['c:10'])''')

    def test_a_deposit_lost_on_the_material_is_paid_by_the_product(self):
        run(BASE + '''D.addPosition(c, 'c:10', 'Linen Cloth', 4, 1000, 'flip', nil, now - 60)
        D.addCost(c, 'c:10', 101, now - 30)
        bolt(2, 1, now)
        bolt(2, 1, now + 1)
        local cloth, made = D.lots(c)[1], lotOf('c:50')
        assert(cloth.lost == 101 and F.UI.lotRow(cloth).profit == 0)
        assert(made.cost == 1101 and made.lost == 0, made.cost)''')

    def test_units_sold_before_the_craft_keep_their_share(self):
        run(BASE + '''D.addPosition(c, 'c:10', 'Linen Cloth', 10, 1000, 'flip', nil, now - 60)
        D.sale(c, 'c:10', 'Linen Cloth', 4, 900, now - 30)
        bolt(6, 3, now)
        local row = F.UI.lotRow(D.lots(c)[1])
        assert(row.profit == 500 and not row.used and row.sold == '4/4', row.sold)
        assert(lotOf('c:50').cost == 600)''')

    def test_more_material_bought_between_two_crafts_changes_no_total(self):
        run(BASE + '''D.addPosition(c, 'c:10', 'Linen Cloth', 2, 100, 'flip', nil, now - 60)
        bolt(1, 1, now - 50)
        D.addPosition(c, 'c:10', 'Linen Cloth', 2, 700, 'flip', nil, now - 40)
        bolt(3, 3, now - 30)
        assert(#D.lots(c) == 2 and F.UI.lotRow(D.lots(c)[1]).profit == 0)
        assert(lotOf('c:50').cost == 800, lotOf('c:50').cost)''')

    def test_an_enchant_uses_its_materials_up(self):
        text = clean(run(BASE + '''D.addPosition(c, 'c:10', 'Strange Dust', 5, 500, 'flip', nil, now - 60)
        local chain = assert(D.convert(c, 'craft', { { key = 'c:10', qty = 2 } }, nil, now))
        assert(#chain.outputs == 0 and c.positions['c:10'].qty == 3 and #D.lots(c) == 1)
        assert(D.convert(c, 'craft', { { key = 'c:10', qty = 1 } }, {}, now) == nil and c.positions['c:10'].qty == 3,
            'a craft whose product is not known takes nothing')
        D.convert(c, 'craft', { { key = 'c:10', qty = 3 } }, nil, now + 5)
        assert(not c.positions['c:10'] and F.UI.lotRow(lotOf('c:10')).used)
        return F.UI.lotLine(lotOf('c:10')) .. ' || ' .. table.concat(F.UI.lotHistory(lotOf('c:10')), ' ## ')'''))
        self.assertIn('5 used for enchants', text)
        self.assertIn('no item to sell', text)
        self.assertNotIn('unsold', text)


class RunTests(unittest.TestCase):
    """Sixty bolts made in a row are one row of the journal, as a purchase made in several clicks is."""

    def test_a_run_of_one_craft_is_one_lot_one_chain_and_one_entry(self):
        run(BASE + '''D.addPosition(c, 'c:10', 'Linen Cloth', 120, 1200, 'flip', nil, now - 60)
        local before = #c.journal
        for i = 1, 60 do bolt(2, 1, now + i * 3) end
        local lots, made = D.lots(c), lotOf('c:50')
        assert(#lots == 2 and made.qty == 60 and made.left == 60 and made.cost == 1200, #lots)
        assert(#made.events == 1 and made.events[1].qty == 60 and made.events[1].amount == 1200, #made.events)
        assert(#lots[1].events == 2 and lots[1].events[2].qty == 120, 'the purchase and the run')
        assert(c.chainSeq == 1 and c.chains[1].cost == 1200 and c.chains[1].inputs[1].qty == 120)
        assert(c.chains[1].outputs[1].qty == 60 and #c.chains[1].inputs[1].lots == 1)
        local e = c.journal[#c.journal]
        assert(#c.journal == before + 1 and e.qty == 120 and e.amount == 1200 and e.kind == 'craft', #c.journal)''')

    def test_another_craft_or_a_later_one_starts_a_row_of_its_own(self):
        run(BASE + '''D.addPosition(c, 'c:10', 'Linen Cloth', 100, 1000, 'flip', nil, now - 60)
        bolt(2, 1, now)
        D.convert(c, 'craft', { { key = 'c:10', qty = 1 } }, { { key = 'c:51', name = 'Bandage', qty = 1 } }, now + 1)
        bolt(2, 1, now + 2)
        assert(#c.chains == 2 and lotOf('c:50').qty == 2, 'the bandage between them splits nothing')
        bolt(2, 1, now + D.LOT_MERGE + 1)
        assert(#c.chains == 3 and #D.lots(c) == 4)
        D.addPosition(c, 'c:50', 'Bolt of Linen Cloth', 1, 30, 'flip', nil, now + D.LOT_MERGE + 2)
        assert(#D.lots(c) == 5, 'a purchase is a lot of its own')''')

    def test_a_product_sold_during_the_run_keeps_its_figures(self):
        run(BASE + '''D.addPosition(c, 'c:10', 'Linen Cloth', 4, 400, 'flip', nil, now - 60)
        bolt(2, 1, now)
        D.sale(c, 'c:50', 'Bolt of Linen Cloth', 1, 500, now + 5)
        bolt(2, 1, now + 10)
        local made = lotOf('c:50')
        assert(made.qty == 2 and made.sold == 1 and made.left == 1 and #made.events == 3, #made.events)
        D.sale(c, 'c:50', 'Bolt of Linen Cloth', 1, 500, now + 20)
        assert(F.UI.lotRow(made).profit == 600 and D.chainProfit(c, 1).profit == 600)''')

    def test_rows_saved_craft_by_craft_become_one_once(self):
        run(BASE + '''-- What 0x38 saved for three bolts and the bag sewn from them.
        local function cloth(chain) return { at = now + chain, kind = 'craft', qty = 2, amount = 20, chain = chain } end
        local function made(id, key, name, chain, cost, left)
            return { id = id, key = key, name = name, at = now + chain, qty = 1, cost = cost, mode = 'flip', left = left, sold = 0,
                received = 0, lost = 0, chain = chain, converted = left == 0 and 1 or nil,
                convertedCost = left == 0 and cost or nil,
                events = { { at = now + chain, kind = 'buy', source = 'craft', mode = 'flip', qty = 1, amount = cost } } }
        end
        c.lots = { { id = 1, key = 'c:10', name = 'Linen Cloth', at = now - 60, qty = 6, cost = 60, mode = 'flip', left = 0,
            sold = 0, received = 0, lost = 0, converted = 6, convertedCost = 60,
            events = { { at = now - 60, kind = 'buy', qty = 6, amount = 60 }, cloth(1), cloth(2), cloth(3) } } }
        c.chains = {}
        for i = 1, 3 do
            local bolt = made(i + 1, 'c:50', 'Bolt', i, 20, 0)
            bolt.events[2] = { at = now + 10, kind = 'craft', qty = 1, amount = 20, chain = 4 }
            c.lots[#c.lots + 1] = bolt
            c.chains[i] = { id = i, op = 'craft', at = now + i, cost = 20,
                inputs = { { key = 'c:10', name = 'Linen Cloth', qty = 2, cost = 20, lots = { { id = 1, qty = 2, amount = 20 } } } },
                outputs = { { key = 'c:50', name = 'Bolt', qty = 1, cost = 20 } } }
            c.journal[#c.journal + 1] = { at = now + i, kind = 'craft', key = 'c:10', qty = 2, amount = 20, chain = i }
        end
        c.lots[5] = made(5, 'c:52', 'Bag', 4, 60, 1)
        c.chains[4] = { id = 4, op = 'craft', at = now + 10, cost = 60,
            inputs = { { key = 'c:50', name = 'Bolt', qty = 3, cost = 60, lots = { { id = 2, qty = 1, amount = 20 },
                { id = 3, qty = 1, amount = 20 }, { id = 4, qty = 1, amount = 20 } } } },
            outputs = { { key = 'c:52', name = 'Bag', qty = 1, cost = 60 } } }
        c.lotSeq, c.chainSeq, c.lotsJoined, c.chainsJoined = 5, 4, 1, nil
        local entries = #c.journal
        local lots = D.lots(c)
        assert(#lots == 3 and lots[2].qty == 3 and lots[2].converted == 3 and lots[2].convertedCost == 60, #lots)
        assert(#lots[1].events == 2 and lots[1].events[2].qty == 6 and lots[1].events[2].chain == 1)
        assert(#lots[2].events == 2 and lots[2].events[1].qty == 3 and lots[2].events[2].qty == 3, #lots[2].events)
        assert(c.chains[1].cost == 60 and c.chains[1].outputs[1].qty == 3 and not c.chains[2] and not c.chains[3])
        for _, ref in ipairs(c.chains[4].inputs[1].lots) do assert(ref.id == lots[2].id) end
        assert(#c.journal == entries and c.journal[#c.journal].chain == 1, 'no entry is deleted')
        assert(c.lotSeq == 5 and c.chainSeq == 4 and D.lots(c) == lots, 'done once')
        bolt(1, 1, now + 20)
        assert(#D.lots(c) == 3 and #lots == 3, 'nothing held, nothing made')''')


class UsedTests(unittest.TestCase):
    """What the Journal says about a material that became something else."""

    SEWN = BASE + '''D.addPosition(c, 'c:10', 'Linen Cloth', 4, 400, 'flip', nil, now - 60)
        bolt(4, 2, now)
        D.convert(c, 'craft', { { key = 'c:50', qty = 2 } }, { { key = 'c:52', name = 'Linen Bag', qty = 2 } }, now + 5)
        local cloth, made, bag = lotOf('c:10'), lotOf('c:50'), lotOf('c:52')
    '''

    def test_the_chain_is_followed_to_the_item_that_is_sold(self):
        text = clean(run(self.SEWN + '''local p = D.chainProfit(c, made.chain)
        assert(p.done and p.profit == 0 and p.passed == 400, 'the bolts passed their cost on: ' .. p.profit)
        D.sale(c, 'c:52', 'Linen Bag', 1, 900, now + 60)
        return table.concat(F.UI.lotHistory(cloth), ' ## ') .. ' || ' .. F.UI.lotLine(cloth) .. ' || '
            .. F.UI.lotLine(made) .. ' || ' .. F.UI.lotLine(bag)'''))
        history, cloth, bolt, bag = text.split(' || ')
        self.assertIn('Used in a craft (Bolt of Linen Cloth) • 4 ×', history)
        self.assertIn('Chain (craft): cost 4s, all of it used for Linen Bag', history)
        self.assertIn('Chain (craft): cost 4s, products brought 9s so far', history)
        self.assertIn('Bought 4 for 4s · 4 made into Bolt of Linen Cloth', cloth)
        self.assertIn('Made 2 at a cost of 4s · 2 made into Linen Bag', bolt)
        self.assertIn('Made 2 at a cost of 4s · Sold 1 for 9s · 1 in stock', bag)
        self.assertNotIn('Still in stock', cloth + bolt)

    def test_the_page_says_used_and_not_unsold(self):
        run(self.SEWN + '''D.addPosition(c, 'c:10', 'Linen Cloth', 5, 500, 'flip', nil, now + 5000)
        D.convert(c, 'craft', { { key = 'c:10', qty = 2 } }, { { key = 'c:51', name = 'Bandage', qty = 1 } }, now + 5001)
        F.UI.show('journal') F.UI.refreshJournal()
        local seen = {}
        for _, r in ipairs(F.UI.lotTable.rows) do
            if r:IsShown() then seen[r.lotID] = { r.cols[2]:GetText(), r.cols[7]:GetText() } end
        end
        for _, lot in ipairs({ cloth, made }) do
            assert(seen[lot.id][1] == '—' and seen[lot.id][2]:find('Used'), seen[lot.id][1] .. seen[lot.id][2])
        end
        assert(seen[bag.id][1] == '0/2' and seen[bag.id][2]:find('2 in stock'))
        local partly = D.lots(c)[4]
        assert(partly.converted == 2 and seen[partly.id][1] == '0/3' and seen[partly.id][2]:find('3 in stock'), seen[partly.id][1])''')

    def test_the_sum_of_marked_rows_counts_the_money_once(self):
        run(self.SEWN + '''F.UI.show('journal') F.UI.refreshJournal()
        local units, cost
        local measure = F.UI.measure
        F.UI.measure = function(t, filter, label, values, second)
            units, cost = 0, 0
            for _, lot in ipairs(t.sorted) do
                local n, total = values(lot)
                units, cost = units + n, cost + total
            end
            return measure(t, filter, label, values, second)
        end
        F.UI.refreshJournal()
        assert(units == 2 and cost == 400, units .. ' ' .. cost)''')

    def test_the_result_of_a_strategy_leaves_out_what_was_used(self):
        run(self.SEWN + '''D.sale(c, 'c:52', 'Linen Bag', 2, 1000, now + 60)
        local by = {}
        for _, s in ipairs(F.Analytics.strategies(7, now + 100)) do by[s.id] = s end
        assert(not by.flip, 'cloth bought and sewn is no resale')
        local s = by.craft
        assert(s.lots == 1 and s.qty == 2 and s.spent == 400 and s.received == 1000 and s.profit == 600, s.spent)
        assert(s.roi == 1.5, s.roi)''')

    def test_classic_says_the_same(self):
        lua = classic()
        lua.execute('''
            local c, D, now = F.Engine.char(), F.Data, F.Engine.clock()
            D.addPosition(c, 'c:10', 'Linen Cloth', 4, 400, 'flip', nil, now - 60)
            D.convert(c, 'craft', { { key = 'c:10', qty = 4 } }, { { key = 'c:50', name = 'Bolt', qty = 2 } }, now)
            UI.show('journal') UI.refresh()
            local seen = {}
            for _, r in ipairs(UI.lotTable.rows) do
                if r:IsShown() then seen[r.key] = { r.cols[1]:GetText(), r.cols[6]:GetText(), r } end
            end
            assert(seen['c:10'][1] == '-' and seen['c:10'][2]:find('Used'), seen['c:10'][1] .. seen['c:10'][2])
            assert(seen['c:50'][1] == '0/2')
            local text = table.concat(UI.lotHistory(D.lots(c)[1]), ' ## ')
            assert(text:find('Used in a craft (Bolt)', 1, true), text)
        ''')
        classic_clean(lua)


class HookTests(unittest.TestCase):
    def test_a_craft_of_a_saved_recipe_with_held_materials(self):
        run(CRAFT + '''fire('TRADE_SKILL_SHOW')
        local D = F.Data
        local c = D.char(F.db, F.Engine.owner())
        D.addPosition(c, 'c:10', 'Linen Cloth', 4, 800, 'flip', nil, F.Engine.clock() - 60)
        fire('UNIT_SPELLCAST_SUCCEEDED', 'player', 'g1', 2963)
        local e = c.journal[#c.journal]
        assert(e.kind == 'craft' and e.chain, tostring(e.kind))
        assert(c.positions['c:10'].qty == 2 and c.positions['c:50'].cost == 400)
        fire('UNIT_SPELLCAST_SUCCEEDED', 'player', 'g2', 999)
        assert(c.journal[#c.journal] == e, 'another spell is no craft')''')

    def test_a_craft_without_held_materials_is_not_a_chain(self):
        run(CRAFT + '''fire('TRADE_SKILL_SHOW')
        local c = F.Data.char(F.db, F.Engine.owner())
        fire('UNIT_SPELLCAST_SUCCEEDED', 'player', 'g1', 2963)
        assert(not c.chains and not c.positions['c:50'])''')

    def test_an_enchant_spends_the_materials_it_was_made_with(self):
        run(CRAFT + '''local schematic = C_TradeSkillUI.GetRecipeSchematic
        Enum.TradeskillRecipeType = { Item = 1, Salvage = 2, Enchant = 3, Gathering = 4 }
        C_TradeSkillUI.GetAllRecipeIDs = function() return { 2963, 7418 } end
        C_TradeSkillUI.GetRecipeSchematic = function(id)
            if id ~= 7418 then return schematic(id) end
            return { name = 'Enchant Bracer', recipeType = 3, quantityMin = 1,
                reagentSlotSchematics = { { required = true, quantityRequired = 1, reagents = { { itemID = 10 } } } } }
        end
        fire('TRADE_SKILL_SHOW')
        local c = F.Data.char(F.db, F.Engine.owner())
        assert(c.enchants[7418] and not c.recipes[7418], 'no recipe page lists it')
        F.Data.addPosition(c, 'c:10', 'Linen Cloth', 4, 800, 'flip', nil, F.Engine.clock() - 60)
        fire('UNIT_SPELLCAST_SUCCEEDED', 'player', 'g1', 7418)
        assert(c.positions['c:10'].qty == 3 and c.positions['c:10'].cost == 600)
        assert(c.journal[#c.journal].kind == 'craft' and c.journal[#c.journal].amount == 200)''')

    def test_a_disenchant_of_a_held_item(self):
        run(SETUP + '''local F = ForeverFlip
        local DE = F.Disenchant
        local info = F.Util.itemInfo
        addItem(41, 'Green Blade', 100, 'commodity')
        addItem(10939, 'Greater Magic Essence', 0, 'commodity')
        F.Util.itemInfo = function(id)
            if id == 41 then return 'Green Blade', nil, 2, 25, 20, '', '', 1, '', 0, 100, 2 end
            return info(id)
        end
        function GetNumLootItems() return 1 end
        function GetLootSlotLink() return '|Hitem:10939:|h[Greater Magic Essence]|h' end
        function GetLootSlotInfo() return 0, 'x', 2 end
        bags[0] = { [7] = { itemID = 41, stackCount = 1, isLocked = true, hyperlink = link(41) } }
        local c = F.Data.char(F.db, F.Engine.owner())
        local key = F.AH.keyFor(41, link(41))
        F.Data.addPosition(c, key, 'Green Blade', 1, 5000, 'flip', nil, F.Engine.clock() - 60)
        fire('UNIT_SPELLCAST_START', 'player', 'g1', DE.SPELL)
        fire('UNIT_SPELLCAST_SUCCEEDED', 'player', 'g1', DE.SPELL)
        fire('LOOT_OPENED')
        local e = c.journal[#c.journal]
        assert(e.kind == 'disenchant' and e.chain and e.amount == 5000, tostring(e.kind))
        local p = c.positions[F.AH.keyFor(10939)]
        assert(p and p.qty == 2 and p.cost == 5000 and not c.positions[key])''')


if __name__ == '__main__':
    unittest.main()
