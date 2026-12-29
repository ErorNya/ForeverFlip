import unittest

from test_addon import SETUP, run, runtime
from test_classic_ui import classic


QUICK = """
local F=ForeverFlip
local D, S, A=F.Deals, F.Sniper, F.AH
enableBrowse(6)
F.db.settings.autoVerify=false
"""


class QuickPagingTests(unittest.TestCase):
    def test_cumulative_prices_preserve_large_and_fractional_values(self):
        run(QUICK + """
        S.query={kind='browse'}
        A.browseFull=function() return false end
        local function update(price,qty,own)
            S.backlog={}
            S.onResults(true,{{id=10,minPrice=price,qty=qty,containsOwnerItem=own}},true)
            return #S.backlog
        end
        assert(update(2^33-1,2^19-1,true)==1)
        assert(update(2^33-1,2^19-1,true)==0)
        assert(update(2^33-1,2^19-1,false)==1)
        assert(update(2^33,1)==1 and update(2^33,1)==0)
        assert(update(2^33-1,2^19+1)==1,'oversized quantity must not spill into price')
        assert(update(10.5,1)==1 and update(10.5,1)==0)
        assert(update(10.5,2)==1 and update(10.25,2)==1)
        """)

    def test_reordered_gear_versions_keep_their_own_price_quantity_and_owner(self):
        run(QUICK + """
        addItem(80,'Club',100,'gear')
        local function row(suffix,price,qty,own)
            return {itemKey={itemID=80,itemLevel=12,itemSuffix=suffix},
                minPrice=price,totalQuantity=qty,containsOwnerItem=own}
        end
        assert(S.startQuick())
        S.step()
        C_AuctionHouse.HasFullBrowseResults=function() return false end
        local function update(rows)
            browseShown=rows
            fire('AUCTION_HOUSE_BROWSE_RESULTS_UPDATED')
        end
        update({row(1,100,1),row(2,200,1)})
        S.readBacklog()
        update({row(2,200,1),row(1,100,1)})
        assert(#S.backlog==0)
        update({row(3,100,1),row(1,100,1),row(2,200,1)})
        assert(#S.backlog==1 and S.backlog[1].itemKey.itemSuffix==3)
        S.readBacklog()
        update({row(3,100,1),row(1,100,2),row(2,200,1,true)})
        assert(#S.backlog==3 and S.backlog[1].itemKey.itemSuffix==3 and S.backlog[2].qty==2 and S.backlog[3].containsOwnerItem)
        """)

    def test_updated_can_insert_before_an_unprocessed_page_and_reprice_a_read_row(self):
        run(QUICK + """
        enableBrowse(2)
        for id=1,3 do
            addItem(id,'Cloth '..id,100,'commodity')
            addAuction(id,200+id,1)
        end
        S.PER_FRAME=1
        assert(S.startQuick())
        S.step()
        browseAnswer()
        S.step()
        assert(S.items==1 and S.low(1) and not S.low(2))
        local function row(id,price)
            return {itemKey={itemID=id},minPrice=price,totalQuantity=1}
        end
        browseShown={row(3,10),row(1,20),row(2,202)}
        fire('AUCTION_HOUSE_BROWSE_RESULTS_UPDATED')
        while #S.backlog>0 do S.step() end
        assert(S.items==4,'originals, one new row and one changed price')
        assert(S.low(3).price==10 and S.low(1).price==20 and S.low(2).price==202)
        assert(S.judged['c:1'] and S.judged['c:3'] and #S.candidates==2)
        """)

    def test_updated_replacement_preserves_new_cheaper_row(self):
        run(QUICK + """
        enableBrowse(2)
        for id=700,702 do
            addItem(id,'Cloth '..id,100,'commodity')
            addAuction(id,200+id,1)
        end
        assert(S.startQuick())
        S.step()
        browseAnswer()
        S.step()
        assert(S.query)
        -- The client can replace the prefix while a browse round is still open. The new
        -- row must be read, while unchanged rows are not copied again.
        browseShown={
            {itemKey={itemID=702},minPrice=55,totalQuantity=1},
            {itemKey={itemID=700},minPrice=900,totalQuantity=1},
            {itemKey={itemID=701},minPrice=901,totalQuantity=1},
        }
        fire('AUCTION_HOUSE_BROWSE_RESULTS_UPDATED')
        while #S.backlog>0 do S.step() end
        assert(S.low(702).price==55,'replacement item was lost')
        assert(S.low(700).price==900 and S.low(701).price==901)
        assert(S.items==3,'replacement copied an unchanged prefix: '..tostring(S.items))
        """)

    def test_replacement_drops_unread_and_delayed_rows_before_the_next_frame(self):
        run(QUICK + """
        enableBrowse(5)
        for id=1,6 do
            addItem(id,'Cloth '..id,100,'commodity')
            addAuction(id,20+id,1)
        end
        S.PER_FRAME=1
        items[1].cached=false
        assert(S.startQuick())
        S.step()
        browseAnswer()
        S.readBacklog()
        assert(S.quick.pending[1] and S.backlogAt==2)
        items[1].cached=true
        fire('ITEM_KEY_ITEM_INFO_RECEIVED',1)
        assert(S.backlog[#S.backlog].retry)
        browseShown={browseShown[3],browseShown[5],{itemKey={itemID=2},minPrice=222,totalQuantity=1}}
        fire('AUCTION_HOUSE_BROWSE_RESULTS_UPDATED')
        fire('ITEM_DATA_LOAD_RESULT',1,true)
        assert(not S.quick.pending[1] and #S.backlog==3)
        while #S.backlog>0 do S.readBacklog() end
        assert(not S.low(1) and not S.low(4) and S.low(2).price==222)
        assert(not D.get('c:1') and not D.get('c:2') and not D.get('c:4'))
        assert(S.low(3).price==23 and S.low(5).price==25 and #S.candidates==2)
        """)

    def test_mass_replacement_rescans_the_deal_list_once_and_keeps_exact_checks(self):
        run(QUICK + """
        S.query={kind='browse'}
        A.browseFull=function() return false end
        local rows={}
        for id=1,500 do
            local key='c:'..id
            rows[id]={id=id,minPrice=5,qty=1}
            D.list[id]={key=key,id=id,quick=true,verified=id%10==0 and now or nil}
            S.judged[key]={price=5,at=now}
        end
        S.onResults(true,rows,true)
        local passes, iterate=0,ipairs
        function ipairs(t)
            if t==D.list then passes=passes+1 end
            return iterate(t)
        end
        S.onResults(true,{},true)
        assert(passes==1 and #D.list==50 and not next(S.judged) and #S.backlog==0)
        for i,d in iterate(D.list) do assert(d.id==10*i and d.verified==now) end
        """)

    def test_updated_replacement_removes_missing_rows(self):
        run(QUICK + """
        enableBrowse(2)
        for id=1,3 do
            addItem(id,'Cloth '..id,100,'commodity')
            addAuction(id,20+id,1)
        end
        assert(S.startQuick())
        S.step()
        browseAnswer()
        S.step()
        assert(S.query)
        assert(S.low(2) and F.Deals.get('c:2'))
        -- An UPDATED event replaces the loaded list and removes the second item.
        browseShown={{itemKey={itemID=1},minPrice=21,totalQuantity=1}}
        fire('AUCTION_HOUSE_BROWSE_RESULTS_UPDATED')
        while #S.backlog>0 do S.step() end
        assert(S.low(2)==nil,'removed browse row kept its low price')
        assert(not F.Deals.get('c:2'),'removed browse row kept its quick deal')
        """)

    def test_updated_can_shrink_or_reorder_a_list_without_rejudging_unchanged_rows(self):
        run(QUICK + """
        enableBrowse(2)
        for id=1,4 do
            addItem(id,'Cloth '..id,100,'commodity')
            addAuction(id,200+id,1)
        end
        assert(S.startQuick())
        S.step()
        browseAnswer()
        S.step()
        browseShown={browseShown[2],browseShown[1]}
        fire('AUCTION_HOUSE_BROWSE_RESULTS_UPDATED')
        assert(#S.backlog==0)
        browseShown={{itemKey={itemID=4},minPrice=50,totalQuantity=1}}
        fire('AUCTION_HOUSE_BROWSE_RESULTS_UPDATED')
        S.step()
        assert(S.items==3 and S.judged['c:4'])
        """)

    def test_partial_round_still_gives_sniper_candidates_time_to_run(self):
        run(SETUP + QUICK + """
        F.db.settings.sniper=true
        S.roundAt=GetTime()-S.BETWEEN-1
        addItem(40,'Wool',100,'commodity')
        addAuction(40,5,1)
        S.step()
        local get=C_AuctionHouse.GetBrowseResults
        C_AuctionHouse.GetBrowseResults=function()
            return {get()[1],{itemKey={itemID=41}}}
        end
        browseAnswer()
        S.step()
        assert(S.rounds==0 and #S.candidates==1)
        assert(S.next()=='c:40')
        """)

    def test_unreadable_pages_keep_valid_prices_without_claiming_full_coverage(self):
        run(QUICK + """
        enableBrowse(1)
        for id=1,2 do
            addItem(id,'Cloth '..id,100,'commodity')
            addAuction(id,200,1)
        end
        assert(S.startQuick())
        S.step()
        local get=C_AuctionHouse.GetBrowseResults
        C_AuctionHouse.GetBrowseResults=function() return {{itemKey={itemID=1}}} end
        browseAnswer()
        C_AuctionHouse.GetBrowseResults=get
        S.step()
        browseAnswer()
        S.step()
        assert(not S.quick and S.rounds==0 and F.Engine.message=='quick_partial')
        assert(S.lastQuick.items==1 and S.low(2).price==200)
        """)

    def test_only_one_page_can_arrive_ahead_of_local_processing(self):
        run(QUICK + """
        for id=1,18 do
            addItem(id,'Cloth '..id,100,'commodity')
            addAuction(id,200,1)
        end
        S.PER_FRAME=2
        assert(S.startQuick())
        S.step()
        browseAnswer()
        S.step()
        assert(S.items==2 and browsePendingNow() and S.inFlight())
        browseAnswer()
        S.step()
        assert(S.items==4 and not browsePendingNow())
        S.step()
        assert(S.items==6 and browsePendingNow())
        browseAnswer()
        assert(S.quick and S.quick.done)
        for i=1,6 do S.step() end
        assert(not S.quick and S.lastQuick.items==18 and S.rounds==1)
        for id=1,18 do assert(S.low(id).price==200) end
        """)

    def test_paused_or_throttled_pages_wait_even_with_work_buffered(self):
        run(QUICK + """
        for id=1,12 do
            addItem(id,'Cloth '..id,100,'commodity')
            addAuction(id,200,1)
        end
        S.PER_FRAME=1
        assert(S.startQuick())
        S.step()
        browseAnswer()
        local holding=D.holding
        D.holding=function() return true end
        S.step()
        assert(not browsePendingNow())
        D.holding=holding
        throttleReady=false
        S.step()
        assert(not browsePendingNow())
        throttleReady=true
        S.step()
        assert(browsePendingNow() and S.items==3)
        """)

    def test_active_sniper_leaves_the_round_to_quick_scan(self):
        run(SETUP + QUICK + """
        enableBrowse(1)
        F.db.settings.sniper=true
        S.candidates={{key='c:10',score=1}}
        assert(S.startQuick())
        S.step()
        assert(browsePendingNow())
        local pages=0
        while not S.quick.done do
            assert(browsePendingNow() and not D.search)
            browseAnswer()
            pages=pages+1
            run(0.1)
            assert(pages<20)
        end
        run(0.5)
        assert(D.search and D.search.source=='sniper')
        """)

    def test_rejected_next_page_frees_the_queue(self):
        run(SETUP + QUICK + """
        enableBrowse(1)
        assert(S.startQuick())
        S.step()
        browseAnswer()
        A.browseMore=function() error('client rejected request') end
        S.step()
        assert(not S.inFlight() and S.quick and S.nextRound>GetTime())
        """)

    def test_another_browse_cannot_complete_a_partial_round(self):
        run(SETUP + QUICK + """
        enableBrowse(1)
        enableHooks()
        A.browseHooked=false
        A.hookBrowse()
        assert(S.startQuick())
        S.step()
        browseAnswer()
        assert(S.query.more)
        C_AuctionHouse.SendBrowseQuery({searchString='Linen'})
        browseAnswer()
        assert(not S.query and S.quick and not S.quick.done)
        assert(S.rounds==0 and not lastCall('RequestMoreBrowseResults'))
        """)

    def test_stopped_scan_does_not_mark_pending_candidates_as_checked(self):
        run(SETUP + QUICK + """
        assert(S.startQuick())
        S.read({{id=10,minPrice=5,qty=1}})
        S.backlog={{id=10,minPrice=3,qty=1}}
        assert(#S.candidates==1 and S.stopQuick())
        S.step()
        assert(S.low(10).price==5 and #S.candidates==0)
        assert(S.startQuick())
        S.read({{id=10,minPrice=5,qty=1}})
        assert(#S.candidates==1)
        """)

    def test_no_query_spends_no_throttle_allowance(self):
        run(QUICK + """
        F.db.settings.sniper=true
        S.nextRound=GetTime()+30
        throttleReady=false
        local forced=A.forced or 0
        for i=1,140 do
            now=now+0.05
            A.ready(true)
            S.step()
        end
        assert(not S.query and (A.forced or 0)==forced)
        """)


class QuickJudgementTests(unittest.TestCase):
    def test_both_item_ready_events_resume_quick_scan_in_classic_and_modern(self):
        for layout in (classic, runtime):
            for event in ('ITEM_KEY_ITEM_INFO_RECEIVED', 'ITEM_DATA_LOAD_RESULT'):
                with self.subTest(layout=layout.__name__, event=event):
                    lua = layout()
                    if layout is runtime:
                        lua.execute(SETUP)
                    lua.globals().readyEvent = event
                    lua.execute(QUICK + """
                    items[10].cached=false
                    assert(S.startQuick())
                    S.step()
                    browseAnswer()
                    S.step()
                    assert(S.quick and S.low(10).price==60 and not S.judged['c:10'])
                    items[10].cached=true
                    fire(readyEvent,10,true)
                    assert(#S.backlog==1)
                    S.step()
                    assert(S.judged['c:10'] and S.items==3)
                    """)

    def test_late_item_key_is_judged_once_in_a_frame_after_the_last_page(self):
        run(QUICK + """
        addItem(10,'Linen Cloth',100,'commodity')
        addAuction(10,60,5)
        items[10].cached=false
        local learned=0
        F.Market.learnLow=function() learned=learned+1 end
        assert(S.startQuick())
        S.step()
        browseAnswer()
        S.step()
        assert(S.quick and S.quick.done and S.items==1 and #S.candidates==0)
        assert(S.low(10).price==60 and learned==0)
        local recorded=S.low(10).at
        fire('ITEM_DATA_LOAD_RESULT',10,true)
        S.step()
        assert(S.quick and #S.candidates==0)
        now=now+1
        items[10].cached=true
        fire('ITEM_KEY_ITEM_INFO_RECEIVED',10)
        fire('ITEM_DATA_LOAD_RESULT',10,true)
        assert(#S.backlog==1 and learned==0,'events must only queue work')
        S.step()
        assert(S.items==1 and S.low(10).at==recorded and learned==1)
        assert(S.judged['c:10'] and #S.candidates==1)
        run(0.5)
        assert(D.search and D.search.key=='c:10')
        answer()
        run(0.5)
        assert(not S.quick and S.lastQuick.items==1 and F.Engine.message=='quick_done')
        """)

    def test_missing_item_key_does_not_block_known_rows_or_hold_a_scan_forever(self):
        run(QUICK + """
        for id=1,2 do
            addItem(id,'Cloth '..id,100,'commodity')
            addAuction(id,200+id,1)
        end
        items[1].cached=false
        assert(S.startQuick())
        S.step()
        browseAnswer()
        S.step()
        assert(S.quick and S.low(2).price==202)
        now=now+S.KIND_WAIT+0.1
        S.step()
        assert(not S.quick and S.lastQuick.items==2 and F.Engine.message=='quick_partial')
        items[1].cached=true
        fire('ITEM_KEY_ITEM_INFO_RECEIVED',1)
        assert(#S.backlog==0)
        """)

    def test_retries_obey_frame_budget_and_never_replace_a_newer_price(self):
        run(QUICK + """
        for id=1,3 do
            addItem(id,'Cloth '..id,100,'commodity')
            items[id].cached=false
        end
        assert(S.startQuick())
        S.read({{id=1,minPrice=30,qty=5},{id=2,minPrice=50,qty=10},{id=3,minPrice=40,qty=4}})
        S.PER_FRAME=1
        for id=1,3 do
            items[id].cached=true
            fire('ITEM_KEY_ITEM_INFO_RECEIVED',id)
        end
        S.read({{id=3,minPrice=200,qty=20}})
        S.readBacklog()
        assert(#S.candidates==1 and S.judged['c:1'])
        S.readBacklog()
        S.readBacklog()
        assert(S.items==4 and #S.candidates==2 and not S.judged['c:3'])
        assert(S.low(3).price==200 and S.low(3).qty==20)
        """)

    def test_uncached_gear_retries_each_version_without_losing_the_cheapest_lot(self):
        run(QUICK + """
        addItem(80,'Club',100,'gear')
        items[80].cached=false
        local history=F.Data.market(F.db,F.Engine.scope()).history
        history['g:80:club']={}
        assert(S.startQuick())
        S.read({
            {id=80,itemKey={itemLevel=12,itemSuffix=1},minPrice=5,qty=1},
            {id=80,itemKey={itemLevel=12,itemSuffix=2},minPrice=500,qty=1},
        })
        assert(S.items==2 and #S.candidates==0)
        items[80].cached=true
        fire('ITEM_KEY_ITEM_INFO_RECEIVED',80)
        fire('ITEM_DATA_LOAD_RESULT',80,true)
        assert(#S.backlog==2,'one retry per version')
        S.readBacklog()
        assert(S.items==2 and #S.candidates==1 and S.judged['g:80:club'].price==5)
        """)

    def test_stopping_the_scan_discards_queued_and_unresolved_metadata(self):
        run(QUICK + """
        addItem(10,'Linen Cloth',100,'commodity')
        addAuction(10,60,5)
        items[10].cached=false
        assert(S.startQuick())
        S.step()
        browseAnswer()
        S.step()
        items[10].cached=true
        fire('ITEM_KEY_ITEM_INFO_RECEIVED',10)
        assert(#S.backlog==1 and S.stopQuick())
        fire('ITEM_DATA_LOAD_RESULT',10,true)
        S.step()
        assert(#S.backlog==0 and #S.candidates==0 and S.items==1)
        """)

    def test_backlog_reuses_item_kind_across_time_slices(self):
        run(SETUP + QUICK + """
        local old, calls, judge = A.kindOf, 0, S.judge
        A.kindOf = function(id) calls=calls+1; return old(id) end
        S.judge = function() end
        S.backlog, S.backlogAt = {}, 1
        for i=1,20 do S.backlog[i]={id=10,minPrice=5,qty=1} end
        local saved, ticks = debugprofilestop, 0
        debugprofilestop = function() ticks=ticks+1; return ticks end
        for i=1,30 do S.step() end
        debugprofilestop = saved
        S.judge = judge
        A.kindOf = old
        assert(calls==1, 'repeated rows asked for kind '..calls..' times')
        """)

    def test_equal_prices_at_two_houses_are_judged_independently(self):
        run(SETUP + QUICK + """
        S.read({{id=10,minPrice=5,qty=1}})
        assert(S.next()=='c:10')
        F.Engine.house='Neutral'
        S.read({{id=10,minPrice=5,qty=2}})
        assert(S.next()=='c:10' and S.low(10).qty==2)
        """)

    def test_a_large_gear_history_is_indexed_across_frames_before_judging(self):
        run(QUICK + """
        addItem(80,'Club',100,'gear')
        local history=F.Data.market(F.db,F.Engine.scope()).history
        for id=1,2000 do history['g:'..id..':item '..id]={} end
        history[false]={}
        history['g:80:club']={}
        history['g:80:'..string.char(208,162)]={}
        S.backlog={{id=80,minPrice=3,qty=1}}
        local ms=0
        debugprofilestop=function() ms=ms+1 return ms end
        S.step()
        assert(S.items==0 and S.backlogAt==1 and not S.judged['g:80:club'])
        for i=1,10 do S.step() end
        assert(S.items==1 and #S.candidates==2 and #S.gearFor(80)==2)
        assert(S.judged['g:80:club'])
        """)

    def test_promoted_candidate_is_reordered_and_survives_eviction(self):
        run(QUICK + """
        S.threshold=function() return 1000 end
        for id=1,200 do
            assert(S.judge('c:'..id,id,500+id,{}))
        end
        assert(S.judge('c:200',200,10,{}))
        assert(S.judge('c:201',201,100,{}))
        assert(#S.candidates==200 and S.next()=='c:200')
        assert(S.next()=='c:201' and S.next()=='c:1')
        S.putBack('c:201')
        assert(S.next()=='c:201')
        assert(S.judge('c:201',201,1,{}))
        assert(S.next()=='c:201' and S.next()=='c:2')
        """)

    def test_one_vendor_lookup_per_item_with_all_endings_evaluated(self):
        run(QUICK + """
        addItem(80,'Club',100,'gear')
        local history=F.Data.market(F.db,F.Engine.scope()).history
        for i=1,10 do history['g:80:club '..i]={} end
        local calls=0
        A.vendorPrice=function() calls=calls+1 return 100 end
        S.read({{id=80,minPrice=5,qty=1}})
        assert(calls==1 and #S.candidates==10 and S.found==1)
        S.read({{id=80,minPrice=5,qty=1}})
        assert(calls==1 and #S.candidates==10 and S.found==1)
        S.read({{id=80,minPrice=1,qty=1}})
        assert(calls==2 and #S.candidates==10 and S.found==2)
        """)

    def test_shopping_ending_does_not_change_the_history_index(self):
        run(QUICK + """
        addItem(80,'Club',1,'gear')
        local history=F.Data.market(F.db,F.Engine.scope()).history
        history['g:80:club of strength']={}
        local wanted='g:80:club of speed'
        F.Shopping.add(wanted,10000,1,'Club')
        S.read({{id=80,minPrice=9000,qty=1}})
        assert(#S.candidates==1 and S.next()==wanted)
        assert(#S.gearFor(80)==1 and S.gearFor(80)[1]=='g:80:club of strength')
        F.Shopping.remove(wanted)
        S.read({{id=80,minPrice=8000,qty=1}})
        assert(#S.candidates==0)
        """)

    def test_an_ending_named_later_joins_the_index_without_reading_the_house_again(self):
        run(QUICK + """
        local U=F.Util
        F.db.gearEndings={}
        U.endingsChanged()
        local history=F.Data.market(F.db,F.Engine.scope()).history
        history['g:80:club of strength']={}
        history['g:80:#77']={}
        history['g:81:#78']={}
        assert(#S.gearFor(80)==1 and S.gearFor(81)==nil)
        local walks, walk = 0, pairs
        pairs=function(t) if t==history then walks=walks+1 end return walk(t) end
        U.learnEnding(80,77,'Club of the Boar')
        assert(#S.gearFor(80)==2 and S.gearFor(81)==nil)
        U.learnEnding(81,78,'Axe of the Boar')
        assert(#S.gearFor(81)==1 and S.gearFor(81)[1]=='g:81:#78' and #S.gearFor(80)==2)
        assert(walks<=1, 'read '..walks..' times')
        """)

    def test_item_ready_ignores_a_row_from_an_older_quick_scan_generation(self):
        run(QUICK + """
        S.backlog, S.backlogAt = {}, 1
        S.quick = { generation = 9, pending = { [10] = {
            old = { id = 10, retry = 'old', generation = 8 },
            current = { id = 10, retry = 'current', generation = 9 },
        } } }
        S.itemReady(10, true)
        assert(#S.backlog == 1 and S.backlog[1].retry == 'current', 'stale item callback was queued')
        """)


if __name__ == '__main__':
    unittest.main()
