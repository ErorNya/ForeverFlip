"""Selling's Sure column: the chance on the route each row shows, and no 0% for a lot under all others."""

import unittest

from test_addon import run
from test_classic_ui import classic, clean
from test_site_demand import SITE
from test_vendor_consistency import CRAFTED_MATERIAL


ROWS = """
local function cell(name)
    for _, r in ipairs(UI.sellTable.rows) do
        if r.item and r:IsShown() and r.name:GetText():find(name, 1, true) then
            local col = UI.classic and 4 or 5
            return (r.cols[col]:GetText():gsub('|c%x%x%x%x%x%x%x%x', ''):gsub('|r', '')), r
        end
    end
    error('no row ' .. name)
end
"""

DISENCHANT = """
addItem(60,'Rough Boots',5,'gear')
putBag(0,3,60,1)
F.AH.invalidateBags()
local quote, sureOf = T.quote, F.Deals.sureOf
T.quote = function(key, id, slice)
    local q = quote(key, id, slice)
    if id == 60 then
        q = { key = key, best = 'disenchant', value = 700, disenchant = 700, net = 100, post = 120, vendor = 5 }
    end
    return q
end
F.Disenchant.outcomes = function() return { { 10940, 1.5 }, { 10938, 0.5 } } end
F.Disenchant.materialPrice = function(_, id) return id == 10940 and 100 or 300 end
F.Deals.sureOf = function(key, price, ...)
    if key == 'c:50' then return 0.8, false elseif key == 'c:10940' then return 0.9, false elseif key == 'c:10938' then return 0.5, true end
    return sureOf(key, price, ...)
end
F.Crafting.kept = nil
"""


class SellingSureTests(unittest.TestCase):
    ROUTES = ROWS + DISENCHANT + """
        T.sellWay = (function(way) return function(key, id, ...)
            if id == 60 then return 'disenchant', 700, T.quote(key, id), nil, false end
            return way(key, id, ...)
        end end)(T.sellWay)
        UI.show('sell');UI.refreshSell()
        assert(F.Crafting.materialRoute(10).row.route=='auction')
        assert(T.waySure('craft','c:10',10)==0.8)
        local craft=cell('Linen Cloth')
        assert(craft=='80%',craft)
        -- 1.5 dust at 1s and 0.5 essence at 3s: half of the money each.
        local sure,approx=F.Disenchant.sure(60)
        assert(approx and math.abs(sure-0.7)<1e-9,tostring(sure))
        local boots,row=cell('Rough Boots')
        assert(boots=='~70%',boots)
        assert(row.cols[3]:GetText()~='—' and UI.common.routePrice(row.bestWay,'disenchant')==700,'its materials have a price')
        assert(T.waySure('vendor','c:10',10)==1)
        UI.sellView='hidden'
        assert(UI.common.rowSure({key='c:10',id=10,away=true},{name='vendor'})==nil,'nothing for an item that left the bags')
        """

    def test_craft_and_disenchant_rows_show_the_sure_of_what_they_become(self):
        run(CRAFTED_MATERIAL + self.ROUTES + "assert(row.cols[6]:GetText()=='Disenchant',row.cols[6]:GetText())")

    def test_classic_shows_the_same(self):
        lua = classic()
        lua.execute(CRAFTED_MATERIAL + self.ROUTES)
        clean(lua)

    def test_a_lot_under_all_others_is_not_judged_by_the_queue_at_the_usual_price(self):
        # The site's Sure of a flooded item is 0 at its usual price, behind every cheaper lot.
        run(SITE + """
        ForeverFlipShared.scans[1]=text.."//fc."..S.enc(2400000).."."..S.enc(0)..".10/sh.0.4/0.2s"
        ForeverFlipShared.revisions[scope]='ac.01'
        assert(F.Raw.importCommunity()==1)
        assert(h.shared.m==100 and h.shared.min==80 and h.shared.sure==0)
        assert(D.sureOf(key,100,1,now)==0,'at the usual price the queue counts')
        assert(D.sureOf(key,90,1,now)==0,'the lots under 90 are not known')
        local sure,approx=D.sureOf(key,79,1,now)
        assert(approx and sure>0.5 and sure<=M.RATE_SURE_MAX,tostring(sure))
        local _,away=D.houseSales(scope,key,79,now)
        assert(away>0.5,tostring(away))
        -- The player's own scan knows the lots below: few of them, then thousands.
        h.lots,h.lotsAt='80:3:1',now
        assert(D.sureOf(key,90,1,now)>0.5)
        h.lots='80:9000:1'
        assert(D.sureOf(key,90,1,now)<0.01)
        """)

    def test_a_newer_check_replaces_the_queue_of_the_last_scan(self):
        run("""local F=ForeverFlip;local D,M,T=F.Deals,F.Market,F.Trade
        local key='c:10'
        local h={}
        F.Data.market(F.db,F.Engine.scope()).history[key]=h
        M.recordSales(h,{[19]=40},7200,now-3600)
        h.lots,h.lotsAt='12:9000:5',now-3600
        assert(D.sureAt(key,18,now)<0.01,'nine thousand cheaper units stood there at the last scan')
        T.prices[key]={rows={{unit=19,qty=20},{unit=20,qty=5}},at=now}
        assert(T.unitsBelow(key,18,h,now)==0 and T.unitsBelow(key,20,h,now)==20)
        assert(D.sureAt(key,18,now)>0.5,'they are sold: the check sees nobody under 19')
        T.prices[key]={rows={{unit=12,qty=8000},{unit=19,qty=20}},at=now}
        assert(D.sureAt(key,18,now)<0.01,'still there')
        -- A check that stopped below the price has not seen the whole queue.
        T.prices[key]={rows={{unit=12,qty=3}},at=now}
        assert(T.unitsBelow(key,18,h,now)==9000)
        T.prices[key]={rows={},at=now,silent=true}
        assert(T.unitsBelow(key,18,h,now)==nil,'no reply proves nothing')
        T.prices[key]={rows={{unit=19,qty=20}},at=now-301}
        assert(T.unitsBelow(key,18,h,now)==nil,'too old')
        T.prices[key].at=now-60;h.lotsAt=now-30
        assert(T.unitsBelow(key,18,h,now)==nil,'the scan is newer')
        """)


if __name__ == "__main__":
    unittest.main()
