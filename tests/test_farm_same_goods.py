"""The map, the Vendors page and a merchant's own window name the same goods (Modules/FarmStock.lua, Modules/FarmPlan.lua,
Modules/FarmView.lua, Modules/Merchant.lua)."""

import unittest

from farm_world import BASE, world
from test_addon import ADDON, load_lua, runtime
from test_farm_map_page import MAP

# Darnassus with Landria, as a player met her: her list has a bow she keeps one of and a quiver she never runs out of. The
# knife came with a later build, so no list has it.
CITY = '''
K=F.FarmStock LANDRIA,BOW,QUIVER,KNIFE=4173,11303,5439,287063
addItem(BOW,'Fine Shortbow',637,'gear') addItem(QUIVER,'Small Quiver',25) addItem(KNIFE,'Serrated Knife',722,'gear')
GetMoney=function() return money or 5000000 end
UnitGUID=function(u) return u=='npc' and 'Creature-0-1-0-1-'..(npc or LANDRIA)..'-0000000001' or 'Player-1' end
-- A price under the key the auction house has for it. Six sevenths of the sales count, so a seventh comes on top.
function sells(id,copper,perDay)
    local key=F.AH.keyFor(id) or keyOf[id]
    local h={scan={market=copper,at=now},days={{d=math.floor(now/86400),min=copper,m=copper,q=1000}}}
    F.Market.recordSales(h,{[copper]=perDay*7/6+0.001},86400,now) h.sales.pairs=20
    local history=F.Data.market(F.db,F.Engine.scope()).history
    history[key]=h F.Data.keyAdded(history,key) P.forgetQuotes() F.Engine.changed()
end
keyOf={[BOW]='g:11303:fine shortbow',[KNIFE]='g:287063:serrated knife'}
function again() N.reset() ready() end
function shop(id,map) for _,s in ipairs(V.shops(map or 1457).list) do if s.npc==(id or LANDRIA) then return s end end end
function card(id) local out={} for _,l in ipairs(V.shopCard(shop(id)).lines) do out[#out+1]=l[1]..(l[2] and ' = '..l[2] or '') end return table.concat(out,' | ') end
-- item = pieces, as the map has them and as his window does.
function mapped(id,map) local out={} for _,o in ipairs((shop(id,map).visit or {offers={}}).offers) do out[o.item]=o.qty end return out end
function stand(id,goods) npc=id or LANDRIA
    local who=K.person(npc) world.map,world.x,world.y=who.map,who.x,who.y merchantItems=goods fire('MERCHANT_SHOW') run(1) end
function window() local out={} for _,o in ipairs(F.Merchant.offers()) do out[o.id]=o.qty end return out end
function leave() fire('MERCHANT_CLOSED') merchantItems={} run(1) end
function say(t) local ids,out={},{} for i in pairs(t) do ids[#ids+1]=i end table.sort(ids) for i,id in ipairs(ids) do out[i]=id..'x'..t[id] end return table.concat(out,' ') end
-- A good that two merchants of Stormwind never run out of, and nobody else there has: three a day, 20 silver each.
function both()
    local n,best={},nil
    for _,w in ipairs(K.onMap(1453)) do for item,e in pairs(K.listed(w.npc)) do
        n[item]=(n[item] or 0)+(e.known and e.limit==0 and K.lot(item)==1 and 1 or 10) end end
    for item,c in pairs(n) do if c==2 and (not best or item<best) then best=item end end
    addItem(best,'Good of two',1,'commodity') sells(best,math.floor(K.good(best).price)+2500,3) return best
end
function hers() return {{id=KNIFE,price=3251},{id=BOW,price=2866,available=1},{id=QUIVER,price=90}} end
'''


def city(code):
    lua = world(MAP + CITY + code)
    errors = lua.eval('errors()')
    assert not errors, errors
    return lua


class SameGoodsTests(unittest.TestCase):
    def test_landria_is_no_idle_merchant(self):
        city('''
        sells(KNIFE,7350,5) sells(BOW,4260,0.7) sells(QUIVER,320,1) again()
        local s=shop() assert(s.visit,card()) assert(say(mapped())=='5439x1 11303x1',say(mapped()))
        assert(card():find('Fine Shortbow',1,true) and card():find('Small Quiver',1,true),card())
        stand(LANDRIA,hers()) local seen=say(window()) assert(seen=='5439x1 11303x1 287063x5',seen)
        leave() again() assert(say(mapped())==seen,say(mapped())..' on the map, '..seen..' in the window')
        ''')

    def test_every_merchant_with_the_good_has_it_on_the_map(self):
        city('''
        sells(QUIVER,2000,3) again() local n=0
        for _,who in ipairs(K.onMap(1457)) do if K.listed(who.npc)[QUIVER] then
            n=n+1 assert(mapped(who.npc)[QUIVER]==3,who.name) end end
        assert(n==2,n) local rows=0
        for _,r in ipairs(N.vendorRows()) do rows=rows+(r.item==QUIVER and 1 or 0) end assert(rows==1,'the Vendors page names the best one')
        ''')

    def test_a_small_profit_is_a_small_bag_and_no_idle_one(self):
        city('''
        sells(QUIVER,320,1) again() local s=shop() assert(s.visit and not s.visit.worth,card())
        assert(card():find('Small Quiver',1,true) and card():find('little',1,true),card())
        local M,seen=UI.common.farmMap,{}
        M.drawShops({dot=function(_,_,size,colour) seen[#seen+1]={size=size,colour=colour} end},{s,{x=0,y=0}},{wide=1,high=1,scale=1})
        assert(seen[1].colour==M.COLOURS.idle and seen[2].colour==M.COLOURS.little and seen[2].size<14)
        ''')

    def test_many_small_profits_are_worth_the_way(self):
        city('''
        sells(QUIVER,320,10) again() local s=shop() assert(s.visit and s.visit.worth,card())
        local row for _,r in ipairs(N.vendorRows()) do row=r.item==QUIVER and r or row end assert(row and row.qty==10,'ten of them are a line of the Vendors page')
        ''')

    def test_rare_sales_of_a_dear_good_stand_in_the_window_too(self):
        city('''
        sells(KNIFE,7350,0.2) stand(LANDRIA,hers()) assert(say(window())=='287063x1',say(window())) leave() again()
        assert(say(mapped())=='287063x1',say(mapped()))
        sells(KNIFE,3500,0.2) again() assert(say(mapped())=='',say(mapped())) -- two silver once in five days
        stand(LANDRIA,hers()) assert(say(window())=='',say(window()))
        ''')

    def test_a_good_no_list_has_is_remembered_before_it_pays(self):
        city('''
        again() stand(LANDRIA,hers()) assert(say(window())=='') leave()
        sells(KNIFE,7350,5) again() assert(say(mapped())=='287063x5',say(mapped()))
        ''')

    def test_a_good_he_was_seen_without_does_not_come_back_with_its_price(self):
        city('''
        again() stand(LANDRIA,{{id=BOW,price=2866,available=1}}) leave()
        sells(QUIVER,2000,3) again() assert(say(mapped())=='',say(mapped()))
        ''')

    def test_gear_the_client_has_not_loaded_has_its_price(self):
        city('''
        sells(BOW,9000,1) items[BOW].cached=nil again()
        assert(mapped()[BOW]==1,say(mapped()))
        ''')

    def test_a_good_that_binds_pays_nowhere(self):
        city('''
        sells(KNIFE,7350,5) local info=F.Util.itemInfo
        F.Util.itemInfo=function(id,...) if id==KNIFE then return 'Serrated Knife',link(KNIFE),2,20,20,'','',1,'',134400,722,2,0,1 end return info(id,...) end
        stand(LANDRIA,hers()) assert(say(window())=='',say(window())) leave() again() assert(say(mapped())=='',say(mapped()))
        ''')

    def test_what_is_held_counts_the_same_in_both(self):
        city('''
        sells(QUIVER,2000,3) putBag(0,1,QUIVER,2) fire('BAG_UPDATE',0) fire('BAG_UPDATE_DELAYED') run(2) again()
        local on=say(mapped()) stand(LANDRIA,hers()) assert(on=='5439x1' and say(window())==on,on..' / '..say(window()))
        ''')

    def test_the_gold_counts_the_same_in_both(self):
        city('''
        sells(KNIFE,7350,5) stand(LANDRIA,hers()) leave()
        money=9000 fire('PLAYER_MONEY') again() local on=say(mapped()) stand(LANDRIA,hers())
        assert(on=='287063x2' and say(window())==on,on..' / '..say(window())) leave()
        money=1000 fire('PLAYER_MONEY') again() assert(not shop().visit and card():find('too dear',1,true),card())
        stand(LANDRIA,hers()) assert(say(window())=='')
        ''')

    def test_the_shopping_list_shows_on_the_map(self):
        city('''
        assert(F.Shopping.add(F.AH.keyFor(QUIVER),150,2,'Small Quiver')) again()
        assert(shop().visit and card():find('on your shopping list',1,true),card())
        assert(say(mapped())=='5439x2',say(mapped())) stand(LANDRIA,hers()) assert(say(window())=='5439x2',say(window()))
        ''')

    def test_goods_in_lots_are_bought_in_whole_lots(self):
        city('''
        local item,who=117 addItem(item,'Tough Jerky',1,'commodity') assert(K.lot(item)==5)
        local unit=F.Crafting.lessDiscount(K.good(item).price)
        for _,w in ipairs(K.onMap(1457)) do local e=K.listed(w.npc)[item] who=e and w.npc or who end assert(who)
        for perDay,want in pairs({[3]='',[7]='117x5',[12]='117x10'}) do
            sells(item,2000,perDay) again() assert(say(mapped(who))==want,perDay..': '..say(mapped(who)))
            stand(who,{{id=item,price=unit*5,quantity=5}}) assert(say(window())==want,perDay..': '..say(window())) leave()
        end
        ''')

    def test_sold_out_goods_make_no_golden_bag(self):
        city('''
        sells(BOW,9000,1) again() assert(shop().visit)
        stand(LANDRIA,{{id=QUIVER,price=90},{id=BOW,price=2866,available=0}}) assert(say(window())=='') leave() again()
        assert(not shop().visit and card():find('Fine Shortbow = sold out',1,true),card())
        ''')

    def test_the_card_says_what_nobody_has_looked_at(self):
        city('''
        again() assert(card():find('Nothing known here pays now.',1,true) and card():find('Open the window',1,true),card())
        stand(LANDRIA,hers()) leave() again() assert(card()=='Nothing here pays now.',card())
        ''')

    def test_build_route_buys_a_good_at_one_merchant_only(self):
        city('''
        both() again() assert(V.shops(1453).paying==2,V.shops(1453).paying)
        world.map,world.x,world.y=1453,0.5,0.5 fire('ZONE_CHANGED_NEW_AREA') run(1) V.at={map=1453} V.kind='shop' open('map') V.build()
        for _=1,4000 do if not V.building then break end run(0.05) end
        assert(#T.route()==1,#T.route()) page() main() local r=P.run() assert(#r.buy==1 and r.buy[1].qty[1]==3)
        ''')

    def test_a_route_over_two_merchants_asks_for_the_good_once(self):
        city('''
        local item=both() again() local stops={}
        for _,s in ipairs(V.shops(1453).list) do stops[#stops+1]=s.visit and s.visit.worth and {npc=s.npc} or nil end
        assert(#stops==2,#stops) local list,sum=N.errands(stops),0
        for _,e in ipairs(list) do for i,id in ipairs(e.items) do sum=sum+(id==item and e.qty[i] or 0) end end
        assert(#list==2 and sum==3 and list[2].told,sum)
        ''')

    def test_a_good_no_list_knows_keeps_the_lot_it_is_sold_in(self):
        city('''
        local rows={{id=KNIFE,price=3251*5,quantity=5}} sells(KNIFE,7350,7) again() assert(K.lot(KNIFE)==1)
        stand(LANDRIA,rows) assert(say(window())=='287063x5',say(window())) leave() again()
        assert(K.lot(KNIFE)==5 and say(mapped())=='287063x5',say(mapped()))
        sells(KNIFE,7350,3) again() assert(say(mapped())=='',say(mapped()))
        sells(KNIFE,7350,7) rows[1].price,rows[1].quantity=3251,1 stand(LANDRIA,rows) leave() again()
        assert(K.lot(KNIFE)==1 and say(mapped())=='287063x7',say(mapped()))
        addItem(117,'Tough Jerky',1,'commodity') stand(LANDRIA,{{id=117,price=100,quantity=5}}) leave() assert(next(F.db.farm.lots)==nil,'the list has this one')
        ''')


# Every merchant of the game for one side, with made-up prices, bags, gold and a shopping list. The map's goods are
# compared with his window's twice: as the list has him, then after one visit where he also sold something new and something
# the list has for others only.
EVERYONE = '''
local seed=SEED*7919+13 local function rnd() seed=(seed*16807)%2147483647 return seed/2147483647 end
local big,slot=F.Compat.isRetail(),0 money=({6000,300000,90000000})[1+SEED%3]*(big and 1000 or 1) fire('PLAYER_MONEY')
F.Engine.char().discounts=SEED%2==0 and {} or {x={off=10,at=now}}
local function any(t) return t[1+math.floor(rnd()*#t)] end
local ids,fresh={},{} for item in pairs(F.Static.traders.goods) do ids[#ids+1]=item end table.sort(ids)
for _,item in ipairs(ids) do local p=K.good(item).price
    addItem(item,'Good '..item,1,rnd()<0.3 and 'gear' or rnd()<0.5 and 'commodity' or nil)
    if p>=1 then sells(item,math.floor(p*(0.8+rnd()*1.2)+1+(big and rnd()<0.3 and rnd()*400000 or 0)),any({0.05,0.2,0.7,3,12})) end
    if rnd()<0.05 and slot<15 then slot=slot+1 putBag(0,slot,item,1+math.floor(rnd()*4)) end
    if rnd()<0.03 then F.Shopping.add(F.AH.keyFor(item),math.floor(p*(0.5+rnd())+1),1+math.floor(rnd()*7),'Good '..item) end end
for i=1,40 do local id,lot=990000+i,any({1,1,5,20}) fresh[i]={id=id,price=1000*lot,quantity=lot} addItem(id,'New '..id,1,'commodity')
    sells(id,2500+math.floor(rnd()*9000)+(big and math.floor(rnd()*300000) or 0),any({0.2,0.7,3,12,40})) end
fire('BAG_UPDATE',0) fire('BAG_UPDATE_DELAYED') run(2) again()
local maps,all,rows,seen={},{},{},{}
for _,line in ipairs(F.Static.traders.npcs) do local m=tonumber(line:match('^%d+ %S (%d+)')) if not seen[m] then seen[m]=true maps[#maps+1]=m end end
local function row(item,limit) local lot=K.lot(item)
    return {id=item,price=F.Crafting.lessDiscount(K.good(item).price)*lot,quantity=lot,available=limit>0 and limit or nil} end
for _,map in ipairs(maps) do for _,who in ipairs(K.onMap(map)) do local r={} all[#all+1],rows[who.npc]=who,r
    for item,e in pairs(K.listed(who.npc)) do r[#r+1]=row(item,e.limit) end table.sort(r,function(a,b) return a.id<b.id end) end end
local function compare(when)
    local pay,wrong=0,{}
    for _,map in ipairs(maps) do for _,s in ipairs(V.shops(map).list) do
        local on={} for _,o in ipairs((s.visit or {offers={}}).offers) do on[o.item]=o.qty end on=say(on)
        npc=s.npc merchantItems=rows[s.npc] local win=say(window()) pay=pay+(win~='' and 1 or 0)
        if on~=win then wrong[#wrong+1]=s.name..' ('..s.npc..'): map '..on..' / window '..win end end end
    assert(#wrong==0,when..': '..#wrong..' of '..#all..' differ, '..tostring(wrong[1])) return pay end
local pay=compare('by the list') assert(#all>250 and pay>#all/2,#all..' '..pay)
for i,who in ipairs(all) do local r,has=rows[who.npc],{} for _,x in ipairs(r) do has[x.id]=true end
    r[#r+1]=fresh[1+i%40] local other=any(ids) if not has[other] and K.good(other).price>=1 then r[#r+1]=row(other,2) end
    stand(who.npc,r) leave() end
again() assert(compare('after a visit')>pay)
local errors=F.db.errors or {} assert(not errors[1],errors[1] and errors[1].message)
'''


def everyone(game, side, seed):
    lua = runtime()
    for name in ('Places', 'Traders'):
        load_lua(lua, ADDON / 'Data' / f'{name}{game}.lua')
    if game == 'Retail':
        lua.execute('ForeverFlip.Compat.isRetail=function() return true end ForeverFlip.AH.isRetail=ForeverFlip.Compat.isRetail')
    lua.execute(f"UnitFactionGroup=function() return '{side}','{side}' end SEED={seed}\n" + BASE + '''N=F.FarmPlan;V=F.FarmView
function ready() for _=1,20000 do if N.answer() and not N.working() then return end run(0.05) end error('no answer') end
''' + CITY + EVERYONE)


class EveryMerchantTests(unittest.TestCase):
    """No merchant is a special case: all of both games, for both sides."""

    def test_forever_alliance(self):
        everyone('Forever', 'Alliance', 1)

    def test_forever_horde(self):
        everyone('Forever', 'Horde', 2)

    def test_retail_alliance(self):
        everyone('Retail', 'Alliance', 4)

    def test_retail_horde(self):
        everyone('Retail', 'Horde', 5)


if __name__ == '__main__':
    unittest.main()
