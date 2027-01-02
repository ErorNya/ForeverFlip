"""Retail crafts have quality ranks: better materials raise the skill, the skill decides the rank, and concentration
buys the next one. The client here answers as the game does, for one choice of materials at a time."""

import unittest

from test_addon import clean, run
from test_classic_ui import classic

# A flask of three ranks. 10 herbs and 5 ores come in three ranks each and share the 120 skill good materials can add;
# the vial has none. Rank 2 starts at 150 and rank 3 at 300.
RETAIL = r"""
GetBuildInfo = function() return '12.1.7', '71586', 'Dec 1 2026', 120107 end
local F, U = ForeverFlip, ForeverFlip.Util
local C, K = F.Crafting, F.CraftRanks
F.db.settings.autoVerify, F.db.settings.sniper = false, false
local history = F.Data.market(F.db, F.Engine.scope()).history
function price(id, unit, perDay)
    history['c:' .. id] = { scan = { market = unit, low = unit, at = now } }
    F.Engine.changed()
end
for rank = 1, 3 do
    addItem(100 + rank, 'Flask', 0, 'commodity')
    addItem(110 + rank, 'Herb', 0, 'commodity')
    addItem(120 + rank, 'Ore', 0, 'commodity')
end
addItem(131, 'Vial', 0, 'commodity')
Enum.TradeskillSlotDataType = { Reagent = 1, ModifiedReagent = 2, Currency = 3 }
SKILL, DIFFICULTY, BONUS, calls, open, known = 200, 300, 120, 0, true, true
concentration = 640
C_CurrencyInfo = C_CurrencyInfo or {}
C_CurrencyInfo.GetCurrencyInfo = function(id)
    return id == 3040 and { quantity = concentration, maxQuantity = 1000 } or nil
end
RANK = {}
for rank = 1, 3 do
    RANK[110 + rank] = { 5, (rank - 1) / 2 }
    RANK[120 + rank] = { 10, (rank - 1) / 2 }
end
function reached(infos)
    local sum = 0
    for _, one in ipairs(infos) do
        local w = RANK[one.reagent.itemID]
        if w then sum = sum + w[1] * w[2] * one.quantity end
    end
    return SKILL + BONUS * sum / 100
end
function rankAt(skill) return skill >= DIFFICULTY and 3 or skill >= DIFFICULTY / 2 and 2 or 1 end
local function slot(index, qty, ids, kind)
    local reagents = {}
    for i, id in ipairs(ids) do reagents[i] = { itemID = id } end
    return { required = true, quantityRequired = qty, reagents = reagents, dataSlotIndex = index, slotIndex = index,
        dataSlotType = kind }
end
SCHEMATIC = { recipeID = 900, name = 'Flask', outputItemID = 101, quantityMin = 2, quantityMax = 2,
    hasCraftingOperationInfo = true, reagentSlotSchematics = {
        slot(1, 1, { 131 }, 1), slot(1, 10, { 111, 112, 113 }, 2), slot(2, 5, { 121, 122, 123 }, 2) } }
C_TradeSkillUI = {
    GetAllRecipeIDs = function() return { 900 } end,
    GetRecipeSchematic = function() return SCHEMATIC end,
    GetRecipeInfo = function() return { recipeID = 900, learned = known, supportsQualities = true, maxQuality = 3,
        qualityIDs = { 1, 2, 3 } } end,
    GetRecipeQualityItemIDs = function() return { 101, 102, 103 } end,
    GetCraftingOperationInfo = function(id, infos, guid, concentrate)
        calls = calls + 1
        if not open then return nil end
        assert(guid == nil and concentrate == false)
        for _, one in ipairs(infos) do assert(one.reagent.itemID ~= 131, 'the vial is no quality material') end
        local skill = reached(infos)
        local rank = rankAt(skill)
        local starts = { 0, DIFFICULTY / 2, DIFFICULTY }
        local lower = starts[rank]
        local upper = starts[rank + 1] or lower
        return { recipeID = id, baseDifficulty = DIFFICULTY, bonusDifficulty = 0, baseSkill = SKILL,
            bonusSkill = math.floor(skill - SKILL), isQualityCraft = true, craftingQuality = rank, craftingQualityID = rank,
            quality = rank, lowerSkillThreshold = lower, upperSkillTreshold = upper, concentrationCurrencyID = 3040,
            concentrationCost = upper > lower and math.ceil(200 * (upper - skill) / (upper - lower)) or 0 }
    end,
}
price(101, 1000) price(102, 2000) price(103, 9000)
price(111, 100) price(112, 150) price(113, 300)
price(121, 200) price(122, 260) price(123, 500)
price(131, 10)
function visit()
    open = true
    fire('TRADE_SKILL_SHOW')
    run(2)
end
function row() return C.rowByID(C.profits(true), 900) end
function pick(rank, points)
    for _, o in ipairs(row().ranks) do
        if o.rank == rank and (o.points ~= nil) == (points or false) then return o end
    end
end
-- What the game itself would make of the materials of a choice.
function made(o)
    local infos = {}
    for _, m in ipairs(o.reagents) do
        if m[1] ~= 131 then infos[#infos + 1] = { reagent = { itemID = m[1] }, quantity = m[2] } end
    end
    return rankAt(reached(infos))
end
function units(o)
    local out = {}
    for _, m in ipairs(o.reagents) do out[#out + 1] = m[2] .. 'x' .. m[1] end
    table.sort(out)
    return table.concat(out, ' ')
end
"""


class Learning(unittest.TestCase):
    def test_a_visit_saves_what_the_game_says_of_the_recipe(self):
        run(RETAIL + """
        visit()
        local ranks = F.Engine.char().recipes[900].ranks
        assert(ranks, 'nothing was saved')
        assert(ranks.max == 3 and ranks.from == 2 and ranks.to == 3 and ranks.skill == 200)
        assert(ranks.starts[3] == 300 and ranks.items[3] == 103 and ranks.currency == 3040)
        assert(ranks.add[111] == 0 and ranks.add[113] == 6 and ranks.add[123] == 12 and ranks.add[122] == 6)
        assert(calls == 9, calls .. ' questions')""")

    def test_the_questions_are_spread_over_frames(self):
        run(RETAIL + """
        local clock = 0
        debugprofilestop = function() clock = clock + 3 return clock end
        fire('TRADE_SKILL_SHOW')
        assert(calls == 0, 'asked in the frame the window opened')
        run(0.1)
        assert(calls < 9, 'all in one frame')
        run(20)
        assert(calls == 9 and F.Engine.char().recipes[900].ranks)""")

    def test_an_unchanged_recipe_is_asked_once_a_visit(self):
        run(RETAIL + """
        visit()
        calls = 0
        fire('TRADE_SKILL_CLOSE') run(3) visit()
        assert(calls == 1, calls .. ' questions')
        assert(F.Engine.char().recipes[900].ranks.to == 3)""")

    def test_a_better_tool_is_noticed(self):
        run(RETAIL + """
        visit()
        SKILL = 290
        fire('TRADE_SKILL_CLOSE') run(3) visit()
        local ranks = F.Engine.char().recipes[900].ranks
        assert(ranks.skill == 290 and ranks.to == 3 and ranks.from == 2)""")

    def test_a_window_closed_too_early_keeps_the_last_answer(self):
        run(RETAIL + """
        visit()
        SKILL = 290
        fire('TRADE_SKILL_CLOSE') run(3)
        open = false
        fire('TRADE_SKILL_SHOW') run(2)
        local ranks = F.Engine.char().recipes[900].ranks
        assert(ranks and ranks.skill == 200)""")

    def test_what_was_learned_before_the_window_closed_is_priced(self):
        run(RETAIL + """
        local second = {}
        for field, value in pairs(SCHEMATIC) do second[field] = value end
        second.recipeID = 901
        C_TradeSkillUI.GetAllRecipeIDs = function() return { 900, 901 } end
        C_TradeSkillUI.GetRecipeSchematic = function(id) return id == 901 and second or SCHEMATIC end
        fire('TRADE_SKILL_SHOW')
        local now = 0
        debugprofilestop = function() now = now + 1 return now end
        assert(row() and not row().ranks, 'the row of before')
        for _ = 1, 9 do K.work(0) end
        assert(F.Engine.char().recipes[900].ranks and K.working(), 'one of two is done')
        assert(not row().ranks)
        fire('TRADE_SKILL_CLOSE')
        assert(row().ranks, 'the finished recipe still has its old row')""")

    def test_closing_the_window_stops_the_questions(self):
        run(RETAIL + """
        fire('TRADE_SKILL_SHOW') fire('TRADE_SKILL_CLOSE') run(2)
        assert(calls == 0 and not F.Engine.char().recipes[900].ranks)""")

    def test_recipes_without_ranks_and_ones_not_learned_are_not_asked(self):
        run(RETAIL + """
        known = false
        visit()
        assert(calls == 0 and not F.Engine.char().recipes[900].ranks)
        known = true
        C_TradeSkillUI.GetRecipeInfo = function() return { learned = true, supportsQualities = false } end
        fire('TRADE_SKILL_CLOSE') run(3) visit()
        assert(calls == 0 and not F.Engine.char().recipes[900].ranks)""")

    def test_wow_forever_asks_nothing(self):
        run(RETAIL.replace('120107', '16001') + """
        visit()
        assert(calls == 0 and not F.Engine.char().recipes[900].ranks and not row().ranks)""")

    def test_many_kinds_of_material_are_asked_one_by_one(self):
        run(RETAIL + """
        -- Four slots of three ranks are 81 choices.
        local list = SCHEMATIC.reagentSlotSchematics
        for n = 1, 2 do
            local ids = {}
            for rank = 1, 3 do
                local id = 140 + n * 10 + rank
                addItem(id, 'Dust', 0, 'commodity') price(id, 10 * rank)
                RANK[id], ids[rank] = { 0, 0 }, { itemID = id }
            end
            list[#list + 1] = { required = true, quantityRequired = 1, reagents = ids, dataSlotIndex = 2 + n, dataSlotType = 2 }
        end
        visit()
        assert(calls == 12, calls .. ' questions')
        local o = pick(3)
        assert(o and made(o) == 3, 'rank 3 is still found')
        -- No question was about these two together, and nobody sells the plainest of either.
        for _, id in ipairs({ 111, 113, 121, 123 }) do history['c:' .. id] = nil end
        F.Engine.changed()
        local e = row()
        assert(not e.missing and e.cost and made(e) == e.rank, tostring(e.missing) .. ' ' .. tostring(e.cost))""")

    def test_a_row_without_any_known_mix_says_a_price_is_missing(self):
        run(RETAIL + """
        visit()
        local ranks = F.Engine.char().recipes[900].ranks
        -- Both materials that are sold move the thresholds, so nothing tells their skill in a mix.
        ranks.add[112], ranks.add[113], ranks.tries = nil, nil, '11:2:200:0'
        history['c:111'] = nil
        C.forgetRows() F.Engine.changed()
        assert(row().missing and not row().cost)""")


class Prices(unittest.TestCase):
    def test_each_rank_has_its_own_materials_and_price(self):
        run(RETAIL + """
        visit()
        local two, three = pick(2), pick(3)
        assert(two and three and not pick(1), 'the skill is past rank 1')
        assert(two.cost == 10 + 1000 + 1000 and units(two) == '10x111 1x131 5x121', units(two))
        assert(two.out == 102 and three.out == 103 and made(three) == 3, units(three))
        assert(three.key == 'c:103' and three.exit == 9000)
        assert(three.cost > two.cost and three.profit == three.value - three.cost)""")

    def test_the_row_is_the_rank_that_brings_most(self):
        run(RETAIL + """
        visit()
        local e = row()
        assert(e.rank == 3 and e.out == 103 and e.profit == pick(3).profit)
        price(103, 2100)
        e = row()
        assert(e.rank == 2 and e.out == 102 and e.cost == 2010, e.rank .. ' ' .. e.cost)""")

    def test_a_rank_is_reached_with_the_cheapest_mix(self):
        # Against every mix there is, at prices drawn at random.
        run(RETAIL + """
        math.randomseed(7)
        local worst = 0
        visit()
        for round = 1, 60 do
            for _, id in ipairs({ 111, 121 }) do
                local p = math.random(50, 400)
                price(id, p)
                p = p + math.random(-60, 300) price(id + 1, math.max(1, p))
                p = p + math.random(-60, 500) price(id + 2, math.max(1, p))
            end
            local P = {}
            for _, id in ipairs({ 111, 112, 113, 121, 122, 123 }) do P[id] = history['c:' .. id].scan.market end
            local best
            for a = 0, 10 do for b = 0, 10 - a do for c = 0, 5 do for d = 0, 5 - c do
                local skill = 200 + 3 * a + 6 * b + 6 * c + 12 * d
                if skill >= 300 then
                    local cost = 10 + (10 - a - b) * P[111] + a * P[112] + b * P[113]
                        + (5 - c - d) * P[121] + c * P[122] + d * P[123]
                    best = math.min(best or cost, cost)
                end
            end end end end
            local o = pick(3)
            assert(made(o) == 3, 'round ' .. round .. ' makes rank ' .. made(o) .. ': ' .. units(o))
            assert(o.cost >= best, 'cheaper than possible')
            worst = math.max(worst, o.cost / best)
        end
        assert(worst < 1.06, 'up to ' .. worst .. ' times the cheapest mix')""")

    def test_a_better_material_that_costs_less_is_used(self):
        run(RETAIL + """
        visit()
        price(113, 20) price(123, 30)
        local e = row()
        assert(e.rank == 3 and units(e) == '10x113 1x131 5x123' and e.cost == 360, units(e))
        assert(not pick(2) or pick(2).cost > 360)""")

    def test_a_rank_whose_materials_nobody_sells_is_left_out(self):
        run(RETAIL + """
        visit()
        for _, id in ipairs({ 112, 113, 122, 123 }) do history['c:' .. id] = nil end
        F.Engine.changed()
        assert(pick(2) and not pick(3) and row().rank == 2 and not row().missing)
        history['c:111'] = nil
        F.Engine.changed()
        assert(row().missing == 111, tostring(row().missing))""")

    def test_a_material_can_take_fewer_units_than_the_others_of_its_slot(self):
        run(RETAIL + """
        -- 10 of herb 1, or 2 of herb 3, never both: the game has no mix for a slot whose amounts differ.
        SCHEMATIC.reagentSlotSchematics[2].reagents = { { itemID = 111 }, { itemID = 113 } }
        SCHEMATIC.reagentSlotSchematics[2].variableQuantities = { { reagent = { itemID = 113 }, quantity = 2 } }
        RANK[113], SKILL = { 30, 1 }, 220 -- one unit of it would do for rank 3
        price(113, 300)
        visit()
        assert(units(row()):find('2x113', 1, true) and not units(row()):find('x111', 1, true), units(row()))
        price(113, 2000)
        for _, o in ipairs(row().ranks) do
            assert(not (units(o):find('x111', 1, true) and units(o):find('x113', 1, true)), units(o))
        end
        local plan = C.plan(900, row(), 1, { anySales = true, force = true })
        for _, mat in ipairs(plan.all) do assert(mat.id ~= 113 or mat.needed == 2, mat.needed) end""")

    def test_gear_keeps_one_item_and_a_price_for_each_level(self):
        run(RETAIL + """
        addItem(201, 'Plate Helm', 0, 'gear')
        C_Item.GetDetailedItemLevelInfo = function(item)
            local n = tonumber(tostring(item):match(':(%d+)|h%[')) or 600
            return n, false, n
        end
        SCHEMATIC.outputItemID, SCHEMATIC.quantityMin, SCHEMATIC.quantityMax = 201, 1, 1
        C_TradeSkillUI.GetRecipeQualityItemIDs = function() return nil end
        C_TradeSkillUI.GetRecipeOutputItemData = function(id, infos, guid, quality)
            return { itemID = 201, icon = 1,
                hyperlink = '|cff1eff00|Hitem:201::::::::80:1484::1:1:' .. (600 + quality * 10) .. '|h[Plate Helm]|h|r' }
        end
        history['g:201:@620'] = { scan = { market = 50000, low = 50000, at = now } }
        history['g:201:@630'] = { scan = { market = 90000, low = 90000, at = now } }
        visit()
        assert(pick(2).key == 'g:201:@620' and pick(3).key == 'g:201:@630', tostring(pick(3).key))
        assert(row().rank == 3 and row().out == 201 and row().exit == 90000)""")


class Concentration(unittest.TestCase):
    def test_the_next_rank_is_priced_with_its_points(self):
        run(RETAIL + """
        BONUS = 40 -- the best materials end at 240: rank 3 takes concentration
        visit()
        assert(row().rank == 2 and not row().points and not pick(3))
        local o = pick(3, true)
        assert(o and o.out == 103 and o.points > 0, 'no choice with concentration')
        local gain = o.profit - math.max(0, row().profit)
        assert(math.abs(o.perPoint - gain / o.points) < 0.01 and row().focus == o)
        -- No other whole choice of materials brings more for a point.
        for herb = 111, 113 do for ore = 121, 123 do
            local cost = 10 + 10 * history['c:' .. herb].scan.market + 5 * history['c:' .. ore].scan.market
            local skill = reached({ { reagent = { itemID = herb }, quantity = 10 }, { reagent = { itemID = ore }, quantity = 5 } })
            local points = math.ceil(200 * (300 - skill) / 150)
            assert((o.value - cost - math.max(0, row().profit)) / points <= o.perPoint + 0.01, herb .. ' ' .. ore)
        end end""")

    def test_a_gain_is_counted_from_no_craft_when_the_others_lose(self):
        run(RETAIL + """
        BONUS = 40
        visit()
        price(102, 10)
        assert(row().profit < 0)
        local o = pick(3, true)
        assert(math.abs(o.perPoint - o.profit / o.points) < 0.01)""")

    def test_a_profit_that_needs_concentration_keeps_the_recipe_listed(self):
        run(RETAIL + """
        BONUS = 40
        visit()
        price(102, 10)
        F.db.settings.craftProfitOnly = true
        assert(#C.listed(C.profits()) == 1)
        price(103, 20)
        assert(#C.listed(C.profits()) == 0)""")

    def test_the_best_rank_has_no_concentration(self):
        run(RETAIL + """
        SKILL = 300
        visit()
        assert(row().rank == 3 and not row().focus and #row().ranks == 1)""")

    def test_a_plan_ends_with_the_points_there_are(self):
        run(RETAIL + """
        BONUS = 40
        visit()
        money = 10 ^ 9
        K.choose(900, '3c')
        local e = row()
        assert(e.points and e.rank == 3 and e.out == 103)
        concentration = e.points * 3 + 1
        local plan = C.plan(900, e, nil, { anySales = true })
        assert(plan.crafts == 3 and plan.limit == 'concentration', plan.crafts .. ' ' .. plan.limit)
        plan = C.plan(900, e, 5, { anySales = true, force = true })
        assert(plan.crafts == 5, 'a player may buy for the crafts of tomorrow')""")


class Choosing(unittest.TestCase):
    def test_a_rank_stays_chosen_until_it_cannot_be_made(self):
        run(RETAIL + """
        visit()
        assert(row().rank == 3)
        K.choose(900, '2')
        local e = row()
        assert(e.rank == 2 and e.cost == pick(2).cost and e.chosen)
        assert(F.Engine.char().craftRank[900] == '2')
        K.choose(900, nil)
        assert(row().rank == 3 and not row().chosen and not F.Engine.char().craftRank[900])
        K.choose(900, '1')
        assert(row().rank == 3, 'rank 1 cannot be made: the best again')""")

    def test_the_next_choice_goes_round(self):
        run(RETAIL + """
        BONUS = 40
        visit()
        local seen = {}
        for _ = 1, 4 do
            seen[#seen + 1] = tostring(F.Engine.char().craftRank and F.Engine.char().craftRank[900])
            K.next(row())
        end
        assert(table.concat(seen, ' ') == 'nil 2 3c nil', table.concat(seen, ' '))""")

    def test_the_materials_bought_are_those_of_the_rank(self):
        run(RETAIL + """
        visit()
        money = 10 ^ 9
        local e = row()
        local plan = C.plan(900, e, 2, { anySales = true, force = true })
        local per = {}
        for _, m in ipairs(e.reagents) do per[m[1]] = m[2] end
        local n = 0
        for _, mat in ipairs(plan.all) do
            n = n + 1
            assert(per[mat.id] and mat.needed == 2 * per[mat.id], mat.id .. ' ' .. mat.needed)
        end
        assert(n == #e.reagents and plan.cost == 2 * e.cost)""")


class Elsewhere(unittest.TestCase):
    NEXT = RETAIL + """
    -- A cauldron takes one flask of any rank; rank 3 is worth making because it sells for 9000.
    addItem(150, 'Cauldron', 0, 'commodity')
    price(150, 90000)
    visit()
    F.Engine.char().recipes[901] = { name = 'Cauldron', out = 150, n = 1, nMax = 1, learned = true, r = { { 103, 1 } },
        slots = { { options = { { 103, 1 } } } } }
    C.kept, C.few = nil, nil
    F.Engine.changed()
    """

    def test_a_material_is_made_in_the_rank_the_recipe_asks_for(self):
        run(self.NEXT + """
        local unit, source, recipe = C.materialCost(history, 103)
        assert(source == 'craft' and recipe.name == 'Flask' and unit == pick(3).cost / 2, unit .. ' ' .. source)
        price(103, 100)
        unit, source = C.materialCost(history, 103)
        assert(source == 'auction' and unit == 100)
        unit, source = C.materialCost(history, 101)
        assert(source == 'auction', 'rank 1 cannot be made')""")

    def test_a_plan_makes_the_material_with_the_mix_of_its_rank(self):
        run(self.NEXT + """
        money = 10 ^ 9
        local plan = C.plan(901, nil, 2, { anySales = true, force = true })
        local buys = {}
        for _, mat in ipairs(plan.all) do if mat.buy > 0 then buys[#buys + 1] = { mat.id, mat.buy } end end
        assert(units({ reagents = buys }) == units(pick(3)), units({ reagents = buys }))""")

    def test_the_cost_to_make_is_that_of_the_rank(self):
        run(self.NEXT + """
        local each, profit = C.costToMake(102)
        assert(each == pick(2).cost / 2 and profit == pick(2).profit / 2, tostring(each))
        assert(C.costToMake(103) == pick(3).cost / 2)
        assert(C.costToMake(101) == nil)""")

    def test_a_new_price_of_any_rank_redraws_the_recipe(self):
        run(RETAIL + """
        visit()
        assert(row().rank == 3)
        history['c:102'].scan.market, history['c:102'].scan.low = 99000, 99000
        C.priceChanged(102)
        assert(row().rank == 2, 'the row kept the old price')
        history['c:122'].scan.market = 1
        C.priceChanged(122)
        assert(pick(3).reagents and units(pick(3)):find('x122'), units(pick(3)))""")

    def test_check_all_asks_for_every_rank_that_can_be_made(self):
        run(RETAIL + """
        visit()
        local keys = {}
        for _, key in ipairs(C.keys()) do keys[key] = true end
        assert(keys['c:102'] and keys['c:103'] and keys['c:113'] and keys['c:131'] and not keys['c:101'])""")

    def test_stock_counts_every_rank(self):
        run(RETAIL + """
        visit()
        C.keep(900, 10)
        F.Compat.itemCount = function(id) return ({ [101] = 1, [102] = 2, [103] = 4 })[id] or 0 end
        local short = C.restock()[1]
        assert(short and short.have == 7 and short.crafts == 2, short and short.have)
        local needs = C.restockNeeds(C.restock())
        local e, n = row(), 0
        for _, m in ipairs(e.reagents) do n = n + 1 assert(needs[m[1]] == 2 * m[2], m[1]) end
        assert(n > 2)""")

    def test_a_mix_at_the_edge_of_a_rank_is_not_called_that_rank(self):
        run(RETAIL + """
        -- The skill of an answer is rounded: a mix counted at 300 can be 299.5 in the game.
        visit()
        local ranks = F.Engine.char().recipes[900].ranks
        for _, o in ipairs(row().ranks) do
            local skill = ranks.skill
            for _, m in ipairs(o.reagents) do skill = skill + (ranks.add[m[1]] or 0) * m[2] end
            assert(o.points or o.rank < 3 or skill >= 300 + K.MARGIN or units(o) == '10x113 1x131 5x123', units(o) .. ' ' .. skill)
        end""")

    def test_a_skill_lost_while_the_window_is_open_is_read_again(self):
        run(RETAIL + """
        visit()
        assert(pick(3))
        SKILL = 150 -- the flask that raised it ran out: no materials make rank 3 now
        C.craftCard(900, 1)
        run(3)
        local ranks = F.Engine.char().recipes[900].ranks
        assert(ranks.skill == 150 and not pick(3) and not ranks.margin, tostring(ranks.skill))""")

    def test_the_game_corrects_a_mix_that_falls_short(self):
        run(RETAIL + """
        visit()
        -- The last units of a slot count for less than the first ones here.
        local plain = reached
        reached = function(infos) return plain(infos) - (#infos > 2 and 9 or 0) end
        assert(made(pick(3)) == 2, 'the mix falls short: ' .. units(pick(3)))
        C.craftCard(900, 1)
        assert(F.Engine.char().recipes[900].ranks.margin > K.MARGIN)
        assert(made(pick(3)) == 3, units(pick(3)))""")


LOOK = RETAIL + r"""
local UI = F.UI
CreateAtlasMarkup = function(atlas) return '<' .. atlas .. '>' end
C_TradeSkillUI.GetItemReagentQualityInfo = function(id) return id ~= 131 and { iconChat = 'T' .. id % 10 } or nil end
BONUS = 80 -- the best materials end at 280: rank 3 takes concentration
visit()
UI.show('crafting')
function hover(r)
    tooltipLines = {}
    r.scripts.OnEnter(r)
    return GameTooltip:GetText() .. ' ## ' .. table.concat(tooltipLines, ' ## ')
end
"""


class Screens(unittest.TestCase):
    def both(self, code):
        """Runs `code` in the modern and in the classic look and returns what each answered."""
        answers = [run(LOOK + code)]
        lua = classic()
        answers.append(lua.execute(LOOK + code))
        return [clean(a) if isinstance(a, str) else a for a in answers]

    def test_the_name_has_the_rank_behind_it(self):
        for name in self.both("return UI.craftTable.rows[1].name:GetText()"):
            self.assertIn('Flask <T2>', name)

    def test_a_rank_without_an_icon_is_written_out(self):
        for name in self.both("""C_TradeSkillUI.GetItemReagentQualityInfo = nil
        UI.refresh()
        return UI.craftTable.rows[1].name:GetText()"""):
            self.assertIn('Flask (rank 2)', name)

    def test_the_hover_lists_every_rank_and_the_concentration(self):
        for text in self.both("return hover(UI.craftTable.rows[1])"):
            for part in ('10 x Herb <T1>', '1 x Vial (', 'Ranks', '<T2> = +', 'concentration = +', 'per point)',
                         'Concentration: 640 now, enough for'):
                self.assertIn(part, text)

    def test_recipes_sort_by_the_gold_of_a_point(self):
        # The simulated client says it is Retail only after the classic window was built: its page is built again.
        self.both("""
        if UI.classic then UI.createCrafting(CreateFrame('Frame', nil, UIParent)) end
        local second = { name = 'Plain', out = 150, n = 1, nMax = 1, learned = true, r = { { 131, 1 } },
            slots = { { options = { { 131, 1 } } } } }
        addItem(150, 'Plain', 0, 'commodity') price(150, 9 * 10 ^ 6)
        F.Engine.char().recipes[901] = second
        C.forgetRows() F.Engine.changed() UI.refresh()
        local head
        for _, h in ipairs(UI.craftTable.headers) do head = h:GetText():lower():find('gold a point') and h or head end
        assert(head and UI.craftTable.rows[1].recipe.id == 901)
        head:Click()
        assert(UI.craftTable.rows[1].recipe.id == 900)""")

    def test_wow_forever_keeps_its_columns(self):
        run(LOOK.replace('120107', '16001') + """
        assert(not UI.craftRank:IsShown())""")

    def test_the_button_changes_the_rank(self):
        for said in self.both("""
        UI.craftTable.rows[1]:Click()
        local b, seen = UI.craftRank, {}
        for _ = 1, 4 do
            seen[#seen + 1] = b:GetText() .. ' ' .. tostring(UI.craftSelected.rank)
            b:Click()
        end
        return table.concat(seen, ', ')"""):
            self.assertEqual('Best rank 2, Rank 2 2, Rank 3 + concentration 3, Best rank 2', said)

    def test_the_button_is_there_only_for_a_choice(self):
        self.both("""
        assert(not UI.craftRank:IsShown(), 'nothing is selected')
        UI.craftTable.rows[1]:Click()
        assert(UI.craftRank:IsShown())
        F.Engine.char().recipes[900].ranks = nil
        C.forgetRows() F.Engine.changed() UI.refresh()
        assert(not UI.craftRank:IsShown(), 'a recipe without ranks')""")

    def test_the_plan_says_the_concentration_ends_it(self):
        for text in self.both("""
        money = 10 ^ 9
        K.choose(900, '3c')
        concentration = row().points + 1
        UI.refresh()
        UI.craftTable.rows[1]:Click()
        local plan = C.plan(900, UI.craftSelected, nil, { anySales = true })
        return table.concat(UI.craftPlanLines(UI.craftSelected, plan), ' ## ')"""):
            self.assertIn('the concentration you have now', text)
            self.assertIn('Ranks', text)
            self.assertIn('enough for 1 crafts', text)

    def test_the_materials_to_buy_say_their_rank(self):
        for text in self.both("""
        money = 10 ^ 9
        UI.craftTable.rows[1]:Click()
        UI.craftStartRun()
        local out = {}
        for _, r in ipairs(UI.materialPopup.rows) do out[#out + 1] = r:IsShown() and r.name:GetText() or nil end
        return table.concat(out, ', ')"""):
            self.assertIn('Herb <T1>', text)
            self.assertIn('Ore <T1>', text)

    def test_the_panel_beside_the_profession_window(self):
        for text in self.both("""
        ProfessionsFrame = CreateFrame('Frame', 'ProfessionsFrame', UIParent)
        ProfessionsFrame.rightProfessionTabs = {}
        EventRegistry:TriggerEvent('ProfessionsFrame.Show')
        EventRegistry:TriggerEvent('ProfessionsRecipeListMixin.Event.OnRecipeSelected', { recipeID = 900 })
        local panel = UI.common.professionPanel
        assert(panel.rank:IsShown() and panel.focus:IsShown())
        local tall
        panel.SetHeight = function(_, height) tall = height end
        UI.common.refreshProfession()
        local before = tall
        local text = panel.title:GetText() .. ' / ' .. panel.focus:GetText() .. ' / ' .. panel.rank:GetText()
        panel.rank:Click()
        assert(panel.rank:GetText() == 'Rank 2' and panel.row.chosen)
        text = text .. ' / ' .. hover(panel.figures)
        F.Engine.char().recipes[900].ranks = nil
        C.forgetRows() F.Engine.changed() UI.common.refreshProfession()
        assert(not panel.rank:IsShown() and not panel.focus:IsShown() and tall < before)
        return text"""):
            self.assertRegex(text, r'^Flask <T2> / \+.* for \d+ / Best rank / ')
            self.assertIn('10 x Herb <T1>', text)

    def test_the_panel_counts_the_stock_of_every_rank(self):
        self.both("""
        F.Compat.itemCount = function(id) return ({ [101] = 1, [102] = 2, [103] = 4 })[id] or 0 end
        ProfessionsFrame = CreateFrame('Frame', 'ProfessionsFrame', UIParent)
        ProfessionsFrame.rightProfessionTabs = {}
        EventRegistry:TriggerEvent('ProfessionsFrame.Show')
        EventRegistry:TriggerEvent('ProfessionsRecipeListMixin.Event.OnRecipeSelected', { recipeID = 900 })
        local said = UI.common.professionPanel.keepLabel:GetText()
        assert(said:find('now 7', 1, true), said)""")


if __name__ == '__main__':
    unittest.main()
