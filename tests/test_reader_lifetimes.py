"""Readers release records even when a reply arrives after its page closed."""

import unittest

from test_addon import SETUP, run, runtime
from test_analytics_model import BASE as REBUILD
from test_classic_ui import classic
from test_first_scan_leads import COLD
from test_window import HOUSE


BASE = SETUP + """
local F=ForeverFlip
local Data, S, E, AH, T=F.Data, F.Scan, F.Engine, F.AH, F.Trade
"""


class ReaderLifetimeTests(unittest.TestCase):
    def test_post_prediction_uses_listing_time_for_the_whole_stack(self):
        run(BASE + """
        putBag(0,1,10,5)
        local at
        F.Deals.saleChanceAt=function(key,price,when,qty,queue,hours)
            assert(qty==5 and hours==24)
            assert(key=='c:10' and price==120)
            at=when
            return .625
        end
        assert(T.post(AH.bagItems()[1],5,120,3))
        assert(at==now and T.lastPost.at==at and T.lastPost.saleChance==.625)
        T.onAuctionCreated(99)
        local journal=E.char().journal
        local e=journal[#journal]
        assert(e.kind=='post' and e.saleHours==24 and e.saleChance==.625 and e.qty==5 and e.amount==600)
        """)

    def test_a_post_keeps_the_site_figures_its_page_showed(self):
        run(BASE + """
        putBag(0,1,10,5)
        F.Deals.saleChanceAt=function() end
        F.Deals.siteChance=function(key,price,qty) return qty==1 and .8 or .1 end
        F.Deals.rateOf=function() return { known=true, perDay=12.345, siteAt=now } end
        assert(T.post(AH.bagItems()[1],5,120,3))
        T.onAuctionCreated(99)
        local journal=E.char().journal
        local e=journal[#journal]
        assert(e.kind=='post' and e.qty==5 and e.saleHours==24 and e.saleChance==.1 and e.perDay==12.35, tostring(e.saleChance)..' '..tostring(e.perDay))
        """)

    def test_queued_arguments_and_callbacks_do_not_survive_an_error(self):
        run(BASE + """
        local weak=setmetatable({}, {__mode='v'})
        local function fail()
            local payload={}
            weak[1]=payload
            E.listen('interrupt',function(row)
                E.emit('inner',row,nil,row)
                error('cancel')
            end)
            weak[2]=E.listeners.interrupt[1]
            E.emit('interrupt',payload)
            E.listeners.interrupt=nil
        end
        fail()
        collectgarbage('collect')
        assert(not weak[1] and not weak[2])
        local count=0
        E.listen('inner',function(...) count=count+select('#',...) end)
        E.emit('inner',nil,'ok',nil)
        assert(count==3)
        """)

    def test_listener_expiry_failure_and_house_close_free_records(self):
        run(BASE + """
        local count, h, later = 0, {}, {}
        local function callback(id) count=count+1; return false end
        local first=AH.onItemInfo(10,callback,1,nil,h)
        assert(first==AH.onItemInfo(10,callback,3,nil,h) and Data.held(h))
        assert(AH.queueStats().listenerDuplicates==1)
        now=now+2; AH.pump(GetTime())
        assert(Data.held(h))
        fire('ITEM_DATA_LOAD_RESULT',10,true)
        assert(count==1 and not Data.held(h))
        AH.onItemInfo(20,callback,1,nil,h)
        now=now+2; AH.pump(GetTime())
        assert(not Data.held(h))
        AH.onItemInfo(10,function() error('bad listener') end,1,nil,h)
        AH.onItemInfo(10,callback,1,nil,later)
        fire('ITEM_DATA_LOAD_RESULT',10,false)
        assert(count==2 and not Data.held(h) and not Data.held(later))
        AH.onItemInfo(20,callback,1,nil,h)
        fire('AUCTION_HOUSE_CLOSED')
        assert(not Data.held(h) and AH.itemInfoListenerCount()==2)
        """)

    def test_item_services_survive_reopen_and_a_failing_consumer(self):
        run(BASE + """
        local ok,failed,ready=0,0,0
        S.itemLoaded=function(id) ok=ok+1; assert(id==10); error('reader') end
        S.itemFailed=function(id) failed=failed+1; assert(id==10) end
        F.Sniper.itemReady=function(id,success)
            ready=ready+1
            assert(id==10 and success==(ready==1))
        end
        fire('ITEM_DATA_LOAD_RESULT',10,true)
        fire('AUCTION_HOUSE_CLOSED'); now=now+301; fire('AUCTION_HOUSE_SHOW')
        fire('ITEM_DATA_LOAD_RESULT',10,false)
        assert(ok==1 and failed==1 and ready==2 and AH.itemInfoListenerCount()==2)
        """)

    def test_tooltip_reader_releases_on_error_in_both_layouts(self):
        for ui in (runtime, classic):
            with self.subTest(layout=ui.__name__):
                client = ui()
                client.execute((SETUP if ui is runtime else "") + """
                local F=ForeverFlip
                fullScan()
                local h=F.Data.market(F.db,F.Engine.scope()).history['c:10']
                local quote,held=F.Trade.quote,false
                F.Trade.quote=function()
                    held=F.Data.held(h)
                    F.Data.reading(function() F.Data.holdRead(h) end)
                    assert(F.Data.held(h))
                    error('tooltip interrupted')
                end
                F.UI.tipCache=nil; GameTooltip.itemLink=link(10)
                tooltipCalls[1](GameTooltip)
                assert(held and not F.Data.held(h))
                F.Trade.quote=quote
                tooltipCalls[1](GameTooltip)
                assert(not F.Data.held(h))
                """)

    def test_pending_and_approved_review_follow_the_selection(self):
        run(COLD + """
        UI.show('deals:vendor'); UI.selectDeal(k,true); answer(); UI.refresh()
        local lead=assert(D.review(k,'vendor'))
        local history=assert(F.Data.market(F.db,F.Engine.scope()).history[k])
        assert(D.approveReview(k,'vendor') and F.Data.held(lead))
        assert(F.Data.held(history) and not F.Data.packWarm(history))
        UI.selectDeal(nil)
        assert(not F.Data.held(lead))
        assert(F.Data.held(history)==(D.search~=nil))
        UI.selectDeal(k,false); now=now+1; D.step(); answer(); UI.refresh()
        assert(not D.reviewApproval and not T.op and not F.Data.held(history))
        local nextLead=assert(D.review(k,'vendor'))
        assert(D.approveReview(k,'vendor') and F.Data.held(nextLead))
        now=now+1; D.step(); answer(); UI.refresh()
        local checked=assert(D.reviewApproval).approvedLead
        assert(F.Data.held(checked) and not F.Data.held(nextLead))
        fire('AUCTION_HOUSE_CLOSED')
        assert(not D.reviewApproval and not F.Data.held(checked) and not F.Data.held(history) and not T.op)
        """)

    def test_post_releases_on_completion_timeout_rejection_and_late_success(self):
        for action in ("T.onAuctionCreated(77)", "now=now+11; T.step()", "T.onPostError()",
                       "T.onPostWarning()", "T.onDropped()", "fire('AUCTION_HOUSE_CLOSED')"):
            with self.subTest(action=action):
                run(BASE + """
                putBag(0,1,30,3)
                local h={days={{d=1,m=29900}}}
                Data.market(F.db,E.scope()).history['i:30']=h
                assert(T.post(AH.bagItems()[1],1,29900,3))
                local listing=assert(T.lastPost)
                assert(Data.held(listing) and Data.held(h) and not listing.hold)
                """ + action + """
                assert(not Data.held(listing) and not Data.held(h))
                if T.lastPost then T.onAuctionCreated(77) end
                if listing.ids[1] then
                    assert(E.char().listings[1]==listing and listing.ids[1]==77 and not listing.hold)
                end
                """)

    def test_idle_repack_waits_for_active_trade_and_releases_when_it_ends(self):
        run(BASE + """
        local count=0
        Data.repackStep=function() count=count+1 end
        T.lastPost={at=now,ids={},auctions=1}
        E.update(.1)
        assert(count==0)
        T.lastPost=nil
        now=now+1; E.update(.1)
        assert(count==1)
        """)

    def test_exact_history_hold_ends_on_answer_drop_close_or_logout(self):
        for action in ("answer()", "F.Deals.onDropped()", "fire('AUCTION_HOUSE_CLOSED')",
                       "fire('PLAYER_LOGOUT')"):
            with self.subTest(action=action):
                run(BASE + """
                fullScan()
                local h=assert(Data.market(F.db,E.scope()).history['c:10'])
                assert(F.Deals.verify('c:10'))
                local lease=assert(F.Deals.search.queryLease)
                assert(lease.channel=='exact' and Data.held(h))
                """ + action + """
                assert(not Data.held(h) and not lease.history)
                """)

    def test_rebuild_restarts_after_a_history_replacement_and_releases_both(self):
        run(REBUILD + """
        ForeverFlipRaw={format=R.FORMAT,scans=standard()}
        local old=market.history
        S.planRebuild(now)
        S.rebuildStep()
        assert(D.held(old))
        market.history=F.Util.copy(old)
        for i=1,1000 do
            S.rebuildStep()
            if not S.rebuild then break end
        end
        assert(not S.rebuild and not D.held(old) and not D.held(market.history))
        assert(old['c:10'].sales.pairs==99 and market.history['c:10'].sales.pairs==2)
        assert(market.statsBackup and not market.statsError)
        """)

    def test_logout_clears_build_and_reader_holds(self):
        run(BASE + """
        local history=Data.market(F.db,E.scope()).history
        local callback={}
        AH.onItemInfo(10,function() end,20,nil,callback)
        F.Share.building={hold=Data.acquire(history,'share-build')}
        assert(Data.held(history) and Data.held(callback))
        fire('PLAYER_LOGOUT')
        assert(not Data.held(history) and not F.Share.building and not Data.held(callback))
        """)

    def test_soft_row_budget_preserves_delayed_vendor_prices(self):
        run(BASE + """
        S.ROW_SOFT_BYTES=1
        local price,known=AH.vendorPrice,AH.vendorKnown
        AH.vendorPrice=function(id,...) if id~=10 then return price(id,...) end end
        AH.vendorKnown=function(id) if id==10 then return false end return known(id) end
        fullScan()
        local group=assert(S.last.waitVendor[10][1])
        assert(group==S.last.groups['c:10'] and group.packedRows and not rawget(group,'rows'))
        AH.vendorPrice,AH.vendorKnown=price,known
        fire('ITEM_DATA_LOAD_RESULT',10,true)
        local deal=assert(F.Deals.get('c:10'))
        assert(deal.qty==15 and deal.cost==900 and not S.last.waitVendor[10])
        """)

    def test_scan_groups_release_on_cancel_finish_failure_and_reprice(self):
        for action in ("S.stop()", "while S.job do S.step() end",
                       "F.Deals.evaluate=function() error('bad evaluate') end; "
                       "assert(not pcall(function() while S.job do S.step() end end))"):
            with self.subTest(action=action):
                run(BASE + """
                assert(S.start()); fire('REPLICATE_ITEM_LIST_UPDATE')
                local groups=assert(S.job.groups)
                assert(Data.held(groups))
                """ + action + """
                assert(not S.job and not Data.held(groups))
                if S.last then
                    local last=S.last
                    S.scheduleReprice(last,true)
                    assert(Data.held(groups) and Data.held(last.profileGroups))
                    fire('AUCTION_HOUSE_CLOSED')
                    assert(not Data.held(groups) and not Data.held(last.profileGroups))
                    fire('AUCTION_HOUSE_SHOW')
                    assert(S.repricing)
                    while S.repricing do S.step() end
                    assert(not Data.held(last.profileGroups) and F.Deals.get('c:10'))
                end
                """)

    def test_repack_encoder_failure_keeps_the_only_copy_and_resumes(self):
        run(BASE + """
        local h={days={{d=1,m=4500,min=3700,n=2}},sales={pairs=3}}
        local history={['c:10']=h}
        local db={markets={house={history=history}}}
        Data.repackStep(db,10,now)
        local encode=Data.encodeValue
        Data.encodeValue=function() error('cold interrupted') end
        now=now+Data.REPACK_AFTER
        assert(not pcall(Data.repackStep,db,10,now))
        assert(not h.dz and h.days[1].m==4500 and h.sales.pairs==3)
        Data.encodeValue=encode
        assert(Data.repackStep(db,10,now+1)==0 and not h.dz)
        for i=1,3 do Data.repackStep(db,10,now+5+i) end
        local back=history['c:10']
        assert(back.dz and back.days[1].min==3700 and back.sales.pairs==3)
        """)

    def test_stalled_rebuild_does_not_replace_statistics(self):
        run(REBUILD + """
        ForeverFlipRaw={format=R.FORMAT,scans=standard()}
        local before=dump(market.history)
        S.planRebuild(now)
        S.rebuildStep(); S.rebuildStep()
        R.readLines=function() return false end
        S.rebuildStep(); now=now+121; S.rebuildStep()
        assert(market.statsError and market.statsError:find('no progress in read'))
        assert(dump(market.history)==before and not market.statsBackup and not D.held(market.history))
        S.rebuildStep()
        assert(not S.rebuild)
        """)

    def test_attachment_failures_back_off_and_recover_once_per_visit(self):
        runtime(False).execute(HOUSE + """
        local ui=F.UI
        local attach,calls=ui.attach,0
        ui.attach=function(...)
            calls=calls+1
            if calls<3 then error('native frame loading') end
            return attach(...)
        end
        fire('AUCTION_HOUSE_SHOW')
        local visit=F.Engine.visit
        for i=1,25 do F.Engine.update(.01) end
        assert(calls==1 and ui.awaitingHouse)
        now=now+6; F.Engine.update(.01)
        now=now+1; F.Engine.update(.01)
        assert(calls==2 and ui.awaitingHouse)
        now=now+5; F.Engine.update(.01); F.Engine.update(.01)
        assert(calls==3 and ui.tab and not ui.awaitingHouse and F.Engine.visit==visit)
        """)
