"""A check or purchase uses the table and plan the player can see."""

import unittest

import test_levelling
from test_addon import SETUP, runtime
from test_classic_ui import classic
from test_crafting import CRAFT

LEVEL = test_levelling.LevellingPageTests.PLAN


class ProfessionActions(unittest.TestCase):
    def both(self, code):
        for layout in ("modern", "classic"):
            with self.subTest(layout=layout):
                client = classic() if layout == "classic" else runtime()
                client.execute(code.removeprefix(SETUP) if layout == "classic" else code)
                client.execute("""
                    local errors=ForeverFlip.db.errors
                    assert(not (errors and errors[1]), errors and errors[1] and errors[1].message)
                """)

    def test_check_all_uses_the_sorted_learned_recipes_and_their_slots(self):
        self.both(SETUP + """
        local F, UI = ForeverFlip, ForeverFlip.UI
        local recipes = {}
        F.Engine.char().recipes = recipes
        for i = 1, 515 do
            addItem(1000+i, 'Product '..i, 500, 'commodity')
            addItem(2000+i, 'Ingredient '..i, 5, 'commodity')
            recipes[i] = {name='Recipe '..i, out=1000+i, n=1, learned=i<=2, r={{2000+i,1},{10,1}}}
        end
        F.db.settings.hideUnlearned=true
        UI.show('crafting')
        UI.craftTable.sortIndex, UI.craftTable.descending = 1, true
        UI.refresh()
        assert(#UI.craftTable.sorted==2 and UI.bulkButton:IsEnabled())
        local scope, keys = UI.statusTargets()
        local expected='c:1002,c:2002,c:10,c:1001,c:2001'
        assert(scope=='crafting' and table.concat(keys,',')==expected,table.concat(keys,','))
        throttleReady=false
        UI.bulkButton:Click()
        local batch = F.Deals.batch
        assert(batch.active and batch.total==5 and table.concat(batch.keys,',')==expected)
        UI.craftHideButton:Click()
        assert(#UI.craftTable.sorted==515 and batch.total==5)
        F.Deals.clear()
        UI.refresh()
        assert(#select(2,UI.statusTargets())==1031)
        recipes[1].learned,recipes[2].learned = false,false
        UI.craftHideButton:Click()
        assert(#UI.craftTable.sorted==0 and not UI.bulkButton:IsEnabled())
        """)

    def test_level_route_and_material_list_each_check_their_own_rows(self):
        self.both(LEVEL + """
        local step = assert(state.plan.steps[1])
        addItem(step.recipe.item, 'Bandage', 100, 'commodity')
        local scope, keys = UI.statusTargets()
        assert(scope=='levelling' and #keys==2 and keys[1]==F.AH.keyFor(step.recipe.item)
            and keys[2]=='c:2589',table.concat(keys,','))
        UI.levelView:Click()
        assert(UI.bulkButton:IsEnabled())
        local _, materials = UI.statusTargets()
        assert(#materials==1 and materials[1]=='c:2589')
        UI.bulkButton:Click()
        assert(F.Deals.batch.total==1 and F.Deals.batch.keys[1]=='c:2589')
        """)

    def test_check_all_waits_for_unresolved_item_keys_before_starting(self):
        self.both(SETUP + """
        local F, UI = ForeverFlip, ForeverFlip.UI
        local recipes = {}
        F.Engine.char().recipes = recipes
        recipes[1] = {name='Delayed', out=4001, n=1, learned=true, r={{4002,1}}}
        addItem(4001, 'Delayed product', 100, 'commodity')
        addItem(4002, 'Delayed material', 10, 'commodity')
        local history = F.Data.market(F.db, F.Engine.scope()).history
        history['c:4001'] = {scan={market=500, low=500, at=now}}
        history['c:4002'] = {scan={market=10, low=10, at=now}}
        items[4001].cached, items[4002].cached = false, false
        UI.show('crafting'); UI.refresh()
        assert(#UI.craftTable.sorted == 1, 'delayed recipe row missing')
        UI.bulkButton:Click()
        local batch = assert(F.Deals.batch)
        assert(batch.resolving and batch.active and batch.total==2 and not F.Deals.search)
        assert(UI.bulkButton:GetText()=='Stop')
        UI.show('shop')
        items[4001].cached, items[4002].cached = true, true
        fire('ITEM_KEY_ITEM_INFO_RECEIVED', 4001)
        fire('ITEM_KEY_ITEM_INFO_RECEIVED', 4002)
        F.Deals.step()
        assert(batch==F.Deals.batch and not batch.resolving and batch.scope=='crafting')
        assert(table.concat(batch.keys,',')=='c:4001,c:4002' and batch.total==2)
        """)

    def test_levelling_holds_the_route_order_and_only_checks_shared_materials_once(self):
        self.both(LEVEL + """
        local id = state.plan.steps[1].recipe.item
        addItem(id,'Bandage',100,'commodity')
        items[id].cached=false
        UI.bulkButton:Click()
        local batch = assert(F.Deals.batch)
        assert(batch.resolving and batch.total==2)
        UI.levelView:Click()
        fire('ITEM_DATA_LOAD_RESULT',id,true)
        F.Deals.step()
        assert(batch.resolving)
        items[id].cached=true
        fire('ITEM_KEY_ITEM_INFO_RECEIVED',id)
        now=now+0.3
        F.Deals.step()
        assert(not batch.resolving and batch.keys[1]=='c:'..id and batch.keys[2]=='c:2589')
        assert(batch.scope=='levelling' and #batch.keys==2)
        """)

    def test_missing_ingredient_is_reported_even_if_only_the_product_can_be_checked(self):
        self.both(SETUP + """
        local F,UI=ForeverFlip,ForeverFlip.UI
        F.Engine.char().recipes={[1]={name='Cloth',out=10,learned=true,n=1,r={{4002,2},{4002,3}}}}
        UI.show('crafting')
        UI.bulkButton:Click()
        local batch=assert(F.Deals.batch)
        assert(batch.total==2 and batch.resolving)
        now=now+2
        fire('ITEM_DATA_LOAD_RESULT',4002,false)
        F.Deals.step()
        assert(batch.resolving)
        now=now+1.1
        for i=1,30 do
            F.Deals.step()
            if F.Deals.search then answer() end
            if not batch.active then break end
            now=now+0.5
        end
        local done,total,active,failed=F.Deals.batchProgress()
        assert(not active and done==2 and total==2 and failed==1)
        assert(batch.unanswered[1]=='Item 4002' and batch.missingIDs[1]==4002)
        assert(F.Trade.prices['c:10'] and not F.Trade.prices['c:4002'])
        """)

    def test_missing_every_key_can_be_stopped_or_expire_without_a_search(self):
        self.both(SETUP + """
        local F,UI=ForeverFlip,ForeverFlip.UI
        F.Engine.char().recipes={[1]={name='Cloth',out=4001,learned=true,n=1,r={{4002,2}}}}
        UI.show('crafting')
        UI.bulkButton:Click()
        assert(F.Deals.stoppingWork())
        UI.bulkButton:Click()
        now=now+5
        fire('ITEM_KEY_ITEM_INFO_RECEIVED',4001)
        F.Deals.step()
        assert(not F.Deals.batch and not F.Deals.search)
        UI.bulkButton:Click()
        now=now+5
        F.Deals.step()
        local done,total,active,failed=F.Deals.batchProgress()
        assert(not active and done==2 and total==2 and failed==2 and not F.Deals.search)
        assert(table.concat(F.Deals.batch.unanswered,',')=='Item 4001,Item 4002')
        """)

    def test_long_cold_batch_resolves_in_slices_and_clicks_still_go_first(self):
        self.both(SETUP + """
        local F,D,T=ForeverFlip,ForeverFlip.Deals,ForeverFlip.Trade
        local keys,ready,calls={},false,0
        for i=1,130 do keys[i]=4000+i end
        keys[131]='c:4001'
        local original=F.AH.keyFor
        F.AH.keyFor=function(id,...)
            if id<=4000 then return original(id,...) end
            calls=calls+1
            if ready or id%2==0 then return 'c:'..id end
        end
        assert(D.startBatch('crafting',keys,false)==131)
        local batch=D.batch
        keys[1]=0
        D.step()
        assert(calls==64 and batch.resolving)
        assert(T.checkPrice('c:10'))
        if not D.search then now=now+0.5; D.step() end
        assert(D.search.key=='c:10','a click waits for the materials')
        answer()
        ready=true
        now=now+D.BATCH_KEY_WAIT
        for i=1,5 do
            local before=calls
            D.step()
            assert(calls-before<=64)
            if not batch.resolving then break end
        end
        assert(not batch.resolving and batch.total==130 and batch.failed==0)
        for i=1,130 do assert(batch.keys[i]=='c:'..(4000+i)) end
        """)

    def test_waiting_materials_cannot_start_searches_at_another_house(self):
        self.both(SETUP + """
        local F,D=ForeverFlip,ForeverFlip.Deals
        assert(D.startBatch('levelling',{4001,'c:10'},false)==2)
        assert(D.batch.resolving)
        F.Engine.scope=function() return 'Other-Neutral' end
        addItem(4001,'Material',100,'commodity')
        now=now+5
        D.step()
        assert(not D.batch and not D.search and not D.pending())
        assert(not F.Trade.prices['c:10'])
        """)

    def test_materials_do_not_widen_a_saved_rule_or_consume_its_quantity(self):
        self.both(CRAFT + """
        local UI,Sh,T=F.UI,F.Shopping,F.Trade
        Sh.add('c:10',1000,90,'Linen Cloth')
        local saved=Sh.saved('c:10')
        fire('TRADE_SKILL_SHOW')
        UI.show('crafting')
        UI.craftTable.rows[1]:Click()
        UI.craftCount:SetText('3')
        UI.refresh()
        assert(UI.craftShop:GetText()==F.Locale.text('Buy materials') and UI.craftShop:IsEnabled())
        UI.craftShop:Click()
        local popup=assert(UI.materialPopup)
        assert(popup:IsShown() and not UI.materialRun)
        popup.confirm:Click()
        assert(UI.section=='crafting' and UI.materialRun.items[1].qty==6)
        for i=1,5 do if F.Deals.search then answer() end run(0.5) end
        assert(not T.op and not lastCall('ConfirmCommoditiesPurchase'))
        popup.confirm:Click()
        assert(T.op and T.op.qty==6 and T.op.cost==360 and T.op.browseOrder)
        fire('COMMODITY_PRICE_UPDATED',60,360)
        UI.refresh()
        assert(popup.confirm:GetText()==(UI.classic and F.Locale.text('Confirm purchase') or F.Locale.text('Confirm')..' '..F.Util.tradeMoney(360)))
        popup.confirm:Click()
        assert(not lastCall('ConfirmCommoditiesPurchase'))
        now=now+1
        popup.confirm:Click()
        assert(lastCall('ConfirmCommoditiesPurchase'))
        fire('COMMODITY_PURCHASE_SUCCEEDED')
        UI.refresh()
        assert(not UI.materialRun and UI.section=='crafting')
        assert(saved==Sh.saved('c:10') and saved.qty==90 and saved.max==1000)
        """)

    def test_level_buy_confirm_and_stop_stay_on_the_plan(self):
        self.both(LEVEL + """
        assert(UI.levelShop:GetText()==F.Locale.text('Buy materials'))
        UI.levelShop:Click()
        local popup=assert(UI.materialPopup)
        assert(popup:IsShown() and not UI.materialRun)
        popup.confirm:Click()
        local count=UI.materialRun.items[1].qty
        assert(UI.section=='levelling' and not F.Shopping.saved('c:2589'))
        for i=1,4 do if F.Deals.search then answer() end run(0.5) end
        popup.confirm:Click()
        local op=F.Trade.op
        assert(op and op.qty==count and op.cost==count*120)
        fire('COMMODITY_PRICE_UPDATED',120,op.cost)
        UI.refresh()
        UI.levelStop:Click()
        assert(not F.Trade.op and not UI.materialRun and not lastCall('ConfirmCommoditiesPurchase'))
        UI.levelShop:Click()
        popup.confirm:Click()
        for i=1,4 do if F.Deals.search then answer() end run(0.5) end
        popup.confirm:Click()
        fire('COMMODITY_PRICE_UPDATED',120,count*120)
        now=now+1
        UI.refresh()
        popup.confirm:Click()
        assert(lastCall('ConfirmCommoditiesPurchase') and UI.section=='levelling')
        fire('COMMODITY_PURCHASE_SUCCEEDED')
        UI.refresh()
        assert(not UI.materialRun and UI.levelPlan:IsShown())
        """)

    def test_a_price_increase_warns_and_still_buys_but_a_stale_response_cannot(self):
        self.both(LEVEL + """
        local said={}
        local notify=F.Engine.notify
        F.Engine.notify=function(m,...) said[#said+1]=tostring(m) return notify(m,...) end
        UI.levelShop:Click()
        local popup=assert(UI.materialPopup)
        popup.confirm:Click()
        local count=UI.materialRun.items[1].qty
        for _,a in ipairs(auctions) do
            if a.item==2589 then a.buyout=121*a.count end
        end
        for i=1,4 do if F.Deals.search then answer() end run(0.5) end
        assert(said[#said]:find('planned price for Linen Cloth is gone',1,true), said[#said])
        assert(UI.levelShop:GetText():find('Linen Cloth',1,true), UI.levelShop:GetText())
        popup.confirm:Click()
        local op=F.Trade.op
        assert(op and op.qty==count and op.cost==count*121, 'bought at the current price')
        UI.levelStop:Click()
        assert(not F.Trade.op and not UI.materialRun)
        UI.levelShop:Click()
        popup.confirm:Click()
        UI.show('shop')
        for i=1,4 do if F.Deals.search then answer() end run(0.5) end
        assert(not UI.materialRun and not F.Trade.op and not F.Deals.browseOffer)
        assert(not F.Shopping.saved('c:2589') and not lastCall('ConfirmCommoditiesPurchase'))
        """)

    def test_next_material_waits_for_a_new_click_and_respects_new_stock(self):
        self.both(LEVEL + """
        state.plan.materials[10]=3
        UI.refresh()
        UI.levelShop:Click()
        local popup=assert(UI.materialPopup)
        popup.confirm:Click()
        local order=UI.materialRun
        local first,second=order.items[1],order.items[2]
        assert(first.id==10 and first.qty==3 and second.id==2589)
        for i=1,4 do if F.Deals.search then answer() end run(0.5) end
        popup.confirm:Click()
        fire('COMMODITY_PRICE_UPDATED',60,F.Trade.op.cost)
        now=now+1
        UI.refresh()
        popup.confirm:Click()
        putBag(0,1,2589,2)
        fire('COMMODITY_PURCHASE_SUCCEEDED')
        UI.refresh()
        for i=1,4 do if F.Deals.search then answer() end run(0.5) end
        assert(order.i==2 and not F.Trade.op and second.deal.qty==second.qty-2)
        popup.confirm:Click()
        local op = F.Trade.op
        assert(op and op.qty==second.qty-2 and op.key=='c:2589')
        fire('COMMODITY_PRICE_UPDATED',120,op.cost)
        putBag(0,1,2589,second.qty)
        UI.refresh()
        assert(not F.Trade.op and not UI.materialRun, 'the new stock covers the outstanding quote')
        """)

    def test_missing_purchase_reply_ends_the_run_until_the_player_checks_the_journal(self):
        self.both(LEVEL + """
        UI.levelShop:Click()
        local popup=assert(UI.materialPopup)
        popup.confirm:Click()
        for i=1,4 do if F.Deals.search then answer() end run(0.5) end
        popup.confirm:Click()
        fire('COMMODITY_PRICE_UPDATED',120,F.Trade.op.cost)
        now=now+1
        UI.refresh()
        popup.confirm:Click()
        assert(F.Trade.op.state=='awaiting')
        now=now+31
        F.Trade.step()
        UI.refresh()
        assert(not UI.materialRun and not F.Trade.op and not F.Deals.pending('c:2589'))
        assert(F.Engine.message=='buy_unknown' and F.Engine.char().unknown[1].key=='c:2589')
        """)
