import unittest

from test_addon import QUIET_SETUP, run


BASE = QUIET_SETUP + """
local S, Data, M, U, E = F.Scan, F.Data, F.Market, F.Util, F.Engine
local scope = E.scope()
local history = Data.market(F.db,scope).history
local day = math.floor(now / 86400)
S.COMPACT_AT = 1
enableTimeLeft()
local function scan()
    assert(S.start())
    fire('REPLICATE_ITEM_LIST_UPDATE')
    for i=1,1000 do
        S.step()
        if not S.job and not S.packing() then return end
    end
    error('scan still active')
end
"""


class ScanMemoryTests(unittest.TestCase):
    def test_packed_scan_lots_match_exact_rows_with_both_kinds_of_pooled_sellers(self):
        run(BASE + """
        local names={'Second',false,'Third'}
        local lots={31/3,3,false,100000000000033,2,'Second'}
        local rows={{unit=31/3,qty=3},{unit=100000000000033,qty=2,owner='Second'}}
        assert(U.packScanLots,'the final pass should not rebuild a table per lot to write a string')
        for _,field in ipairs({'owners','priceOwners'}) do
            lots[field]=field=='owners' and names or {owners=names}
            rows[2][field]=lots[field]
            assert(U.packScanLots(lots)==U.packRows(rows))
            lots[field],rows[2][field]=nil,nil
        end
        lots[6]='bad'..string.char(1)..'name'
        assert(not U.packScanLots(lots))
        """)

    def test_scans_release_row_tables_before_deals_and_keep_every_lot_at_the_cutoff(self):
        run(BASE + """
        F.db.settings.scanRows=100
        for id=99,101 do
            addItem(id,'Cloth '..id,200,'commodity')
            for n=1,id do addAuction(id,75,1,'Seller'..n) end
        end
        addItem(102,'Bag',200,'item')
        for n=1,101 do addAuction(102,90,1,'Bag'..n) end
        addAuction(102,12,3,'Cheap').buyout=31
        assert(S.start())
        fire('REPLICATE_ITEM_LIST_UPDATE')
        while S.job and S.job.state=='reading' do S.step() end
        local group=S.job.groups['i:102']
        assert(not rawget(group,'rows') or type(group.rows[1])~='table',
               'deep stacks kept a table per lot throughout the read')
        while S.job do S.step() end
        assert(S.packing() and not rawget(group,'rows'),'the evaluated lots stay compact')
        local lots=S.unpackGroup(group).rows
        assert(#lots==100 and lots[1].owner=='Cheap' and lots[1].unit==31/3)
        assert(lots[100].qty==1 and lots[100].priceOwners)
        local prices=U.packRows(lots)
        for id=99,101 do
            local key='c:'..id
            local deal=assert(D.get(key))
            local rows=S.unpackGroup(S.last.groups[key]).rows
            assert(#rows==math.min(id,100) and rows[#rows].qty==(id==101 and 2 or 1))
            assert(deal.qty==id and deal.cost==id*75 and deal.profit==id*125)
            assert(#F.Sellers.details(deal)==id)
        end
        while S.packing() do S.step() end
        assert(prices and U.packRows(S.unpackGroup(group).rows)==prices)
        assert(U.packRows(lots)==prices,'a previously returned list changed during packing')
        """)

    def test_close_packs_held_live_and_checked_groups_in_slices_without_losing_selling(self):
        run(BASE + """
        for id=1000,1300 do
            addItem(id,'Bag '..id,200,'item')
            addAuction(id,50,1,'Seller'..id)
        end
        scan()
        local last=S.last
        D.verifyCallback('c:10',{{unit=31,qty=5,owner='Checked'}},true)
        local checked=last.checkedGroups['c:10']
        local old=checked.rows
        local live=last.groups['c:10'].rows
        local hold=Data.acquire(last.groups,'test')
        AuctionHouseFrame:Hide()
        assert(S.compactClosed,'the auction close has no packing pass')
        S.compactClosed()
        assert(S.stepDue())
        S.step()
        assert(rawget(last.groups['c:10'],'rows')==live)
        Data.release(hold,'test')
        InCombatLockdown=function() return true end
        S.step()
        InCombatLockdown=function() return false end
        local function open()
            local n=0
            for _,g in pairs(last.groups) do if rawget(g,'rows') then n=n+1 end end
            return n
        end
        local n=open()
        assert(n>=302,'close must wait through combat')
        S.step()
        assert(open()>0 and open()<n,'a close has to yield')
        AuctionHouseFrame:Show()
        n=open()
        for i=1,30 do S.step() end
        assert(open()==n,'packing continued after the house reopened')
        AuctionHouseFrame:Hide()
        S.compactClosed()
        for i=1,100 do if S.stepDue() then S.step() end end
        assert(open()==0 and checked.packedRows and not rawget(checked,'rows'))
        assert(old[1].owner=='Checked' and live[1].unit==60,'packing changed another reader')
        AuctionHouseFrame:Show()
        now=last.at+299
        assert(T.scanPrice('c:10').rows[1].unit==31 and T.scanPrice('i:1300').rows[1].unit==50)
        now=last.at+301
        assert(not T.scanPrice('i:1300'))
        """)

    def test_packed_cold_reads_are_cached_and_rollback_opens_them(self):
        run(BASE + """
        local h={shared={m=42}}
        local market={history={['c:77']=h},statsBackup={items={['c:77']={sales={pairs=99,hours=1/3},flow={pairs=77}}}}}
        Data.packHistory(h,true)
        assert(h.z and not rawget(h,'shared'))
        local decodes=0
        local old=Data.decodeField
        Data.decodeField=function(...) decodes=decodes+1; return old(...) end
        Data.reading(function()
            for i=1,1000 do assert(h.sales==nil) end
        end)
        Data.decodeField=old
        assert(decodes==1,decodes)
        assert(Data.rollbackStats(market))
        assert(h.sales and h.sales.pairs==99 and h.flow and h.flow.pairs==77)
        assert(h.shared and h.shared.m==42)
        """)

    def test_absent_items_expire_or_receive_confirmed_sales(self):
        run(BASE + """
        local keep = {scan={at=now-1200}, days={{d=day,m=100}}, shared={at=now-5000},
                      lots=M.packLots({100,3,2}), lotsAt=now-1200}
        local sold = {days={{d=day,m=100,cm=100,s=7}}, pending=M.packPending({150,2,222}), pendingAt=now-900}
        local old = {days={{d=day-16,m=80}}, shared={at=now-16*86400}}
        local shared = {days={{d=day-16,m=90}}, shared={at=now-600}}
        local ancient = {days={{d=day-13,m=100}}, scan={at=now-24*86400}}
        history['c:91'],history['c:92'],history['c:93'],history['c:94'],history['c:95']=keep,sold,old,shared,ancient
        Data.packHistories(F.db)
        local text = keep.dz
        scan()
        assert(keep.dz == text and not rawget(keep,'days') and keep.z)
        assert(history['c:92']==sold and sold.dz and not sold.pending and sold.z)
        local mine, other=Data.daySales(sold.days[1])
        assert(mine==2 and other==7 and sold.days[1].s==7)
        assert(not history['c:93'] and history['c:94']==shared and shared.z and shared.dz)
        assert(history['c:95']==ancient and ancient.dz)
        """)

    def test_history_pool_handles_trim_same_day_and_multiple_scans(self):
        run(BASE + """
        local plain={}
        for i=1,600 do
            local id=1000+i
            local key='c:'..id
            addItem(id,'Cloth '..i,0,'commodity')
            addAuction(id,200+i,12)
            local days={}
            local n=i%3==0 and 1 or i%3==1 and S.DAYS or S.DAYS+1
            for j=1,n do
                days[j]={d=day-n+j-i%2,m=i+j,min=j,n=i,cm=i+j,cmin=j,s=3}
            end
            history[key]={days=days,shared={m=i,at=now-1200}}
            Data.packHistory(history[key])
        end
        scan()
        assert(S.last.stats.items>600)
        for i=1,600 do
            local h=history['c:'..(1000+i)]
            assert(h.dz and h.z and not rawget(h,'days'))
            local days=Data.decodeDays(h.dz)
            local last=days[#days]
            assert(last.d==day and last.m==200+i and U.dayLm(last)==last.m)
            if i%2==0 then
                local n=i%3==0 and 1 or i%3==1 and S.DAYS or S.DAYS+1
                assert(U.dayCm(last)==i+n and last.s==3 and #days==n)
            else
                assert(#days==(i%3==0 and 2 or S.DAYS))
                assert(days[#days-1].d==day-1 and days[#days-1].n==i)
            end
            plain[i]=h.dz
        end
        now=now+1200
        scan()
        for i=1,600 do
            local h=history['c:'..(1000+i)]
            assert(h.dz==plain[i] and h.z and not rawget(h,'days'))
        end
        """)

    WITH_SALES = BASE + """
        for i=1,300 do
            local id=1000+i
            local key='c:'..id
            addItem(id,'Cloth '..i,0,'commodity')
            addAuction(id,200+i,12)
            history[key]={days={{d=day-1,m=i,min=i,n=i}},shared={m=i/7,at=now-1200},
                          sales={hours=i/3,pairs=2,at=now-1200,b={}}}
            Data.packHistory(history[key],true)
        end
        local function toDeals()
            assert(S.start())
            fire('REPLICATE_ITEM_LIST_UPDATE')
            for i=1,1000 do
                S.step()
                if not S.job then return end
            end
            error('scan still active')
        end
        local function open()
            local n=0
            for i=1,300 do
                local h=history['c:'..(1000+i)]
                assert(h.dz and not rawget(h,'days'),'the daily rows are packed during the scan')
                if not rawget(h,'z') then n=n+1 end
            end
            return n
        end
        """

    def test_a_scan_leaves_no_loose_tables_but_those_of_its_deals(self):
        run(self.WITH_SALES + """
        toDeals()
        local D=F.Deals
        local deal,held='c:1007','c:1009'
        D.list={{key=deal,id=1007,kind='commodity',profit=1}}
        local before={}
        for i=1,300 do
            local key='c:'..(1000+i)
            local h=history[key]
            before[key]={at=h.scan.at,market=h.scan.market,units=h.units}
            assert(rawget(h,'scan') and h.units==12)
        end
        local token=Data.acquire(history[held],'test')
        for i=1,200 do if S.packing() then S.step() end end
        assert(not S.packing())
        for i=1,300 do
            local key='c:'..(1000+i)
            local h=history[key]
            if key==deal or key==held then
                assert(rawget(h,'scan') and rawget(h,'units')==12,key)
            else
                assert(rawget(h,'sz') and rawget(h,'wz'),key)
                local slots=0
                for k in next,h do slots=slots+1 end
                assert(slots<=4,key..' keeps '..slots..' fields')
            end
            assert(h.scan.at==before[key].at and h.scan.market==before[key].market and h.units==12,key)
            assert(h.sales.hours==i/3 and h.shared.m==i/7,key)
        end
        Data.release(token,'test')
        """)

    def test_sales_tables_are_packed_after_the_deals_are_shown(self):
        run(self.WITH_SALES + """
        F.db.settings.rawScans=true
        toDeals()
        assert(S.last and S.last.stats.items>=300 and open()==300)
        assert(S.packing() and S.stepDue() and not S.busy() and not S.reading())
        assert(F.Raw.unsaved and not F.UI.common.scanWaits(),'no reload is offered before the records are packed')
        S.step()
        local left=open()
        assert(left>0 and left<300,'a slice a frame: '..left)
        for i=1,20 do if S.packing() then S.step() end end
        assert(not S.packing() and open()==0 and F.UI.common.scanWaits())
        for i=1,300 do
            local h=history['c:'..(1000+i)]
            assert(h.shared.m==i/7 and h.sales.hours==i/3)
        end
        """)

    def test_a_logout_before_the_packing_keeps_every_table(self):
        run(self.WITH_SALES + """
        toDeals()
        S.step()
        assert(open()>0)
        fire('PLAYER_LOGOUT')
        Data.openChunks(F.db)
        Data.openHistories(F.db)
        local kept=Data.market(F.db,scope).history
        for i=1,300 do
            local h=kept['c:'..(1000+i)]
            assert(math.abs(h.shared.m-i/7)<0.01 and math.abs(h.sales.hours-i/3)<0.01)
            assert(#h.days==2 and h.days[2].m==200+i)
        end
        """)

    def test_the_evaluation_gets_the_same_time_as_the_reading(self):
        run(self.WITH_SALES + """
        local asked={}
        local slice=E.workSlice
        E.workSlice=function(ms,soft)
            if S.job then asked[S.job.state]={ms,soft} end
            return slice(ms,soft)
        end
        toDeals()
        for _, state in ipairs({'reading','finishing'}) do
            assert(asked[state][1]==S.READ_MS and asked[state][2]==S.READ_SOFT_MS,state)
        end
        """)

    def test_scan_tidy_snapshot_survives_history_mutation_between_slices(self):
        run(BASE + """
        -- More than one finish slice is needed so the history can change while its keys are copied.
        for i=1,1000 do
            history['c:'..(10000+i)]={days={{d=day-1,m=1}},lots=M.packLots({1,1,1}),lotsAt=now-1200}
        end
        assert(S.start())
        fire('REPLICATE_ITEM_LIST_UPDATE')
        for i=1,1000 do
            S.step()
            if S.job and S.job.tidyBuildKey then break end
        end
        assert(S.job and S.job.tidyBuildKey,'tidy snapshot did not yield')
        local removed=S.job.tidyBuildKey
        history[removed]=nil
        history['c:99999']={days={{d=day,m=1}}}
        for i=1,1000 do
            S.step()
            if not S.job then break end
        end
        assert(not S.job,'tidy did not finish after a cursor was removed')
        assert(history['c:99999'],'a history key added during the snapshot was lost')
        """)

    def test_new_shared_records_during_tidy_do_not_skip_older_keys_after_a_rehash(self):
        run(BASE + """
        for i=1,1300 do
            history['c:'..(10000+i)]={days={{d=day-18,m=1}}}
        end
        assert(S.start())
        fire('REPLICATE_ITEM_LIST_UPDATE')
        for i=1,1000 do
            S.step()
            if S.job and S.job.tidyBuildKey then break end
        end
        assert(S.job and S.job.tidyCount>0)
        local additions={}
        for i=1,2300 do
            additions[i]={key='c:'..(20000+i),m=120,min=100,n=2}
        end
        assert(F.Share.merge({scope=scope,at=now-120,items=additions},'Other','import')==2300)
        assert(S.job.tidyCount==0 and not S.job.tidyBuildKey)
        for i=1,1000 do S.step(); if not S.job then break end end
        assert(not S.job)
        for i=1,1300 do assert(not history['c:'..(10000+i)]) end
        for i=1,2300 do assert(history['c:'..(20000+i)].shared.m==120) end
        """)

    def test_compact_search_sales_match_legacy_rows_and_keep_missing_bands(self):
        run(BASE + """
        local legacy={}
        legacy[1]={unit=10,qty=5,band=3}; legacy[2]={unit=20,qty=4,band=3}
        local compact={10,5,3,20,4,-1}
        local current={}
        current[1]={unit=10,qty=2,band=3}; current[2]={unit=20,qty=4,band=3}
        local a=M.lookSales(legacy,current,600)
        local b=M.lookSales(compact,{10,2,3,20,4,-1},600)
        assert(a[10]==3 and not a[20], 'legacy sales mismatch '..tostring(a[10])..'/'..tostring(a[20]))
        assert(b[10]==3 and not b[20], 'compact sales mismatch '..tostring(b[10])..'/'..tostring(b[20]))
        -- A missing time band remains distinct from band zero. The normal missing-band rule
        -- allows the quantity delta, while an explicit zero band is rejected as too old.
        local unknown=M.lookSales({10,5,-1},{10,2,-1},600)
        assert(unknown[10]==3)
        local expired=M.lookSales({10,5,0},{10,2,-1},600)
        assert(next(expired)==nil)
        """)

    def test_search_observations_expire_in_slices_even_when_checks_stop(self):
        run(BASE + """
        local rows={{unit=33,qty=5},{unit=22,qty=7,band=3},{unit=33,qty=4,band=2},
            {unit=22,qty=3,band=0},{unit=33,qty=6,band=3},{unit=66,qty=1}}
        for i=1,1000 do S.observeSearch('c:'..i,rows,scope,'') end
        local function count()
            local n=0
            for _ in pairs(S.looks) do n=n+1 end
            return n
        end
        local id=scope..string.char(31)..'c:999'
        assert(table.concat(S.looks[id].rows,',')=='33,15,2,22,10,0,66,1,-1')
        assert(#rows==6 and not rows[1].band and rows[1].qty==5 and rows[2].band==3)
        now=now+S.LOOK_MAX
        S.step()
        assert(count()==1000)
        now=now+1
        S.step()
        assert(count()==872)
        local key=S.pruneKey
        S.observeSearch(key:match('c:%d+$'),{{unit=10,qty=1}},scope,'')
        for i=1,10 do S.step() end
        assert(count()==1 and S.looks[key].at==now and not S.pruneKey)
        now=now+S.LOOK_MAX+1
        S.step()
        assert(not next(S.looks) and not S.pruneLooksAt)
        """)

    def test_session_precision_and_normalization_on_save(self):
        run(BASE + """
        local h = {days={{d=day,m=5/7,min=1/3}}, sales={hours=1/7,rate=4/3},flow={hours=7/9}}
        history['c:88']=h
        assert(Data.packHistory(h,true) and not rawget(h,'days'))
        Data.reading(function()
            assert(h.days[1].m==5/7 and h.sales.hours==1/7 and h.flow.hours==7/9)
        end)
        assert(h.dz and h.z and not Data.scanDayPrefix(h,day,14))
        h.sales.rate=5/8
        h.sales.hours=2/7
        assert(Data.packHistory(h,true))
        h.days[1].min=1/11
        assert(Data.packHistory(h,true))
        assert(Data.decodeTagged(h.z).sales.rate==5/8)
        assert(Data.decodeDays(h.dz)[1].min==1/11)
        Data.chunkHistories(F.db)
        Data.openChunks(F.db)
        Data.openHistories(F.db)
        local back=history['c:88']
        assert(back.days[1].m==0.7143 and back.days[1].min==0.09091)
        assert(back.sales.hours==0.2857 and back.sales.rate==5/8 and back.flow.hours==0.7778)
        local bad={days={{m=1/3},{odd=2}},sales={hours=3/7,unsupported=function() end}}
        assert(not Data.packHistory(bad,true) and bad.days[1].m==1/3 and bad.sales.hours==3/7)
        assert(Data.decodeValue(Data.encodeValue(73))==73)
        """)

    def test_live_rows_keep_precision_posting_sellers_and_five_minute_expiry(self):
        run(BASE + """
        addItem(31,'Odd price',1000,'item')
        addAuction(31,1,3,'Other').buyout=2000
        addAuction(31,900,2,'Second')
        for i=1,45 do addAuction(10,150,1,'Seller'..i) end
        scan()
        local last=S.last
        local g=last.groups['i:31']
        assert(not rawget(g,'rows') and g.packedRows and g.keptLow==2000/3 and g.keptUnits==5)
        local check=S.unpackGroup(g)
        assert(check.rows[1].unit==2000/3 and check.rows[1].owner=='Other' and g.packedRows)
        assert(T.scanPrice('i:31').rows[1].unit==2000/3 and not g.packedRows)
        assert(g.rows==g.rows and not g.keptUnits and g.rows[2].owner=='Second')
        local cloth=last.groups['c:10']
        assert(cloth.keptUnits==80 and cloth.keptLow==60 and cloth.packedRows)
        cloth.scanScratch={}
        local weak=setmetatable({cloth.scanScratch},{__mode='v'})
        local rows=S.unpackGroup(cloth).rows
        assert(#rows==40 and rows[40].owners and #rows[40].owners>1)
        D.verifyCallback('i:31',{{unit=780,qty=3,owner='Checked',auctionID=444}},true)
        assert(T.scanPrice('i:31').rows[1].unit==780)
        now=last.at+301
        while not last.packed do S.step() end
        assert(not last.groups and not T.scanPrice('i:31'))
        local profile=last.profileGroups['c:10']
        assert(profile~=cloth and profile.packedRows==cloth.packedRows and not profile.rows)
        assert(not profile.keptLow and not profile.keptUnits and not profile.scanScratch)
        assert(#S.unpackGroup(profile).rows==40)
        assert(not rawget(cloth,'rows') and cloth.keptLow==60)
        assert(#cloth.rows==40 and not cloth.packedRows and profile.packedRows)
        cloth=nil
        collectgarbage('collect')
        assert(not weak[1])
        """)

    def test_exact_profiles_outlive_scan_rows_and_replace_stale_offers_on_preset_change(self):
        run(BASE + """
        scan()
        local k,last='c:10',S.last
        local function reprice()
            S.onSettings(false,true)
            assert(S.repricing)
            while S.repricing do S.step() end
        end
        last.waitVendor[10]={last.groups[k]}
        D.verifyCallback(k,{{unit=42,qty=12,owner='Checked'}},true)
        now=last.at+301
        while not last.packed do S.step() end
        assert(last.profileGroups[k].packedRows and not last.checkedGroups)
        last.unread={[10]=true}
        D.get(k).rows={{unit=60,qty=15}}
        reprice()
        assert(D.get(k).qty==12 and D.get(k).cost==504)
        D.verifyCallback(k,{{unit=33,qty=9,owner='New'}},true)
        assert(last.profileGroups[k].packedRows and not last.profileGroups[k].rows)
        D.remove(k)
        reprice()
        assert(D.get(k).qty==9 and D.get(k).cost==297)
        S.save()
        local pool=Data.market(F.db,scope).last.pool
        assert(#pool==1 and pool[1].rows[1].unit==33)
        D.remove(k)
        S.itemLoaded(10)
        assert(D.get(k).qty==9 and D.get(k).cost==297)
        D.verifyCallback(k,{},true)
        assert(last.profileGroups[k].packedRows=='')
        reprice()
        assert(not D.get(k))
        """)

    def test_purchases_and_non_packable_exact_rows_never_revert_to_the_original_scan(self):
        run(BASE + """
        scan()
        local k,last='c:10',S.last
        last.waitVendor[10]={last.groups[k]}
        now=last.at+301
        while not last.packed do S.step() end
        D.verifyCallback(k,{{unit=33,qty=12,clientDetail={value=7}}},true)
        local profile=last.profileGroups[k]
        assert(profile.checked and not profile.packedRows and profile.rows[1].clientDetail.value==7)
        D.afterPurchase({key=k,id=10,kind='commodity',qty=2})
        assert(last.purchased[k] and D.get(k).qty==10)
        D.remove(k)
        S.onSettings(false,true)
        while S.repricing do S.step() end
        S.save()
        assert(#Data.market(F.db,scope).last.pool==0)
        S.itemLoaded(10)
        assert(not D.get(k))
        """)

    def test_deposit_queue_sleeps_outside_its_house_and_wakes_on_return(self):
        run(BASE + """
        S.rebuildChecked=true
        S.last={scope='another house',at=now,checkDeposits={[10]=true}}
        assert(not S.stepDue())
        S.last.scope=scope
        assert(S.stepDue())
        S.step()
        assert(not S.last.checkDeposits and not S.stepDue())
        """)

    def test_vendor_waiters_keep_the_same_rows_until_item_load(self):
        run(BASE + """
        local price,known=F.AH.vendorPrice,F.AH.vendorKnown
        F.AH.vendorPrice=function(id,...) if id~=10 then return price(id,...) end end
        F.AH.vendorKnown=function(id) if id==10 then return false end return known(id) end
        scan()
        local last=S.last
        assert(last.waitVendor[10][1].rows==last.groups['c:10'].rows)
        F.AH.vendorPrice,F.AH.vendorKnown=price,known
        S.itemLoaded(10)
        assert(not last.waitVendor[10] and D.get('c:10').qty==15)
        """)

    def test_expired_vendor_waiters_share_packed_profiles_until_item_load(self):
        run(BASE + """
        local price,known=F.AH.vendorPrice,F.AH.vendorKnown
        F.AH.vendorPrice=function(id,...) if id~=10 then return price(id,...) end end
        F.AH.vendorKnown=function(id) if id==10 then return false end return known(id) end
        scan()
        local last=S.last
        local weak=setmetatable({last.waitVendor[10][1].rows},{__mode='v'})
        now=last.at+301
        while not last.packed do S.step() end
        collectgarbage('collect')
        assert(not weak[1])
        assert(last.waitVendor[10][1]==last.profileGroups['c:10'] and last.waitVendor[10][1].packedRows)
        S.save()
        assert(Data.market(F.db,scope).last.pool[1].rows[1].unit==60)
        F.AH.vendorPrice,F.AH.vendorKnown=price,known
        S.itemLoaded(10)
        assert(not last.waitVendor[10] and D.get('c:10').qty==15)
        """)

    def test_every_preset_after_expiry_keeps_exact_routes_prices_and_seller_exclusions(self):
        setup = BASE + """
        F.Sellers.set('Blocked',true)
        addItem(31,'Odd price',1000,'item')
        addAuction(31,1,3,'Other').buyout=2000
        addAuction(31,400,2,'Blocked')
        addItem(32,'Extra',5000,'commodity')
        for i=1,50 do addAuction(32,100+10*i,i,'Seller'..i) end
        scan()
        D.verifyCallback('c:10',{{unit=31,qty=5,owner='Checked'},{unit=36,qty=9,owner='Blocked'}},true)
        now=S.last.at+301
        """
        prices = """
        local out={}
        local n=0
        for name,preset in pairs(Data.PRESETS) do
            n=n+1
            F.Rules.apply(F.db.settings,preset,Data.PRESET_UNITS[name])
            S.onSettings(false,true)
            while S.repricing do S.step() end
            for _,deal in ipairs(D.list) do
                for d in D.eachRoute(deal) do
                    out[#out+1]=table.concat({name,d.key,d.mode,d.qty,d.cost,d.profit},' ')
                end
            end
        end
        assert(n==6 and #out>=5)
        table.sort(out)
        return table.concat(out,'\\n')
        """
        packed = run(setup + 'while not S.last.packed do S.step() end' + prices)
        original = run(setup + 'S.last.packed=true; S.step()' + prices)
        self.assertEqual(packed, original)

    def test_version_updates_are_lazy_bounded_and_survive_logout_or_forgetting(self):
        run(BASE + """
        local db=F.db
        db.itemKeys={}
        for id=80,84 do
            db.itemKeys[id]={at=now-120,list={{l=1,s=2,n='old',e='known',mixed=true}}}
        end
        assert(Data.packItemKeys(db)==5)
        for id=80,84 do
            Data.rememberVersion(db,id,now,1,2,'fresh',3)
            Data.rememberVersion(db,id,now,1,2,nil,3)
            Data.rememberVersion(db,id,now,2,3,nil,3)
            assert(not rawget(db.itemKeys,id) and db.itemKeysZ[id])
        end
        local seen={}
        Data.eachItemKey(db,function(id,at) seen[id]=at end)
        assert(seen[80]==now and seen[84]==now)
        F.AH.forgetKeys(80)
        assert(not db.itemKeys[80] and not db.itemKeysZ[80])
        local a=db.itemKeys[81]
        assert(#a.list==2 and a.list[1].n=='fresh' and a.list[1].mixed and a.list[1].e=='known')
        assert(a.at==now and a.list[2].n==nil)
        Data.rememberVersion(db,82,now,3,4,'third',3)
        Data.rememberVersion(db,82,now,4,5,'fourth',3)
        assert(#db.itemKeys[82].list==3 and db.itemKeys[82].list[3].n=='third')
        db.itemKeys[83]={at=9,list={}}
        Data.packItemKeys(db)
        assert(db.itemKeys[83].at==9 and #db.itemKeys[83].list==0)
        assert(#db.itemKeys[84].list==2 and db.itemKeys[84].list[1].n=='fresh')
        """)

    def test_later_browse_low_preserves_the_local_and_shared_scan_prices(self):
        run(BASE + """
        scan()
        local h=history['c:10']
        assert(h.dz)
        M.learnLow(history,{id=10,minPrice=30},now,'commodity')
        local today=h.days[#h.days]
        assert(today.min==30 and U.dayLmin(today)==60)
        F.Share.mergeDay(h,day,{min=30,m=today.m,n=1},false,true)
        Data.packHistory(h,true)
        M.learnLow(history,{id=10,minPrice=20},now,'commodity')
        today=h.days[#h.days]
        assert(today.min==20 and U.dayLmin(today)==60 and U.dayField(today,'cmin')==30)
        """)

    def test_sniper_auto_duration_does_not_open_history_or_retain_old_scan(self):
        run(BASE + """
        local h={scan={at=now,market=50000},sales={hours=24,pairs=5,at=now,b={}},
                 days={{d=day,m=50000,n=10,s=3}}}
        M.bucketAdd(h.sales.b,50000,240)
        history['c:10']=h
        Data.packHistory(h,true)
        local old=setmetatable({h.scan},{__mode='v'})
        local limit=F.Sniper.threshold('c:10',10,history)
        assert(limit>100 and h.z and h.dz)
        scan()
        collectgarbage('collect')
        assert(not old[1] and h.scan.market~=50000)
        """)

    def test_browse_delta_with_no_payload_reads_only_new_rows(self):
        run(BASE + """
        local rows={{itemKey={itemID=20},minPrice=100,totalQuantity=10}}
        C_AuctionHouse.GetBrowseResults=function() return rows end
        local reads,read=0,F.AH.rememberKey
        F.AH.rememberKey=function(...) reads=reads+1 return read(...) end
        local result,whole,incomplete=F.AH.browseAnswer(true)
        assert(#result==1 and whole and not incomplete and reads==1)
        result,whole,incomplete=F.AH.browseAnswer(false)
        assert(#result==0 and not whole and not incomplete and reads==1)
        rows[2]={itemKey={itemID=30},minPrice=101,totalQuantity=11}
        result,whole,incomplete=F.AH.browseAnswer(false)
        assert(#result==1 and result[1].id==30 and not whole and not incomplete and reads==2)
        """)

    def test_event_dispatch_is_reentrant_and_preserves_nil_arguments(self):
        run(BASE + """
        local event=F.frame.scripts.OnEvent
        local weak=setmetatable({},{__mode='v'})
        local count=0
        E.handle=function(name,...)
            if name=='outer' then
                local first,_,third=...
                assert(select('#',...)==4 and first==weak[1] and third==3)
                event(F.frame,'inner',nil,'test',nil)
                event(F.frame,'failure')
                assert(select(1,...)==first and select(3,...)==3)
            elseif name=='inner' then
                assert(select('#',...)==3 and select(2,...)=='test')
                count=count+1
            else
                error('caught by event wrapper')
            end
        end
        local function send()
            local value={}
            weak[1]=value
            event(F.frame,'outer',value,nil,3,nil)
        end
        send()
        send()
        collectgarbage('collect')
        assert(not weak[1] and count==2 and #F.db.errors==1)
        """)

    def test_late_jobs_take_turns_and_the_budget_resets_after_a_frame(self):
        run(BASE + """
        local t=0
        debugprofilestop=function() return t end
        local slices, ran={}, {}
        S.rebuildChecked=false
        D.pre={quick=true}
        F.Share.later(0,function() end)
        S.step=function() slices[1]=E.workSlice(12) t=t+11 end
        D.step=function() slices[2]=E.workSlice(4) ran[#ran+1]='deals' t=t+3 end
        F.Share.stepDue=function() return true end
        F.Share.step=function() slices[3]=E.workSlice(4) ran[#ran+1]='share' end
        E.update(.02)
        -- A quarter of 20 ms. The scan used it up, so the other jobs wait for the next frame.
        assert(slices[1]==5 and #ran==0 and E.workSlice(4)==4)
        local before=0
        for i=1,12 do
            E.update(.02)
            assert(#ran-before<=1, 'one late job a frame')
            before=#ran
        end
        assert(#ran>=6, tostring(#ran))
        for i=2,#ran do assert(ran[i]~=ran[i-1], 'and they take turns') end
        assert(slices[2]==1 and slices[3]==1)
        E.input()
        E.update(.02)
        assert(slices[1]==2 and E.workSlice(4)==2)
        assert(#ran>before, 'a click keeps the jobs moving')
    """)

    def test_reading_a_scan_at_the_auction_house_gets_a_larger_share(self):
        run(BASE + """
        local t, slice=0
        debugprofilestop=function() return t end
        S.step=function() slice=E.workSlice(12) end
        S.job={state='waiting'}
        for i=1,20 do E.update(1/50) end
        assert(slice==5, 'waiting for the server reads nothing')
        S.job={state='reading'}
        E.update(1/50)
        assert(slice==12, tostring(slice))
        F.AH.isOpen=function() return false end
        E.update(1/50)
        assert(slice==5, 'finished in the world: play comes first')
        """)

    def test_duplicate_events_do_not_invalidate_prices_or_block_selected_trades(self):
        run(BASE + """
        scan()
        UI.show('deals:all')
        UI.selected=nil
        E.dirty=false
        local version=E.version
        F.db.settings.learnBrowsing=false
        for i=1,10 do
            fire('REPLICATE_ITEM_LIST_UPDATE')
            fire('AUCTION_HOUSE_THROTTLED_SYSTEM_READY')
            fire('ITEM_SEARCH_RESULTS_ADDED',{itemID=20})
            fire('COMMODITY_SEARCH_RESULTS_UPDATED',10)
        end
        assert(not E.dirty and E.version==version)
        UI.selected='c:10'
        fire('AUCTION_HOUSE_THROTTLED_SYSTEM_READY')
        assert(E.dirty and E.version==version)
        """)


if __name__ == '__main__':
    unittest.main()
