"""Both themes use the same observations, source priority and gap boundaries."""
import unittest

from test_addon import run
from test_classic_ui import classic, clean


BASE = """
local F, M = ForeverFlip, ForeverFlip.Market
local key, day = "c:2589", 20100
local hour = day * 24 + 6
local now = hour * 3600
"""


class SharedHistoryTests(unittest.TestCase):
    def test_sales_without_prices_draw_in_both_layouts_and_do_not_create_prices(self):
        both = BASE + """
        local UI=F.UI
        local L=F.Locale.text
        F.Engine.clock=function() return now end
        local h={days={{d=day,s=2}},siteSoldDays=M.ringPut(nil,day,7,30),
            siteSoldHours=M.ringPut(nil,hour,4,24)}
        F.Data.market(F.db,F.Engine.scope()).history[key]=h
        UI.showHistory(key)
        local w=UI.historyFrame
        """
        check = both + """
        for _,r in ipairs({{'month',30,7},{'week',7,7},{'hours',24,4}}) do
            w.ranges[r[1]]:Click()
            local points=M.salesPoints(h,now,r[1])
            assert(#points==1 and points[1].v==r[3])
            local _,slots=F.historyBuckets(key,h,{},now,r[1])
            local d=slots[points[1].d]
            assert(d.s==r[3] and not d.m and not d.min)
            assert(w.bars[r[2]].sold:IsShown() and not w.bars[r[2]].price:IsShown())
            local label=r[2]==24 and 'Green shows units sold per hour.' or 'Green shows units sold per day.'
            assert(w.summary:GetText()==L(label),w.summary:GetText())
        end
        h.siteSoldHours=nil
        UI.showHistory(key)
        assert(not w.bars[24].sold:IsShown() and w.summary:GetText()=='')
        """
        lua = classic('uk')
        lua.execute(check)
        clean(lua)
        run(both + """
        local v=w.view
        v.spark.GetWidth=function() return 480 end
        v.spark.GetHeight=function() return 90 end
        for _,b in ipairs(v.tabs) do if b.view=='sales' then b:Click() end end
        for i,r in ipairs({{'hours',4},{'week',7},{'month',7}}) do
            assert(v.ranges[i].range==r[1])
            v.ranges[i]:Click()
            assert(#v.drawn==1 and v.drawn[1].v==r[2] and v.summary:IsShown())
            assert(v.summary:GetText():find(r[2]..' units',1,true),v.summary:GetText())
        end
        for _,b in ipairs(v.tabs) do if b.view=='history' then b:Click() end end
        for _,b in ipairs(v.tabs) do if b.view=='sales' then b.scripts.OnClick(b,'RightButton') end end
        for i=1,3 do
            v.ranges[i]:Click()
            assert(#v.drawn==0 and v.empty:IsShown() and not v.dot:IsShown(),'sales are no prices')
        end
        """)

    def test_sale_and_auctionator_price_in_the_same_slot_stay_independent(self):
        run(BASE + """
        local h={siteSoldDays=M.ringPut(nil,day,7,30)}
        local display={days={{d=day,min=60,m=60,s=99,auctionator=true}}}
        local days,slots=F.historyBuckets(key,display,{},now,'week',h)
        assert(slots[day].s==7 and slots[day].min==60 and slots[day].auctionator)
        assert(#M.salesPoints(display,now,'week')==0)
        local summary=F.historySummary(key,h,now,M.priceSeries(days,{},now,7,86400),60,display,7)
        assert(summary:find('Green shows units sold per day.',1,true) and not summary:find('unknown'))
        """)

    def test_external_lows_only_fill_missing_days(self):
        run(BASE + """
        local h = {days={}, sharedDays=M.ringPut(nil,day-1,900,30), mo=M.ringPut(nil,day,700,30)}
        for i=2,0,-1 do
            table.insert(h.days,{d=day-i,m=10+i,min=10+i,auctionator=true})
        end
        local p=M.rangePrices(h,now,"month")
        assert(#p==3 and p[1].auctionator and p[1].v==12 and p[2].v==900 and p[3].v==700)
        local days,slots=F.historyBuckets(key,h,{},now,"month")
        assert(slots[day-2].min==12 and not slots[day-2].m)
        assert(not slots[day-1].min and slots[day-1].m==900)
        local s=M.priceSeries(days,{},now,30,86400)
        assert(#s.usual==2 and #s.auctionator==1 and #s.cheap==0)
        local text=F.observedTimes(s)
        assert(not text:find("Auctionator") and text:find("Best time to buy"))
        assert(h.days[3].m==10 and h.days[3].auctionator)
        """)

    def test_display_copy_gets_the_verified_quote_and_older_own_scan(self):
        run(BASE + """
        local market=F.Data.market(F.db,F.Engine.scope())
        local h={shared={from="community",at=now,m=420}}
        market.history[key],market.siteAt=h,now
        local copy={days={}}
        local days=F.historyBuckets(key,copy,{},now,"hours",h)
        assert(#days==1 and days[1].m==420)
        assert(#F.historyBuckets("c:99",copy,{},now,"hours",h)==0)
        h.scan={at=now,market=630}
        days=F.historyBuckets(key,copy,{},now,"hours",h)
        assert(days[1].m==630 and not days[1].site)
        h.scan.recovered=true
        days=F.historyBuckets(key,copy,{},now,"hours",h)
        assert(days[1].m==420)
        assert(not copy.shared and not h.siteHours)
        """)

    def test_price_history_uses_the_same_sales_series_as_deals(self):
        run(BASE + """
        local h={days={{d=day-1,s=2}},sales={log={
            string.format('%d:100:3:l',now-2*86400),
            string.format('%d:100:4:p',now-2*86400+3600),
            string.format('%d:100:5:l',now-3600)}},
            siteSoldDays=M.ringPut(nil,day,6,30)}
        local points=M.salesPoints(h,now,'month')
        local days=F.historyBuckets(key,h,{},now,'month')
        local by={}
        for _,p in ipairs(points) do by[p.d]=p.v end
        for _,d in ipairs(days) do
            if by[d.d] then assert(d.s==by[d.d],d.d..':'..tostring(d.s)..'/'..by[d.d]) end
        end
        assert(by[day-2]==7 and by[day-1]==2 and by[day]==6)
        assert(days[#days].s==6)
        """)

    def test_midnight_and_hour_boundaries_never_connect_across_a_gap(self):
        classic().execute(BASE + """
        for _,unit in ipairs({3600,86400}) do
            local slot=math.floor(now/unit)
            local endAt=slot*unit
            local s=M.priceSeries({{d=slot-2,m=100},{d=slot,m=200},{d=slot+1,m=500}}, {},endAt,7,unit)
            assert(#s.usual==2 and s.high==200 and s.unit==unit)
            local dots=0
            F.historyCurve({},s,function(t) return (t-s.from)/unit*40 end,function(v) return v end,
                function() dots=dots+1 end)
            assert(dots==2, "a missing bucket must not be interpolated")
        end
        """)

    def test_curve_between_observations_stays_within_their_bounds(self):
        classic().execute(BASE + """
        local values={120,400,410,70,70,180}
        local days={}
        for i,v in ipairs(values) do days[i]={d=hour-7+i,m=v} end
        local s=M.priceSeries(days,{},now,24,3600)
        local n=0
        F.historyCurve({},s,function(t) return 50*(t-s.usual[1].t)/3600 end,function(v) return v end,
            function(_,x,y,w)
                if w==2 then
                    local i=math.floor(x/50)+1
                    assert(y>=math.min(values[i],values[i+1]) and y<=math.max(values[i],values[i+1]))
                    n=n+1
                end
            end)
        assert(n>100)
        """)
