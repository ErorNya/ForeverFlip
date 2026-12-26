import unittest

from test_addon import run


BASE = """
local F=ForeverFlip
local S, A, B, M=F.Scan, F.AH, F.Bids, F.Market
local scope=F.Engine.scope()
local history=F.Data.market(F.db,scope).history
F.db.settings.autoVerify=false
local function begin()
    assert(S.start())
    fire('REPLICATE_ITEM_LIST_UPDATE')
    assert(S.job and S.job.state=='reading')
    for i=1,100 do
        S.step()
        if S.job.state=='recovering' then return end
    end
    error('reading did not end')
end
local function finish()
    for i=1,100 do
        S.step()
        if not S.job then return end
    end
    error('scan did not finish')
end
"""

PARTIAL_REPLICATE = """
local original=A.replicateRow
A.replicateRow=function(i,reuse)
    local row=original(i,reuse)
    if i==1 then row.complete=false end
    return row
end
"""


class FullScanPipelineTests(unittest.TestCase):
    def test_only_unfinished_items_rotate_after_many_ids_become_ready(self):
        run(BASE + """
        for id=1,801 do
            addItem(id,'Waiting '..id,2,'commodity')
            addAuction(id,20,2)
            items[id].cached=false
        end
        begin()
        local j=S.job
        local buckets=setmetatable({j.waitBy[1],j.waitBy[800]},{__mode='v'})
        for id=1,800 do items[id].cached=true end
        for i=1,5 do S.step() end
        collectgarbage('collect')
        assert(not buckets[1] and not buckets[2])
        assert(j.waitHead==j.waitTail and j.waitHead.id==801 and j.waitLeft==1)
        assert(not j.waitHead.next and not j.waitBy[1] and not j.waitBy[800])
        items[801].cached=true
        S.step()
        assert(j.state=='finishing' and j.read==801)
        finish()
        assert(S.last.skipped==0 and S.last.listed['c:801']==2)
        """)

    def test_recovery_rotates_large_item_buckets_without_reordering_their_lots(self):
        run(BASE + """
        F.db.settings.rawScans=false
        for id=40,41 do
            addItem(id,'Waiting '..id,2,'commodity')
            items[id].cached=false
        end
        for i=1,500 do
            addAuction(40,100+i,1)
            addAuction(41,200+i,1)
        end
        begin()
        local read,seen=A.replicateRow,{[40]=0,[41]=0}
        A.replicateRow=function(i,...)
            local r=read(i,...)
            seen[r.id]=seen[r.id]+1
            assert(r.buyout==(r.id==40 and 100 or 200)+seen[r.id])
            return r
        end
        items[40].cached,items[41].cached=true,true
        local bucket=S.job.waitBy[40]
        S.step()
        assert(seen[40]==200 and seen[41]==0)
        -- Rows already read are cleared; the count and the next position still hold.
        assert(bucket.n==500 and bucket.pos==201 and bucket[200]==nil and bucket[201]~=nil)
        assert(S.job.waitLeft==800)
        S.step()
        assert(seen[40]==200 and seen[41]==200)
        finish()
        assert(seen[40]==500 and seen[41]==500 and S.last.skipped==0)
        """)

    def test_unread_items_remain_unknown_after_reload(self):
        run(BASE + """
        addItem(40,'Wool',1,'commodity')
        addAuction(40,20,3)
        items[40].cached=false
        begin()
        now=now+S.RECOVER+1
        finish()
        S.save()
        S.last=nil
        assert(S.restore(scope))
        assert(not S.notListed('c:40',7200))
        assert(S.notListed('c:41',7200))
        """)

    def test_partial_group_does_not_discard_an_older_unverified_lead(self):
        run(BASE + """
        F.db.settings.rawScans=false
        addItem(40,'Wool',100,'commodity')
        addAuction(40,200,3)
        addAuction(40,5,7)
        local lead={key='c:40',kind='commodity',id=40,mode='vendor',found=now-950,profit=95}
        F.Deals.replace({lead},scope)
        """ + PARTIAL_REPLICATE + """
        begin()
        now=now+S.RECOVER+1
        finish()
        assert(S.last.unread[40] and F.Deals.get('c:40')==lead)
        assert(not lead.verified and not F.Trade.scanPrice(lead.key))
        F.Deals.verifyCallback(lead.key,{},true)
        assert(not F.Deals.get(lead.key))
        """)

    def test_partial_item_does_not_replace_complete_lots_or_record_sales(self):
        run(BASE + """
        F.db.settings.rawScans=false
        enableTimeLeft()
        addItem(40,'Wool',1,'commodity')
        addAuction(40,20,3)
        addAuction(40,20,7)
        local key='c:40'
        local lots=M.packLots({20,10,3})
        local h={lots=lots,lotsAt=now-900,scan={at=now-900,low=20},units=10}
        history[key]=h
        """ + PARTIAL_REPLICATE + """
        begin()
        now=now+S.RECOVER+1
        finish()
        assert(S.last.read==1 and S.last.unread[40] and S.listedUnits(key)==nil)
        assert(h.lots==lots and h.units==10 and not h.sales and not h.pending)
        assert(not F.Trade.scanPrice(key))
        """)

    def test_timeout_marks_each_id_without_reading_the_rows_again(self):
        run(BASE + """
        for id=1,3 do
            addItem(id,'Cloth '..id,2,'commodity')
            items[id].cached=false
            for i=1,600 do addAuction(id,20,2) end
        end
        local info,reads=C_AuctionHouse.GetReplicateItemInfo,0
        C_AuctionHouse.GetReplicateItemInfo=function(i) reads=reads+1 return info(i) end
        begin()
        local before=reads
        now=now+S.RECOVER+1
        finish()
        assert(reads==before and S.last.skipped==1800)
        for id=1,3 do
            assert(S.last.unread[id] and S.listedUnits('c:'..id)==nil)
        end
        """)

    def test_delayed_gear_keeps_its_variants_and_scan_order_across_chunks(self):
        for chunk in (1, 2, 4, 5, 9, 5000):
            with self.subTest(chunk=chunk):
                run(BASE + f"F.Raw.SLICE={chunk}\n" + r"""
                local R=F.Raw
                F.db.settings.rawScans=true
                enableTimeLeft()
                addItem(40,'Ring',1,'gear')
                addItem(50,'Cloth',1,'commodity')
                addItem(60,'Other',1,'item')
                addAuction(50,90,3)
                addAuction(50,200,4)
                addAuction(40,100,1,'Smith','Ring of Power')
                addAuction(60,300,1)
                addAuction(50,560,2)
                addAuction(50,560,2)
                addAuction(40,120,1,'Me','Ring of Speed')
                addAuction(50,90,3)
                local a=addAuction(40,200,1,'Smith','Ring, of Focus')
                a.minBid=5
                a.bid=6
                items[40].cached=false
                items[60].cached=false
                local link=C_AuctionHouse.GetReplicateItemLink
                C_AuctionHouse.GetReplicateItemLink=function(i)
                    if i==2 or i==6 or i==8 then
                        if not items[40].cached then return '|Hitem:40|h[]|h' end
                    end
                    return link(i)
                end
                local info=C_AuctionHouse.GetItemKeyInfo
                C_AuctionHouse.GetItemKeyInfo=function(k)
                    if k.itemID==40 then return {isEquipment=true} end
                    return info(k)
                end
                local calls=0
                local get=C_AuctionHouse.GetReplicateItemInfo
                C_AuctionHouse.GetReplicateItemInfo=function(i) calls=calls+1 return get(i) end
                begin()
                assert(S.job.rawWait)
                items[60].cached=true
                S.step()
                items[40].cached=true
                finish()
                local s=R.saved()[1]
                assert(s.count==9 and calls==13)
                assert(S.last.skipped==0 and S.last.read==8 and S.last.own==1)
                -- Every link of the mock carries one ending number: the name read first takes it.
                assert(S.last.groups[F.Util.key('gear',40,'Ring of Power')])
                assert(S.last.groups[F.Util.key('gear',40,'Ring, of Focus')])
                local expected={
                    '50,3,270,0,0,3,0,c,', '50,4,800,0,0,3,0,c,',
                    '40,1,100,0,0,3,0,g,Ring of Power', '60,1,300,0,0,3,0,i,',
                    '50,2,1120,0,0,3,0,c,', '50,2,1120,0,0,3,0,c,',
                    '40,1,120,0,0,3,1,g,Ring of Speed', '50,3,270,0,0,3,0,c,',
                    '40,1,200,5,6,3,0,g,Ring  of Focus'
                }
                local seal=0
                for _,line in ipairs(expected) do seal=R.chain(seal,line) end
                assert(s.rows==table.concat(expected,'\n'),s.rows)
                assert(s.seal==R.chain(seal,s.scope..'|'..s.at..'|9'))
                """)

    def test_raw_recovery_keeps_original_prices_and_unconfirmed_identity(self):
        run(BASE + r"""
        F.Raw.SLICE=2
        F.db.settings.rawScans=true
        addItem(40,'Ring',1,'gear')
        addItem(41,'Cloth',1,'commodity')
        addItem(42,'Shoes',1,'item')
        local a=addAuction(40,100,1)
        local b=addAuction(40,220,1)
        local c=addAuction(40,320,1)
        local d=addAuction(40,420,1)
        local e=addAuction(40,520,1)
        addAuction(42,610,4)
        items[40].cached=false
        items[42].cached=false
        local link=C_AuctionHouse.GetReplicateItemLink
        C_AuctionHouse.GetReplicateItemLink=function(i)
            if not items[40].cached then return nil end
            return link(i)
        end
        begin()
        a.buyout=110
        b.count=2
        c.item=41
        d.owner='Me'
        e.minBid=50
        items[40].cached=true
        now=now+S.RECOVER_MAX+1
        finish()
        local s=F.Raw.saved()[1]
        local lines={'40,1,100,0,0,,0,,','40,1,220,0,0,,0,,','40,1,320,0,0,,0,,',
                     '40,1,420,0,0,,0,,','40,1,520,0,0,,0,,','42,4,2440,0,0,,0,,'}
        local seal=0
        for _,line in ipairs(lines) do seal=F.Raw.chain(seal,line) end
        assert(s.rows==table.concat(lines,'\n'),s.rows)
        assert(s.seal==F.Raw.chain(seal,s.scope..'|'..s.at..'|6'))
        assert(S.last.unread[42] and S.last.unread[40])
        """)

    def test_replaced_recovery_row_cannot_change_original_item_identity(self):
        run(BASE + """
        addItem(40,'Wool',1,'commodity')
        addItem(41,'Silk',1,'commodity')
        local a=addAuction(40,20,3)
        items[40].cached=false
        begin()
        items[40].cached=true
        a.item=41
        finish()
        assert(S.last.read==0 and S.last.skipped==1 and S.last.unread[40])
        assert(not S.last.groups['c:41'] and not S.last.groups['c:40'])
        """)

    def test_a_single_large_item_may_take_longer_than_the_idle_limit(self):
        run(BASE + """
        addItem(40,'Wool',1,'commodity')
        for i=1,1600 do addAuction(40,20,3) end
        items[40].cached=false
        begin()
        items[40].cached=true
        local start=now
        for i=1,12 do
            now=now+10
            S.step()
            if S.job.state~='recovering' then break end
        end
        assert(now-start>S.RECOVER and now-start<S.RECOVER_MAX)
        finish()
        assert(S.last.skipped==0 and S.listedUnits('c:40')==4800)
        """)

    def test_scan_row_storage_is_reused_and_gear_names_stay_distinct(self):
        for raw in ('true', 'false'):
            with self.subTest(raw=raw):
                run(BASE + 'F.db.settings.rawScans=' + raw + """
                addItem(80,'Club',10,'gear')
                addItem(81,'Wool',1,'commodity')
                local a=addAuction(80,400,1,'Smith','Club of Power')
                a.minBid=2
                addAuction(80,400,1,'Smith','Club of Power')
                addAuction(81,20,5,'Trader')
                addAuction(80,300,1,'Sam','Club of Speed')
                addAuction(80,200,1,'Me','Club of Speed')
                enableTimeLeft()
                a.timeLeft=1
                local method=F.db.settings.rawScans and 'replicateRaw' or 'replicateRow'
                local original,seen,reads=A[method],nil,0
                A[method]=function(i,reuse)
                    assert(reuse and (not seen or reuse==seen))
                    seen,reads=reuse,reads+1
                    return original(i,reuse)
                end
                begin()
                assert(seen and reads==5 and #S.job.bids==1 and S.job.bids.owner[1]=='Smith')
                finish()
                local power=S.last.groups['g:80:#14323'] -- the number of every link here
                local speed=S.last.groups['g:80:club of speed']
                assert(power.units==2 and power.rows[2].owner=='Smith')
                assert(speed.units==1 and speed.rows[1].owner=='Sam')
                assert(S.last.ownUnits[speed.key]==1 and S.last.groups['c:81'].units==5)
                """)

    def test_prefetch_has_a_frame_bound_and_tolerates_a_removed_cursor(self):
        run(BASE + """
        for i=1,30 do history['g:'..i..':first']={scan={at=now-1000}} end
        replicateIgnored=true
        assert(S.start())
        S.step()
        assert(S.job.prefetched and A.queueStats().queued==0,
            'history records are not mass-prefetched while the answer is pending')
        """)

    def test_gear_from_the_last_scan_loads_before_older_vendor_items(self):
        run(BASE + """
        S.last={scope=scope,at=now-900,listed={['g:78:first']=1}}
        assert(S.start())
        S.step()
        assert(S.job.prefetched and A.queueStats().queued==1)
        """)

    def test_only_the_first_row_of_an_uncached_item_enters_the_load_queue(self):
        run(BASE + """
        addItem(40,'Wool',1,'commodity')
        for i=1,400 do addAuction(40,150,2) end
        items[40].cached=false
        local before=A.queueStats()
        begin()
        local stats=A.queueStats()
        assert(stats.enqueued==before.enqueued+1 and stats.deduplicated==before.deduplicated)
        assert(S.job.waitLeft==400)
        A.pump(GetTime())
        assert(requestedItems[#requestedItems]==40)
        now=now+5
        S.step()
        A.pump(GetTime())
        assert(A.queueStats().retried==before.retried+1)
        items[40].cached=true
        fire('ITEM_DATA_LOAD_RESULT',40,true)
        finish()
        assert(S.last.skipped==0 and S.listedUnits('c:40')==800)
        """)

    def test_item_wait_and_deal_publication_are_counted_separately(self):
        run(BASE + """
        addItem(40,'Wool',100,'commodity')
        addAuction(40,40,2)
        items[40].cached=false
        assert(S.start())
        now=now+13
        fire('REPLICATE_ITEM_LIST_UPDATE')
        now=now+3
        S.step()
        assert(S.job.state=='recovering')
        now=now+4
        items[40].cached=true
        S.step()
        assert(S.job.state=='finishing')
        local replace=F.Deals.replace
        F.Deals.replace=function(...)
            now=now+2
            return replace(...)
        end
        now=now+5
        finish()
        local t=S.last.stats.timing
        assert(t.answer==13 and t.read==3 and t.items==4 and t.evaluate==7 and t.total==27)
        assert(F.Deals.get('c:40').profit==120)
        """)

    def test_equal_lots_confirm_suspected_sales_without_matching_again(self):
        run(BASE + """
        local seq,owners={200,3,3},{111}
        local h={lots=M.packLots(seq),lotOwners=M.packOwners(owners),lotsAt=now-900,
            pending=M.packPending({150,2,222}),pendingAt=now-900}
        M.trackSales=function() error('redundant matching') end
        local sold,confirmed=S.trackLots(h,seq,now,owners,'i:40',scope)
        assert(sold==2 and confirmed[150]==2 and not h.pending)
        assert(h.sales.pairs==1 and h.sales.hours==0.25)
        sold,confirmed=S.trackLots(h,seq,now+900,owners,'i:40',scope)
        assert(sold==0 and not next(confirmed) and h.sales.pairs==2)
        """)

    def test_equal_prices_with_different_sellers_still_use_lot_matching(self):
        run(BASE + """
        local seq={200,3,3}
        local h={lots=M.packLots(seq),lotOwners=M.packOwners({111}),lotsAt=now-900}
        local calls,original=0,M.trackSales
        M.trackSales=function(...) calls=calls+1 return original(...) end
        S.trackLots(h,seq,now,{222},'i:40',scope)
        assert(calls==1 and h.lotOwners==M.packOwners({222}))
        """)

    def test_outcome_index_expires_between_evaluation_slices(self):
        run(BASE + """
        local journal=F.Engine.char().journal
        journal[1]={kind='post',key='i:30',qty=4,hours=12,at=now}
        journal[2]={kind='expired',key='i:30',qty=4,lossQty=1,at=now}
        journal[3]={kind='sell',key='i:31',qty=8,at=now}
        F.Trade.OUTCOMES_MIN=1
        local function hours(slice)
          local h,source=F.Trade.expectedHours('i:30',4,100,slice)
          assert(source=='own posts');return h
        end
        local slice={}
        local unsold=hours(slice)
        journal[4]={kind='sell',key='i:30',qty=2,at=now}
        assert(hours(slice)==unsold,'one slice reads the journal once')
        local sold=hours({})
        assert(sold<unsold and hours()==sold,'the next slice sees the sale')
        """)

    def test_purchase_totals_stay_separate_by_key_time_and_house(self):
        run(BASE + """
        local journal=F.Engine.char().journal
        journal[1]={kind='buy',key='i:30',qty=4,at=now-600,scope=scope}
        journal[2]={kind='buy',key='i:31',qty=10,at=now-200,scope=scope}
        journal[3]={kind='buy',key='i:31',qty=1,at=now-100,scope='other'}
        journal[4]={kind='buy',key='i:31',qty=7,at=now-80,scope=scope,merchant=true}
        journal[5]={kind='buy',key='i:31',qty=8,at=now+5,scope=scope}
        local slice={}
        assert(S.ownBought('i:30',now-900,now,scope,slice)==4)
        assert(S.ownBought('i:31',now-900,now,scope,slice)==10)
        assert(S.ownBought('i:31',now-100,now,scope,slice)==0)
        assert(S.ownBought('i:31',now-400,now,scope,slice)==10)
        assert(S.ownBought('i:30',now-400,now,scope,slice)==0)
        assert(S.ownBought('i:30',now-900,now,scope,slice)==4)
        assert(S.ownBought('i:31',now-900,now,'other',slice)==1)
        assert(S.ownBought('i:31',now-900,now+5,scope,slice)==18)
        """)

    def test_auction_purchases_stay_out_of_scan_and_search_demand_after_500_posts(self):
        run(BASE + """
        enableTimeLeft()
        local D,c,key,first=F.Data,F.Engine.char(),'c:10',now
        local h={}
        history[key]={}
        S.trackLots(h,{60,5,3},first,nil,key,scope)
        S.observeSearch(key,{{unit=60,qty=5,band=3}},scope,'')
        D.log(c,{at=first+30,kind='buy',key=key,qty=2,amount=120,scope=scope})
        now=first+2700
        for i=1,520 do
            D.log(c,{at=first+30+4*i,kind='post',key='c:77',qty=1,amount=500,scope=scope})
            if i==499 or i==500 then
                assert(#c.journal==500 and S.ownBought(key,first,now,scope,{})==2)
                assert((i==499 and not c.purchaseLedger) or (i==500 and c.purchaseLedger.count==1))
            end
        end
        assert(#c.journal==500 and c.journal[1].kind=='post' and c.purchaseLedger.count==1)
        assert(c.daily[math.floor((first+30)/86400)].buys==1)
        assert(S.trackLots(h,{60,3,3},now,nil,key,scope,{})==0)
        assert(M.demandAt(h,60,now).sold==0)
        assert(S.observeSearch(key,{{unit=60,qty=3,band=3}},scope,'')==0)
        assert(M.demandAt(history[key],60,now).sold==0)
        """)

    def test_legacy_overflow_and_live_buys_survive_reload_with_scope_and_time_boundaries(self):
        run(BASE + """
        local D,key=F.Data,'i:30'
        local function legacy(owner,qty)
            local c=D.char(F.db,owner)
            c.journal={{at=now-650,kind='buy',key=key,qty=qty}}
            D.log(c,{at=now-640,kind='buy',key=key,qty=100,merchant=true})
            D.log(c,{at=now-630,kind='buy',key=key,qty=4,scope='Realm-Neutral'})
            for i=1,500 do D.log(c,{at=now-600+i,kind='sell',key='i:99',qty=1}) end
            assert(c.purchaseLedger.count==2)
            D.log(c,{at=now,kind='buy',key=key,qty=3,scope=scope})
            return c
        end
        local c=legacy('Realm-Ally',2)
        legacy('Elsewhere-Ally',100)
        F.db=D.open(F.Util.copy(F.db))
        local slice={}
        assert(S.ownBought(key,now-651,now,scope,slice)==8)
        assert(S.ownBought(key,now-650,now,scope,slice)==6)
        assert(S.ownBought(key,now-651,now-1,scope)==2)
        assert(S.ownBought(key,now-651,now,'Realm-Neutral',slice)==10)
        assert(S.ownBought(key,now-651,now,'Elsewhere-Alliance')==100)
        assert(c.purchaseLedger.count==2 and #c.journal==500)
        """)

    def test_a_recounted_return_never_enters_purchase_overflow(self):
        run(BASE + """
        local D,c,key=F.Data,F.Engine.char(),'c:10'
        D.log(c,{at=now-720,kind='post',key=key,qty=10,amount=600})
        for i=1,2 do D.log(c,{at=now-710+i,kind='buy',key=key,qty=5,amount=300}) end
        assert(S.ownBought(key,now-900,now,scope)==10)
        assert(#D.markReturns(c.journal)==2)
        assert(S.ownBought(key,now-900,now,scope,{})==0)
        for i=1,500 do D.log(c,{at=now-600+i,kind='post',key='i:99',qty=1}) end
        assert(not c.purchaseLedger and S.ownBought(key,now-900,now,scope)==0)
        """)

    def test_overflow_is_bounded_and_expires_on_writes_without_mutating_replay_reads(self):
        run(BASE + """
        local D,c,key=F.Data,F.Engine.char(),'c:10'
        D.PURCHASE_MAX=3
        for i=1,5 do D.log(c,{at=now-600+i,kind='buy',key=key,qty=i}) end
        for i=1,500 do D.log(c,{at=now-500+i,kind='post',key='i:99',qty=1}) end
        local ledger=c.purchaseLedger
        local first=now-597
        assert(ledger.count==3 and D.purchaseAt(ledger,1).at==first and D.purchaseAt(ledger,3).qty==5)
        assert(S.ownBought(key,first-1,now,scope)==12)
        assert(S.ownBought(key,first-1,first+D.PURCHASE_KEEP+1,scope)==9)
        assert(c.purchaseLedger==ledger and ledger.count==3 and S.ownBought(key,first-1,now,scope)==12)
        D.log(c,{at=first+D.PURCHASE_KEEP+1,kind='sell',key='i:99',qty=1})
        assert(ledger.count==2 and D.purchaseAt(ledger,1).qty==4)
        D.log(c,{at=first+D.PURCHASE_KEEP+3,kind='sell',key='i:99',qty=1})
        assert(not c.purchaseLedger)
        """)

    def test_owner_merge_keeps_the_newest_overflow_and_orders_older_journal_evictions(self):
        run(BASE + """
        local D,key=F.Data,'c:10'
        D.PURCHASE_MAX=4
        local function busy(owner,at)
            local c=D.char(F.db,owner)
            for i=1,5 do D.log(c,{at=at+i,kind='buy',key=key,qty=i}) end
            for i=1,500 do D.log(c,{at=at+10+i,kind='post',key='i:99',qty=1}) end
            return c
        end
        local a=busy('Realm-A',now-850)
        local b=busy('Realm-B',now-800)
        a.journal[1]={at=now-839,kind='buy',key=key,scope=scope,qty=99}
        assert(D.mergeOwner(F.db,'Realm-A','Realm-B'))
        assert(S.ownBought(key,now-820,now,scope)==14)
        D.log(b,{at=now,kind='sell',key='i:99',qty=1})
        assert(#b.journal==500 and b.purchaseLedger.count==4)
        assert(S.ownBought(key,now-900,now,scope)==14 and S.ownBought(key,now-797,now,scope)==9)
        assert(D.rehome(F.db,{'Realm'},'Renamed'))
        assert(S.ownBought(key,now-900,now,'Renamed-Alliance')==14)
        assert(S.ownBought(key,now-900,now,scope)==0)
        """)

    def test_missing_browse_answer_does_not_finish_a_quick_scan(self):
        run(BASE + """
        enableBrowse()
        local quick=F.Sniper
        assert(quick.startQuick())
        quick.step()
        C_AuctionHouse.GetBrowseResults=function() error('unavailable') end
        browseAnswer()
        assert(not quick.query and quick.quick and not quick.quick.done and quick.rounds==0)
        """)

    def test_a_full_scan_waits_for_check_all_to_release_the_browse(self):
        run(BASE + """
        enableBrowse()
        addItem(40,'Wool',1,'commodity')
        addItem(41,'Silk',1,'commodity')
        assert(F.Deals.startBatch('deals:all',{'c:40','c:41'},true)==2)
        assert(F.Deals.preFlight() and not S.canStart() and not S.start())
        browseAnswer()
        F.Deals.step()
        assert(not F.Deals.preFlight() and S.canStart())
        """)

    def test_one_browse_read_supplies_the_prices_of_every_gear_version(self):
        run(BASE + """
        enableBrowse()
        addItem(40,'Ring',5000,'item')
        addItem(41,'Necklace',5000,'item')
        F.db.itemKeys={[40]={at=now,list={{l=5,s=0},{l=7,s=0}}}}
        F.Trade.checkPrice('i:40',function() end,true)
        local d=F.Deals
        assert(d.search and d.search.phase=='prices')
        d.search.asked[41]={['6:0']=true}
        local reads=0
        C_AuctionHouse.GetBrowseResults=function()
            reads=reads+1
            return {
                {itemKey={itemID=40,itemLevel=5},minPrice=800,totalQuantity=1},
                {itemKey={itemID=41,itemLevel=6},minPrice=400,totalQuantity=1},
                {itemKey={itemID=40,itemLevel=5},minPrice=700,totalQuantity=1},
            }
        end
        browseAnswer()
        assert(reads==1 and d.versionSeen[40].prices['5:0']==700)
        assert(d.versionSeen[41].prices['6:0']==400)
        assert(#d.search.keys==1 and d.search.keys[1].itemLevel==5)
        """)

    def test_bids_are_ranked_in_slices_and_published_once(self):
        run(BASE + """
        addItem(40,'Ring',50000,'item')
        enableTimeLeft()
        for i=1,5000 do
            local a=addAuction(40,0,1,'Trader')
            a.minBid,a.timeLeft=6000-i,1
        end
        local old,calls=B.candidates,0
        B.value=function() calls=calls+1 return 50000 end
        begin()
        S.step()
        S.step()
        assert(S.job and S.job.bidRank and S.job.bidRank.index>1)
        assert(B.candidates==old and not S.last)
        finish()
        assert(calls==1 and #B.candidates==F.Market.CHECKS.bidsKept and B.candidates[1].bid==1000)
        assert(F.db.bidCandidates[scope].list==B.candidates)
        """)

    def test_hiding_a_deal_during_bid_ranking_keeps_it_hidden(self):
        run(BASE + """
        addItem(40,'Ring',50000,'item')
        enableTimeLeft()
        addAuction(40,100,1,'Trader')
        for i=1,2500 do
            local a=addAuction(40,0,1,'Trader')
            a.minBid,a.timeLeft=100+i,1
        end
        begin()
        S.step()
        S.step()
        assert(S.job and S.job.bidRank and S.job.deals[1].key=='i:40')
        F.Shopping.block('i:40','Ring')
        finish()
        assert(#B.candidates==0 and not F.Deals.get('i:40'))
        """)

    def test_ranking_refreshes_when_exclusions_change(self):
        run(BASE + """
        local j={scope=scope,bids={}}
        B.value=function() return 50000 end
        for i=1,20 do
            j.bids[i]={key='i:'..i,id=i,bid=100+i,count=1,band=0,owner=i==1 and 'Smith' or 'Trader'}
        end
        local function stop() return true end
        assert(not B.rank(j,history,stop))
        assert(F.Sellers.set('Smith',true))
        assert(not B.rank(j,history,stop))
        F.Shopping.block('i:2','Ring')
        B.finish(j,history)
        assert(#B.candidates==18 and B.candidates[1].key=='i:3')
        """)

    def test_bid_columns_preserve_ties_sellers_cutoffs_and_mid_rank_revisions(self):
        run(BASE + """
        local packed,plain={scope=scope},{scope=scope,bids={}}
        local function stop() return true end
        B.value=function(k,id) return 3000+id/7,4000,'auction',100/3 end
        F.db.settings.minProfit,F.db.settings.minROI=1,0
        for i=1,300 do
            local id=40+i%5
            local row={id=id,band=math.floor(i/4)%2,count=2,minBid=100+i%7}
            if i%4==0 then row.owners={'Blocked','Other'}
            elseif i%4==1 then row.owner='Blocked'
            elseif i%4==2 then row.owner='Other'..i end
            B.consider(packed,'i:'..id,'item',row)
            B.consider(plain,'i:'..id,'item',row)
        end
        assert(not B.rank(packed,history,stop))
        assert(F.Sellers.set('Blocked',true))
        assert(not B.rank(packed,history,stop) and packed.bidRank.index==9)
        F.Shopping.block('i:42','Ring')
        assert(not B.rank(packed,history,stop) and packed.bidRank.index==9)
        F.db.settings.minProfit=5906
        assert(not B.rank(packed,history,stop) and packed.bidRank.index==9)
        assert(not B.rank(packed,history,stop) and packed.bidRank.index==17)
        local want=B.rank(plain,history)
        B.finish(packed,history)
        assert(#B.candidates==#want and #want>0 and not packed.bids and not packed.bidRank)
        local mixed,anonymous=false,false
        for i,c in ipairs(B.candidates) do
            assert(c.key~='i:42' and c.owner~='Blocked')
            mixed=mixed or c.owners~=nil
            anonymous=anonymous or not (c.owners or c.owner)
            for _,field in ipairs({'key','id','kind','bid','count','band','ends','owner','owners','value',
                                    'exit','route','unitRisk','profit'}) do
                assert(c[field]==want[i][field],i..' '..field)
            end
        end
        assert(mixed and anonymous)
        """)
