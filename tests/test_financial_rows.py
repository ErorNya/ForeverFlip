"""Compare amounts and click behaviour in both auction house windows."""

import unittest

from test_addon import runtime
from test_classic_ui import classic, clean
from test_first_scan_leads import COLD


BASE = """
local F=ForeverFlip
local UI,D,U,M,B=F.UI,F.Deals,F.Util,F.Market,F.Bids
U.coins=false
F.db.settings.sniper=false
addItem(500,'Wool',1050,'commodity')
local k='c:500'
local function plain(fs)
    return (fs:GetText():gsub('|c%x%x%x%x%x%x%x%x',''):gsub('|r',''))
end
-- The units that are zero are left out, and no figure is padded: 4s 1c.
local function same(fs,want)
    want=want:gsub(' 00[sc]',''):gsub(' 0(%d[sc])',' %1')
    local got=plain(fs)
    assert(got==want or got:gsub(',','')==want, got..' for '..want)
    return true
end
"""


class FinancialRows(unittest.TestCase):
    def both(self, code):
        for start in (runtime, classic):
            with self.subTest(layout=start.__name__):
                lua = start()
                lua.execute("F = ForeverFlip")
                lua.execute(code)
                clean(lua)

    def test_empty_cost_and_profit_tiles_always_have_captions(self):
        runtime().execute(BASE + """
        money=0
        for _,id in ipairs({'deals:all','deals:vendor','bids'}) do
            UI.show(id)
            local tiles = (id=='bids' and UI.bidKpis or UI.kpis).tiles
            assert(tiles[2].sub:GetText()=='purchase cost')
            local note = id=='deals:vendor' and 'based on vendor prices' or 'after fees'
            assert(tiles[3].sub:GetText()==note,tiles[3].sub:GetText())
        end
        """)

    def test_vendor_full_offer_average_is_independent_of_wallet(self):
        self.both(BASE + """
        money=700
        local d={mode='vendor',key=k,id=500,kind='commodity',qty=1,cost=700,profit=350,exit=1050,
            offer={qty=3,cost=2302,profit=848,lots={{unit=700,qty=1},{unit=801,qty=2}}}}
        D.list={d}
        UI.show('deals:vendor')
        local r=UI.vendorTable.rows[1]
        assert(same(r.cols[1],'3'))
        assert(same(r.cols[2],'~7s 67c'),plain(r.cols[2]))
        assert(plain(r.cols[3]):find('10s 50c',1,true))
        assert(same(r.cols[4],'23s 02c'))
        assert(same(r.cols[5],'2s 83c'))
        if not UI.classic then assert(same(r.cols[6],'8s 48c'),plain(r.cols[6])) end
        local totals=UI.dealTotals(D.list,now,true)
        assert(totals.cost==2302 and totals.positiveProfit==848 and totals.positiveExpected==848)
        money=0
        UI.refreshDeals()
        assert(same(r.cols[2],'~7s 67c') and same(r.cols[5],'2s 83c'))
        """)

    def test_resale_displays_gross_exit_per_unit_and_net_profit_for_the_stack(self):
        self.both(BASE + """
        M.CUT=.15
        local d={mode='flip',key=k,id=500,kind='commodity',qty=3,cost=1201,exit=1000,
            risk=100,profit=1249,ev=-30}
        D.list={d}
        UI.show('deals:flip')
        local r=UI.dealTable.rows[1]
        assert(same(r.cols[2],'~4s 00c') and plain(r.cols[3]):find('10s',1,true))
        assert(same(r.cols[4],'12s 49c'))
        local check=D.checkDeal(d,1100,now)
        assert(check.profit==2805-1201-100)
        if UI.classic then
            assert(UI.pageText:GetText():find('expected '..U.money(0),1,true))
        else
            assert(UI.kpis.tiles[4].value:GetText()==U.tableMoney(0))
        end
        """)

    def test_formula_and_currency_matrix_is_identical_for_each_window_size(self):
        self.both(BASE + """
        local values = {0, 1, 100, 10000}
        local function numeric(text)
            local clean = (text or ''):gsub('|c%x%x%x%x%x%x%x%x',''):gsub('|r',''):gsub('|T.-|t','')
            local sign = clean:find('-', 1, true) and -1 or 1
            return sign * (U.parseMoney(clean:gsub('-', '')) or 0)
        end
        for _, amount in ipairs(values) do
            assert(U.parseMoney(U.plainMoney(amount)) == amount, 'plain money '..amount)
            assert(numeric(U.money(amount)) == amount, 'detail money '..amount)
            assert(numeric(U.tableMoney(amount)) == amount, 'table money '..amount)
            assert(numeric(U.tileMoney(amount)) == amount, 'tile money '..amount)
        end
        assert(UI.common.unitCost({cost=1001, qty=3}) == 334)
        assert(UI.common.unitExit({cost=1201, qty=3, profit=-30}) == 390)
        local d={mode='flip',key=k,kind='commodity',qty=3,cost=1201,exit=1000,profit=-30,ev=-30,risk=0}
        D.list={d}
        UI.show('deals:flip')
        local row=UI.dealTable.rows[1]
        assert(plain(row.cols[2]):find('4s',1,true), plain(row.cols[2]))
        assert(plain(row.cols[3]):find('10s',1,true), plain(row.cols[3]))
        assert(plain(row.cols[4]):find('-30',1,true), plain(row.cols[4]))
        if UI.classic then
            assert(UI.pageText:GetText():find(U.money(-30),1,true), UI.pageText:GetText())
        else
            assert(UI.kpis.tiles[4].value:GetText():find(U.tileMoney(0),1,true), UI.kpis.tiles[4].value:GetText())
        end
        """)

    def test_long_sell_price_drops_only_its_copper_in_the_tables_format(self):
        self.both(BASE + """
        local d={mode='vendor',key=k,id=500,kind='commodity',qty=1,cost=10000,exit=12345678,profit=12335678}
        D.list={d}
        UI.show('deals:all')
        local cell=UI.dealTable.rows[1].cols[3]
        function cell:IsTruncated() return #plain(self)>10 end
        UI.refreshDeals()
        assert(same(cell,'1234g 56s') and not cell:IsTruncated(),plain(cell))
        assert(math.abs(U.parseMoney((plain(cell):gsub(',','')))-d.exit)<100)
        d.exit=150
        UI.refreshDeals()
        assert(same(cell,'1s 50c'),plain(cell))
        """)

    def test_disenchant_exit_is_already_net_per_item(self):
        self.both(BASE + """
        local DE=F.Disenchant
        DE.value=function() return 5000 end
        local d=assert(DE.evaluate({{unit=1200,qty=1},{unit=1400,qty=2}},500,5000))
        d.key,d.id,d.kind=k,500,'commodity'
        D.list={d}
        UI.show('deals:disenchant')
        local r=UI.dealTable.rows[1]
        assert(d.qty==3 and d.cost==4000 and d.profit==11000)
        assert(same(r.cols[2],'~13s 33c') and same(r.cols[3],'50s 00c'))
        assert(same(r.cols[4],'1g 10s'),plain(r.cols[4]))
        assert(UI.dealTotals(D.list,now,false).positiveExpected==11000)
        """)

    def test_all_opens_the_visible_review_without_a_purchase(self):
        self.both("auctions={}\n" + COLD + """
        D.list={}
        s.medianShare=0
        s.allFlip=false
        UI.show('deals:all')
        assert(UI.onlyReviews and UI.buyButton:IsEnabled() and not UI.selected)
        UI.buyButton:Click()
        assert(UI.selected==k and D.pending(k) and not T.op)
        answer(); UI.refresh()
        assert(UI.selected==k and D.review(k,'all').mode=='vendor')
        assert(not D.forPurchase(k) and not T.op)
        assert(UI.buyButton:GetText()=='To vendor')
        UI.buyButton:Click()
        assert(UI.filter=='vendor' and UI.selected==k and not T.op)
        now=now+1; D.step(); answer(); UI.refresh()
        local approve=UI.classic and UI.buyButton or UI.approveVendor
        assert(approve:GetText()=='Approve once' and approve:IsEnabled())
        -- Its tooltip names the vendor limit that holds the offer back, set now and here.
        local limits=UI.common.reviewLimits(D.review(k,'vendor'))
        assert(#limits>=1, 'a limit is named')
        tooltipLines={}
        UI.common.approveTip(approve, D.review(k,'vendor'))
        local tip=table.concat(tooltipLines,' | ')
        assert(tip:find('Not bought regularly',1,true) and tip:find('Vendor limits',1,true), tip)
        assert(tip:find(limits[1].label,1,true) and tip:find('set '..limits[1].now,1,true), tip)
        approve:Click()

        assert(D.pending(k) and not T.op)
        now=now+1; D.step(); answer(); UI.refresh()
        assert(D.forPurchase(k,'vendor') and not T.op and not lastCall('StartCommoditiesPurchase'))
        """)

    def test_bids_show_the_exact_quantity_and_charge_one_cut_and_deposit(self):
        self.both(BASE + """
        addItem(700,'Bag',50,'item')
        local key='i:700'
        local market=F.Data.market(F.db,F.Engine.scope())
        market.history[key]={scan={at=now,market=10000}}
        M.CUT=.15
        M.saleability=function() return {known=true,perDay=2} end
        M.unitDeposit=function() return 100 end
        D.sureOf=function(_,price)
            assert(price==10000,price)
            return .5,true
        end
        local j={scope=F.Engine.scope()}
        for i=1,2 do B.consider(j,key,'item',{id=700,band=0,minBid=500*i,count=5}) end
        B.finish(j,market.history)
        local c=assert(B.get(key))
        assert(c.exit==10000 and c.value==42000 and c.unitRisk==100)
        B.offers[key]={auctionID=11,qty=2,bid=401,profit=16399,at=now}
        UI.show('bids')
        local r=UI.bidTable.rows[1]
        assert(not UI.bidTable.rows[2]:IsShown(),'an exact offer should appear only once')
        assert(same(r.cols[1],'2') and same(r.cols[2],'~2s 01c'))
        assert(same(r.cols[3],'1g 00s 00c'),plain(r.cols[3]))
        assert(same(r.cols[4],UI.classic and '1g 63s' or '1g 63s 99c'),plain(r.cols[4]))
        assert(plain(r.cols[6]):find('~50%',1,true))
        if UI.bidKpis then
            local tiles=UI.bidKpis.tiles
            assert(tiles[1].value:GetText()=='1 item' and tiles[2].value:GetText()==U.tableMoney(401))
            assert(tiles[3].value:GetText()==U.tableMoney(16399) and tiles[4].value:GetText()==U.tableMoney(8100))
        end
        r:Click()
        assert(plain(UI.bidText):find('Total 4s 1c',1,true))
        UI.bidChecked={key=key,price=10000}
        local checked=assert(UI.bidCheckResult(c,now))
        assert(checked.qty==2 and checked.cost==401 and checked.profit==16399)
        """)
