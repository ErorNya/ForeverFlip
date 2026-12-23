"""Cache identity, short-lived price quotes and reads of packed markets."""

import unittest

from test_addon import run
from test_material_index import SETUP


class MarketCacheScopeTests(unittest.TestCase):
    def test_key_ring_survives_turnover_and_replacing_the_endings_map(self):
        run(SETUP + """
        local U=F.Util
        F.db.gearEndings={[55]={[1]='axe'}}
        assert(U.key("gear",55,"Axe")=="g:55:#1")
        F.db.gearEndings={[55]={[3]='axe'}}
        assert(U.key("gear",55,"Axe")=="g:55:#3")
        F.Log.setDev(true)
        for id=1,13000 do
            assert(U.key("commodity",id)=="c:"..id)
        end
        assert(F.Log.cacheStats["item-key"].size==4096)
        assert(U.key("gear",55,"Axe")=="g:55:#3")
        for _,k in ipairs({"g:55:#3","g:55:@2:axe","i:5:p81","c:13","x:1","bad"}) do
            assert(U.keyID(k)==(U.parseKey(k) or {}).id)
        end
        """)

    def test_crafting_reuses_a_direct_price_only_within_the_current_pass(self):
        run(SETUP + """
        local calls,buy={},C.buyCost
        C.buyCost=function(h,id)
            calls[id]=(calls[id] or 0)+1
            return buy(h,id)
        end
        local first=C.profits(true)
        assert(calls[61]==1 and C.rowByID(first,200).cost==400)
        assert(C.profits(true)==first)
        local market=F.db.markets[F.Engine.scope()]
        history["c:61"].scan.market=200
        market.siteBody="corrected"
        local second=C.profits(true)
        assert(calls[61]==2 and C.rowByID(second,200).cost==700)
        F.Share.historyChanged(history)
        assert(C.profits(true)~=second)
        """)

    def test_planner_rechecks_after_wallet_locale_and_time_changes(self):
        run(SETUP + """
        local A=F.Advisor
        A.plan=function() return {money} end
        A.cache.plan=nil
        local p=A.shownPlan()
        assert(A.shownPlan()==p)
        money=money-1
        local nextPlan=A.shownPlan()
        assert(nextPlan~=p and nextPlan[1]==money)
        F.Locale.apply("uk")
        local uk=A.shownPlan()
        assert(uk~=nextPlan)
        now=now-10
        assert(A.shownPlan()~=uk)
        """)

    def test_variant_lookup_refreshes_after_an_addition_without_waiting_a_minute(self):
        run(SETUP + """
        local item={id=81,key="g:81:#0"}
        F.db.gearEndings={[81]={[1]="axe of strength",[2]="axe of the owl"}}
        F.Util.endingsChanged()
        history["g:81:#1"]={scan={at=now,market=2400}}
        local price,source=F.Trade.fallbackPrice(item)
        assert(price==2400 and source=="similar")
        history["g:81:#2"]={scan={at=now,market=1500}}
        F.Share.historyChanged(history)
        assert(F.Trade.fallbackPrice(item)==1950, 'the middle of 1500 and 2400')
        history["g:81:#2"]=nil
        F.Share.historyChanged(history)
        assert(F.Trade.fallbackPrice(item)==2400)
        """)

    def test_shopping_and_crafting_leave_days_and_warm_fields_packed(self):
        run(SETUP + """
        local h=history["c:61"]
        h.days={{d=math.floor(now/86400),m=100,min=95,n=2}}
        assert(F.Data.packHistory(h,true) and F.Data.packWarm(h))
        assert(F.Shopping.add("c:61",120,1,"Item 61"))
        assert(F.Shopping.loginCheck())
        assert(C.rowByID(C.profits(),200).cost==400)
        assert(rawget(h,"dz") and rawget(h,"sz") and not rawget(h,"days") and not rawget(h,"scan"))
        """)

    def test_dev_telemetry_counts_only_measured_ages(self):
        run(SETUP + """
        F.Log.cache("test",true,3,8)
        assert(not F.Log.cacheStats.test)
        F.Log.setDev(true)
        F.Log.cache("test",false,2)
        F.Log.cache("test",true,4,8)
        F.Log.cache("test",true,4,-1)
        local c=F.Log.cacheStats.test
        assert(c.hits==2 and c.size==4 and c.samples==1 and c.lifetime==8)
        """)
