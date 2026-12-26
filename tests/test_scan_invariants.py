"""Reconciliation, active-house evidence and exact auction pages."""

import unittest

from test_addon import SETUP, run
from test_crafting import CRAFT
from test_disenchant_page import PAGE
from test_site_demand import SITE


BASE = SETUP + """
local F = ForeverFlip
local D, M, AH, T, A = F.Deals, F.Market, F.AH, F.Trade, F.Advisor
local scope, c = F.Engine.scope(), F.Engine.char()
"""


class ScanInvariants(unittest.TestCase):
    def test_large_history_matches_open_results_across_price_consumers(self):
        fixture = CRAFT + """
        local Data, M, D, A = F.Data, F.Market, F.Deals, F.Analytics
        local home, neutral = F.Transfer.houses('out')
        local history=Data.market(F.db,home).history
        local away=Data.market(F.db,neutral).history
        fire('TRADE_SKILL_SHOW')
        local day=math.floor(now/86400)
        local total=0
        for _ in pairs(history) do total=total+1 end
        local target=41306
        local function demand(h,price)
            for i=1,8 do M.recordSales(h,{[price]=4},3600,now) end
        end
        demand(history['c:10'],history['c:10'].scan.market)
        away['c:10']={scan={at=now,market=1000,low=950,above={2,2,2,2}}}
        demand(away['c:10'],1000)
        F.db.settings.minProfit=0
        M.postDeposit=function() return 0 end
        M.unitDeposit=function() return 0 end
        local first=total+1
        for i=first,target do
            local unit=200+i%191
            history['i:'..(100000+i)]={
                days={{d=day-1,m=100,min=95,n=10},{d=day,m=unit,min=unit-10,n=20}},
                scan={at=F.Scan.last.at,market=unit,low=unit-10},units=20,
            }
        end
        if packed then
            for _,h in pairs(history) do
                Data.packHistory(h,true)
                Data.packWarm(h)
            end
            Data.packHistory(away['c:10'],true)
        end
        local out={}
        local function add(v) out[#out+1]=tostring(assert(v)) end
        assert(A.refresh("manual"))
        while A.stepDue() do A.step() end
        local market=A.market(now)
        assert(market.items==target and #market.rising==50,market.items)
        for _,r in ipairs(market.rising) do add(r.key) add(r.market) add(r.cheap) end
        local k='c:10'
        local price=M.usual(history[k])
        add(D.saleChanceOf(k,price,1,now))
        add(D.rateOf(k,history[k],price,now).perDay)
        add(F.Trade.estimatedDemand(k,history[k],price,1).perDay)
        local row=F.Crafting.profits()[1]
        add(row.cost) add(row.profit) add(row.route)
        add(F.Levelling.price(10))
        local route=assert(F.Advisor.compareHouses()[1])
        add(route.from) add(route.to) add(route.profit) add(route.perDay)
        local j={scope=home}
        F.Bids.consider(j,'i:30','item',{id=30,band=0,minBid=1,count=2})
        local bid=assert(F.Bids.rank(j,history)[1])
        add(bid.key) add(bid.profit)
        if packed then
            for i=first,target do
                local h=history['i:'..(100000+i)]
                assert(not rawget(h,'days') and not rawget(h,'scan'))
            end
        end
        return table.concat(out,'|')
        """
        self.assertEqual(run('local packed=false\n' + fixture), run('local packed=true\n' + fixture))

    def test_external_search_for_same_id_cannot_complete_a_bid_or_manual_check(self):
        run(BASE + """
        enableBrowse()
        enableHooks()
        AH.browseHooked=false
        AH.hookBrowse()
        local replies=0
        assert(D.enqueue('c:10',function(k,rows,complete)
            assert(k=='c:10' and not complete and not rows)
            replies=replies+1
        end))
        local search=assert(D.search)
        assert(search.queryLease and AH.ownsQuery(search))
        C_AuctionHouse.SendSearchQuery({itemID=10}, {}, true)
        assert(not AH.ownsQuery(search))
        answer()
        assert(replies==1 and not D.search and not search.queryLease)
        D.clear()
        assert(replies==1)
        """)

    def test_shopping_retries_a_displaced_lookup_without_using_a_foreign_answer(self):
        run(BASE + """
        enableBrowse()
        enableHooks()
        AH.browseHooked=false
        AH.hookBrowse()
        local got
        F.Shopping.find('inen clo',function(k,_,err) got=k or err end)
        F.Shopping.step()
        local p=assert(F.Shopping.lookup)
        local serial=p.queryLease.serial
        C_AuctionHouse.SendBrowseQuery({searchString='Bag'})
        browseAnswer()
        assert(not got and not AH.ownsQuery(p))
        now=now+AH.FOREIGN_WAIT+0.1
        F.Shopping.step()
        assert(p.queryLease.serial>serial and AH.ownsQuery(p))
        browseAnswer()
        assert(got=='c:10' and not p.queryLease, tostring(got))
        """)

    def test_full_scan_lease_belongs_to_the_original_house_and_ends_before_evaluation(self):
        run(BASE + """
        assert(F.Scan.start())
        local j=assert(F.Scan.job)
        assert(j.queryLease.owner=='full' and AH.ownsQuery(j))
        local original=F.Engine.scope
        F.Engine.scope=function() return 'another' end
        assert(not AH.ownsQuery(j))
        F.Scan.onReplicate()
        assert(j.state=='waiting')
        F.Engine.scope=original
        F.Scan.onReplicate()
        assert(j.state=='reading' and not j.queryLease)
        """)

    def test_cumulative_pages_reuse_only_identical_rows_and_preserve_tie_order(self):
        run(BASE + """
        local request,item={}, {kind='item',id=30}
        local key={itemID=30}
        local source={
            {auctionID=1,buyoutAmount=50,quantity=3,itemLink=link(30)},
            {auctionID=2,buyoutAmount=80,quantity=1,itemLink=link(30)},
            {auctionID=3,buyoutAmount=90,quantity=2,itemLink=link(30)},
            {auctionID=4,minBid=10,quantity=1,itemLink=link(30)}
        }
        local complete=false
        C_AuctionHouse.GetNumItemSearchResults=function() return #source end
        C_AuctionHouse.GetItemSearchResultInfo=function(_,i) return source[i] end
        C_AuctionHouse.HasFullItemSearchResults=function() return complete end
        local first=AH.rows(item,key,true,request)
        assert(#first==3 and request.pageState)
        source[2].quantity=2
        source[3].containsOwnerItem=true
        source[5]={auctionID=1,buyoutAmount=50,quantity=2,itemLink=link(30)}
        source[6]={auctionID=8,buyoutAmount=45,quantity=1,itemLink=link(30)}
        complete=true
        local rows,whole,count,version=AH.rows(item,key,true,request)
        local reference=AH.rows(item,key,true)
        assert(whole and count==6 and not request.pageState and #rows==4)
        assert(rows[1].auctionID==8 and rows[4].qty==2 and first[2].qty==1)
        assert(version.rows[1]==first[1] and version.rows[2]~=first[2])
        for i,row in ipairs(rows) do
            assert(row.auctionID==reference[i].auctionID and row.qty==reference[i].qty)
        end
        """)

    def test_book_a_duplicate_id_once_and_only_in_the_current_house(self):
        run(BASE + """
        local function listing(house)
            return {key='c:10',name='Linen Cloth',qty=3,price=34,at=now,ids={7},open=3,scope=house}
        end
        local other, first, duplicate = listing('elsewhere'), listing(scope), listing(scope)
        c.listings={other, first, duplicate}
        F.Data.addPosition(c,'c:10','Linen Cloth',3,30,'flip',nil,now)
        owned={{auctionID=7,itemKey={itemID=10},quantity=3,buyoutAmount=101,status=1}}
        T.onOwned()
        T.onOwned()
        assert(other.open==3 and first.open==0 and duplicate.open==3)
        assert(first.awaiting==3 and c.stats['c:10'].earned==M.net(101,1))
        """)

    def test_late_ids_advance_through_matching_listings_in_order(self):
        run(BASE + """
        for _,n in ipairs({100,500,1000,2000}) do
            c.listings,owned={},{}
            for i=1,n do
                c.listings[i]={scope=scope,key='c:10',name='Linen Cloth',ids={},at=now-60,open=1,qty=1,price=30}
                owned[i]={auctionID=5000+i,itemKey={itemID=10},quantity=1,buyoutAmount=30,timeLeftSeconds=60}
            end
            T.onOwned()
            T.onOwned()
            for i=1,n do assert(#c.listings[i].ids==1 and c.listings[i].ids[1]==5000+i) end
        end
        """)

    def test_sold_while_cancelling_restores_only_that_houses_listing(self):
        run(BASE + """
        local function listing(house)
            return {key='c:10',name='Linen Cloth',qty=3,price=34,at=now,ids={7},open=0,cancelled=3,scope=house}
        end
        local other, here = listing('another'), listing(scope)
        other.open=3
        c.listings={other,here}
        c.cancels={[7]={scope=scope,at=now-10,listed=3}}
        F.Data.addPosition(c,'c:10','Linen Cloth',3,30,'flip',nil,now)
        owned={{auctionID=7,itemKey={itemID=10},quantity=3,buyoutAmount=101,status=1}}
        T.ownedAsked=now-1
        T.onOwned()
        assert(not c.cancels[7] and other.open==3 and other.cancelled==3)
        assert(here.awaiting==3 and here.cancelled==0 and here.open==0)
        """)

    def test_a_shrinking_bag_does_not_read_removed_slots_or_empty_slots_twice(self):
        run(BASE + """
        local n, reads, data = 3, 0, {{itemID=10, stackCount=3},nil,{itemID=10, stackCount=2}}
        F.Compat.bagIndexes=function() return {0} end
        F.Compat.bagSlots=function() return n end
        F.Compat.bagItem=function(_,s) assert(s<=n) reads=reads+1 return data[s] end
        A.snapshot(false)
        local old=A.slotState.bags[0][1]
        assert(c.stock.bags[10]==5)
        reads, n, data[1].stackCount=0,2,4
        A.bagUpdate(0)
        A.flushBags()
        assert(reads==2 and old==A.slotState.bags[0][1] and c.stock.bags[10]==4)
        n=0
        A.bagUpdate(0)
        A.flushBags()
        assert(not c.stock.bags[10])
        """)

    def test_daily_sales_survive_an_incomplete_flow_and_a_ring_only_history(self):
        run(BASE + """
        local day=math.floor(now/86400)
        local h={scan={at=now,market=100}, flow={}, localSoldDays=M.ringPut(nil,day-15,9,30)}
        local key='c:10'
        F.Data.market(F.db,scope).history[key]=h
        assert(M.dailySales(h,now).units==9)
        assert(D.rateOf(key,h,100,now).perDay==9)
        assert(D.saleChanceOf(key,100,1,now)>0)
        local rate,chance=D.houseSales(scope,key,100,now)
        assert(rate==9 and chance>0)
        assert(not M.saleability({flow={}},100,now).known)
        """)

    def test_house_estimates_are_invalidated_before_the_refresh_timer(self):
        run(SITE + """
        assert(D.houseSales(scope,key,100,now))
        market.siteAt=at+1
        assert(not D.houseSales(scope,key,100,now))
        """)

    def test_house_gear_and_fallback_prices_refresh_on_the_same_second(self):
        run(BASE + """
        local market=F.Data.market(F.db,scope)
        local history=market.history
        local item={key='g:30:alpha',id=30}
        assert(not F.Sniper.gearFor(30))
        local _,source=T.fallbackPrice(item)
        assert(source~='similar')
        local key='g:30:beta'
        history[key]={days={{d=math.floor(now/86400),m=99}}}
        F.Share.historyChanged(history)
        assert(F.Sniper.gearFor(30)[1]==key)
        local value,kind=T.fallbackPrice(item)
        assert(value==99 and kind=='similar')
        A.requestHouses('manual')
        while A.housesJob do A.housesStep() end
        local result=assert(A.houses())
        market.siteRevision=(market.siteRevision or 0)+1
        assert(A.houses()==result and not A.housesJob)
        A.requestHouses('manual')
        assert(A.houses()==result and A.housesJob)
        while A.housesJob do A.housesStep() end
        assert(A.houses()~=result)
        history[key]=nil
        F.Share.historyChanged(history)
        assert(not F.Sniper.gearFor(30))
        local _,removed=T.fallbackPrice(item)
        assert(removed~='similar')
        """)

    def test_profile_holds_end_on_replacement_expiry_and_completion(self):
        run(BASE + """
        local S,Data=F.Scan,F.Data
        S.ROW_SOFT_BYTES=1
        fullScan()
        local last=S.last
        local live=last.groups['c:10']
        assert(live.packedRows and not rawget(live,'rows'))
        assert(S.unpackGroup(live).rows[1].unit==60)
        local profiles=last.profileGroups
        S.scheduleReprice(last)
        local old=S.repricing.hold
        assert(Data.held(profiles))
        S.scheduleReprice(last)
        assert(not old.record and Data.held(profiles))
        now=last.at+301
        local other=Data.acquire(profiles,'review')
        S.step()
        assert(not S.repricing and not last.packed and Data.held(profiles))
        Data.release(other,'review')
        assert(not Data.held(profiles))
        while not last.packed do S.step() end
        S.onSettings(false,true)
        assert(Data.held(profiles))
        while S.repricing do S.step() end
        assert(not Data.held(profiles) and D.get('c:10'))
        """)

    def test_late_gear_can_be_reviewed_after_the_live_rows_expire(self):
        run(PAGE + """
        local D,S,key=F.Deals,F.Scan,'g:60:#14323'
        local info=C_Item.GetItemInfo
        F.db.vendor[60]=50
        C_Item.GetItemInfo=function(id) if id~=60 then return info(id) end end
        fullScan()
        local last=S.last
        assert(last.waitGear[60][key] and last.profileGroups[key])
        now=last.at+301
        while not last.packed do S.step() end
        C_Item.GetItemInfo=info
        S.itemLoaded(60)
        local review=assert(D.review(key,'disenchant'))
        assert(review.recovered and not D.forPurchase(key,'disenchant') and not last.waitGear[60])
        """)

    def test_deal_index_keeps_endings_and_order_through_mutations_and_house_changes(self):
        run(BASE + """
        local function row(ending,profit)
            return {key='g:30:'..ending,id=30,kind='gear',profit=profit,mode='flip'}
        end
        local a,b,c=row('alpha',1),row('beta',2),row('gamma',3)
        D.replace({c,b,a},scope)
        local new=row('alpha',5)
        D.add(new,scope)
        assert(#D.list==3 and D.list[1]==new and D.get(a.key)==new and D.get(b.key)==b)
        D.remove(c.key)
        assert(not D.get(c.key) and D.get(b.key)==b and #D.list==2)
        D.replace({a},'another house')
        assert(D.get(a.key)==a and not D.get(b.key))
        """)

    def test_the_answers_to_a_full_scan_are_not_listened_to_while_it_is_read(self):
        # The game sends the event for every item it loads: thousands of calls a second.
        run(BASE + """
        local frame
        for _, w in ipairs(widgets) do
            local events = rawget(w, 'events')
            if events and events.REPLICATE_ITEM_LIST_UPDATE then frame = w end
        end
        assert(frame)
        local real = F.Scan.job
        F.Scan.job = { state = 'waiting', at = now, scope = F.Engine.scope() }
        local step, due = F.Scan.step, F.Scan.stepDue
        F.Scan.step, F.Scan.stepDue = function() end, function() return false end
        F.Engine.update(0.05)
        assert(frame.events.REPLICATE_ITEM_LIST_UPDATE, 'waiting for the answer')
        F.Scan.job.state = 'read'
        F.Engine.update(0.05)
        assert(not frame.events.REPLICATE_ITEM_LIST_UPDATE, 'reading it')
        F.Scan.job = real
        F.Engine.update(0.05)
        assert(frame.events.REPLICATE_ITEM_LIST_UPDATE, 'heard again for the next one')
        F.Scan.step, F.Scan.stepDue = step, due
        """)
