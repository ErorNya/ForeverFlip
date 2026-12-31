import unittest

from test_addon import QUIET_SETUP, SETUP, run


BASE = SETUP + """
local F, UI, S, D = ForeverFlip, ForeverFlip.UI, ForeverFlip.Scan, ForeverFlip.Deals
UI.show("deals:all")
"""


class ScanControlTests(unittest.TestCase):
    def test_idle_click_sends_immediately_and_reports_elapsed_time(self):
        run(BASE + """
        local start = now
        UI.scanButton:Click()
        assert(lastCall("ReplicateItems") and S.job.at == start and not S.wanted)
        now = now + 4
        UI.refreshStatus()
        assert(UI.status:GetText():find("4 s elapsed", 1, true), UI.status:GetText())
        local line, share = UI.runningWork()
        assert(line == UI.status:GetText() and share == 0)
        S.step()
        assert(UI.runningWork():find("Receiving auctions", 1, true))
        fire("REPLICATE_ITEM_LIST_UPDATE")
        assert(S.job.state == "reading" and UI.runningWork():find("Reading auctions", 1, true))
        assert(S.cooldown() == S.COOLDOWN - 4)
        while S.job do S.step() end
        assert(S.last.stats.timing.queue == 0 and S.last.stats.timing.answer == 4)
        assert(F.db.traceStats["scan.answer.s"].total == 4)
        S.save()
        S.last = nil
        assert(S.restore(F.Engine.scope()))
        UI.show("settings:developer")
        assert(UI.scanMetrics.answer:GetText() == "4 s")
        assert(UI.scanMetrics.vendorDeals:GetText() == tostring(S.last.stats.vendorDeals))
        """)

    def test_another_addons_scan_while_the_house_opens_only_starts_the_wait_with_reading_off(self):
        run(SETUP + '''local F, S = ForeverFlip, ForeverFlip.Scan
        F.db.settings.readOtherScans = false
        local function sent() local n = 0; for _, c in ipairs(calls) do if c[1] == 'ReplicateItems' then n = n + 1 end end return n end
        enableHooks(); F.Engine.replicateHooked = nil; F.Engine.hookReplicate()
        fire('AUCTION_HOUSE_CLOSED'); AuctionHouseFrame:Hide()
        F.db.lastScan = nil
        local list = C_AuctionHouse.GetNumReplicateItems
        C_AuctionHouse.GetNumReplicateItems = function() return 0 end -- the answer takes its time
        C_AuctionHouse.ReplicateItems() -- from its handler of the opening event, before the window shows
        assert(F.db.lastScan == time() and S.cooldown() > 0, tostring(F.db.lastScan))
        local at = F.db.lastScan
        AuctionHouseFrame:Show(); fire('AUCTION_HOUSE_SHOW')
        assert(not S.busy() and S.othersTurn(), 'it is left to the addon that asked')
        run(15)
        C_AuctionHouse.GetNumReplicateItems = list
        fire('REPLICATE_ITEM_LIST_UPDATE')
        assert(not S.busy() and not S.othersTurn() and F.db.lastScan == at, 'its answer is no second scan')
        run(30)
        assert(sent() == 1 and not F.db.scanLog, 'none of ours')
        fire('AUCTION_HOUSE_CLOSED'); fire('AUCTION_HOUSE_SHOW'); run(5)
        assert(F.db.lastScan == at and sent() == 1, 'reopening counts nothing twice')''')

    def test_a_scan_nobody_told_of_starts_the_wait_too(self):
        run(SETUP + '''local F, S = ForeverFlip, ForeverFlip.Scan
        fullScan()
        now = now + 3600
        assert(S.canStart(), 'the list in the client is the one we read')
        addAuction(10, 65, 5) -- a scan by an addon that kept the function from before our hook
        F.AH.replicating = true; C_AuctionHouse.ReplicateItems(); F.AH.replicating = false
        local ok, why = S.canStart()
        assert(not ok and why == 'cooldown', tostring(why))
        assert(F.UI.scanCaption():find('15:', 1, true), F.UI.scanCaption())
        now = now + S.COOLDOWN + 1
        assert(S.canStart(), 'and a scan is possible after it')''')

    def test_stop_ends_the_scan_and_closing_the_house_does_not(self):
        run(SETUP + '''local F, S = ForeverFlip, ForeverFlip.Scan
        assert(S.start())
        fire('AUCTION_HOUSE_CLOSED'); run(5); fire('AUCTION_HOUSE_SHOW')
        assert(S.busy(), 'the scan the player asked for goes on')
        F.UI.scanClick()
        assert(not S.busy() and not F.db.scanPending and F.Engine.message == 'scan_stopped')
        assert(S.cooldown() > 0)
        fire('REPLICATE_ITEM_LIST_UPDATE')
        fire('AUCTION_HOUSE_CLOSED'); run(5); fire('AUCTION_HOUSE_SHOW'); run(5)
        assert(not S.busy() and not S.last, 'stopped for good')''')

    def test_rescan_does_not_lift_a_wait_the_server_surely_keeps(self):
        run(SETUP + '''local F, S = ForeverFlip, ForeverFlip.Scan
        fullScan()
        now = now + 60
        SlashCmdList.FOREVERFLIP('rescan')
        assert(S.cooldown() > 0, 'the last scan was answered a minute ago')
        F.db.scanLog[1].outcome = 'no answer'
        SlashCmdList.FOREVERFLIP('rescan')
        assert(S.cooldown() == 0)''')

    def test_queued_click_starts_at_first_opportunity_and_cannot_extend_deadline(self):
        run(BASE + """
        D.search = {source="sniper", key="c:10"}
        UI.scanClick()
        local untilAt = S.wanted
        assert(untilAt and not lastCall("ReplicateItems"))
        assert(UI.scanReady() and UI.scanCaption()=="Cancel queued scan")
        assert(UI.runningWork():find("queued",1,true))
        now = now + 2
        F.Engine.keyScan()
        assert(S.wanted == untilAt)
        D.search = nil
        S.step()
        assert(S.job and not S.wanted and lastCall("ReplicateItems"))
        now = now + 7
        fire("REPLICATE_ITEM_LIST_UPDATE")
        while S.job do S.step() end
        local t = S.last.stats.timing
        assert(t.queue == 2 and t.answer == 7)
        """)

    def test_cancelling_a_queued_click_does_not_consume_a_scan(self):
        run(BASE + """
        D.search = {source="sniper", key="c:10"}
        UI.scanClick()
        assert(S.wanted)
        UI.scanClick()
        D.search = nil
        S.step()
        assert(not S.wanted and not S.busy() and not lastCall("ReplicateItems") and S.cooldown()==0)
        """)

    def test_synchronous_reply_survives_reopen_without_counting_read_time_as_wait(self):
        run(BASE + """
        replicateEventInside=true
        assert(S.request() and F.db.scanPending.answered)
        S.stop()
        now = now + 9
        assert(S.resume(F.Engine.scope()))
        S.step()
        now = now + S.SETTLE
        while S.job do S.step() end
        assert(S.last.stats.timing.answer == 0 and S.last.stats.timing.read >= 9)
        """)

    def test_dev_mode_recovers_from_trace_off_and_reports_do_not_change_settings(self):
        run(BASE + """
        UI.show("settings:developer")
        SlashCmdList.FOREVERFLIP("trace off")
        assert(not UI.traceBox:GetChecked())
        SlashCmdList.FOREVERFLIP("dev")
        assert(UI.devBox:GetChecked() and UI.traceBox:GetChecked() and F.Log.dev())
        F.Log.stat("scan.answer.s", 8)
        F.Log.slow(3300,"c:10","late")
        F.Log.trace("test_event")
        for b, word in pairs({[UI.timingButton]="scan.answer.s", [UI.slowButton]="late",
                              [UI.traceShowButton]="test_event"}) do
            b:Click()
            assert(UI.exportFrame.box:GetText():find(word,1,true))
            UI.exportFrame:Hide()
        end
        UI.traceBox:SetChecked(false)
        UI.traceBox:Click()
        assert(not F.Log.tracing() and not F.db.settings.dev and not UI.devBox:GetChecked())
        SlashCmdList.FOREVERFLIP("trace on")
        assert(F.Log.tracing() and not F.Log.dev())
        F.Scan.last={stats={}}
        UI.refreshDeveloper()
        assert(UI.scanMetrics.queue:GetText()=="—" and UI.scanMetrics.total:GetText()=="—")
        """)

    def test_vendor_limits_use_save_and_preserve_per_unit_setting(self):
        run(BASE + """
        local perUnit = F.db.settings.vendorMinProfit
        UI.show("settings")
        local boxes = UI.common.form.byKey
        assert(not boxes.vendorMinROI:IsVisible())
        UI.menuKids["settings:presets"]:Click()
        assert(boxes.vendorMinROI:IsVisible() and boxes.vendorMinDeal:IsVisible())
        boxes.vendorMinROI:SetText("3.25")
        boxes.vendorMinDeal:SetText("2s 1c")
        assert(F.db.settings.vendorMinDeal==0)
        UI.saveButton:Click()
        assert(F.db.settings.vendorMinDeal==201 and F.db.settings.vendorMinROI==0.0325)
        assert(F.db.settings.vendorMinProfit==perUnit)
        """)


class SellerControlTests(unittest.TestCase):
    def test_empty_list_and_paging_after_last_seller_is_allowed(self):
        run(BASE + """
        UI.showSellers()
        local w=UI.shoppingDialog
        local width, height=w:GetSize()
        assert(width<500 and height<320 and w.empty:IsShown() and w.help:IsShown())
        assert(not w.next:IsShown() and not w.prev:IsShown())
        for i=1,8 do assert(F.Sellers.set("Seller"..i,true)) end
        UI.showSellers()
        assert(not w.empty:IsShown() and w.next:IsShown() and w.next:IsEnabled())
        w.next:Click()
        assert(w.page:GetText():find("8 ignored",1,true) and w.rows[2]:IsShown() and not w.rows[3]:IsShown())
        w.rows[1].button:Click()
        assert(#F.Sellers.names()==7 and w.next:IsShown())
        w.rows[1].button:Click()
        assert(#F.Sellers.names()==6 and not w.next:IsShown())
        for i=1,6 do w.rows[1].button:Click() end
        assert(w.empty:IsShown() and not w.rows[1]:IsShown() and #F.Sellers.names()==0)
        assert(select(2,w:GetSize())==height)
        UI.showSellers({"Seller1"})
        w.rows[1].button:Click()
        assert(w.rows[1].info:GetText()=="Ignored" and not w.empty:IsShown())
        w.close:Click()
        assert(not w:IsShown())
        """)


class LateListTests(unittest.TestCase):
    def test_a_list_asked_for_at_another_house_is_not_read_here(self):
        for ended in ('refused', 'timeout'):
            for house in ('Neutral', 'Alliance'):
                with self.subTest(ended=ended, house=house):
                    run(QUIET_SETUP + f'''local F = ForeverFlip
                    local S = F.Scan
                    replicateDeferred = true
                    assert(S.start())
                    if '{ended}' == 'refused' then
                        Enum.AuctionHouseError = {{ DatabaseError = 4 }}
                        fire('AUCTION_HOUSE_SHOW_ERROR', 4)
                    else
                        now = now + S.ANSWER_WAIT + 2; run(0.1)
                    end
                    assert(not S.job and S.late)
                    fire('AUCTION_HOUSE_CLOSED'); now = now + 75
                    F.Engine.detectHouse = function() return '{house}' end
                    fire('AUCTION_HOUSE_SHOW')
                    replicateAnswer(); fire('REPLICATE_ITEM_LIST_UPDATE')
                    for _ = 1, 300 do if not S.busy() then break end; run(0.05) end
                    if '{house}' == 'Neutral' then
                        assert(not S.last, 'another house, another list')
                        assert(not next(F.Data.market(F.db, F.Engine.scope()).history))
                    else
                        assert(S.last and S.last.scope == F.Engine.scope(), 'the same house: read after all')
                    end''')


class NamelessRowTests(unittest.TestCase):
    def test_a_row_without_an_item_does_not_prove_that_nobody_sells(self):
        run(QUIET_SETUP + '''local F = ForeverFlip
        local S, T = F.Scan, F.Trade
        addItem(70, 'Recipe: Crispy Bat Wing', 25, 'item'); addAuction(70, 25000, 1, 'Rival')
        local get, last = C_AuctionHouse.GetReplicateItemInfo, #auctions - 1
        C_AuctionHouse.GetReplicateItemInfo = function(i)
            if i ~= last then return get(i) end
        end
        fullScan()
        assert(S.last.unreadable == 1)
        assert(not S.notListed('i:70') and S.listedUnits('i:70') == nil, 'not known')
        assert(S.listedUnits('i:30') and S.listedUnits('i:30') > 0, 'what was read stays')
        S.save(); S.last = nil; S.restore(F.Engine.scope())
        assert(S.last.unreadable == 1 and not S.notListed('i:70', 7200), 'nor after a reload')''')
