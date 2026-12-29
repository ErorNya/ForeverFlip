"""One price, quantity and time for a listing, including manual edits."""
import unittest

from test_addon import run
from test_classic_ui import classic, clean
from test_selling_rules import SELL


BOOK = SELL + """
local UI,M,D,U=F.UI,F.Market,F.Deals,F.Util
local now=F.Engine.clock()
local s,k=F.db.settings,'c:10'
local h=F.Data.market(F.db,F.Engine.scope()).history[k]
local day=math.floor(now/86400)
local item={key=k,id=10,kind='commodity',count=20}
h.scan.market=1200
h.days={{d=day,m=1500},{d=day-1,m=1500},{d=day-2,m=1500}}
h.sales={at=now,hours=20,pairs=6,b={},cuts=0}
M.bucketAdd(h.sales.b,1200,40)
M.bucketAdd(h.sales.b,1500,8)
s.minPricePercent,s.duration,s.saleMode=0,0,'auto'
s.undercutPercent,s.matchPrice,s.maxPricePercent=0,false,2
T.prices[k]={at=now,rows={{unit=1001,qty=5},{unit=1300,qty=40}}}
"""

FORM = BOOK + """
putBag(0,1,10,20)
T.checkPrice=function() end
UI.show('sell')
UI.selectSell(F.AH.bagItems()[1])
local function row()
    for _,r in ipairs(UI.sellTable.rows) do
        if r.item and r.item.key==k and r:IsShown() then return r end
    end
    error('missing listing')
end
local function read(i)
    return (row().cols[i]:GetText():gsub('|c%x%x%x%x%x%x%x%x',''):gsub('|r',''))
end
local function edit(box,v)
    box:SetText(v)
    box:GetScript('OnTextChanged')(box,true)
    UI.refreshSell()
end
"""


class BestPriceTests(unittest.TestCase):
    def test_intermediate_price_and_fixed_term(self):
        run(BOOK + """
        s.duration=2
        D.saleChanceOf=function(key,p,q,at,queue,hours)
            assert(key==k and q==20 and (hours==8 or hours==T.PATIENT_HOURS))
            return p<=1200 and .95 or .01,false
        end
        local best=T.salePlan(item,20,1000)
        assert(best.price==1200 and best.hours==8 and best.chance==.95,best.price)
        assert(T.clickPrice(item)==best.price)
        s.saleMode='quick'
        assert(T.clickPrice(item)==1000)
        s.saleMode='patient'
        assert(T.clickPrice(item)==1200,'do not chase a one-percent sale')
        """)

    def test_form_follows_mode_manual_and_quantity(self):
        run(FORM + """
        D.saleChanceOf=function(key,p,q,at,queue,hours)
            return math.min(.99,(hours or 24)/24*(1000/p)*(10/q)),false
        end
        UI.saleModes[1]:Click()
        UI.durations[3]:Click()
        assert(read(4)=='10s' and read(6)=='50%',read(4)..' '..read(6))
        UI.saleModes[2]:Click()
        assert(read(4)=='15s' and read(6)=='33%',read(4)..' '..read(6))
        UI.saleModes[3]:Click()
        assert(UI.saleModes[3]:GetText()=='Best' and UI.durations[4]:GetText()=='Best')
        edit(UI.sellCoins[2],'20')
        for _,b in ipairs(UI.saleModes) do assert(b.ffSlice.name=='seg') end
        assert(read(4)=='20s' and read(6)=='25%',read(4)..' '..read(6))
        UI.durations[2]:Click()
        assert(read(4)=='20s' and read(6)=='8%',read(6))
        edit(UI.sellQty,'5')
        assert(read(6)=='33%',read(6))
        UI.saleModes[1]:Click()
        assert(U.parseMoney(UI.sellPrice:GetText())==1000 and read(4)=='10s')
        assert(UI.saleModes[1].ffSlice.name=='seg-on')
        assert(not lastCall('PostCommodity'))
        """)

    def test_a_vendor_row_shows_the_merchant_until_a_price_is_typed(self):
        # Best said Vendor, and beside it stood the auction price of the post bar with a Sale chance of 0%.
        run(FORM + """
        local original=T.sellWay
        T.sellWay=function(key,...)
            if key==k then
                return 'vendor',87,{post=1000,market=1000,net=950,vendor=87,floor=0,guess=false}
            end
            return original(key,...)
        end
        D.saleChanceOf=function() return .02,false end
        UI.refreshSell()
        UI.durations[3]:Click()
        local w=row().bestWay
        assert(w.plan and w.plan.price,'the post bar still has a price')
        assert(U.parseMoney(UI.sellPrice:GetText())==w.plan.price)
        assert(read(4)=='87c' and read(6)=='100%',read(4)..' '..read(6))
        edit(UI.sellCoins[2],'20')
        assert(read(4)=='20s' and read(6)=='2%','a typed price previews its auction: '..read(4)..' '..read(6))
        """)

    def test_real_book_prefers_middle_and_rewards_queue_position(self):
        run(BOOK + """
        local best=T.salePlan(item,20,1000)
        s.saleMode='quick'
        local quick=T.salePlan(item,20,1000)
        s.saleMode='patient'
        local patient=T.salePlan(item,20,1000)
        assert(quick.price==1000 and best.price==1299 and patient.price==1299,'just under the big lot at 1300')
        assert(quick.chance>patient.chance and patient.chance==best.chance)
        assert(quick.chance==D.saleChanceOf(k,1000,20,now,nil,quick.hours))
        assert(D.saleChanceOf(k,1500,20,now,nil,24)<M.SALE_UNLIKELY)
        T.prices[k]={at=now,rows={{unit=1001,qty=5},{unit=1300,qty=1}}}
        h.days=nil
        local small=T.salePlan(item,5,1000)
        assert(small.best==1299 and small.price==1500 and small.chance>=M.SALE_UNLIKELY and small.chance<quick.chance)
        assert(T.salePlan(item,20,1000,0,1500).price==1500,'manual override')
        assert(T.salePlan(item,20,nil,1100).price==nil,'the minimum is not a quote')
        """)

    def test_the_three_modes_ask_what_their_hints_say(self):
        run(BOOK + """
        -- a small lot far enough under the rest: the competitive price passes it
        local rows={{unit=900,qty=5},{unit=1101,qty=30},{unit=1200,qty=400},{unit=1400,qty=50}}
        T.prices[k]={at=now,rows=rows}
        local early,late={},{}
        D.saleChanceOf=function(_,p,q,at,queue,hours)
            if hours<=8 then return early[p] or .1,false end
            if hours>24 then return late[p] or 0,false end
            return p<=1100 and .9 or p<=1199 and .85 or .05,false
        end
        local function prices(mode)
            s.saleMode=mode
            local p=T.salePlan(item,20,1100)
            assert(T.salePlan(item,20,1100,nil,nil,nil,true).price==p.price,'the click posts what is shown')
            return p.price,p
        end
        early[899],early[1100]=.8,.2
        assert(prices('quick')==899,'in front of the small lot: it sells hours sooner')
        early[1100]=.75
        assert(prices('quick')==1100,'not for less money: '..prices('quick'))
        assert(prices('auto')==1199,'under the big lot at 1200')
        h.days={}
        for i=0,9 do h.days[i+1]={d=day-9+i,m=i%2==0 and 1000 or 1450} end
        local price,p=prices('patient')
        assert(price==1225 and p.patientDays==5 and p.patientKnown==10,price)
        for i=8,10 do h.days[i].m=1000 end -- the price is gone for three days
        price,p=prices('patient')
        assert(price==1199 and not p.patient,'no higher price holds: the one of Best')
        late[1399]=.6
        price,p=prices('patient')
        assert(price==1399 and not p.patientDays,'likely within three days')
        T.depositFor=function() return 5000 end
        assert(not select(2,prices('patient')).patient,'the deposits of three posts cost more than it brings')
        """)

    def test_each_button_tells_its_price_for_the_item(self):
        run(FORM + """
        D.saleChanceOf=function(_,p,q,at,queue,hours) return p<=1299 and (hours<=8 and .5 or .8) or 0,false end
        local function tip(i)
            tooltipLines={}
            UI.saleModes[i]:GetScript('OnEnter')(UI.saleModes[i])
            return (table.concat(tooltipLines,'\\n'):gsub('|c%x%x%x%x%x%x%x%x',''):gsub('|r',''))
        end
        local quick,patient,best=tip(1),tip(2),tip(3)
        assert(quick:find('Now: 10s each • Sale chance 50% in 8 h',1,true),quick)
        assert(best:find('Now: 12s 99c each • Sale chance 80% in 24 h',1,true),best)
        assert(patient:find('asks the same as Best',1,true),patient)
        for i=3,7 do h.days[i]={d=day-i+1,m=1500} end
        patient=tip(2)
        assert(patient:find('Now: 15s each • at this price or higher on 7 of 7 days',1,true),patient)
        UI.sellSelected=nil
        assert(not tip(3):find('Now:',1,true))
        """)

    def test_quick_does_not_follow_a_decoy_or_go_under_a_merchant_or_the_minimum(self):
        run(BOOK + """
        s.saleMode='quick'
        D.saleChanceOf=function(_,p) return p<1100 and .9 or .1,false end
        T.prices[k]={at=now,rows={{unit=900,qty=5},{unit=1101,qty=30}}}
        assert(T.salePlan(item,20,1100).price==899)
        assert(T.salePlan(item,20,1100,1000).price==1000,'the least the player allows')
        F.AH.vendorPrice=function() return 870 end
        assert(T.salePlan(item,20,1100).price==1100,'a merchant pays more than 899 after the cut')
        F.AH.vendorPrice=function() end
        T.prices[k]={at=now,rows={{unit=100,qty=1},{unit=1101,qty=30}}}
        assert(T.salePlan(item,20,1100).price==1100,'one unit at a tenth of the price')
        """)

    def test_manual_post_matches_row_and_requires_click(self):
        run(FORM + """
        UI.durations[2]:Click()
        edit(UI.sellQty,'5')
        edit(UI.sellCoins[2],'20')
        local plan=row().bestWay.plan
        assert(plan.duration==2 and plan.price==2000 and plan.qty==5 and plan.manual)
        assert(plan.chance==D.saleChanceOf(k,2000,5,now,nil,8))
        assert(not lastCall('PostCommodity'))
        UI.postButton:Click()
        local a=assert(lastCall('PostCommodity'))
        assert(a[3]==plan.duration and a[4]==plan.qty and a[5]==plan.price)
        assert(not UI.sellSelected and not UI.sellManual)
        """)

    def test_bad_values_and_switching_items_do_not_keep_an_old_forecast(self):
        run(FORM + """
        edit(UI.sellCoins[2],'0')
        assert(not row().bestWay.plan.price and not row().bestWay.plan.chance)
        edit(UI.sellCoins[2],'22')
        edit(UI.sellQty,'')
        assert(not row().bestWay.plan.chance and not UI.postButton:IsEnabled())
        assert(UI.sellReceive:GetText()=='—')
        edit(UI.sellQty,'21')
        assert(not row().bestWay.plan.chance and not UI.postButton:IsEnabled())
        edit(UI.sellQty,'5')
        assert(row().bestWay.plan.chance and UI.postButton:IsEnabled())
        putBag(0,2,30,1)
        F.AH.invalidateBags()
        T.prices['i:30']={at=now,rows={{unit=30001,qty=1}}}
        for _,it in ipairs(F.AH.bagItems()) do
            if it.id==30 then UI.selectSell(it) end
        end
        assert(UI.sellSelected.id==30 and not UI.sellManual)
        assert(not row().bestWay.plan.manual and read(4)~='22s')
        assert(UI.saleModes[3].ffSlice.name=='seg-on')
        assert(not lastCall('PostCommodity'))
        """)

    def test_retail_uses_real_terms_and_the_posting_grid(self):
        run(FORM + """
        GetBuildInfo=function() return '12.0.1','1','Nov 1 2026',120001 end
        T.readDurations()
        U.priceGrid=100
        edit(UI.sellCoins[2],'17')
        edit(UI.sellCoins[3],'49')
        for d, length in ipairs({12,24,48}) do
            UI.durations[d]:Click()
            local plan=row().bestWay.plan
            assert(plan.price==1700 and plan.hours==length)
            assert(plan.chance==D.saleChanceOf(k,1700,20,now,nil,length))
            assert(read(4)=='17s' and plan.manual)
        end
        """)

    def test_term_cache_keeps_short_and_full_predictions_separate(self):
        run(BOOK + """
        local function chance(hours)
            return D.saleChanceOf(k,1200,20,now,nil,hours)
        end
        local short,whole=chance(2),chance(24)
        assert(short<whole)
        local before=D.chanceComputed
        for i=1,20 do assert(chance(2)==short and chance(24)==whole) end
        assert(D.chanceComputed==before)
        T.prices[k]={at=now+1,rows={{unit=800,qty=200}}}
        now=now+1
        assert(chance(24)<whole)
        """)

    def test_classic_manual_price_and_duration(self):
        lua = classic()
        lua.execute(BOOK + """
        putBag(0,1,10,20)
        T.checkPrice=function() end
        UI.show('sell')
        UI.selectSell(F.AH.bagItems()[1])
        UI.sellPrice:SetText('20s')
        UI.sellPrice:GetScript('OnTextChanged')(UI.sellPrice,true)
        UI.durations[2]:Click()
        local w=UI.sellTable.rows[1].bestWay
        assert(w.plan.manual and w.plan.price==2000 and w.plan.hours==8)
        assert(w.plan.chance==D.saleChanceOf(k,2000,20,now,nil,8))
        UI.selectSell(UI.sellSelected)
        assert(not UI.sellManual)
        """)
        clean(lua)

    def test_classic_best_previews_retail_without_sales(self):
        lua = classic()
        lua.execute(BOOK + """
        GetBuildInfo=function() return '12.0.1','1','Nov 1 2026',120001 end
        T.readDurations()
        T.expectedHours=function() return nil end
        putBag(0,1,10,20)
        T.checkPrice=function() end
        UI.show('sell')
        UI.selectSell(F.AH.bagItems()[1])
        tooltipLines={}
        local b=UI.durations[4]
        b:GetScript('OnEnter')(b)
        assert(table.concat(tooltipLines):find('Best will post for 48 hours.',1,true))
        UI.sellQty:SetText('')
        UI.sellQty:GetScript('OnTextChanged')(UI.sellQty,true)
        UI.refreshSell()
        assert(not UI.sellTable.rows[1].bestWay.plan.chance and not UI.postButton:IsEnabled())
        """)
        clean(lua)

    def test_one_histogram_pass_matches_each_reference_price(self):
        run(BOOK + """
        local limit=T.postLimit(M.usual(h),h)
        local high=M.paidTop
        M.paidTop=function() error('Best already read the upper bound') end
        assert(T.salePlan(item,20,1000).price==1299)
        assert(T.postLimit(M.usual(h),h,M.saleLevels(h))==limit)
        M.paidTop=high
        for i=0,30 do
            h.sales.b={}
            for j=1,i do M.bucketAdd(h.sales.b,100+j*j*37,(i+j)%9+1) end
            local top,cap,typical=M.saleLevels(h)
            assert(top==M.paidTop(h) and cap==M.saleCap(h) and typical==M.salePrice(h))
        end
        """)

    def test_best_shares_deposits_and_forecasts_each_price_for_its_term(self):
        run(BOOK + """
        local deposits,forecasts=0,{}
        T.expectedHours=function() return 35,'market' end
        T.undercutsPerHour=function() return 2 end
        T.depositFor=function(_,qty,d)
            deposits=deposits+1
            return qty*({5,40,120})[d]
        end
        D.saleChanceOf=function(_,price,qty,at,queue,hours)
            local key=price..'/'..hours
            assert(not forecasts[key],'redundant prediction at '..key)
            forecasts[key]=true
            return price<=1200 and .9 or .2, false
        end
        local plan=T.salePlan(item,20,1000)
        assert(plan.duration==1 and deposits==3)
        assert(forecasts['1500/8'])
        assert(forecasts['1000/2'] and forecasts['1200/2'] and forecasts['1500/2'])
        assert(forecasts[plan.price..'/2'])
        """)

    def test_best_does_not_choose_a_price_that_only_sells_on_a_longer_term(self):
        run(BOOK + """
        T.expectedHours=function() return 35,'market' end
        T.undercutsPerHour=function() return 2 end
        T.depositFor=function(_,qty,d) return qty*({5,40,120})[d] end
        D.saleChanceOf=function(_,price,qty,at,queue,hours)
            if price >= 1500 then
                return 0,false
            end
            return .81,false
        end
        local plan=T.salePlan(item,20,1000)
        assert(plan.price == 1299 and plan.hours == 2 and plan.chance == .81,
            tostring(plan.price)..' '..tostring(plan.hours)..' '..tostring(plan.chance))
        """)

    def test_duration_tooltip_costs_use_the_sale_chance_for_each_term(self):
        run(BOOK + """
        T.expectedHours=function() return 35,'market' end
        T.undercutsPerHour=function() return 0 end
        T.depositFor=function(_,qty,d) return qty*({10,20,40})[d] end
        D.saleChanceOf=function(_,price,qty,at,queue,hours)
            return ({[2]=.5,[8]=.8,[24]=.9})[hours],false
        end
        local costs,choice,_,_,_,chances=T.durationCosts(k,2,1000)
        assert(choice==3 and chances[1]==.5 and chances[2]==.8 and chances[3]==.9)
        assert(costs[1] > costs[2] and costs[2] > costs[3],
            tostring(costs[1])..' '..tostring(costs[2])..' '..tostring(costs[3]))
        """)

    def test_queue_and_floor_and_unknown(self):
        run(BOOK + """
        s.duration=0
        D.saleChanceOf=function() return nil,false end
        h.sales=nil; h.flow=nil
        local plan=T.salePlan(item,5,1000,1150)
        assert(plan.price==1150 and plan.chance==nil and plan.duration==3)
        U.priceGrid=100
        plan=T.salePlan(item,5,1000,1150,1599)
        assert(plan.price==1500 and plan.chance==nil)
        """)

    def test_best_deal_reprices_after_purchase_independent_of_form(self):
        run(BOOK + """
        s.minProfit,s.minROI,s.resaleMinSales,s.resaleDays=0,0,0,7
        s.resaleSeenOnly=false
        h.sales.cuts=100
        local g={id=10,key=k,kind='commodity',market=1200,
            rows={{unit=200,qty=4},{unit=1300,qty=40}},seq={200,4,0,1300,40,0}}
        local function evaluate(mode,duration)
            s.saleMode,s.duration=mode,duration
            local books={}
            local d=assert(D.route(D.evaluate(g,0,h,now,{saleBooks=books}),'flip'))
            assert(d.duration and d.forecast.hours==T.DURATION_HOURS[d.duration])
            local p=M.saleFromScan(books[k],d.exit,d.qty,d.qty,false,d.forecast.hours)
            assert(p and p==d.saleChance and d.ev==M.dealExpected(d,p,0))
            assert(d.chanceParts.ahead==0)
            return d
        end
        local deposit=function(_,_,d) return function(n) return n*({8,42,110})[d] end end
        M.env.depositFn=deposit
        local d=evaluate('patient',3)
        assert(d.duration==1 and d.risk==8*d.qty)
        local e=evaluate('quick',2)
        assert(d.exit==e.exit and d.saleChance==e.saleChance and d.duration==e.duration)
        """)

    def test_term_comparison_uses_one_horizon(self):
        run(BOOK + """
        local costs={}
        local function pick(cuts)
            return M.bestTerm(costs,40.5,cuts,240000,1000,4000,12000,T.DURATION_HOURS)
        end
        assert(pick(0)==3)
        assert(pick(.2)==1)
        assert(costs[1]<costs[3])
        """)

    def test_deals_choose_their_own_duration_and_keep_it(self):
        run(BOOK + """
        local book=M.saleBook(F.Engine.scope(),k,now,h,{[1000]=20},1,1200,1,0)
        local d={mode='flip',key=k,qty=2,exit=1000,scope=book.scope,duration=2}
        F.Scan.last={scope=book.scope,at=now,saleBooks={[k]=book}}
        local p=M.saleFromScan(book,d.exit,d.qty,d.qty,false,8)
        local full=M.saleFromScan(book,d.exit,d.qty,d.qty,false,24)
        assert(p and full and p<full,'separate horizons')
        s.duration=1; s.saleMode='patient'
        assert(D.dealSaleChance(d,now)==p and d.forecast.hours==8)
        s.duration=3; s.saleMode='quick'
        assert(D.dealSaleChance(d,now)==p)
        """)

