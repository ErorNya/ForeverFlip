"""A simulated Elwynn Forest with prices, for the tests of the Farm tab."""

from test_addon import ADDON, load_lua, runtime

BASE = '''
F=ForeverFlip;P=F.Farm;UI=F.UI
local names={[2770]='Copper Ore',[2835]='Rough Stone',[2447]='Peacebloom',[765]='Silverleaf',[2449]='Earthroot',
    [785]='Mageroyal',[2589]='Linen Cloth',[2318]='Light Leather',[4306]='Silk Cloth',[774]='Malachite',
    [818]='Tigerseye',[2771]='Tin Ore',[2836]='Coarse Stone',[2450]='Briarthorn',[2592]='Wool Cloth',
    [2775]='Silver Ore',[2452]='Swiftthistle',[2772]='Iron Ore',[10620]='Thorium Ore',[1206]='Moss Agate'}
for id,name in pairs(names) do addItem(id,name,5,'commodity') end
fire('AUCTION_HOUSE_CLOSED')
run(3)
-- A usual price, today's lowest and units sold a day in the player's house.
function price(id,copper,perDay,scope)
    local h={scan={market=copper,at=now},days={{d=math.floor(now/86400),min=copper,m=copper,q=1000}}}
    if perDay then F.Market.recordSales(h,{[copper]=perDay},86400,now) h.sales.pairs=20 end
    F.Data.market(F.db,scope or F.Engine.scope()).history['c:'..id]=h
    P.forgetQuotes() F.Engine.changed()
    return h
end
function learn(name,line,rank)
    F.db.chars[F.Engine.owner()].professions=F.db.chars[F.Engine.owner()].professions or {}
    known=known or {} known[#known+1]={name=name,rank=rank,maxRank=300,line=line}
    F.Crafting.professions=function() return known end
    F.FarmPlan.forgetSkills()
end
enableWorld()
'''


def world(code='', data=True, base=BASE):
    lua = runtime()
    if data:
        for name in ('PlacesForever.lua', 'TradersForever.lua'):
            load_lua(lua, ADDON / 'Data' / name)
    lua.execute(base + code)
    return lua
