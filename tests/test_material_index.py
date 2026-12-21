"""Recipes found by material match a full pass over every recipe row."""

import unittest

from test_addon import run
from test_classic_ui import classic
from test_craft_shared_inputs import RECIPES


SETUP = """
local F,C = ForeverFlip,ForeverFlip.Crafting
local history = F.Data.market(F.db, F.Engine.scope()).history
for id = 61,70 do
    addItem(id, 'Item '..id, 0, 'commodity')
    history['c:'..id] = {scan={market=100, low=100, at=now}}
end
history['c:66'].scan.market, history['c:66'].scan.low = 5000, 5000
history['c:67'].scan.market, history['c:67'].scan.low = 9000, 9000
local recipes = {
    [200]={name='Twice', out=66, n=1, r={{61,2},{62,1}}, slots={{options={{61,2}}},{options={{62,1}}},{options={{61,1}}}}, learned=true},
    [201]={name='Shared', out=67, n=1, r={{61,1},{63,4}}, learned=true},
    [202]={name='Unlearned', out=67, n=1, r={{61,1}}, learned=false},
}
F.Engine.char().recipes = recipes
local function full(id)
    local unit = C.materialCost(history, id)
    local out = {}
    for _, row in ipairs(C.profits()) do
        if row.learned and not row.missing then
            local value = F.Market.craftValue(row, id, unit)
            if value and value > 0 then out[#out+1] = row.name .. '=' .. value end
        end
    end
    table.sort(out)
    return table.concat(out, ',')
end
local function indexed(id)
    local out = {}
    for _, route in ipairs(C.materialRoutes(id)) do out[#out+1] = route.name .. '=' .. route.value end
    table.sort(out)
    return table.concat(out, ',')
end
local function same(label)
    for id = 61,64 do
        assert(full(id) == indexed(id), label .. ' ' .. id .. ': ' .. full(id) .. ' / ' .. indexed(id))
    end
end
"""


class MaterialIndexTests(unittest.TestCase):
    def test_one_of_500_material_prices_changes_the_order_without_repricing_the_rest(self):
        run(SETUP + """
        local sample = {}
        for i=1,500 do
            local id = 10000+i
            addItem(id,'Material '..id,0,'commodity')
            history['c:'..id]={scan={market=i+500,low=i+500,at=now}}
            sample[i]={name='Recipe '..i,out=67,n=1,r={{id,1}},learned=true}
        end
        F.Engine.char().recipes=sample
        local calls,buy=0,C.buyCost
        C.buyCost=function(...) calls=calls+1;return buy(...) end
        local rows=C.profits()
        assert(calls==500,calls)
        calls=0
        C.rememberMerchantPrice(10500,1)
        local changed=C.profits()
        assert(calls==1,calls)
        assert(changed[1].id==500 and #changed==500 and rows[1].id==1)
        C.kept=nil
        local rebuilt=C.profits()
        for i,row in ipairs(changed) do
            for _,field in ipairs({'id','out','profit','cost','value','route','sure','perDay'}) do
                assert(row[field]==rebuilt[i][field],i..' '..field)
            end
        end
        """)

    def test_exact_price_reply_reprices_only_its_users_and_preserves_a_full_rebuild(self):
        run(SETUP + """
        addAuction(62, 35, 100)
        assert(F.Deals.startBatch("crafting", {"c:62"}, false) == 1)
        local before, ctx = C.profits(), C.context()
        local original = C.rowByID(before, 200)
        local other = C.rowByID(before, 201)
        assert(original.cost == 400)
        answer()
        local after = C.profits()
        assert(C.rowByID(after, 200).cost == 335 and original.cost == 400)
        assert(C.rowByID(after, 201) == other and ctx == C.context())
        local profit, count = C.profitableTotals()
        assert(count == 2 and profit == C.rowByID(after, 200).profit + other.profit)
        local routes = indexed(61)
        C.kept = nil
        assert(routes == indexed(61))
        local expected, n = C.profitableTotals()
        assert(profit == expected and count == n)
        """)

    def test_cheaper_alternative_replaces_the_old_material_and_updates_parent_recipes(self):
        run(SETUP + """
        recipes[203]={name='Parent',out=68,n=1,r={{66,1}},learned=true}
        recipes[200].slots[2].options[2]={64,1}
        history['c:68'].scan.market = 15000
        local before = C.profits()
        assert(C.rowByID(before,203).cost==400 and #C.rowsUsing(62)==2 and #C.rowsUsing(64)==0)
        C.rememberMerchantPrice(64,5)
        local after = C.profits()
        assert(C.rowByID(after,203).cost==305 and #C.rowsUsing(64)==2 and #C.rowsUsing(62)==0)
        assert(C.rowByID(before,201)==C.rowByID(after,201))
        C.rememberMerchantPrice(66,1)
        assert(#C.rowsUsing(64)==1 and C.rowByID(C.profits(),203).cost==1)
        recipes[200].learned=false
        F.Engine.changed()
        assert(#C.rowsUsing(64)==0)
        """)

    def test_direct_and_shared_nested_inputs_use_the_same_value_in_selling_and_both_tooltips(self):
        code = RECIPES + """
        recipes[103].r={{63,1},{64,1},{61,2}}
        history['c:65'].scan.market=5000
        F.Trade.prices['c:65'].rows={{unit=5000,qty=100}}
        local row=C.rowByID(C.profits(),103)
        assert(row.inputs[61].count==3 and row.inputs[61].value==30 and row.cost==50)
        local route=F.Trade.craftRoute(61)
        assert(route.row==row and route.value==row.value/5)
        local tip=UI.craftRoutes(61,1)[1]
        assert(tip.name==row.name and tip.value==route.value and tip.low==F.Market.net(5000,1)/5)
        local p=C.plan(103,row,1,{anySales=true})
        assert(p.spend==50 and C.materialOrder(p)[1].qty==5)
        putBag(0,1,62,1)
        fire('BAG_UPDATE_DELAYED')
        F.Engine.char().stock = {mail={[62]=1}}
        local current=C.rowByID(C.profits(),103)
        local held=C.plan(103,current,1,{anySales=true})
        assert(held.spend==20 and held.cost==50 and C.materialOrder(held)[1].qty==2)
        assert(F.Trade.craftRoute(61).value==route.value)
        """
        run(code)
        classic().execute(code)

    def test_context_is_shared_on_a_warm_page_and_empty_queries_skip_price_lookups(self):
        run(SETUP + """
        local rows = C.profits()
        local before, reads = C.context(), 0
        local iterate = pairs
        function pairs(t) if t==recipes then reads=reads+1 end return iterate(t) end
        local buy = C.buyCost
        C.buyCost = function(h,id) assert(id~=70, 'non-material was priced') return buy(h,id) end
        for id=61,70 do
            assert(C.context()==before)
            F.Trade.craftRoute(id)
            C.profitableTotals()
            assert(C.rowByID(rows,200).name=='Twice')
        end
        pairs = iterate
        assert(reads==0,reads)
        F.Engine.changed()
        C.profits()
        assert(C.context()==before)
        """)

    def test_index_matches_a_full_pass_through_changes(self):
        run(SETUP + """
        same('start')
        assert(indexed(61):find('Twice') and indexed(61):find('Shared'))
        local rows = C.rowsUsing(61)
        local n = 0
        for _, row in ipairs(rows) do if row.name == 'Twice' then n = n + 1 end end
        assert(n == 1, 'a recipe naming a material twice is listed once')
        -- A newly learned recipe, then a changed price, then a lost recipe.
        recipes[202].learned = true
        C.kept = nil
        F.Engine.changed()
        same('learned')
        assert(indexed(61):find('Unlearned'))
        history['c:67'].scan.market, history['c:67'].scan.low = 20000, 20000
        C.kept = nil
        F.Engine.changed()
        same('price')
        recipes[201] = nil
        C.kept = nil
        F.Engine.changed()
        same('removed')
        assert(not indexed(63):find('Shared'))
        """)

    def test_one_index_pass_serves_every_tooltip(self):
        run(SETUP + """
        local reads, iterate = 0, ipairs
        C.materialRoutes(61)
        local rows = C.profits()
        function ipairs(t) if t == rows then reads = reads + 1 end return iterate(t) end
        C.materialCache = nil
        for id = 61,64 do C.materialRoutes(id) end
        ipairs = iterate
        assert(reads == 0, reads)
        """)

    def test_rows_using_reuses_non_escaping_walk_scratch(self):
        run(SETUP + """
        local scratch = C.rowsIndexScratch
        assert(scratch and not scratch.busy)
        local first = C.rowsUsing(61)
        assert(#first == 2 and not scratch.busy)
        local candidates, visited = scratch.candidates, scratch.visited
        for id = 61, 64 do
            local rows = C.rowsUsing(id)
            assert(rows and not scratch.busy)
        end
        assert(scratch.candidates == candidates and scratch.visited == visited)
        assert(next(candidates) == nil and next(visited) == nil, 'walk scratch must be cleared')
        local ctx, iterate, nested = C.context(), ipairs
        function ipairs(t)
            if t == ctx.users[61] and not nested then
                nested = C.rowsUsing(62)
            end
            return iterate(t)
        end
        local outer = C.rowsUsing(61)
        assert(#nested == 1 and #outer == 2 and #first == 2 and not scratch.busy)
        function ipairs(t)
            if t == ctx.users[61] then error('walk interrupted') end
            return iterate(t)
        end
        assert(not pcall(C.rowsUsing,61))
        ipairs = iterate
        assert(not scratch.busy and not next(visited) and not next(candidates))
        assert(#C.rowsUsing(61) == 2)
        """)


if __name__ == '__main__':
    unittest.main()
