"""Crafting profits from saved recipes and disenchant deals."""

import unittest

from test_addon import SETUP, run
from test_classic_ui import classic

CRAFT = SETUP + '''local F=ForeverFlip
addItem(50,'Bolt of Linen Cloth',100,'commodity')
addItem(51,'Coarse Thread',5,'commodity')
for i=1,4 do addAuction(50,900,5) end
C_TradeSkillUI={
  GetAllRecipeIDs=function() return {2963} end,
  GetRecipeSchematic=function(id) return {name='Bolt of Linen Cloth',outputItemID=50,quantityMin=1,
    reagentSlotSchematics={{required=true,quantityRequired=2,reagents={{itemID=10}}}}} end,
}
fullScan()
'''


class CraftingTests(unittest.TestCase):
    def test_an_item_still_loading_leaves_no_material_or_product_out(self):
        for missing in (11, 12):
            with self.subTest(missing=missing):
                run(SETUP + '''local F = ForeverFlip
                local c, D = F.Engine.char(), F.Data
                for id = 10, 12 do addItem(id, 'Item ' .. id, 1, 'commodity') end
                c.recipes = { [900] = { name = 'Bar', out = 12, n = 1, nMax = 1, learned = true, r = { { 10, 1 }, { 11, 1 } } } }
                D.addPosition(c, 'c:10', 'Ore', 1, 100, 'flip', nil, now)
                D.addPosition(c, 'c:11', 'Coal', 1, 200, 'flip', nil, now)
                items[%d].cached = false
                fire('UNIT_SPELLCAST_SUCCEEDED', 'player', 'craft-1', 900)
                items[%d].cached = true
                fire('ITEM_KEY_ITEM_INFO_RECEIVED', %d); run(2)
                assert(not c.positions['c:10'] and not c.positions['c:11'], 'both materials are used')
                assert(c.positions['c:12'].cost == 300, c.positions['c:12'].cost)''' % ((missing,) * 3))

    def test_recipes_are_learned_when_the_profession_window_opens(self):
        run(CRAFT + '''fire('TRADE_SKILL_SHOW')
        local c=F.Data.char(F.db,F.Engine.owner());local r=c.recipes[2963]
        assert(r and r.out==50 and r.r[1][1]==10 and r.r[1][2]==2)''')

    def test_profit_uses_material_and_product_prices(self):
        run(CRAFT + '''fire('TRADE_SKILL_SHOW')
        local p=F.Crafting.profits()[1]
        local cloth=F.Data.market(F.db,F.Engine.scope()).history['c:10'].scan.market
        local bolt=F.Data.market(F.db,F.Engine.scope()).history['c:50'].scan.market
        assert(p.cost==2*cloth,p.cost)
        assert(p.value==F.Market.net(bolt,1)-F.Market.postDeposit(50,'commodity',1) and p.route=='auction')
        assert(p.profit==p.value-p.cost)''')

    def test_material_routes_keep_only_the_current_rows(self):
        run(CRAFT + '''fire('TRADE_SKILL_SHOW')
        local C=F.Crafting
        local row=C.profits()[1]
        local first=C.materialRoutes(10)
        assert(#first==1 and first[1].row==row,'the recipe is a route for its material')
        assert(C.materialRoutes(10)[1]==first[1],'same rows: the routes are reused')
        for n=1,40 do
          F.Engine.changed()
          local list=C.materialRoutes(10)
          assert(#list==1 and list[1].value==first[1].value and list[1].name==first[1].name)
          C.materialRoutes(51)
        end
        assert(C.few.routes[10][1].row~=row,'only the newest rows are held')
        local n=0
        for _ in pairs(C.few.routes) do n=n+1 end
        assert(n==1,'one entry per item of the current rows (51 has no route): '..n)''')

    def test_merchant_price_is_used_when_cheaper(self):
        run(CRAFT + '''F.Crafting.rememberMerchantPrice(10,10)
        fire('TRADE_SKILL_SHOW');assert(F.Crafting.profits()[1].cost==20)''')

    def test_missing_material_price_is_reported(self):
        run(CRAFT + '''C_TradeSkillUI.GetRecipeSchematic=function() return {name='X',outputItemID=50,quantityMin=1,
          reagentSlotSchematics={{quantityRequired=1,reagents={{itemID=51}}}}} end
        fire('TRADE_SKILL_SHOW');assert(F.Crafting.profits()[1].missing==51)''')

    def test_crafting_page_lists_the_recipe(self):
        run(CRAFT + '''fire('TRADE_SKILL_SHOW');local UI=F.UI;UI.show('crafting')
        assert(UI.craftTable.rows[1].recipe and UI.craftTable.rows[1].name:GetText()=='Bolt of Linen Cloth')
        UI.craftTable.rows[1]:Click();assert(UI.craftShop:IsEnabled())''')

    def test_crafting_totals_include_loss_making_rows_and_deposit_risk(self):
        run(CRAFT + '''fire('TRADE_SKILL_SHOW')
        local UI = F.UI
        UI.show('crafting')
        local loss = {id=9001, out=51, cost=900, value=800, profit=-100, route='auction'}
        local gain = {id=9002, out=50, cost=100, value=350, profit=250, route='auction', saleChance=.25, risk=10}
        F.Crafting.profits = function() return {loss, gain} end
        UI.refreshCrafting()
        local totals, money = UI.craftTotals, F.Util.tileMoney
        assert(type(totals)=='table' and type(getmetatable(totals).__call)=='function')
        local tiles = totals.tiles
        assert(tiles[2].value:GetText()==money(1000))
        assert(tiles[3].value:GetText()==money(150))
        assert(tiles[4].value:GetText()==money(118)) -- 360 x 25% + (180 left - 10 deposit) x 75% - 100
        assert(tiles[1].value:GetText()=='2 items',tiles[1].value:GetText())
        assert(tiles[2].sub:GetText()=='Materials of one craft')
        assert(tiles[3].sub:GetText()=='after fees')
        assert(tiles[4].sub:GetText()=='weighted by Sale chance')
        assert(UI.craftTable.rows[1].cols[4]:GetText():find('-'..F.Util.money(100),1,true))
        gain.saleChance = 0
        UI.refreshCrafting()
        assert(tiles[4].value:GetText()==money(70)) -- 180 left - 10 deposit - 100
        gain.route, gain.risk = 'vendor', 0
        UI.refreshCrafting()
        assert(tiles[4].value:GetText()==money(250))
        loss.route = 'vendor'
        UI.refreshCrafting()
        assert(tiles[4].value:GetText()==money(150))
        totals(0, nil, nil, nil)
        for i=2,4 do assert(tiles[i].value:GetText()==money(0)) end
        ''')

    def test_multi_output_price_is_per_unit_but_product_and_profit_are_per_craft(self):
        run(CRAFT.replace('quantityMin=1', 'quantityMin=3') + '''
        fire('TRADE_SKILL_SHOW')
        local row = F.Crafting.profits()[1]
        assert(row.route == 'auction' and row.n == 3)
        assert(row.exit == 900 and row.risk == F.Market.postDeposit(50, 'commodity', 3) and row.risk > 0)
        assert(row.value == F.Market.net(900, 3) - row.risk)
        assert(row.profit == row.value - row.cost)
        F.Deals.sellPriceOf = function() return nil end
        F.Crafting.kept = nil
        row = F.Crafting.profits()[1]
        assert(row.route == 'vendor' and row.value == 300 and row.exit == 100)
        assert(row.risk == 0 and row.profit == 300 - row.cost)
        ''')

    def test_selected_recipe_shows_sale_alternatives(self):
        run(CRAFT + '''F.Crafting.rememberMerchantPrice(50,77);fire('TRADE_SKILL_SHOW')
        local UI=F.UI;UI.show('crafting');UI.craftTable.rows[1]:Click()
        local text=UI.craftPlanText.full()
        assert(text:find('Net per item',1,true) and text:find('Vendor',1,true),text)''')

    def test_preview_uses_the_crafted_item_before_and_after_selection(self):
        run(CRAFT + '''fire('TRADE_SKILL_SHOW')
        local UI=F.UI
        UI.show('crafting')
        local view, row=UI.craftInsight, UI.craftTable.rows[1]
        local asset, opacity, listed
        function view.icon:SetTexture(file) asset=file end
        function view.icon:SetAlpha(alpha) opacity=alpha end
        function row.icon:SetTexture(file) listed=file end
        C_Item.GetItemIconByID=function(id) return id==50 and 123456 or 134400 end
        UI.refreshCrafting()
        assert(asset==123456 and asset==listed and not UI.craftSelected,'use the product, not the spell')
        assert(opacity==1,'the first row preview must show its icon before selection')
        assert(view.name:GetText()=='Bolt of Linen Cloth')
        row:Click()
        assert(UI.craftSelected and asset==123456 and opacity==1)
        C_Item.GetItemIconByID=function() return 134400 end
        UI.refreshCrafting()
        assert(type(asset)=='string' and asset==listed and opacity==1,'same fallback while loading')
        C_Item.GetItemIconByID=function() return 789123 end
        UI.refreshCrafting()
        assert(asset==789123 and listed==asset and opacity==1,'replace the fallback when the item arrives')''')

    def test_preview_uses_the_sale_key_or_only_the_output_while_loading(self):
        run(CRAFT + '''fire('TRADE_SKILL_SHOW')
        local UI=F.UI
        UI.show('crafting')
        local view=UI.craftInsight
        local asset, key
        function view.icon:SetTexture(file) asset=file end
        C_Item.GetItemIconByID=function(id) return id==50 and 123456 or 134400 end
        local fill=UI.fillInsight
        UI.fillInsight=function(v,o,...)
            if v==view then key=o and o.key end
            return fill(v,o,...)
        end
        F.AH.keyFor=function(id) if id==50 then return 'g:50:#0','gear' end end
        UI.refreshCrafting()
        assert(key=='g:50:#0','use the same market key as the craft price')
        F.AH.keyFor=function() return nil end
        UI.refreshCrafting()
        assert(key==nil and asset==123456,'an unknown market key must not hide a known item')
        assert(view.name:GetText()=='Bolt of Linen Cloth' and view.h==nil)''')

    def test_every_sale_chance_column_pairs_the_percentage_with_a_reusable_bar(self):
        run(CRAFT + """
        fire('TRADE_SKILL_SHOW')
        local UI=F.UI
        UI.show('crafting')
        for _,list in ipairs({UI.craftTable,UI.dealTable,UI.sellTable,UI.bidTable}) do
            for _,r in ipairs(list.rows) do assert(r.chanceBar and r.chanceBar.fill and r.chanceBar.track) end
        end
        local row=UI.craftTable.rows[1]
        local data=assert(row.recipe)
        F.Crafting.profits=function() return {data} end
        local bar=row.chanceBar
        local w
        bar.fill.SetWidth=function(_,v) w=v end
        local function check(route, saleChance, approx, text, width)
            data.route,data.saleChance,data.approx=route,saleChance,approx
            UI.refreshCrafting()
            assert(row.cols[7]:GetText():find(text,1,true), row.cols[7]:GetText())
            assert(bar.track:IsShown()==(width~=nil))
            assert(bar.fill:IsShown()==(width~=nil and width>0))
            if width and width>0 then assert(w==math.max(1,math.floor(width+.5)),w) end
        end
        check('auction',.04,nil,'4%',2)
        check('auction',.1,true,'~10%',4)
        check('vendor',.1,nil,'100%',UI.CHANCE_BAR)
        check('auction',0,nil,'0%',0)
        check('auction',nil,nil,'—',nil)
        check(nil,nil,nil,'—',nil)
        """)

    def test_removed_recipe_clears_the_selected_product(self):
        run(CRAFT + '''fire('TRADE_SKILL_SHOW')
        local UI=F.UI
        UI.show('crafting')
        local view=UI.craftInsight
        local asset, opacity
        function view.icon:SetTexture(file) asset=file end
        function view.icon:SetAlpha(alpha) opacity=alpha end
        UI.craftTable.rows[1]:Click()
        assert(UI.craftSelected and asset and opacity==1)
        F.Crafting.profits=function() return {} end
        UI.refreshCrafting()
        assert(not UI.craftSelected and not asset and opacity==0,'old product stayed on an empty page')
        assert(view.name:GetText()=='' and not UI.craftShop:IsEnabled() and UI.craftQueue==nil)''')

    def test_import_help_shows_character_count_and_steps(self):
        run(CRAFT + '''fire('TRADE_SKILL_SHOW')
        local UI=F.UI;UI.show('crafting')
        assert(not UI.craftProfButton and UI.craftHelp:GetText()=='?')
        local lines={}
        GameTooltip={SetOwner=function() end,SetText=function() end,
            AddLine=function(_,s) lines[#lines+1]=s end,Show=function() end}
        UI.craftHelp:Click()
        local t=table.concat(lines,' ')
        assert(t:find('Full Scan') and t:find('All recipes') and t:find('character: 1'), t)''')

    def test_own_recipes_load_after_the_window_without_an_extra_event(self):
        run(CRAFT + '''local T=C_TradeSkillUI
        T.GetFilteredRecipeIDs=T.GetAllRecipeIDs;T.GetAllRecipeIDs=nil
        local ready=false;T.IsTradeSkillReady=function() return ready end
        fire('TRADE_SKILL_SHOW')
        ready=true;run(1)
        assert(F.Engine.char().recipes[2963].out==50)''')

    def test_external_and_partial_recipes_do_not_replace_complete_costs(self):
        run(CRAFT + '''local T=C_TradeSkillUI
        fire('TRADE_SKILL_SHOW')
        local saved=F.Engine.char().recipes[2963]
        local schematic=T.GetRecipeSchematic()
        T.GetRecipeSchematic=function() return schematic end
        for _,k in ipairs({'IsTradeSkillLinked','IsTradeSkillGuild','IsTradeSkillGuildMember','IsNPCCrafting'}) do
            T[k]=function() return true end
            assert(F.Crafting.learn()==0)
            T[k]=nil
        end
        schematic.reagentSlotSchematics[2]={required=true,quantityRequired=3,reagents={}}
        assert(F.Crafting.learn()==0 and F.Engine.char().recipes[2963]==saved)
        schematic.reagentSlotSchematics[2].required=false
        assert(F.Crafting.learn()==1)''')

    def test_closing_the_profession_cancels_pending_reads(self):
        run(CRAFT + '''local n=0;C_TradeSkillUI.GetAllRecipeIDs=function() n=n+1;return {} end
        fire('TRADE_SKILL_SHOW');fire('TRADE_SKILL_CLOSE');run(3)
        assert(n==1,n)''')


UNLEARNED = SETUP + '''local F=ForeverFlip
addItem(50,'Bolt of Linen Cloth',100,'commodity')
addItem(2840,'Copper Bar',100,'commodity')
for i=1,3 do addAuction(50,900,5);addAuction(2840,900,5) end
C_TradeSkillUI={
  GetAllRecipeIDs=function() return {2963,2657} end,
  GetRecipeSchematic=function(id) if id==2963 then return {name='Bolt of Linen Cloth',outputItemID=50,quantityMin=1,
    reagentSlotSchematics={{quantityRequired=2,reagents={{itemID=10}}}}} end
    return {name='Smelt Copper',outputItemID=2840,quantityMin=1,
      reagentSlotSchematics={{quantityRequired=1,reagents={{itemID=11}}}}} end,
  GetRecipeInfo=function(id) return {recipeID=id,learned=(id==2963)} end,
}
fullScan()
'''


class UnlearnedRecipeTests(unittest.TestCase):
    def test_the_flag_is_read_from_the_game(self):
        run(UNLEARNED + '''fire('TRADE_SKILL_SHOW')
        local c=F.Data.char(F.db,F.Engine.owner())
        assert(c.recipes[2963].learned==true and c.recipes[2657].learned==false)''')

    def test_both_are_profitable_so_only_the_flag_separates_them(self):
        run(UNLEARNED + '''fire('TRADE_SKILL_SHOW')
        assert(#F.Crafting.profits()==2,'off by default: both recipes are listed')''')

    def test_the_setting_leaves_the_unlearned_recipe_out(self):
        run(UNLEARNED + '''fire('TRADE_SKILL_SHOW');F.db.settings.hideUnlearned=true
        local p=F.Crafting.profits()
        assert(#p==1 and p[1].name=='Bolt of Linen Cloth',#p)''')

    def test_the_button_toggles_it_and_shows_the_count(self):
        run(UNLEARNED + '''fire('TRADE_SKILL_SHOW');local UI=F.UI;UI.show('crafting')
        local function listed(id)
          for _,r in ipairs(UI.craftTable.rows) do
            if type(r.recipe)=='table' and r.recipe.id==id then return true end
          end
          return false
        end
        assert(UI.craftHideButton:GetText()=='All recipes' and UI.craftHideButton:IsShown(),UI.craftHideButton:GetText())
        assert(listed(2657),'off by default: the unlearned recipe is listed')
        UI.craftHideButton:Click()
        assert(F.db.settings.hideUnlearned==true)
        assert(not listed(2657),'the unlearned row is gone')
        assert(listed(2963),'the learned one stays')
        assert(UI.craftHideButton:GetText()=='Learned recipes only',UI.craftHideButton:GetText())
        UI.craftHideButton:Click()
        assert(listed(2657) and UI.craftHideButton:GetText()=='All recipes')''')

    def test_a_recipe_saved_before_the_flag_counts_as_learned(self):
        run(UNLEARNED + '''fire('TRADE_SKILL_SHOW');F.db.settings.hideUnlearned=true
        local c=F.Data.char(F.db,F.Engine.owner());c.recipes[2657].learned=nil
        assert(#F.Crafting.profits()==2,'only a known "no" hides a recipe')''')

    def test_an_unlearned_recipe_is_marked_when_it_is_listed(self):
        run(UNLEARNED + '''fire('TRADE_SKILL_SHOW');local UI=F.UI;UI.show('crafting')
        local marked
        for _,r in ipairs(UI.craftTable.rows) do
          if type(r.recipe)=='table' and r.recipe.id==2657 then marked=r.name:GetText() end
        end
        assert(marked and marked:find('(not learned)',1,true),marked)''')

    def test_hiding_everything_says_so(self):
        run(UNLEARNED + '''fire('TRADE_SKILL_SHOW');F.db.settings.hideUnlearned=true
        local c=F.Data.char(F.db,F.Engine.owner());c.recipes[2963].learned=false
        local UI=F.UI;UI.show('crafting')
        assert(UI.craftTable.empty:IsShown())
        assert(UI.craftTable.empty:GetText():find('has not learned',1,true),UI.craftTable.empty:GetText())''')


DE = SETUP + '''local F=ForeverFlip
local DE=F.Disenchant
function IsPlayerSpell(id) return id==13262 end
addItem(10940,'Strange Dust',0,'commodity');addItem(10938,'Lesser Magic Essence',0,'commodity')
for i=1,3 do addAuction(10940,2000,10);addAuction(10938,5000,5) end
-- a level 12 green armor piece
addItem(60,'Rough Boots',50,'gear')
C_Item.GetItemInfo=function(id) local it=items[id];if not it then return nil end
  return it.name,link(id),id==60 and 2 or 1,id==60 and 12 or 1,1,'','',1,'',134400,it.vendor,id==60 and 4 or 7 end
addAuction(60,400,1,'Seller','Rough Boots');addAuction(60,9000,1,'Seller','Rough Boots')
'''


class DisenchantTests(unittest.TestCase):
    def test_fractional_yields_keep_exact_copper_and_floor_only_real_fractions(self):
        run('''local F=ForeverFlip
        local prices={[10940]=6847,[10938]=7738,[10939]=5617}
        F.Util.itemInfo=function() return "Sword",nil,2,12,nil,nil,nil,nil,nil,nil,nil,2 end
        F.Deals.sellPriceOf=function(key) return prices[tonumber(key:sub(3))] end
        F.Market.CUT=0.15
        -- 5820 * 0.3 + (4777 / 3) * 1.2 = 3656.8, including the convertible essence cap.
        assert(F.Disenchant.value(60)==3656)
        prices[10940]=6843
        assert(F.Disenchant.value(60)==3655) -- 3655.9 remains a conservative estimate
        ''')

    def test_outcome_table(self):
        run('''local DE=ForeverFlip.Disenchant
        local o=DE.outcomes(2,12,4);assert(o[1][1]==10940 and math.abs(o[1][2]-1.2)<1e-9 and o[2][1]==10938)
        local w=DE.outcomes(2,12,2);assert(math.abs(w[1][2]-0.3)<1e-9,'weapons give essence more often')
        assert(DE.outcomes(3,60,4)[2][1]==20725 and DE.outcomes(2,12,7)==nil)''')

    def test_epics_and_the_levels_the_old_table_left_out(self):
        run('''local DE=ForeverFlip.Disenchant
        local e=DE.outcomes(4,60,4);assert(#e==1 and e[1][1]==20725 and e[1][2]==1)
        assert(DE.outcomes(4,63,4)[1][2]==1,'one crystal above item level 60 too')
        assert(DE.outcomes(4,42,2)[1][2]==3 and DE.outcomes(4,39,2)==nil,'epics from item level 40')
        assert(DE.outcomes(3,21,4)[1][1]==10978 and DE.outcomes(3,70,4)[1][1]==14344)
        assert(DE.outcomes(2,70,4)[1][1]==16204)''')

    def test_an_item_the_game_refuses_has_no_disenchant_value(self):
        run('''local F=ForeverFlip;local DE=F.Disenchant
        assert(DE.never(11287) and DE.never(272716) and not DE.never(60) and not DE.never(7520))
        assert(DE.refuses(11287) and not DE.refuses(60))''')

    def test_cheap_green_is_a_disenchant_deal(self):
        run(DE + '''fullScan();local v=DE.value(60);assert(v and v>1000,v)
        local d=F.Deals.get('g:60:#14323');assert(d and d.mode=='disenchant' and d.qty==1 and d.cost==400,d and d.mode)''')

    def test_no_disenchant_deal_without_the_skill(self):
        run(DE + '''function IsPlayerSpell() return false end;fullScan()
        local d=F.Deals.get('g:60:rough boots');assert(not d or d.mode~='disenchant')''')



class SpellBookLearnedTests(unittest.TestCase):
    """WoW Forever's GetRecipeInfo gives no learned flag: the spell book answers instead."""

    NO_FLAG = UNLEARNED + """C_TradeSkillUI.GetRecipeInfo=function(id) return {recipeID=id} end
"""

    def test_the_spell_book_hides_a_recipe_the_character_does_not_know(self):
        run(self.NO_FLAG + """C_SpellBook={IsSpellKnown=function(id) return id==2963 end}
        fire('TRADE_SKILL_SHOW');F.db.settings.hideUnlearned=true
        local p=F.Crafting.profits()
        assert(#p==1 and p[1].name=='Bolt of Linen Cloth',#p)
        assert(F.Crafting.unlearnedCount()==1)""")

    def test_a_recipe_saved_without_the_flag_is_answered_by_the_spell_book(self):
        run(self.NO_FLAG + """fire('TRADE_SKILL_SHOW')
        local c=F.Data.char(F.db,F.Engine.owner())
        assert(c.recipes[2657].learned==nil,'no answer without the spell book')
        C_SpellBook={IsSpellKnown=function(id) return id==2963 end}
        F.db.settings.hideUnlearned=true
        assert(#F.Crafting.profits()==1,'hidden without reopening the profession window')""")

    def test_a_spell_book_that_knows_none_of_them_is_not_believed(self):
        run(self.NO_FLAG + """C_SpellBook={IsSpellKnown=function() return false end}
        fire('TRADE_SKILL_SHOW');F.db.settings.hideUnlearned=true
        assert(#F.Crafting.profits()==2,'IDs that are not spells hide nothing')""")



class CraftPlanTests(unittest.TestCase):
    """Crafting.plan: how many crafts pay, and up to what price each material is bought."""

    # A product that brings 755 a craft and sells 100 a day; two Linen Cloth a craft, listed in
    # three lots: 6 at 100, 4 at 200, 10 at 400.
    PLAN = CRAFT + r"""fire('TRADE_SKILL_SHOW')
    local profits = F.Crafting.profits
    F.Crafting.profits = function(all)
        local out = profits(all)
        for _, row in ipairs(out) do row.value, row.perDay, row.route = 755, 100, 'auction' end
        return out
    end
    F.Trade.prices['c:10'] = { rows = { { unit = 100, qty = 6 }, { unit = 200, qty = 4 }, { unit = 400, qty = 10 } }, at = F.Engine.clock() }
    """

    def test_crafts_stop_where_the_next_lots_no_longer_pay(self):
        run(self.PLAN + """local plan = F.Crafting.plan(2963)
        -- 2 x 400 = 800 a craft leaves less than 5% of 755: the dear lot is not bought.
        assert(plan.crafts == 5 and plan.limit == 'price', plan.crafts .. ' ' .. plan.limit)
        local m = plan.materials[1]
        assert(m.buy == 10 and m.maxPrice == 200 and m.spend == 6 * 100 + 4 * 200, m.buy .. ' ' .. tostring(m.maxPrice))
        assert(plan.profit == 5 * 755 - 1400, plan.profit)""")

    def test_the_money_on_hand_limits_the_plan(self):
        run(self.PLAN + """money = 1000 -- 80% may be spent: 800
        local plan = F.Crafting.plan(2963)
        assert(plan.crafts == 3 and plan.limit == 'money' and plan.spend == 600, plan.crafts .. ' ' .. plan.limit)""")

    def test_materials_in_the_bags_are_used_first(self):
        run(self.PLAN + """putBag(0, 1, 10, 4)
        local plan = F.Crafting.plan(2963)
        local m = plan.materials[1]
        assert(m.held == 4 and m.buy == plan.crafts * 2 - 4, m.held .. ' ' .. m.buy)""")

    def test_the_sales_cap_the_crafts(self):
        run(self.PLAN + """F.Crafting.profits = (function(inner) return function(all)
            local out = inner(all); for _, row in ipairs(out) do row.perDay = 2 end; return out end end)(F.Crafting.profits)
        local plan = F.Crafting.plan(2963)
        assert(plan.crafts == 2 and plan.limit == 'sales', plan.crafts .. ' ' .. plan.limit)""")

    def test_a_busy_market_still_ends_at_the_most_crafts(self):
        run(self.PLAN + """F.Crafting.PLAN_MAX = 3
        local plan = F.Crafting.plan(2963)
        assert(plan.crafts == 3 and plan.limit == 'max', plan.crafts .. ' ' .. plan.limit)""")

    def test_a_day_of_crafts_divides_by_the_units_made(self):
        run(self.PLAN + """F.Data.char(F.db, F.Engine.owner()).recipes[2963].n = 5
        F.Crafting.profits = (function(inner) return function(all)
            local out = inner(all); for _, row in ipairs(out) do row.perDay = 10 end; return out end end)(F.Crafting.profits)
        local plan = F.Crafting.plan(2963)
        assert(plan.crafts == 2 and plan.limit == 'sales', 'ten a day of a recipe that makes five: ' .. plan.crafts)""")

    def test_plan_is_above_the_chart_and_reuses_the_visible_profit_pass(self):
        run(self.PLAN + """
        local UI,C=F.UI,F.Crafting
        F.db.settings.hideUnlearned=true
        local calls=0
        local compute=C.computeProfits
        C.computeProfits=function(...) calls=calls+1;return compute(...) end
        C.kept=nil
        UI.show('crafting')
        local detail=UI.craftDetail
        assert(detail:IsShown() and not UI.craftShop:IsEnabled(), 'the first recipe is only previewed')
        local moved=0
        local set=detail.SetPoint
        function detail:SetPoint(...) moved=moved+1; return set(self,...) end
        local cell=UI.craftTable.rows[1]
        calls=0
        cell:Click()
        UI.refreshCrafting()
        UI.refreshCrafting()
        assert(calls==1,calls)
        assert(moved==0,'its place was set once')
        assert(detail.note:GetText():find('Bolt of Linen Cloth') or detail.lines.full():find('Bolt of Linen Cloth'))
        assert(detail.parts.rows[1]:IsShown() and detail.parts.rows[1].name:GetText()=='Linen Cloth')
        assert(UI.craftShop:IsEnabled())
        cell:Click()
        assert(detail:IsShown() and not UI.craftShop:IsEnabled())
        """)

    def test_zero_crafts_explain_the_cost_and_cannot_create_orders_or_queue(self):
        run(self.PLAN + """
        F.Trade.prices['c:10'].rows={{unit=400,qty=10}}
        local UI=F.UI
        UI.show('crafting')
        UI.craftTable.rows[1]:Click()
        local summary=UI.craftPlanText.full()
        assert(summary:find('0 crafts') and summary:find('cheapest materials'),summary)
        assert(UI.craftDetail.parts.rows[1].name:GetText()=='Linen Cloth')
        assert(UI.craftShop:IsEnabled(), 'a plan that does not pay can still be reviewed and bought')
        UI.craftCount:SetText('4'); UI.refreshCrafting()
        assert(UI.craftShop:IsEnabled(), 'more products than pay can still be bought, after a question')
        UI.craftShop:Click()
        assert(UI.materialPopup and UI.materialPopup:IsShown() and not UI.materialRun, 'review opens first')
        UI.materialPopup.confirm:Click()
        assert(UI.materialRun and UI.materialRun.items[1].qty == 8 and not F.Shopping.saved('c:10'))
        """)

    def test_missing_prices_and_unlearned_recipes_never_enable_actions(self):
        run(CRAFT + """
        local UI=F.UI
        F.db.settings.hideUnlearned=false
        F.Engine.char().recipes={[999]={out=50,n=1,r={{51,2}},name='Unlearned',learned=false}}
        F.Engine.changed()
        UI.show('crafting')
        UI.craftTable.rows[1]:Click()
        local summary=UI.craftPlanText.full()
        assert(summary:find('Not learned'),summary)
        local material=UI.craftDetail.parts.rows[1]
        assert(material:IsShown() and material.name:GetText()=='Coarse Thread')
        assert(material.cols[4]:GetText()=='?' and material.cols[5]:GetText()=='?','no price: '..material.cols[4]:GetText())
        assert(not UI.craftShop:IsEnabled())
        """)

    def test_all_materials_held_still_lets_the_player_buy_for_more(self):
        run(self.PLAN + """
        putBag(0,1,10,250)
        local UI=F.UI
        UI.show('crafting')
        UI.craftTable.rows[1]:Click()
        assert(UI.craftShop:IsEnabled(), 'the review opens to raise the number')
        UI.craftShop:Click()
        local popup = UI.materialPopup
        assert(popup and popup:IsShown() and #popup.items == 0 and not popup.confirm:IsEnabled())
        """)

    def test_the_page_shows_the_plan(self):
        run(self.PLAN + """local UI = F.UI; UI.show('crafting'); UI.craftTable.rows[1]:Click(); UI.refresh()
        local t = UI.craftPlanText.full()
        assert(t:find('5 crafts', 1, true), t)
        local material = UI.craftDetail.parts.rows[1]
        assert(material.name:GetText() == 'Linen Cloth' and material.cols[3]:GetText() == '10', material.cols[3]:GetText())
        assert(UI.craftCount:GetText() == '5', 'the field counts products: ' .. UI.craftCount:GetText())
        UI.craftShop:Click()
        assert(UI.materialPopup and UI.materialPopup:IsShown() and not UI.materialRun, 'review opens first')
        UI.materialPopup.confirm:Click()
        assert(F.Engine.message == 'run_checking', tostring(F.Engine.message))
        assert(UI.section == 'crafting' and UI.materialRun and UI.materialRun.owner == 'craft', 'it stays on Crafting')
        UI.refresh()
        assert(UI.craftShop:GetText():find('Buy') and UI.craftStop:IsShown(), UI.craftShop:GetText())
        UI.craftStop:Click()
        assert(not UI.materialRun)""")



class MaterialListTests(unittest.TestCase):
    LUTE = """local F = ForeverFlip; local C, UI = F.Crafting, F.UI
        F.db.settings.sniper = false; F.db.settings.autoVerify = false
        addItem(4470, 'Simple Wood', 2, 'commodity'); addItem(10940, 'Strange Dust', 1, 'commodity')
        addItem(90, 'Enchanted Lute', 9000, 'item'); addAuction(10940, 100, 500); addAuction(90, 20000, 1)
        fullScan()
        F.Engine.char().recipes = { [7] = { name = 'Lute', out = 90, n = 1, r = { { 4470, 1 }, { 10940, 1 } } } }
        C.rememberMerchantPrice(4470, 35)
        putBag(0, 1, 10940, 31); F.Engine.char().stock = { mail = { [10940] = 140 } }
        F.Engine.changed()
    """

    def test_the_window_lists_all_a_craft_takes_and_where_each_comes_from(self):
        for start in (run, lambda code: classic().execute(code)):
            start(self.LUTE + """
            UI.show('crafting'); UI.craftTable.rows[1]:Click()
            UI.craftCount:SetText('100'); UI.refreshCrafting(); UI.craftShop:Click()
            local w = UI.materialPopup
            assert(w and w:IsShown() and #w.items == 0 and not w.confirm:IsEnabled(), 'nothing for the auction house')
            local wood, dust = w.rows[1], w.rows[2]
            if wood.name:GetText() ~= 'Simple Wood' then wood, dust = dust, wood end
            assert(wood.need:GetText() == '100' and wood.have:GetText() == '0' and wood.qty:GetText() == '100')
            assert(wood.detail:GetText():find('sold by a merchant'), wood.detail:GetText())
            assert(wood.total:GetText() == F.Util.money(3500), wood.total:GetText())
            assert(dust.need:GetText() == '100' and dust.have:GetText() == '171' and not dust.qty:IsShown())
            assert(dust.detail:GetText():find('140 in the bank or mail'), dust.detail:GetText())
            assert(not wood.pick:IsShown() and not dust.pick:IsShown())""")

    def test_only_what_the_auction_house_sells_cheaper_is_bought_there(self):
        run(self.LUTE + """
        addAuction(4470, 20, 30) -- 30 cheaper than the merchant's 35c
        now = now + 901; F.db.lastScan = 0; fullScan()
        UI.show('crafting'); UI.craftTable.rows[1]:Click()
        UI.craftCount:SetText('200'); UI.refreshCrafting(); UI.craftShop:Click()
        local w = UI.materialPopup
        local byID = {}
        for _, item in ipairs(w.items) do byID[item.id] = item end
        local wood, dust = byID[4470], byID[10940]
        assert(wood.need == 200 and wood.qty == 30 and wood.max == 20 and wood.total == 600, wood.qty)
        assert(wood.merchant == 170 and wood.merchantTotal == 170 * 35)
        assert(dust.need == 200 and dust.qty == 29, 'the bags and the mail hold 171: ' .. dust.qty)
        w.confirm:Click()
        local run = assert(UI.materialRun, tostring(F.Engine.message))
        assert(#run.items == 2, 'the auction house alone')
        for _, item in ipairs(run.items) do assert(item.qty == (item.id == 4470 and 30 or 29)) end""")


class ProfitFilterTests(unittest.TestCase):
    def test_a_tick_leaves_only_recipes_with_a_profit(self):
        for start in (run, lambda code: classic().execute(code)):
            start(MaterialListTests.LUTE + """
            addItem(91, 'Plain Lute', 10, 'item')
            F.Engine.char().recipes[8] = { name = 'Plain', out = 91, n = 1, r = { { 4470, 1 } } }
            F.Engine.changed()
            UI.show('crafting')
            local function shown()
                local out = {}
                for _, r in ipairs(UI.craftTable.rows) do
                    if r:IsShown() then out[#out + 1] = r.recipe.id end
                end
                return table.concat(out, ' ')
            end
            assert(shown() == '7 8' and not F.db.settings.craftProfitOnly, shown())
            local box = UI.craftProfitTick
            box:SetChecked(true); box.scripts.OnClick(box)
            assert(F.db.settings.craftProfitOnly and shown() == '7' and C.visibleCount() == 1, shown())
            F.Engine.char().recipes[7] = nil; F.Engine.changed(); UI.refresh()
            assert(shown() == '' and UI.craftTable.empty:GetText():find('No recipe brings a profit'),
                tostring(UI.craftTable.empty:GetText()))
            box:SetChecked(false); box.scripts.OnClick(box)
            assert(shown() == '8' and not F.db.settings.craftProfitOnly)""")


class CraftingPageTests(unittest.TestCase):
    def test_shop_materials_buys_on_the_crafting_page(self):
        run(CRAFT + '''local UI, T, Sh = F.UI, F.Trade, F.Shopping
        fire('TRADE_SKILL_SHOW')
        UI.show('crafting'); UI.craftTable.rows[1]:Click(); UI.refresh()
        UI.craftCount:SetText('1'); UI.refreshCrafting()
        UI.craftShop:Click()
        assert(UI.materialPopup and UI.materialPopup:IsShown() and not UI.materialRun, 'review opens first')
        local popup = UI.materialPopup
        popup.confirm:Click()
        assert(UI.materialRun, 'a run starts after confirmation')
        assert(UI.section == 'crafting' and not Sh.saved('c:10'), 'the order stays on Crafting')
        -- The product's own check (the row click) goes first, then the material's.
        while F.Deals.search do answer(); run(1) end
        UI.refresh()
        popup.confirm:Click()
        assert(T.op and T.op.key == 'c:10' and T.op.route == 'shop', 'the second click asks the price')
        fire('COMMODITY_PRICE_UPDATED', 2, T.op.cost); UI.refresh()
        assert(popup.confirm:GetText() == F.Locale.text('Confirm') .. ' ' .. F.Util.tradeMoney(T.op.cost), popup.confirm:GetText())
        now = now + 1; popup.confirm:Click()
        assert(lastCall('ConfirmCommoditiesPurchase'), 'the third click confirms')''')

    def test_a_material_made_of_a_made_material_is_costed_three_steps_down(self):
        run(SETUP + '''local F, C = ForeverFlip, ForeverFlip.Crafting
        -- Ore (61) makes a bar (62), the bar a part (63), the part a frame (64), the frame goes into a
        -- product: only the ore is cheap to buy.
        for id, p in pairs({ [61] = 10, [62] = 100000, [63] = 100000, [64] = 100000 }) do
            addItem(id, 'Item ' .. id, 1, 'commodity')
            for _ = 1, 4 do addAuction(id, p, 5) end
        end
        fullScan()
        local history = F.Data.market(F.db, F.Engine.scope()).history
        F.Engine.char().recipes = {
            [100] = { name = 'Bar', out = 62, n = 1, r = { { 61, 2 } }, learned = true },
            [101] = { name = 'Part', out = 63, n = 1, r = { { 62, 2 } }, learned = true },
            [102] = { name = 'Frame', out = 64, n = 1, r = { { 63, 2 } }, learned = true },
        }
        local ctx = C.context()
        local unit, source = C.materialCost(history, 64, ctx, 99)
        assert(source == 'craft' and unit == 2 * 2 * 2 * 10, 'frame from parts from bars from ore: ' .. tostring(unit))
        local out = C.expand({ [64] = 1 }, history, ctx)
        assert(out[61] == 8 and not out[62] and not out[63], 'one frame takes eight ore and nothing dear')''')


if __name__ == '__main__':
    unittest.main()
