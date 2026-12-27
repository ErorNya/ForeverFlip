"""Site observations and local lot counts describe one market, even after a replay."""

import unittest

from test_addon import SETUP, run
from test_lot_sales import SCANS


DAY = SCANS + '''
local D, S, scope = F.Data, F.Share, F.Engine.scope()
local market = D.market(F.db,scope)
local day = math.floor(now / 86400)
-- Looked up each time, as the addon does: an idle record's table is replaced by a compact copy.
local function rec() return market.history['c:10'] end
local function site(sold)
    S.mergeDay(rec(),day,{m=130,min=20,n=880,s=sold},false,true)
end
local function buy(n)
    auctions[1].count=auctions[1].count-n
    auctions[1].buyout=60*auctions[1].count
    scan()
end
local function exported()
    for _,it in ipairs(S.snapshot().items) do
        if it.key=='c:10' then return it end
    end
end
'''


class SharedDaySales(unittest.TestCase):
    def test_import_between_local_scans_never_adds_the_same_sales_twice(self):
        run(DAY + '''
        site(3)
        buy(2)
        local d=rec().days[#rec().days]
        assert(d.s==3, d.s)
        assert(exported().days[1].s==2)
        site(3)
        buy(2)
        assert(d.s==4 and exported().days[1].s==4)
        site(3)
        assert(d.s==4)
        ''')

    def test_local_then_site_then_rebuild_and_rollback_preserve_both_sources(self):
        run(DAY + '''
        buy(2)
        site(3)
        local d=rec().days[#rec().days]
        assert(d.s==3 and exported().days[1].s==2)
        D.commitStats(D.startCommit(market,{['c:10']={sales={},daySold={[day]=1}}},now))
        assert(d.s==3 and exported().days[1].s==1)
        assert(D.rollbackStats(market))
        assert(d.s==3 and exported().days[1].s==2)
        buy(2)
        -- Five minutes after it was read the item is packed again (Data.repackStep): read it anew.
        d=rec().days[#rec().days]
        assert(d.s==4)
        D.commitStats(D.startCommit(market,{['c:10']={sales={},daySold={[day]=1}}},now))
        assert(d.s==3 and exported().days[1].s==1)
        assert(D.rollbackStats(market))
        assert(d.s==4 and exported().days[1].s==4)
        ''')

    def test_sharing_keeps_site_only_rows_and_mixed_prices_out_of_the_players_scan(self):
        run(DAY + '''
        site(3)
        local foreign={}
        market.history['i:777']=foreign
        S.mergeDay(foreign,day,{m=888,min=2,n=999,s=122},false,true)
        S.mergeDay(rec(),day-1,{m=120,min=10,n=500,s=4},false,true)
        local d=rec().days[#rec().days]
        assert(d.min==20 and d.lmin==60 and d.cm==130)
        local function check(snap)
            local found=false
            for _,it in ipairs(snap.items) do
                assert(it.key~='i:777')
                if it.key=='c:10' then
                    found=true
                    assert(it.min==60 and #it.days==1)
                    local mine=it.days[1]
                    assert(mine.min==60 and mine.m==d.lm and mine.n==rec().units)
                    assert((mine.s or 0)==0)
                end
            end
            assert(found)
        end
        check(S.snapshot())
        check(S.decode(S.build(true).text))
        ''')

    def test_legacy_mixed_day_never_reexports_ambiguous_units(self):
        run(DAY + '''
        local d=rec().days[#rec().days]
        d.s,d.cm=10,100
        buy(2)
        assert(d.s==10 and exported().days[1].s==2)
        ''')

    def test_mixed_counts_survive_a_reload_and_clear_with_the_old_sales_model(self):
        run(DAY + '''
        site(3)
        buy(2)
        local db=D.open(F.db)
        local days=db.markets[scope].history['c:10'].days
        local d=days[#days]
        local mine, shared=D.daySales(d)
        assert(mine==2 and shared==3)
        D.addDaySales(d,2)
        assert(d.s==4 and exported().days[1].s==4)
        db.salesModel=D.SALES_MODEL-1
        D.cleanSales(db)
        assert(not d.s and not d.ls and not d.cs and d.lm and d.cm)
        ''')

    def test_old_backups_restore_ambiguous_daily_totals_as_external(self):
        run(DAY + '''
        site(3)
        market.statsBackup={items={['c:10']={s={day,9}}}}
        assert(D.rollbackStats(market))
        local d=rec().days[#rec().days]
        assert(d.s==9 and not exported().days[1].s)
        D.addDaySales(d,2)
        assert(d.s==9 and exported().days[1].s==2)
        ''')


SITE = SETUP + '''
local F, UI = ForeverFlip, ForeverFlip.UI
local D, M, S, scope = F.Deals, F.Market, F.Share, F.Engine.scope()
local key, at = 'c:10', now-60
local text = 'FF3|'..scope..'|'..S.enc(at)..'|c:10,2s,28,5,'
ForeverFlipShared={scans={text}, official={[scope]=at}, revisions={[scope]='ab.01'},
    sales={[scope]='c:10,8,6o'}}
assert(F.Raw.importCommunity()==1)
local market=F.db.markets[scope]
local h=market.history[key]
'''


class SiteDemand(unittest.TestCase):
    def test_forecast_is_price_scope_and_snapshot_specific_and_zero_is_measured(self):
        run(SITE + '''
        local function replace(rate, revision)
            ForeverFlipShared.scans[1]=text.."//fr."..S.enc(rate)..".k/sh.0.4/0.2s"
            ForeverFlipShared.revisions[scope]=revision
            assert(F.Raw.importCommunity()==1)
        end
        replace(32500,'ac.01')
        local dear=D.rateOf(key,h,200,now).perDay
        assert(D.rateOf(key,h,100,now).perDay==3.25 and dear>0 and dear<=3.25/16, 'the fourth power of the price: '..dear)
        local demand=D.siteDemand(key,h,100,now)
        assert(demand and demand.perDay==3.25 and demand.hours==2 and demand.pairs==1)
        -- A minute old: the age takes less than a thousandth off.
        local function near(got,want) return got and got<=want and want-got<0.001 end
        local tail=M.rateChances(3.25,24)
        assert(near(D.saleChanceOf(key,100,15,now),tail(15)))
        assert(near(D.saleChanceOf(key,200,1,now,D.BOUGHT_OUT),M.rateChances(dear,24)(1)))
        assert(D.saleChanceOf(key,200,1,now)<=D.saleChanceOf(key,200,1,now,D.BOUGHT_OUT))
        assert(UI.dealSaleChanceText({key=key,mode="flip",exit=100,qty=15},now):find("~"..UI.pct(tail(15)).."%",1,true))
        assert(not D.rateOf('c:11',h,100,now).known)
        assert(not D.rateOf(key,h,100,at-601).known and not D.siteChance(key,100,1,at+S.MAX_AGE+1))
        assert(not D.houseSales('Elsewhere-Neutral',key,100,now))
        local rate,chance,site=D.houseSales(scope,key,100,now)
        assert(rate==3.25 and near(chance,tail(1)) and site)
        market.siteAt=at+1
        assert(not D.rateOf(key,h,100,now).known and not D.siteChance(key,100,1,now))
        market.siteAt=at
        replace(0,'ad.01')
        assert(D.rateOf(key,h,100,now).perDay==0 and D.saleChanceOf(key,100,2,now)==0)
        assert(UI.dealSaleChanceText({key=key,mode="flip",exit=100},now):find("~0%",1,true))
        replace(999990000,'ae.01')
        for i=1,32 do M.recordSales(h,{},900,now) end
        assert(M.quality(h,100,now).reliable)
        assert(D.rateOf(key,h,100,now).perDay==0)
        ''')

    def test_the_forecast_stands_until_the_own_scans_have_watched_for_longer(self):
        run(SITE + '''
        ForeverFlipShared.scans[1]=text.."//fr."..S.enc(32500)..".k/sh.0.4/0.2s"
        ForeverFlipShared.revisions[scope]='ac.01'
        assert(F.Raw.importCommunity()==1)
        M.recordSales(h,{},900,now) -- 15 minutes of the player's own, against two hours of the site
        local e=D.rateOf(key,h,100,now)
        assert(e.siteOnly and e.perDay==3.25, tostring(e.perDay))
        local saleChance, approx=D.saleChanceOf(key,100,1,now)
        assert(approx and math.abs(saleChance-M.rateChances(3.25,24)(1))<0.001, tostring(saleChance))
        assert(D.siteDemand(key,h,100,now).stands)
        for i=1,8 do M.recordSales(h,{},900,now) end
        e=D.rateOf(key,h,100,now)
        assert(not e.siteOnly and e.perDay<3.25, 'the longer sample is the own one now')
        assert(not D.siteDemand(key,h,100,now).stands and not select(2,D.saleChanceOf(key,100,1,now)))
        ''')

    def test_legacy_month_counts_covered_days_and_never_qualifies_an_unverified_buy(self):
        run(SITE + '''
        ForeverFlipShared.scans[1]=text.."0.28.2s.5.0/e.28.2s.5.0/t.28.2s.5.6"
        ForeverFlipShared.sales[scope]=""
        ForeverFlipShared.revisions[scope]="bc.02"
        assert(F.Raw.importCommunity()==1)
        local e=D.rateOf(key,h,100,now)
        assert(e.known and e.siteOnly and e.perDay==2,tostring(e.perDay))
        local saleChance, approx=D.saleChanceOf(key,100,1,now)
        assert(saleChance>0 and approx and not D.siteDemand(key,h,100,now))
        local item={key=key,at=now,history={}}
        D.freezeSaleRate(item,h)
        assert(item.quote and item.quote.rate==2,'a full scan keeps it for the Sale chance of its deals')
        local points=M.salesPoints(h,now,"month")
        assert(#points==1 and points[1].v==6 and points[1].site)
        assert(#M.salesPoints(h,now,"week")==0 and #M.salesPoints(h,now,"hours")==0)
        ''')

    def test_hourly_sales_come_from_todays_count_when_the_site_sends_no_hourly_records(self):
        run(SITE + '''
        ForeverFlipShared.scans[1]=text.."0.28.2s.5.3"
        ForeverFlipShared.revisions[scope]="bf.02"
        assert(F.Raw.importCommunity()==1)
        assert(#M.salesPoints(h,now,"hours")==0, 'one update measures no hour')
        now=now+3600
        local later=now-60
        ForeverFlipShared.scans[1]='FF3|'..scope..'|'..S.enc(later)..'|c:10,2s,28,5,0.28.2s.5.9'
        ForeverFlipShared.official[scope]=later
        ForeverFlipShared.revisions[scope]="bg.02"
        assert(F.Raw.importCommunity()==1)
        local points=M.salesPoints(h,now,"hours")
        assert(#points==1 and points[1].v==6 and points[1].d==math.floor(later/3600),
            tostring(points[1] and points[1].v))
        ''')

    def test_malformed_optional_records_cannot_supply_a_forecast_or_hourly_sale(self):
        run(SITE + '''
        ForeverFlipShared.scans[1]=text.."//fr.2s.0/sh.o.1/sh.1.0/0.2s"
        ForeverFlipShared.sales[scope]=""
        ForeverFlipShared.revisions[scope]="bd.02"
        assert(F.Raw.importCommunity()==1)
        assert(not h.shared.perDay and not h.shared.hours and not h.siteSoldHours and not D.rateOf(key,h,100,now).known)
        assert(M.usual(h)==100)
        ''')

    def test_tooltip_and_sell_use_the_same_source_and_explain_the_uncertainty(self):
        run(SITE + '''
        tooltipLines={}
        GameTooltip.itemLink=link(10)
        for _, fn in ipairs(tooltipCalls) do fn(GameTooltip) end
        local tip=table.concat(tooltipLines, ' | ')
        assert(tip:find('shared by Site',1,true),tip)
        assert(tip:find('Estimated sales / day',1,true) and tip:find(UI.siteDemandNote(),1,true),tip)
        F.db.settings.autoScan=false
        F.db.settings.autoVerify=false
        putBag(0,1,10,2)
        F.AH.invalidateBags()
        UI.show('sell:sale')
        UI.selectSell(F.AH.bagItems()[1])
        assert(UI.sellSelected and UI.sellSelected.key==key)
        UI.refreshSell()
        UI.sellPrice:SetText('2s')
        UI.refreshSell()
        local text=UI.sellBox.full()
        assert(text:find(UI.siteDemandNote(),1,true),text)
        assert(text:find(UI.C.warn..'~0.5|r',1,true),text)
        assert(UI.sellInsight.metrics[3]:GetText()=='~4.4 d',UI.sellInsight.metrics[3]:GetText())
        ''')

    def test_stale_site_demand_is_muted_and_never_blends_into_a_fresh_local_sample(self):
        run(SITE + '''
        local later=at+4*3600
        local old=D.rateOf(key,h,100,later,2)
        local text=UI.perDayText(old.perDay,D.qualityAt(key,100,later),old)..' | '..UI.rateSource(old)
        assert(text:find(UI.C.dim..'~7.2|r',1,true) and text:find('Site (old data)',1,true),text)
        local v=UI.insights[1]
        UI.fillInsight(v,{key=key,qty=2},h,later)
        assert(v.siteDemand and v.siteDemand.stale)
        M.recordSales(h,{},900,later)
        local e=D.rateOf(key,h,100,later)
        assert(e.known and e.perDay==0 and not e.siteAt and not e.stale)
        UI.fillInsight(v,{key=key,qty=2},h,later)
        assert(not v.siteDemand and v.metrics[3]:GetText()=='—')
        ''')

    def test_blended_rate_shows_both_ages_and_keeps_the_older_age(self):
        run(SITE + '''
        local v=UI.insights[1]
        M.recordSales(h,{},900,now)
        UI.fillInsight(v,{key=key,qty=2},h,now)
        assert(v.siteDemand.age==60 and v.siteDemand.at==now and v.siteDemand.siteAt==at)
        local t=v.demandHit
        tooltipLines={}
        t.scripts.OnEnter(t)
        local tip=table.concat(tooltipLines,' | ')
        assert(tip:find('FF · just now',1,true) and tip:find('Site · 1 min ago',1,true),tip)
        assert(tip:find(UI.siteDemandNote(),1,true),tip)
        t.scripts.OnLeave(t)
        ''')

    def test_rate_belongs_to_the_matching_house_key_and_snapshot(self):
        run(SITE + '''
        local e=D.rateOf(key,h,100,now)
        assert(e.known and e.perDay==7.2 and e.siteOnly and e.siteAt==at and e.age==60 and not e.stale)
        assert(D.rateOf(key,h,200,now).perDay==0.45)
        assert(not D.rateOf('c:11',h,100,now).known)
        assert(not D.rateOf(key,h,100,at-601).known)
        assert(not D.rateOf(key,h,100,at+S.MAX_AGE+1).known)
        local old=D.rateOf(key,h,100,at+4*3600)
        assert(old.stale and old.age==4*3600)
        market.siteAt=at-3600
        assert(not D.rateOf(key,h,100,now).known)
        market.siteAt=at
        F.Engine.scope=function() return 'Realm-Neutral' end
        assert(not D.rateOf(key,h,100,now).known)
        ''')

    def test_imported_volume_cannot_overwhelm_lot_evidence_or_raise_a_reliable_zero(self):
        run(SITE + '''
        h.community.s=1000000
        for i=1,32 do
            M.recordSales(h,{},900,now)
            local q=M.quality(h,100,now)
            local e=D.rateOf(key,h,100,now)
            assert(e.known and e.perDay<=q.perDayHigh, e.perDay)
            if q.reliable then
                assert(e.perDay==0 and not e.siteAt)
            else
                assert(e.siteAt==at and not e.siteOnly and UI.rateSource(e)=='FF + Site')
            end
        end
        assert(M.quality(h,100,now).reliable)
        assert(M.salePrice(h)==nil and not M.saleEvidence(h))
        ''')

    def test_check_history_and_cards_share_the_same_estimate_without_inventing_sales(self):
        run(SITE + '''
        local sale=D.rateOf(key,h,100,now,2)
        local saleChance,approx=D.saleChanceOf(key,100,2,now)
        local expected=M.rateSaleChance(h,7.2,24,100,2,now,at,1)
        assert(sale.perDay==7.2 and approx and saleChance==expected and not D.qualityAt(key,100,now).reliable)
        assert(UI.rateSource(sale):find('Site',1,true),UI.rateSource(sale))
        UI.showHistory(key)
        local figures=UI.historyFrame.figures
        assert(figures[3].value:GetText():find('7.2',1,true),figures[3].value:GetText())
        assert(UI.historyFrame.view.source:GetText():find('Site',1,true),UI.historyFrame.view.source:GetText())
        assert(figures[2].value:GetText():find(F.Util.money(100),1,true))
        for _,v in ipairs(UI.insights) do
            local original, label = v.setMetric
            v.setMetric=function(i,value,note)
                if i==3 then label=note end
                original(i,value,note)
            end
            UI.fillInsight(v,{key=key,qty=2,price=10},h,now)
            assert(v.metrics[3]:GetText()=='~7 h' and label=='Site',v.metrics[3]:GetText())
            UI.fillInsight(v,{key=key,qty=2,sellPrice=200},h,now)
            assert(v.metrics[3]:GetText()=='~4.4 d' and label=='Site',v.metrics[3]:GetText())
            UI.fillInsight(v,{key=key,qty=2,perDay=2},h,now)
            assert(v.metrics[3]:GetText()=='~1.0 d' and not label)
            UI.fillInsight(v,{key=key,qty=10,perDay=5.3e-17},h,now)
            assert(v.metrics[3]:GetText()=='>1 year',v.metrics[3]:GetText())
            UI.fillInsight(v,{key=key,qty=2,vendor=true},h,now)
            assert(v.metrics[3]:GetText()=='At once' and label=='merchant')
            UI.fillInsight(v,nil,nil,now)
            assert(v.metrics[3]:GetText()=='—' and not label)
            v.setMetric=original
        end
        assert(not h.sales and not h.scan and not M.salePrice(h))
        ''')


# A scan whose Sale chances go by the site: the player has watched the item for less time than it has.
QUOTED = SITE + '''
local s=F.db.settings
s.minProfit,s.minROI,s.resaleMinSales,s.resaleSeenOnly,s.capPaid,s.skipNeverSold=1,0,0,false,false,false
s.resaleDays=3
ForeverFlipShared.scans[1]=text.."//fr."..S.enc(32500)..".k/sh.0.4/0.2s"
ForeverFlipShared.revisions[scope]='ac.01'
assert(F.Raw.importCommunity()==1)
local day=math.floor(now/86400)
for back=6,1,-1 do S.mergeDay(h,day-back,{m=(back==3 and 200 or 100)+back,min=80,n=200,s=10+back},false,true) end
auctions={}
addAuction(10,20,60)
addAuction(10,100,300)
local function scan() now=now+901 F.db.lastScan=0 fullScan() return F.Scan.last.saleBooks[key] end
scan()
M.recordSales(h,{[100]=3},900,now)
local U=F.Util
-- What the book says with its days written out as rows, as every version up to 3.9.0-beta.1 kept them.
local function written(book)
    local old=U.copy(book)
    old.quote.history.days, old.quote.history.dz=U.copy(h.days), nil
    return old
end
local function same(book, old)
    local differ
    for _, hourly in ipairs({true,false}) do
        book.quote.hourly, old.quote.hourly=hourly, hourly
        for _, price in ipairs({60,90,120,200,400}) do
            for _, qty in ipairs({1,10,120}) do
                local got, want=M.saleFromScan(book,price,qty,60), M.saleFromScan(old,price,qty,60)
                assert(got==want, price..' x'..qty..': '..tostring(got)..' and not '..tostring(want))
                differ=differ or price>100 and want>0 and want<1
            end
        end
    end
    assert(differ, 'no price above the usual one was compared')
end
'''


class QuotedDays(unittest.TestCase):
    """The daily prices behind a Sale chance were most of the tables a full scan left in memory."""

    def test_a_scan_keeps_them_as_one_string_with_the_same_sale_chances(self):
        for size in (512, 1):
            with self.subTest(compact_at=size):
                run(QUOTED + f'''
                F.Scan.COMPACT_AT={size}
                local book=scan()
                local kept=book.quote.history
                assert(type(kept.dz)=='string' and kept.days==nil, 'rows were kept')
                assert(#F.Data.decodeDays(kept.dz)==#h.days and #h.days==7)
                same(book, written(book))
                ''')

    def test_they_outlive_a_reload_and_the_rows_of_an_older_save_still_count(self):
        run(QUOTED + '''
        local book=scan()
        local old=written(book)
        local function reload()
            F.Scan.last=nil
            D.replace({},scope)
            assert(F.Scan.restore(scope))
            return assert(F.Scan.last.saleBooks[key])
        end
        F.Scan.save()
        local restored=reload()
        assert(type(restored.quote.history.dz)=='string')
        same(restored, written(book))
        market.last.saleBooks[key]=old
        restored=reload()
        assert(#restored.quote.history.days==7)
        same(restored, book)
        ''')

    def test_a_day_with_a_field_of_a_later_version_stays_a_table(self):
        run(QUOTED + '''
        h.days[2].later=1
        local book=scan()
        local kept=book.quote.history
        assert(not kept.dz and #kept.days==7 and kept.days[2].later==1)
        same(book, written(book))
        ''')


if __name__ == '__main__':
    unittest.main()


class SiteHourProfile(unittest.TestCase):
    def test_the_site_profile_names_two_hour_windows_in_local_time(self):
        out = run(SITE + '''
        local f = {}
        for hour = 0, 23 do f[#f+1] = S.enc(hour == 3 and 800 or hour == 4 and 820 or hour == 15 and 1200 or hour == 16 and 1180 or 1000) end
        ForeverFlipShared.scans[1]=text.."//fr.2s.k/hp.7."..table.concat(f, ".").."/0.2s"
        ForeverFlipShared.revisions[scope]='af.01'
        assert(F.Raw.importCommunity()==1)
        assert(h.hp and h.hp.n == 7 and M.hourFactors(h.hp)[3] == 0.8, 'the profile is kept')
        local w = M.hourWindow(h, now)
        local day = math.floor(now / 86400) * 86400
        assert(w.low.utc == 3 and w.low.from == date('*t', day + 3 * 3600).hour)
        assert(w.high.utc == 15 and w.high.to == (w.high.from + 2) % 24)
        local timing = M.timing(h, now)
        assert(timing.ready and timing.low.utc == 3 and timing.high.utc == 15 and timing.hours)
        assert(timing.now == 1 and timing.spread == 0 and M.showTimes(timing), 'the profile never says sell now')
        local name = UI.slotName(timing.low)
        assert(name:find(' - ', 1, true) and (name:find('AM', 1, true) or name:find('PM', 1, true)), name)
        h.hp.at = now - 4 * 86400
        assert(not M.hourWindow(h, now), 'an old profile is not used')
        -- Files saved by earlier releases hold the factors as a table.
        local text = h.hp.f
        h.hp = { at = now, n = 7, f = M.hourFactors(h.hp) }
        assert(type(text) == 'string' and h.hp.f[15] == 1.2)
        assert(M.hourWindow(h, now).low.utc == 3)
        return name
        ''')
        self.assertRegex(out, r"^\d{1,2} [AP]M - \d{1,2} [AP]M$")

    def test_a_malformed_profile_is_ignored(self):
        run(SITE + '''
        ForeverFlipShared.scans[1]=text.."//hp.7.1.2.3/0.2s"
        ForeverFlipShared.revisions[scope]='ag.01'
        assert(F.Raw.importCommunity()==1)
        assert(not rawget(h, 'hp') and not M.hourWindow(h, now))
        ''')
