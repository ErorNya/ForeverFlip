"""A plan, its shopping list and the purchase review must agree on stock and whole batches."""

import unittest

from test_addon import run
from test_classic_ui import classic


RECIPES = """
local F,C,UI = ForeverFlip,ForeverFlip.Crafting,ForeverFlip.UI
local history = F.Data.market(F.db, F.Engine.scope()).history
for id = 61,65 do
    addItem(id, 'Item '..id, 0, 'commodity')
    local price = id == 61 and 10 or 500
    history['c:'..id] = {scan={market=price, low=price, at=now}}
    F.Trade.prices['c:'..id] = {rows={{unit=price, qty=100}}, at=now}
end
local recipes = {
    [100]={name='Bars', out=62, n=2, r={{61,3}}, learned=true},
    [101]={name='Part A', out=63, n=1, r={{62,1}}, learned=true},
    [102]={name='Part B', out=64, n=1, r={{62,1}}, learned=true},
    [103]={name='Product', out=65, n=1, r={{63,1},{64,1}}, learned=true}
}
F.Engine.char().recipes = recipes
local function product()
    C.kept = nil
    for _, row in ipairs(C.profits()) do
        if row.id == 103 then return row end
    end
    error('missing product')
end
local function plan(count, force)
    local p = assert(C.plan(103, product(), count, {anySales=true, force=force}))
    local order = C.materialOrder(p)
    local total = 0
    for _, item in ipairs(order) do total = total + item.total end
    assert(total == p.spend, 'plan and order disagree')
    return p, order
end
local function review(count)
    UI.show('crafting')
    for _, row in ipairs(UI.craftTable.rows) do
        if row.recipe and row.recipe.id == 103 then row:Click() break end
    end
    assert(UI.craftSelected and UI.craftSelected.id == 103)
    UI.craftCount:SetText(tostring(count))
    UI.craftShop:Click()
    local w = assert(UI.materialPopup)
    assert(w:IsShown() and not UI.materialRun)
    return w
end
"""


class SharedInputs(unittest.TestCase):
    def test_repeated_slots_consume_held_items_and_cheap_lots_only_once(self):
        run(RECIPES + """
        recipes[103].r = {{61,3},{61,4}}
        putBag(0,1,61,2)
        F.Trade.prices['c:61'].rows = {{unit=10,qty=3},{unit=20,qty=2}}
        local p, order = plan(2)
        assert(p.crafts == 1 and p.limit == 'supply')
        assert(#p.materials == 1 and p.materials[1].per == 7 and p.materials[1].usedHeld == 2)
        assert(#order == 1 and order[1].qty == 5 and order[1].max == 20 and order[1].total == 70)
        assert(p.cost == 70 + 2*p.materials[1].usual)
        assert(C.shopMaterials(103,1) == 1 and F.Shopping.entry('c:61').qty == 5)
        """)

    def test_two_branches_use_one_batch_and_respect_held_intermediates(self):
        run(RECIPES + """
        local p, order = plan(1)
        assert(p.crafts == 1 and p.spend == 30 and p.cost == 30)
        assert(#order == 1 and order[1].id == 61 and order[1].qty == 3)
        assert(C.expand({[63]=1,[64]=1},history)[61] == 3)
        p, order = plan(2)
        assert(p.crafts == 2 and order[1].qty == 6 and p.spend == 60)
        putBag(0,1,62,1)
        F.Engine.char().stock = {mail={[62]=1}}
        p, order = plan(1)
        assert(p.crafts == 1 and p.spend == 0 and p.cost == 30 and p.profit == p.value-30)
        assert(#order == 0 and not next(C.expand({[63]=1,[64]=1},history)))
        local w = review(1)
        assert(#w.items == 0 and not w.confirm:IsEnabled())
        """)

    def test_surplus_carries_across_crafts_and_the_wallet_must_cover_the_batch(self):
        run(RECIPES + """
        recipes[103].r = {{63,1}}
        F.db.settings.spendShare = 0.8
        money = 35
        local p, order = plan(1)
        assert(p.limit == 'money' and p.crafts == 0 and #order == 0)
        p, order = plan(1,true)
        assert(p.spend == 30 and p.cost == 15 and order[1].qty == 3)
        money = 38
        p, order = plan(3)
        assert(p.limit == 'money' and p.crafts == 2 and p.spend == 30 and p.cost == 30)
        assert(order[1].qty == 3 and p.materials[1].make == 2)
        """)

    def test_direct_and_nested_ore_share_a_stock_balance_and_one_lot_cursor(self):
        run(RECIPES + """
        recipes[103].r = {{63,1},{61,2},{64,1}}
        putBag(0,1,61,1)
        F.Trade.prices['c:61'].rows = {{unit=10,qty=3},{unit=20,qty=3}}
        local p, order = plan(2)
        assert(p.limit == 'supply' and p.crafts == 1)
        assert(p.materials[2].needed == 5 and p.materials[2].usedHeld == 1)
        assert(#order == 1 and order[1].qty == 4 and order[1].max == 20 and p.spend == 50)
        assert(C.expand({[63]=1,[64]=1,[61]=1},history)[61] == 4, 'direct needs already net of stock')
        assert(C.shopMaterials(103,1) == 1 and F.Shopping.entry('c:61').qty == 4)
        """)

    def test_expensive_or_missing_nested_lots_cannot_leak_into_the_accepted_order(self):
        run(RECIPES + """
        F.Trade.prices['c:61'].rows = {{unit=10,qty=4},{unit=300,qty=6}}
        local p, order = plan(2)
        assert(p.crafts == 1 and p.limit == 'price' and p.spend == 30)
        assert(order[1].qty == 3 and order[1].max == 10 and order[1].total == 30)
        F.Trade.prices['c:61'].rows = {}
        p, order = plan(1,true)
        assert(p.limit == 'supply' and p.crafts == 0 and #order == 0)
        """)

    def test_depth_limit_applies_to_the_recipe_path_in_either_slot_order(self):
        run(RECIPES + """
        for id=66,67 do addItem(id,'Item '..id,0,'commodity') end
        for id,price in pairs({[63]=4000,[64]=4500,[65]=10000,[66]=3000,[67]=2000}) do
            history['c:'..id] = {scan={market=price,low=price,at=now}}
            F.Trade.prices['c:'..id] = {rows={{unit=price,qty=100}},at=now}
        end
        recipes[104]={name='Deep One',out=66,n=1,r={{67,1}},learned=true}
        recipes[105]={name='Deep Two',out=67,n=1,r={{62,1}},learned=true}
        recipes[101].r = {{66,1}}
        for _,slots in ipairs({{{63,1},{64,1}},{{64,1},{63,1}}}) do
            recipes[103].r=slots
            recipes[102].r = {{62,2}}
            local p,items=plan(1)
            assert(p.crafts==1 and p.cost==530 and p.spend==530 and #items==2)
            local quantities={}
            for _,item in ipairs(items) do quantities[item.id]=item.qty end
            assert(quantities[62]==1 and quantities[61]==3)
            local expanded=C.expand({[63]=1,[64]=1},history)
            assert(expanded[62]==1 and expanded[61]==3)
            recipes[102].r = {{62,1}}
            p,items=plan(1)
            assert(p.spend==30 and #items==1 and items[1].id==61 and items[1].qty==3)
            expanded=C.expand({[63]=1,[64]=1},history)
            assert(not expanded[62] and expanded[61]==3)
        end
        putBag(0,1,62,1)
        for _,slots in ipairs({{{63,1},{64,1}},{{64,1},{63,1}}}) do
            recipes[103].r=slots
            local p,items=plan(1)
            assert(p.spend==30 and #items==1 and items[1].id==61 and items[1].qty==3)
        end
        """)

    def test_review_warns_about_lost_profit_even_if_purchase_quantities_stay_the_same(self):
        code = RECIPES + """
        local w = review(1)
        assert(not w.subtitle:GetText():find('profitable now'))
        F.Trade.prices['c:61'].rows={{unit=300,qty=3}}
        w.confirm:Click()
        assert(not UI.materialRun and w.items[1].total==900)
        assert(w.subtitle:GetText():find('only 0 profitable now'))
        UI.craftSelected.value=2000
        w.confirm:Click()
        assert(not UI.materialRun and not w.subtitle:GetText():find('profitable now'))
        w.confirm:Click()
        assert(UI.materialRun and not F.Trade.op)
        """
        run(code)
        classic().execute(code)

    def test_review_rechecks_lots_and_stock_before_starting_the_run(self):
        code = RECIPES + """
        local w = review(1)
        assert(w.subtitle:GetText():find('30c') and (rawget(w, 'summary') or w.sums[1].value):GetText():find('30c'))
        assert(w.items[1].qty == 3 and w.items[1].total == 30)
        w.steps[1]:Click()
        assert(w.items[1].qty == 6 and w.subtitle:GetText():find('60c'))
        putBag(0,1,62,2)
        w.confirm:Click()
        assert(not UI.materialRun and w.items[1].qty == 3 and w.items[1].total == 30)
        F.Trade.prices['c:61'].rows = {{unit=10,qty=1},{unit=20,qty=2}}
        w.confirm:Click()
        assert(not UI.materialRun and w.items[1].qty == 3 and w.items[1].total == 50)
        w.confirm:Click()
        local order = assert(UI.materialRun).items
        assert(#order == 1 and order[1].qty == 3 and order[1].budget == 50 and order[1].max == 20)
        assert(not F.Trade.op and not lastCall('ConfirmCommoditiesPurchase'))
        """
        run(code)
        classic().execute("F.Util.coins=false\n" + code)

    def test_review_checks_the_actual_wallet(self):
        run(RECIPES + """
        money = 29
        local w = review(1)
        assert(not w.confirm:IsEnabled() and w.sums[2].value:GetText():find('29c'))
        assert(w.status:GetText():find('short'), w.status:GetText())
        money = 30
        w.syncRun()
        assert(w.confirm:IsEnabled() and w.status:GetText():find('confirm each price'), w.status:GetText())
        """)

    def test_classic_review_checks_the_selected_allowance(self):
        classic().execute(RECIPES + """
        money = 32
        local w = review(1)
        assert(w.confirm:IsEnabled())
        w.padSeg.buttons[3]:Click()
        assert(not w.confirm:IsEnabled() and w.wallet:GetText():find('not enough'), w.wallet:GetText())
        w.padSeg.buttons[1]:Click()
        money = 29
        w.confirm:Click()
        assert(not UI.materialRun and not w.confirm:IsEnabled())
        """)

    def test_editing_one_row_uses_the_cheapest_lots_before_the_allowance(self):
        classic().execute("ForeverFlip.Util.coins=false\n" + RECIPES + """
        F.Trade.prices['c:61'].rows={{unit=10,qty=1},{unit=10,qty=1},{unit=20,qty=1}}
        local w=review(1)
        local r=w.rows[1]
        money=25
        r.qty:SetText('2')
        r.qty.scripts.OnTextChanged(r.qty,true)
        assert(w.summary:GetText():find('20c') and r.detail:GetText():find('10c'))
        w.padSeg.buttons[3]:Click()
        assert(w.confirm:IsEnabled() and w.summary:GetText():find('25c'), w.summary:GetText())
        w.confirm:Click()
        local it=assert(UI.materialRun).items[1]
        assert(it.qty==2 and it.budget==25 and it.max==13 and not F.Trade.op)
        """)

    def test_editing_one_row_rechecks_prices_even_when_the_whole_order_costs_the_same(self):
        run(RECIPES + """
        F.Trade.prices['c:61'].rows={{unit=10,qty=2},{unit=20,qty=1}}
        local w=review(1)
        local edit=w.rows[1].qty
        edit:SetText('1')
        edit.scripts.OnTextChanged(edit,true)
        F.Trade.prices['c:61'].rows={{unit=9,qty=1},{unit=11,qty=1},{unit=20,qty=1}}
        w.confirm:Click()
        assert(not UI.materialRun and not F.Trade.op)
        edit:SetText('1')
        edit.scripts.OnTextChanged(edit,true)
        assert(w.sums[1].value:GetText():find('9c'))
        w.confirm:Click()
        local it=assert(UI.materialRun).items[1]
        assert(it.qty==1 and it.budget==9 and it.max==9 and not F.Trade.op)
        """)
