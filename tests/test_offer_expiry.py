"""Deal lifetime belongs to the auction house, not a page or character."""

import unittest
from test_addon import run, runtime, SETUP
from test_bids import BIDS
from test_classic_ui import classic
from test_packed_history import RECORD


HOUSE = """
local F=ForeverFlip
local E,D,S=F.Engine,F.Deals,F.Scan
local s=F.db.settings
local home=E.scope()
local market=F.db.markets[home]
local n=#D.list
assert(n>0)
local function close()
    AuctionHouseFrame:Hide()
    fire("AUCTION_HOUSE_CLOSED")
end
local function open(house)
    E.detectHouse=function() return house or "Alliance" end
    AuctionHouseFrame:Show()
    fire("AUCTION_HOUSE_SHOW")
end
local function wait(t)
    now=now+t
    E.update(0.01)
end
"""

SCAN = SETUP + "fullScan()\n" + HOUSE
BID_SCAN = BIDS + HOUSE + """
local UI=F.UI
assert(B.get("i:30") and #B.current()==1)
local function bidRowsInAll()
    local count=0
    for _,row in ipairs(UI.dealsForView("all")) do
        if row.info=="bids" then count=count+1 end
    end
    return count
end
"""


class OfferExpiryTests(unittest.TestCase):
    def test_bid_candidates_expire_in_both_lists_and_release_hidden_rows(self):
        for layout in (runtime, classic):
            with self.subTest(layout=layout.__name__):
                layout().execute(BID_SCAN + """
                UI.show("deals:all")
                assert(bidRowsInAll()==1)
                UI.show("bids")
                UI.bidTable.rows[1]:Click()
                run(0.1)
                answer()
                UI.refresh()
                local refs=setmetatable({B.get("i:30"),B.offer("i:30")},{__mode="v"})
                assert(refs[1] and refs[2] and UI.bidSelected=="i:30")
                close()
                wait(179)
                assert(#B.current()==1 and F.db.bidCandidates[home])
                wait(1)
                assert(not F.db.bidCandidates[home] and not B.at and not next(B.offers))
                assert(not UI.bidSelected and not rawget(UI.bidTable.rows[1],"key"))
                collectgarbage("collect")
                collectgarbage("collect")
                assert(not next(refs),"a hidden page still holds a bid candidate or quote")
                open()
                UI.show("bids")
                assert(UI.common.bidCount()==0 and not UI.bidButton:IsEnabled() and not UI.bidCheck:IsEnabled())
                UI.show("deals:all")
                assert(#B.current()==0 and not B.get("i:30") and bidRowsInAll()==0)
                assert(not (F.db.errors and F.db.errors[1]))
                now=now+1000
                fullScan()
                assert(#B.current()==1 and bidRowsInAll()==1)
                """)

    def test_placed_bid_plan_and_price_history_outlive_candidates(self):
        run(BID_SCAN + """
        B.check("i:30")
        run(0.1)
        answer()
        assert(B.place("i:30"))
        assert(B.setCap(a.id,700) and B.setPlan(a.id,{from=1,to=4,perDay=2}))
        local bid=E.char().bids[a.id]
        local price=market.history["c:10"].scan.low
        s.clearDealsMinutes=1
        close()
        wait(59)
        open()
        wait(5)
        assert(B.get("i:30"))
        close()
        wait(60)
        assert(not B.get("i:30") and not F.db.bidCandidates[home])
        assert(E.char().bids[a.id]==bid and bid.cap==700 and bid.plan.perDay==2)
        assert(#B.open()==1 and market.history["c:10"].scan.low==price)
        fire("CHAT_MSG_SYSTEM","You won an auction for Linen Bag")
        assert(E.char().positions["i:30"] and #B.open()==0)
        """)

    def test_expiring_one_market_keeps_the_other_bid_list_and_check(self):
        run(BID_SCAN + """
        s.clearDealsOnSwitch=false
        UI.show("bids")
        local old=setmetatable({B.get("i:30")},{__mode="v"})
        close()
        open("Neutral")
        local other=E.scope()
        local candidate={key="i:40",id=40,kind="item",count=1,bid=100,value=300,profit=200}
        F.db.bidCandidates[other]={at=now,list={candidate}}
        B.scope=nil
        assert(B.current()[1]==candidate)
        B.offers["i:30"]={scope=home,at=now}
        B.offers["i:40"]={scope=other,at=now}
        wait(181)
        assert(not F.db.bidCandidates[home] and not B.offers["i:30"])
        assert(B.current()[1]==candidate and F.db.bidCandidates[other] and B.offers["i:40"])
        collectgarbage("collect")
        assert(not old[1])
        close()
        open()
        assert(#B.current()==0)
        """)

    def test_previous_builds_expired_scan_cannot_restore_bid_candidates(self):
        run(BID_SCAN + """
        S.save()
        market.last.offersExpired=true
        market.last.deals={}
        local neutral="Realm-Neutral"
        F.db.markets[neutral]={history={},last={at=now,stats={}}}
        F.db.bidCandidates[neutral]={at=now,list={{key="i:40"}}}
        B.scope,B.candidates,B.at=nil,{},nil
        F.db=F.Data.open(F.db)
        assert(not F.db.bidCandidates[home] and #B.current()==0)
        assert(F.db.bidCandidates[neutral].list[1].key=="i:40")
        """)

    def test_deadline_only_while_closed_keeps_selling_and_no_revival(self):
        run(SCAN + """
        assert(s.clearDeals and s.clearDealsMinutes==3 and s.clearDealsOnQuit and s.clearDealsOnSwitch)
        local record=market.history["c:10"]
        S.save()
        wait(181)
        assert(#D.list==n)
        close()
        assert(market.offersClosedAt==E.clock())
        wait(179)
        assert(#D.list==n)
        open()
        assert(not market.offersClosedAt)
        wait(2)
        assert(#D.list==n)
        close()
        wait(180)
        assert(#D.list==0 and not D.get("c:10") and next(D.heldByLimits.deals)==nil)
        assert(not S.last.profileGroups and not S.last.waitGear and next(S.last.waitVendor)==nil)
        assert(not market.last.deals or #market.last.deals==0)
        assert(market.history["c:10"].scan.low==60 and record.scan.low==60)
        open()
        assert(not S.canReprice())
        S.onSettings(false,true)
        S.itemLoaded(10)
        run(1)
        assert(#D.list==0 and not S.repricing)
        S.save()
        S.last=nil
        S.restore(home)
        assert(#D.list==0 and not S.last.restoreReviews and market.last.stats)
        """)

    def test_reload_switch_character_and_full_exit(self):
        run(SCAN + """
        F.Log.setDev(true)
        close()
        wait(60)
        fire("PLAYER_CAMPING")
        fire("PLAYER_LOGOUT")
        assert(#market.last.deals==n and F.Log.dev())
        local at=market.offersClosedAt
        wait(39)
        fire("ADDON_LOADED","ForeverFlip")
        fire("PLAYER_ENTERING_WORLD",true,false)
        wait(1)
        open()
        assert(#D.list==n and not market.offersClosedAt)
        close()
        wait(60)
        fire("PLAYER_LOGOUT")
        local due=market.offersClosedAt
        assert(due>at and F.Log.dev())
        fire("ADDON_LOADED","ForeverFlip")
        fire("PLAYER_ENTERING_WORLD",false,true)
        wait(119)
        assert(#D.list==n and market.offersClosedAt==due)
        wait(1)
        assert(#D.list==0 and F.Log.dev())
        """)
        run(SCAN + """
        F.Log.setDev(true)
        fire("PLAYER_QUITING")
        fire("LOGOUT_CANCEL")
        fire("PLAYER_LOGOUT")
        assert(F.Log.dev() and #market.last.deals==n)
        fire("PLAYER_QUITING")
        fire("PLAYER_LOGOUT")
        assert(not F.Log.dev() and not F.Log.tracing())
        assert(not market.last.deals or #market.last.deals==0)
        assert(market.last.at and F.Data.open(F.db).markets[home].history["c:10"])
        """)

    def test_exit_with_only_timer_enabled_and_first_login_after_character_screen(self):
        run(SCAN + """
        s.clearDealsOnQuit=false
        fire("PLAYER_QUITING")
        fire("PLAYER_LOGOUT")
        assert(#market.last.deals==n and market.offersClosedAt==E.clock())
        now=now+181
        fire("ADDON_LOADED","ForeverFlip")
        assert(not market.last.deals or #market.last.deals==0)
        """)
        run(SCAN + """
        F.Log.setDev(true)
        close()
        fire("PLAYER_CAMPING")
        fire("PLAYER_LOGOUT")
        C_Glue={IsFirstLoadThisSession=function() return true end}
        fire("ADDON_LOADED","ForeverFlip")
        fire("PLAYER_ENTERING_WORLD",true,false)
        assert(not F.Log.dev() and not F.Log.tracing())
        assert(not market.last.deals or #market.last.deals==0)
        """)

    def test_quick_scan_without_a_full_scan_switches_to_the_new_house(self):
        run(SETUP + """
        local F=ForeverFlip
        local E,S,D=F.Engine,F.Sniper,F.Deals
        enableBrowse(6)
        assert(not F.Scan.last and S.startQuick())
        local old=D.scope
        AuctionHouseFrame:Hide()
        fire("AUCTION_HOUSE_CLOSED")
        E.detectHouse=function() return "Neutral" end
        AuctionHouseFrame:Show()
        fire("AUCTION_HOUSE_SHOW")
        assert(S.startQuick() and E.scope()~=old and D.scope==E.scope())
        """)

    def test_early_return_and_late_switch(self):
        run(SCAN + """
        s.clearDealsMinutes=1
        close()
        now=now+61
        open()
        assert(#D.list==0 and not S.repricing)
        """)
        run(SCAN + """
        close()
        open("Neutral")
        assert(not market.last.deals or #market.last.deals==0)
        close()
        open()
        assert(#D.list==0 and market.history["c:10"])
        """)

    def test_switches_do_not_enable_one_another(self):
        for bits in range(8):
            with self.subTest(bits=bits):
                run(BID_SCAN + """
                s.clearDeals=%s
                s.clearDealsOnQuit=%s
                s.clearDealsOnSwitch=%s
                close()
                open("Neutral")
                close()
                wait(181)
                open()
                local keep=not s.clearDeals and not s.clearDealsOnSwitch
                assert(#D.list==(keep and n or 0))
                assert(#B.current()==(keep and 1 or 0))
                fire("PLAYER_QUITING")
                fire("PLAYER_LOGOUT")
                assert(#(market.last.deals or {})==(keep and not s.clearDealsOnQuit and n or 0))
                assert((F.db.bidCandidates[home]~=nil)==(keep and not s.clearDealsOnQuit))
                """ % tuple(str(bool(bits & k)).lower() for k in (1, 2, 4)))

    def test_no_periodic_queries_even_for_legacy_profile_and_dev_disables_trace(self):
        run(SCAN + """
        local requests=0
        D.verify=function() requests=requests+1 end
        F.AH.searchKeys=function() requests=requests+1 end
        s.autoVerify=true
        now=now+122
        run(3)
        assert(requests==0,requests)
        F.Log.setDev(true)
        F.Log.setDev(false)
        assert(not F.Log.tracing())
        """)

    def test_selected_and_compact_deals_are_collectible_after_expiry(self):
        for lua in (runtime(), classic()):
            lua.execute(SCAN + """
            local UI=F.UI
            UI.show("deals:all")
            run(3)
            UI.selected=D.list[1].key
            UI.refreshDeals()
            assert(UI.dealBox.card)
            UI.showSimple()
            UI.refreshSimple()
            assert(UI.simpleState.visible[1])
            local refs=setmetatable({},{__mode="v"})
            for i,d in ipairs(D.list) do refs[i]=d end
            close()
            wait(179)
            collectgarbage("collect")
            assert(refs[1] and D.list[1]==refs[1])
            wait(1)
            collectgarbage("collect")
            collectgarbage("collect")
            assert(not next(refs),"expired offers still have readers")
            assert(not UI.simpleState.visible and not UI.dealBox.card and not UI.dealAbout)
            assert(not (F.db.errors and F.db.errors[1]))
            """)

    def test_switching_to_simple_releases_expert_deal_views(self):
        for layout in (runtime, classic):
            with self.subTest(layout=layout.__name__):
                lua = layout()
                lua.execute(SCAN + r'''
                local UI=F.UI
                UI.show("deals:all")
                run(3)
                assert(#D.list>0)
                UI.setMode("simple")
                assert(not UI.dealSorted and not UI.dealReadersKept and not UI.dealScratch)
                assert(UI.simple and UI.simple:IsShown())
                assert(type(UI.simpleState.visible[1]) == "string")
                UI.setMode("expert")
                assert(not UI.simpleState.visible)
                ''')

    def test_idle_maintenance_spares_active_rows_and_scales_to_the_frame(self):
        run(RECORD + """
        local E=ForeverFlip.Engine
        local h=record()
        local db={markets={home={history={["c:1"]=h}}}}
        D.repackRestart()
        D.repackStep(db,100,time(),10,false)
        assert(D.isOpen(h))
        local hold=D.acquire(h,"test")
        D.repackRestart()
        D.repackStep(db,100,time()+21,10,true)
        assert(D.isOpen(h))
        D.release(hold,"test")
        D.repackRestart()
        D.repackStep(db,100,time()+22,10,true)
        assert(not D.isOpen(h) and db.markets.home.history["c:1"].days[1].m==500)
        E.frameMs,E.paceMs=12,E.BACKGROUND_MS
        local idle=E.maintenanceSlice(1.5,true)
        E.inputUntil=GetTime()+1
        assert(E.maintenanceSlice(1.5,true)<idle)
        E.inputUntil=nil
        E.frameMs,E.paceMs=42,E.BACKGROUND_MIN
        assert(E.maintenanceSlice(1.5,true)<idle)
        """)

    def test_active_gc_merges_requests(self):
        run("""
        local E=ForeverFlip.Engine
        local step=0
        debugprofilestop=function() step=step+1 return step end
        collectgarbage=function(how)
            if how=="count" then return 123456 end
            assert(how=="step")
            return true
        end
        E.gc.on,E.gc.from,E.gc.steps,E.gc.asked=100,200000,1,"rest"
        assert(E.collectStep(105))
        assert(not E.gc.asked and not E.collectStep(110))
        """)

    def test_idle_deals_redraw_only_on_change_and_clear_hidden_rows(self):
        for lua in (runtime(), classic()):
            lua.execute(SCAN + """
            local UI=F.UI
            UI.show("deals:all")
            run(3)
            local draws,refresh=0,UI.refreshDeals
            UI.refreshDeals=function(...) draws=draws+1 return refresh(...) end
            run(18)
            assert(draws==0,draws)
            local row=UI.dealView().rows[1]
            assert(rawget(row,"key") and UI.dealSorted)
            close()
            wait(181)
            assert(not rawget(row,"dealView") and not rawget(row,"ffInfo") and not rawget(row,"key") and not UI.dealSorted)
            assert(not UI.selected and not UI.dealScratch and not UI.dealReadersKept)
            assert(not (F.db.errors and F.db.errors[1]))
            open()
            UI.show("deals:all")
            run(1)
            assert(not rawget(row,"key") and #D.list==0)
            """)

    def test_price_changes_leave_unrelated_names_and_icons_alone(self):
        for lua in (runtime(), classic()):
            lua.execute(SCAN + """
            local UI=F.UI
            UI.show("deals:vendor")
            UI.refreshDeals()
            -- The selected item's detail panel uses the same lookup separately.
            UI.updateDealInsight=function() end
            local checked,icon={},F.Compat.itemIcon
            F.Compat.itemIcon=function(id,...)
                if id then checked[id]=(checked[id] or 0)+1 end
                return icon(id,...)
            end
            local view=UI.dealView()
            local key=assert(view.rows[1].key)
            local deal=assert(D.get(key))
            local old=deal.profit
            deal.profit=deal.profit+1
            UI.refreshDeals()
            assert(not next(checked),"unchanged item details were queried again")
            E.emit("houseItemReady",deal.id,true)
            UI.refreshDeals()
            assert(checked[deal.id],"missing icon after the item arrived")
            for id in pairs(checked) do assert(id==deal.id) end
            assert(deal.profit==old+1)
            """)

    def test_controls_in_both_layouts(self):
        for lua in (runtime(), classic(), classic("uk")):
            lua.execute("""
            local F=ForeverFlip
            local UI=F.UI
            UI.show("settings:scan")
            local options={}
            for _,b in ipairs(UI.settingFrames.scan.optionBoxes) do options[b.setting]=b end
            assert(not options.autoVerify)
            for _,k in ipairs({"clearDeals","clearDealsOnSwitch","clearDealsOnQuit"}) do
                local b=assert(options[k],k)
                assert(b:GetChecked() and b:IsVisible(),k)
                b:SetChecked(false)
                b:Click()
                assert(not F.db.settings[k])
                b:SetChecked(true)
                b:Click()
            end
            local e=UI.dealMinutes
            assert(tonumber(e:GetText())==3 and e:IsVisible())
            e:SetText("7")
            e:GetScript("OnEnterPressed")(e)
            assert(F.db.settings.clearDealsMinutes==7)
            e:SetText("0")
            e:GetScript("OnEditFocusLost")(e)
            assert(F.db.settings.clearDealsMinutes==7 and e:GetText()=="7")
            for _,v in ipairs({true,false}) do
                F.Log.setDev(v)
                UI.refresh()
                local title=UI.scanCard and UI.scanCard.title or UI.devWarning
                local have=title:IsShown() and title:GetText():find("DEV",1,true)
                assert((not not have)==v,title:GetText())
            end
            """)
