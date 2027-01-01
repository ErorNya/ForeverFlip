"""Selling, the item tooltip and the Advisor send an item in the bags the same way: a resale that waits for buyers, and
holiday goods once the holiday is ending."""

import unittest

from test_addon import run
from test_advisor import ADVISOR
from test_classic_ui import classic

SPIRITS = '''local F=ForeverFlip;local T,UI,D,A=F.Trade,F.UI,F.Data,F.Advisor
F.db.settings.sniper=false;F.db.settings.autoVerify=false;F.db.settings.sellMinReturn=0
addItem(17196,'Holiday Spirits',12,'commodity');addItem(20498,'Silithid Chitin',12,'commodity')
local key,id,c
local chance,deposits=0,nil
F.Deals.saleChanceAt=function() return chance end
F.Deals.saleChanceOf=function() return chance,false end
-- `deposits`: what the sale at the market price brings once the lost ones are counted.
local advice=F.Market.advice
F.Market.advice=function(...)
    local a=advice(...)
    if deposits and a and a.post and a.post<50 and a.auction then a.auction=deposits end
    return a
end
-- 43 units bought to resell at 55 copper each, 39 in the bags, the cheapest now 20 copper, a merchant pays 12.
local function held(item,y,m,d)
    id,key,now=item,'c:'..item,os.time({year=y,month=m,day=d,hour=14})
    bags={};putBag(0,1,id,19);putBag(0,2,id,20)
    c=D.char(F.db,F.Engine.owner());c.positions={}
    D.addPosition(c,key,items[id].name,43,43*55,'flip',58,now-2*86400,nil,'median')
    local market=D.market(F.db,F.Engine.scope())
    market.history[key]={lp=40,lpAt=now-9*86400,scan={at=now,market=20},days={{d=math.floor(now/86400),min=20,m=20,q=100}}}
    market.scannedAt=now
    T.prices[key]={rows={{unit=20,qty=100}},at=now}
    F.Engine.changed()
end
local function tooltip()
    UI.tipCache=nil;tooltipLines={};GameTooltip.itemLink=link(id)
    for _,fn in ipairs(tooltipCalls) do fn(GameTooltip) end
    local text=table.concat(tooltipLines,' ## '):gsub('|c%x%x%x%x%x%x%x%x',''):gsub('|r','')
    text=text:gsub('|T[^|]*|t','c') -- the Classic window draws the coins
    return text:match('Recommendation = (.-) ##') or '',text
end
local function advisor()
    for _,p in ipairs(A.positions()) do if p.key==key then return p.verdict end end
end
local function merchantTakes()
    local n=0
    for _,s in ipairs(T.vendorSellList()) do n=n+s.count end
    return n
end
'''


class ResaleTests(unittest.TestCase):
    WAITS = '''for _,lost in ipairs({-20,0,false}) do for _,odds in ipairs({0,0.03,0.6}) do
            chance,deposits=odds,lost
            held(20498,2026,11,10)
            local way,rec,text=T.sellWay(key,id,39),tooltip()
            local label=tostring(lost)..' '..odds..': '..way..', '..rec
            assert(way=='auction' and rec=='Auction at 58c',label)
            assert((text:find('is unlikely to sell',1,true)~=nil)==(odds<0.1),label..' '..text)
            assert(advisor()~='vendor' and merchantTakes()==0,label)
        end end'''

    def test_lost_deposits_do_not_turn_the_tooltip_to_a_merchant(self):
        # At the market price the lost deposits took all of the sale, the route fell out of the tooltip and it
        # named the only one left, while Selling waited at the player's own price.
        run(SPIRITS + self.WAITS)

    def test_classic_says_the_same(self):
        classic().execute(SPIRITS + self.WAITS)

    def test_selling_tells_that_the_price_is_unlikely(self):
        run(SPIRITS + '''local function told()
            held(20498,2026,11,10)
            local name,value,quote,routes,chosen,strategy=T.sellWay(key,id,39)
            local w={name=name,value=value,quote=quote,routes=routes,strategy=strategy,plan={chance=chance,price=58}}
            return table.concat(UI.bestLines(w),' ')
        end
        assert(told():find('is unlikely to sell',1,true),told())
        chance=0.6
        assert(not told():find('is unlikely to sell',1,true),told())''')


class HolidayTests(unittest.TestCase):
    ENDING = '''for _,day in ipairs({{2026,12,31},{2027,1,1},{2027,1,2},{2027,1,5}}) do for _,lost in ipairs({-20,false}) do
            chance,deposits=0,lost
            held(17196,unpack(day))
            local way,rec,text=T.sellWay(key,id,39),tooltip()
            local label=table.concat(day,'-')..' '..tostring(lost)..': '..way..', '..rec
            assert(way=='vendor' and rec=='Vendor at 12c',label)
            assert(not text:find('sell without hurry',1,true),label..' '..text)
            assert(advisor()=='vendor' and merchantTakes()==39,label..' '..advisor()..' '..merchantTakes())
        end end'''

    def test_goods_nobody_buys_go_to_a_merchant_when_the_holiday_ends(self):
        run(SPIRITS + self.ENDING)

    def test_classic_says_the_same(self):
        classic().execute(SPIRITS + self.ENDING)

    def test_they_go_to_the_auction_house_while_somebody_buys(self):
        run(SPIRITS + '''chance=0.6
        held(17196,2027,1,1)
        local rec,text=tooltip()
        assert(T.sellWay(key,id,39)=='auction' and rec=='Auction at 58c',rec)
        assert(not text:find('sell without hurry',1,true),text)
        assert(advisor()=='sell_now' and merchantTakes()==0,advisor())''')

    def test_before_the_end_a_resale_still_waits(self):
        run(SPIRITS + '''held(17196,2026,12,30)
        local rec=tooltip()
        assert(T.sellWay(key,id,39)=='auction' and rec=='Auction at 58c',rec)
        assert(merchantTakes()==0)''')

    def test_selling_gives_the_reason(self):
        run(SPIRITS + '''held(17196,2027,1,1)
        local name,value,quote,routes=T.sellWay(key,id,39)
        local text=table.concat(UI.bestLines({name=name,value=value,quote=quote,routes=routes}),' ')
        assert(text:find('Winter Veil is nearly over, so the price will not come back: a merchant pays now.',1,true),text)''')

    def test_the_players_own_choice_stays(self):
        run(SPIRITS + '''held(17196,2027,1,1)
        T.setRouteChoice(key,'auction')F.Engine.changed()
        local way,_,_,_,chosen=T.sellWay(key,id,39)
        assert(way=='auction' and chosen and tooltip()=='Auction at 58c',way..' '..tooltip())''')


class DipTests(unittest.TestCase):
    def test_sell_without_hurry_is_not_said_of_an_item_to_sell_now(self):
        run(SPIRITS + '''held(20498,2026,11,10)
        local _,text=tooltip()
        assert(text:find('sell without hurry',1,true),text)
        T.setRouteChoice(key,'vendor')F.Engine.changed()
        _,text=tooltip()
        assert(text:find('Vendor at 12c',1,true) and not text:find('sell without hurry',1,true),text)''')


class AdvisorTests(unittest.TestCase):
    def test_the_advisor_follows_selling(self):
        run(ADVISOR + '''local seen={}
        for _,price in ipairs({40,90,130,400}) do for _,cost in ipairs({60,120}) do for _,live in ipairs({true,false}) do
            market.history['c:10'],c.positions['c:10']=nil,nil
            selling('c:10',price,2)
            T.prices['c:10']=live and {rows={{unit=price,qty=50}},at=now} or nil
            F.Data.addPosition(c,'c:10','Linen Cloth',5,cost*5,'flip',95,now) F.Engine.changed()
            local way,verdict=T.sellWay('c:10',10,5),A.positions()[1].verdict
            assert((way=='vendor')==(verdict=='vendor'),price..' '..cost..' '..tostring(live)..': '..way..', '..verdict)
            seen[way]=true
        end end end
        assert(seen.vendor and seen.auction)''')


if __name__ == '__main__':
    unittest.main()
