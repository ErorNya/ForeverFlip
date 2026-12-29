"""The levelling planner: a route over the shipped recipe table at given prices."""
import unittest

from test_addon import SETUP, run


class LevellingTests(unittest.TestCase):
    def test_every_profession_has_a_route(self):
        run(SETUP + """local P = ForeverFlip.Levelling
        for _, line in ipairs(P.LINES) do
            local plan = P.plan({ line = line, skill = 1, target = 150, price = function() return 100 end,
                patternPrice = function() return 1000 end })
            assert(#plan.steps > 0 and plan.to > 1, line .. ' ' .. plan.to)
            local at = 1
            for _, s in ipairs(plan.steps) do
                if s.kind == 'craft' then
                    assert(s.from == at and s.to > s.from and s.crafts >= 1 and s.safe >= s.crafts, line)
                    at = s.to
                end
            end
            assert(at == plan.to and next(plan.materials))
            local list, total = P.shopping(plan, function() return 0 end, function() return 100 end)
            assert(#list > 0 and total > 0)
        end""")

    def test_a_recipe_with_a_cooldown_is_no_step_and_makes_no_part(self):
        # Mooncloth (95 hours) and transmutes: at these prices each would be the cheapest way to a point.
        for line, skill, materials in ((197, 250, '[14256] = 1, [14342] = 1000000'),
                                       (171, 275, '[7076] = 1, [7078] = 1, [7080] = 1, [7082] = 1, [12803] = 1')):
            with self.subTest(line=line):
                run(SETUP + f"""local F = ForeverFlip
                local cheap = {{ {materials} }}
                local known = {{}}
                for spell in pairs(F.Crafting.COOLDOWN) do known[spell] = true end
                local plan = F.Levelling.plan({{ line = {line}, skill = {skill}, target = 300, known = known,
                    price = function(item) return cheap[item] or 5000 end, patternPrice = function() return 100 end }})
                assert(#plan.steps > 0)
                for _, s in ipairs(plan.steps) do
                    assert(not s.spell or not F.Crafting.COOLDOWN[s.spell], tostring(s.spell) .. ' x' .. tostring(s.crafts))
                end
                """)

    def test_cooking_and_mining_have_their_own_ranks(self):
        run(SETUP + """local P = ForeverFlip.Levelling
        local function ranks(line, skill, level)
            local out = {}
            local plan = P.plan({ line = line, skill = skill, target = 300, maxSkill = 150, level = level,
                price = function() return 100 end, patternPrice = function() return 1000 end })
            for _, s in ipairs(plan.steps) do if s.kind == 'rank' then out[s.rank.name] = s end end
            return out, plan
        end
        local cook = ranks(185, 140, 60)
        assert(cook.Expert.rank.how == 'book' and cook.Expert.rank.item == 16072 and cook.Expert.cost == 100)
        assert(cook.Artisan.rank.how == 'quest' and cook.Artisan.cost == 0)
        local mine = ranks(186, 230, 24)
        assert(not mine.Expert)
        local rank
        for _, r in ipairs(P.RANKS_BY_LINE[186]) do if r.name == 'Artisan' then rank = r end end
        assert(rank.level == 25 and rank.skill == 200 and rank.cost == 50000)""")

    def test_a_dish_for_the_iron_oven_waits_until_the_character_can_place_one(self):
        run(SETUP + """local F = ForeverFlip
        local P = F.Levelling
        local oven = 1263067
        local function dishes(known)
            local n = 0
            local plan = P.plan({ line = 185, skill = 280, target = 300, known = known,
                price = function(item) return item == 13888 and 1 or 5000 end,
                patternPrice = function() return 10 end })
            for _, s in ipairs(plan.steps) do n = n + (F.Static.recipeStations[s.spell or 0] == oven and 1 or 0) end
            return n
        end
        assert(F.Static.recipeStations[18245] == oven)
        assert(dishes({ [18245] = true }) == 0, 'no oven yet')
        assert(dishes({ [18245] = true, [oven] = true }) > 0, 'Lobster Stew is the cheapest')""")

    def test_mining_says_that_ore_raises_the_skill_too(self):
        run(SETUP + """local F, UI = ForeverFlip, ForeverFlip.UI
        addItem(2770, 'Copper Ore', 10, 'commodity')
        F.Levelling.price = function() return 100 end
        UI.show('levelling')
        local function words(line)
            UI.levelling.line = line
            UI.levelFrom:SetText('1')
            UI.levelTo:SetText('60')
            UI.levelPlan:Click()
            return UI.levelling.detail.lines.full()
        end
        assert(words(186):find('Mining ore raises the skill too', 1, true), words(186))
        assert(not words(129):find('Mining ore', 1, true))""")

    def test_mooncloth_is_bought_for_a_product_not_made(self):
        # Only one product can be made here, out of Mooncloth, and only Felcloth is sold.
        run(SETUP + """local P = ForeverFlip.Levelling
        local product
        for _, spell in ipairs(P.spells(197)) do
            local r = P.recipe(197, spell)
            for _, one in ipairs(r.reagents) do
                if one[1] == 14342 and r.learn and r.learn <= 290 and r.grey > 300 then product = r end
            end
        end
        local sold = { [14256] = 1 }
        for _, one in ipairs(product.reagents) do if one[1] ~= 14342 then sold[one[1]] = 1 end end
        local function plan()
            return P.plan({ line = 197, skill = 290, target = 291, known = { [18560] = true, [product.spell] = true },
                price = function(item) return sold[item] end })
        end
        for _, s in ipairs(plan().steps) do assert(s.spell ~= product.spell, 'made of Mooncloth nobody can make in time') end
        sold[14342] = 1000
        local steps = plan().steps
        assert(steps[#steps].spell == product.spell and plan().materials[14342], 'bought, it can')""")

    def test_what_is_owned_is_not_bought(self):
        run(SETUP + """local P = ForeverFlip.Levelling
        local function plan(have)
            return P.plan({ line = 129, skill = 1, target = 30, badLuck = false,
                price = function() return 100 end, have = have })
        end
        local list = P.shopping(plan(function() return 1000 end), function() return 1000 end,
            function() return 100 end)
        for _, row in ipairs(list) do assert(row.buy == 0, row.item) end
        local cheap = P.shopping(plan(nil), function() return 0 end, function() return 100 end)
        assert(cheap[1].item == 2589 and cheap[1].buy >= 29, cheap[1].item .. ' ' .. cheap[1].buy)""")

    def test_materials_in_the_mail_are_owned(self):
        run(SETUP + """local F = ForeverFlip
        local before = F.Levelling.have(2589)
        F.Engine.char().stock = { mail = { [2589] = 7 } }
        assert(F.Levelling.have(2589) == before + 7, F.Levelling.have(2589))""")

    def test_route_and_material_selection_share_the_panel_above_the_chart(self):
        run(SETUP + """
        local F, UI = ForeverFlip, ForeverFlip.UI
        local P, state = F.Levelling, UI.levelling
        addItem(2589,'Linen Cloth',10,'commodity')
        P.have=function() return 2 end
        P.price=function() return 120 end
        P.listed=function() return 3 end
        UI.show('levelling')
        assert(not state.detail:IsShown() and not UI.levelShop:IsEnabled() and not UI.levelView:IsEnabled())
        state.line=129
        UI.levelFrom:SetText('1')
        UI.levelTo:SetText('30')
        UI.levelPlan:Click()
        local detail, plan = state.detail, state.plan
        assert(plan and #plan.steps>0 and detail:IsVisible())
        UI.ensurePage('crafting')
        assert(detail.layoutHeight==UI.craftDetail.layoutHeight)
        assert(detail.lines.full():find('First Aid') and detail.lines.full():find('Recipes'))
        assert(detail.lines.full():find('Net cost') and detail.lines.full():find('shown in red'))
        assert(UI.levelShop:IsEnabled() and UI.levelView:IsEnabled())
        UI.levelTable.rows[1]:Click()
        assert(state.step==plan.steps[1] and detail.parts.rows[1].name:GetText()=='Linen Cloth')
        assert(state.insight.name:GetText()=='Linen Cloth')
        UI.levelTable.rows[1]:Click()
        assert(not state.step and detail.lines.full():find('Net cost'))
        UI.levelView:Click()
        assert(state.view=='buy' and not state.step)
        UI.levelBuyTable.rows[1]:Click()
        assert(state.material==2589 and detail.uses.rows[1]:IsShown() and not detail.parts.rows[1]:IsVisible())
        assert(detail.lines.full():find('scan found 3 units') and detail.lines.full():find('entire plan'))
        assert(state.insight.empty:GetText()~='Select an item to see its prices.')
        UI.levelBuyTable.rows[1]:Click()
        assert(not state.material and detail.lines.full():find('Net cost'))
        UI.levelView:Click()
        assert(state.view=='route')
        UI.levelRoute.pick(state.route)
        assert(not state.plan and not detail:IsShown() and not UI.levelShop:IsEnabled())
        assert(state.view=='route' and state.routeFrame:IsShown())
        """)

    def test_route_values_all_materials_once_and_reprices_when_shopping_changes(self):
        run(SETUP + """
        local P=ForeverFlip.Levelling
        local rate=10
        local function have() return 2 end
        local function price() return rate end
        local plan=P.plan({line=129,skill=1,target=20,have=have,price=price})
        local s=plan.steps[1]
        assert(s.crafts>=1 and #s.materials>0 and s.costPerCraft==10)
        rate=20
        local list=P.shopping(plan,have,price)
        assert(s.costPerCraft==20 and list[1].cost==(list[1].need-2)*20)
        rate=nil
        P.shopping(plan,have,price)
        assert(not s.costPerCraft)
        """)

    def test_shop_is_unavailable_for_owned_or_unpriced_materials(self):
        run(SETUP + """
        local F, UI = ForeverFlip, ForeverFlip.UI
        local P, state = F.Levelling, UI.levelling
        addItem(2589,'Linen Cloth',10,'commodity')
        UI.show('levelling')
        state.line=129
        P.have=function() return 0 end
        P.price=function() return nil end
        UI.levelFrom:SetText('-1')
        UI.levelTo:SetText('30')
        UI.planLevelling()
        assert(UI.levelFrom:GetText()=='1' and state.plan.from==1)
        assert(not UI.levelShop:IsEnabled() and state.detail.lines.full():find('estimate excludes'))
        P.price=function() return 100 end
        P.have=function() return 1000 end
        UI.refreshLevelling()
        assert(not UI.levelShop:IsEnabled() and state.detail.lines.full():find('already have'))
        P.have=function() return 0 end
        UI.refreshLevelling()
        assert(UI.levelShop:IsEnabled() and state.detail.parts.rows[1].name:GetText()=='Linen Cloth')
        """)

    def test_the_page_plans_and_lists(self):
        run(SETUP + """local F, UI = ForeverFlip, ForeverFlip.UI
        UI.attach()
        UI.show('levelling')
        UI.refreshLevelling()
        UI.levelFrom:SetText('1')
        UI.levelTo:SetText('60')
        UI.planLevelling()
        assert(UI.levelling.plan and UI.levelling.plan.to <= 60)
        UI.levelling.view = 'buy'
        UI.refreshLevelling()""")



class LevellingPageTests(unittest.TestCase):
    PLAN = SETUP + '''local F, UI = ForeverFlip, ForeverFlip.UI
    local P, state = F.Levelling, UI.levelling
    addItem(2589, 'Linen Cloth', 10, 'commodity')
    for _ = 1, 4 do addAuction(2589, 120, 50) end
    fullScan()
    P.have = function() return 0 end
    UI.show('levelling')
    state.line = 129
    UI.levelFrom:SetText('1'); UI.levelTo:SetText('30')
    UI.levelPlan:Click()
    '''

    def test_shop_materials_buys_on_the_levelling_page(self):
        run(self.PLAN + '''assert(UI.levelShop:IsEnabled())
        UI.levelShop:Click()
        assert(UI.section == 'levelling' and UI.materialPopup and UI.materialPopup:IsShown() and not UI.materialRun,
            'the material review opens on Levelling')
        assert(not F.Shopping.saved('c:2589'), 'the material order stays on Levelling')
        UI.materialPopup.confirm:Click()
        assert(UI.materialRun and UI.materialRun.owner == 'level', 'it starts after confirmation')
        UI.refresh()
        assert(UI.levelShop:GetText():find('Linen Cloth', 1, true) and UI.levelStop:IsShown() and not UI.levelPlan:IsShown())
        UI.levelStop:Click(); UI.refresh()
        assert(not UI.materialRun and UI.levelPlan:IsShown())''')

    def test_a_material_names_the_reserve_beside_its_recipes(self):
        run(self.PLAN + '''UI.levelTo:SetText('90'); UI.levelPlan:Click()
        UI.common.switchLevelView()
        local rows = P.shopping(state.plan, P.have, P.price, P.listed)
        local asked, reserves = 0, 0
        for _, row in ipairs(rows) do
            local lines, total, reserve = nil, 0, nil
            local fill = state.detail.fillUses
            state.detail.fillUses = function(note, uses, id) lines = uses; return fill(note, uses, id) end
            state.material = row.item
            UI.refresh()
            state.detail.fillUses = fill
            for i, line in ipairs(lines) do
                total = total + line.need
                if line.name == 'Reserve for unlucky crafts' then
                    assert(i == #lines and line.need > 0 and not line.pick)
                    assert(line.cost == (row.unit and row.unit * line.need))
                    reserve = line.need
                end
            end
            assert(total == row.need or total > row.need and not reserve, total .. ' of ' .. row.need)
            asked, reserves = asked + 1, reserves + (reserve and 1 or 0)
        end
        assert(asked == #rows and reserves > 0, reserves .. ' of ' .. asked)''')

    BADGE = PLAN + '''
    local function badge(id)
        for _, chip in ipairs(UI.chips) do
            if chip.row.id == id then return tonumber(chip.row.ffBadge.text:GetText()) end
        end
    end
    '''

    def test_the_tab_counts_the_steps_of_the_plan_on_the_page(self):
        run(self.BADGE + '''local seen = {}
        for _, target in ipairs({ '30', '90', '60' }) do
            UI.levelTo:SetText(target)
            UI.levelPlan:Click()
            local steps = #state.plan.steps
            assert(badge('levelling') == steps, target .. ': ' .. tostring(badge('levelling')) .. ' of ' .. steps)
            seen[steps] = true
        end
        assert(seen[badge('levelling')] and next(seen, next(seen)), 'the plans have different lengths')
        UI.levelRoute.pick('fastest')
        assert(not state.plan and badge('levelling') == 0, 'another route starts without a plan')''')

    def test_the_crafting_tab_counts_with_its_own_filters(self):
        run(self.BADGE + '''F.Crafting.visibleCount = function()
            return F.db.settings.craftProfitOnly and 3 or F.db.settings.hideUnlearned and 17 or 692
        end
        UI.show('crafting')
        for _, case in ipairs({ { true, true, 3 }, { true, false, 17 }, { false, false, 692 } }) do
            F.db.settings.hideUnlearned, F.db.settings.craftProfitOnly = case[1], case[2]
            UI.refresh()
            assert(badge('crafting') == case[3], tostring(badge('crafting')) .. ' of ' .. case[3])
        end''')

    def test_the_hint_of_a_choice_does_not_cover_its_list(self):
        run(self.PLAN + '''local field = UI.levelRoute
        for _, frame in ipairs({ UIParent, field }) do frame.GetEffectiveScale = function() return 1 end end
        local function enter() field:GetScript('OnEnter')(field) end
        GameTooltip:Hide()
        enter()
        assert(GameTooltip:IsShown(), 'the hint is there before the list')
        field:Click()
        assert(UI.popup:IsShown() and UI.popup.rows[3].label:GetText() == 'Fastest')
        assert(not GameTooltip:IsShown(), 'the hint stands where the list opens')
        enter()
        assert(not GameTooltip:IsShown(), 'also when the pointer comes back to the field')
        UI.popup.rows[3]:Click()
        assert(state.route == 'fastest' and not UI.popup:IsShown())
        enter()
        assert(GameTooltip:IsShown())''')

    def test_the_route_shows_where_a_product_sells(self):
        run(self.PLAN + '''local t = UI.levelTable
        assert(#t.headers >= 7 or t.headers[7], 'Product, Est./day and Sale chance columns')
        local r = t.rows[1]
        assert(r.cols[5]:GetText() and r.cols[6]:GetText() and r.cols[7]:GetText())''')

    def test_the_product_and_its_chance_are_what_the_step_makes(self):
        run(self.PLAN + '''local M, D = F.Market, F.Deals
        F.db.settings.duration = 1
        local step
        for _, s in ipairs(state.plan.steps) do
            if s.recipe and s.recipe.item > 0 and s.crafts > 1 then step = step or s end
        end
        local id, key = step.recipe.item, 'c:' .. step.recipe.item
        step.recipe = setmetatable({ makes = 2 }, { __index = step.recipe })
        addItem(id, 'Bandage', 50, 'commodity')
        local s = { pairs = 20, hours = 24, at = now - 60, confirmedUnits = 60, lots = 0, b = {}, bl = {}, log = {} }
        M.bucketAdd(s.b, 200, 60)
        F.Data.market(F.db, F.Engine.scope()).history[key] =
            { scan = { market = 200, low = 200, at = now - 60 }, sales = s }
        F.AH.resetDeposits()
        F.Engine.changed(); UI.refresh()
        local row
        for _, r in ipairs(UI.levelTable.rows) do if r.step == step then row = r end end
        assert(UI.levelTable.headers[6]:GetText():upper() == 'PRODUCT', UI.levelTable.headers[6]:GetText())
        local units = step.crafts * 2
        local value = M.net(200, 2) - M.postDeposit(id, 'commodity', 2, 1)
        assert(row.cols[5]:GetText() == F.Util.tableMoney(value), row.cols[5]:GetText())
        local all, one = D.saleChanceOf(key, 200, units, now, nil, 2), D.saleChanceOf(key, 200, 1, now, nil, 24)
        assert(all < one)
        assert(row.cols[7]:GetText() == UI.saleChanceText(all), row.cols[7]:GetText() .. ' for ' .. units)''')

    def test_steps_share_the_materials_in_the_bags(self):
        run(self.PLAN + '''UI.levelTo:SetText('90'); UI.levelPlan:Click()
        local need, steps = {}, {}
        for _, s in ipairs(state.plan.steps) do
            for _, m in ipairs(s.materials or {}) do
                if m[1] == 2589 then steps[#steps + 1], need[#need + 1] = s, m[2] end
            end
        end
        assert(#steps > 1, 'two steps take the same cloth')
        P.have = function(id) return id == 2589 and need[1] + 1 or 0 end
        local shown = {}
        local fill = state.detail.fill
        state.detail.fill = function(caption, note, rows, about)
            for _, r in ipairs(rows) do if r.id == 2589 then shown[#shown + 1] = r end end
            return fill(caption, note, rows, about)
        end
        for i = 1, 2 do state.step = steps[i]; UI.refresh() end
        assert(shown[1].buy == 0, 'the first step has enough')
        assert(shown[2].have == 1 and shown[2].buy == need[2] - 1, shown[2].have .. ' left for the second')''')

if __name__ == "__main__":
    unittest.main()
