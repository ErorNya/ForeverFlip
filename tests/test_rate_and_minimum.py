"""Sales a day belong to a price, so every window names it, and the three sale modes say when the player's
minimum is what they all ask."""

import unittest

from test_addon import run
from test_open_choice import CHITIN

# A player's Silithid Chitin: hundreds a day sell at 10s, next to none at the usual 12s 80c and none at 18s 8c.
RATES = CHITIN + '''local day=math.floor(now/86400)
F.Deals.rateOf=function(_,_,price) return {known=true,perDay=price<=1100 and 400 or price<=1280 and 0.9 or 0.001} end
auctionPrice(1280)
local h=D.market(F.db,F.Engine.scope()).history[key]
h.days={}
for i=6,0,-1 do h.days[#h.days+1]={d=day-i,m=1000,min=1000,s=i==0 and 256 or 400} end
local function plain(s) return (s:gsub('|c%x%x%x%x%x%x%x%x',''):gsub('|r','')) end
'''
# Bought at 9s 90c, 6s each lost in deposits: at least 11s 26c brings the price and the minimum profit back.
FLOOR = CHITIN + '''F.db.settings.belowMin='min';F.db.settings.sellMinReturn=0.08
D.addPosition(c,key,'Silithid Chitin',26,26*990,'vendor',1000,now,nil,'vendor')
D.addCost(c,key,15600,now,26)
local item={key=key,id=20498,kind='commodity',count=26}
'''


class SalesRateTests(unittest.TestCase):
    def test_price_history_names_the_price_of_its_rate_and_all_the_sales(self):
        run(RATES + '''UI.showHistory(key,link(20498))
        local row=UI.historyFrame.figures[3]
        assert(plain(row.label:GetText())=='Est./day at 12s 80c',row.label:GetText())
        assert(plain(row.value:GetText())=='~0.9 of ~400 sold a day',row.value:GetText())''')

    def test_without_counted_sales_the_rate_stands_alone(self):
        run(RATES + '''for _,d in ipairs(h.days) do d.s=nil end
        UI.showHistory(key,link(20498))
        assert(plain(UI.historyFrame.figures[3].value:GetText())=='~0.9')''')

    def test_sells_in_names_its_price(self):
        run(RATES + '''local said={}
        local view={setMetric=function(i,main,note) said[i]=plain(main..' '..(note or '')) end}
        UI.insightFacts(view,h,now,26,0.001,nil,{},nil,1808)
        assert(said[3]=='>1 year at 18s 8c',said[3])
        UI.insightFacts(view,h,now,1,0.9,nil,{},'Site',1280)
        assert(said[3]=='~1.1 d Site • at 12s 80c',said[3])
        UI.insightFacts(view,h,now,1,nil,true,{},nil,1280)
        assert(said[3]=='At once merchant',said[3])''')

    def test_the_tooltip_names_the_price_too(self):
        run(RATES + '''local _,text=recommends()
        local price=text:match('Estimated sales / day = %((.-)%)')
        assert(price=='at 12s 79c',text)''')

    def test_the_days_count_from_the_first_sale_to_yesterday(self):
        run(RATES + '''local M=F.Market
        assert(M.soldADay(h,now)==400,'today is not over')
        h.days={{d=day-4,s=100},{d=day-1,s=100}}
        assert(M.soldADay(h,now)==50,'days without a sale count')
        h.days={{d=day,s=100}}
        assert(M.soldADay(h,now)==nil and M.soldADay(nil,now)==nil)''')


class MinimumTests(unittest.TestCase):
    def test_each_mode_says_that_the_minimum_decides(self):
        run(FLOOR + '''auctionPrice(1000)
        assert(T.floorFor(item)==1126,T.floorFor(item))
        local plan=T.modePlan(item,26)
        assert(plan.soon==1126 and plan.best==1126 and plan.minimum==1126,plan.minimum)
        for _,mode in ipairs({'auto','quick','patient'}) do
            local tip=UI.common.modeTip(mode,item,26):gsub('|c%x%x%x%x%x%x%x%x',''):gsub('|r','')
            assert(tip:find('Your minimum is 11s 26c, above the 9s 99c the market allows now.',1,true),tip)
            assert(tip:find('It returns the 9s 90c you paid for each after the cut, with your Minimum profit of 8% (Settings > Selling).',1,true),tip)
            assert(tip:find('Best, Quick and Patient all ask it.',1,true),tip)
            assert(not tip:find('asks the same',1,true),tip)
        end''')

    def test_the_price_floor_is_named_when_it_decides(self):
        run(FLOOR + '''c.positions[key]=nil;F.db.settings.minPricePercent=0.85
        auctionPrice(2000);T.prices[key].rows[1].unit=1000
        local tip=UI.common.modeTip('auto',item,26):gsub('|c%x%x%x%x%x%x%x%x',''):gsub('|r','')
        assert(tip:find('It is your Price floor: 85% of the usual price (Settings > Selling).',1,true),tip)''')

    def test_lost_deposits_do_not_raise_the_minimum(self):
        # The market of the report: 18s 8c stood above every seller, so the three modes had nothing to choose from.
        run(FLOOR + '''local before=T.floorFor(item)
        D.addCost(c,key,15600,now,26)
        assert(T.floorFor(item)==before,'a failed post raises no minimum')
        local rows={}
        for _,r in ipairs({{1098,39},{1099,50},{1100,300},{1180,272},{1190,59},{1199,34},{1200,9},{1280,8},{1294,148},{1295,184},
            {1299,47},{1300,509},{1333,22},{1349,8},{1350,65},{1355,88}}) do rows[#rows+1]={unit=r[1],qty=r[2]} end
        auctionPrice(1280);T.prices[key].rows=rows
        local day=math.floor(now/86400);local h=D.market(F.db,F.Engine.scope()).history[key]
        h.days={};for i=13,0,-1 do h.days[#h.days+1]={d=day-i,m=1300,min=1100,s=100} end
        F.Deals.saleChanceOf=function(_,price) return price<=1130 and 0.9 or price<=1200 and 0.8 or 0.1,false end
        F.Deals.saleChanceAt=F.Deals.saleChanceOf
        local plan=T.modePlan(item,26)
        assert(plan.best<1300 and plan.soon<1300,plan.best..' '..plan.soon)
        assert(not (plan.soon==plan.best and plan.minimum),'the modes choose a price of the market again')''')

    def test_the_post_bar_says_it_too(self):
        run(FLOOR + '''auctionPrice(1000)
        UI.show('sell');UI.refresh();chitin():Click();UI.refresh()
        local function says(text) return UI.sellPriceCaption:GetText():upper():find(text,1,true) end
        assert(says('PRICE PER UNIT: MINIMUM PROFIT 8%'),UI.sellPriceCaption:GetText())
        F.db.settings.settingsUnits.sellMinReturn='exact';F.db.settings.sellMinReturn=100;UI.refresh()
        assert(says('PRICE PER UNIT: MINIMUM PROFIT') and not says('8%'),UI.sellPriceCaption:GetText())
        F.db.settings.minPricePercent=2;UI.refresh()
        assert(says('PRICE PER UNIT: PRICE FLOOR 200%'),UI.sellPriceCaption:GetText())
        F.db.settings.minPricePercent=0
        auctionPrice(3000);UI.refresh()
        assert(not says('PRICE PER UNIT:'),UI.sellPriceCaption:GetText())''')

    def test_a_market_above_the_minimum_says_nothing(self):
        run(FLOOR + '''auctionPrice(3000)
        assert(not T.modePlan(item,26).minimum)
        assert(not UI.common.modeTip('quick',item,26):find('Your minimum is',1,true))''')


if __name__ == '__main__':
    unittest.main()
