"""Settings, Scanning: Read other addons' full scans. The list another addon asked for is read here too."""

import unittest

from test_addon import SETUP, run

BASE = SETUP + '''enableBrowse()
local F, S, UI = ForeverFlip, ForeverFlip.Scan, ForeverFlip.UI
function hooksecurefunc(t, name, fn)
    local orig = t[name]
    t[name] = function(...) local a, b, c = orig(...); fn(...); return a, b, c end
end
F.Engine.replicateHooked = false
F.Engine.hookReplicate()
addItem(10, 'Linen Cloth', 0, 'commodity')
for i = 1, 300 do addAuction(10, 100 + (i % 9), 1, 'S' .. (i % 50)) end
local function leave() AuctionHouseFrame:Hide(); fire('AUCTION_HOUSE_CLOSED') end
local function enter() AuctionHouseFrame:Show(); fire('AUCTION_HOUSE_SHOW') end
local function sent()
    local n = 0
    for _, c in ipairs(calls) do if c[1] == 'ReplicateItems' then n = n + 1 end end
    return n
end
-- Another addon asks; its answer comes `wait` seconds later.
local function other(wait, silent)
    replicateDeferred = true
    C_AuctionHouse.ReplicateItems()
    replicateDeferred = nil
    run(wait or 0)
    replicateAnswer()
    if not silent then fire('REPLICATE_ITEM_LIST_UPDATE') end
end
local function begun()
    for _ = 1, 200 do
        if S.busy() then return true end
        run(0.05)
    end
    return false
end
local function finish()
    for _ = 1, 4000 do
        if not S.busy() then return end
        run(0.05)
    end
    error('the reading never ended')
end
'''


class OtherScanTests(unittest.TestCase):
    def test_its_list_brings_prices_and_sales_like_a_scan_of_our_own(self):
        run(BASE + '''other(10)
        assert(begun() and S.job.other, 'read once it is there')
        finish()
        assert(S.last and S.last.total == #auctions and S.last.scope == F.Engine.scope(), 'the last scan is this one')
        assert(F.Data.market(F.db, F.Engine.scope()).scannedAt >= now - 60)
        assert(sent() == 1, 'none of ours was sent')
        assert(S.cooldown() > 0 and F.db.scanOther, 'the button still counts down')
        assert(F.db.scanLog[1].outcome == 'read' and F.db.scanLog[1].other, 'and /ff diag names it')
        run(60)
        assert(not S.busy(), 'once')''')

    def test_a_list_that_comes_without_the_event_is_read_too(self):
        run(BASE + '''other(10, true)
        assert(begun() and S.job.other)
        finish()
        assert(S.last.total == #auctions)''')

    def test_it_is_on_from_the_start_and_after_an_update(self):
        run(BASE + '''local D = F.Data
        assert(F.db.settings.readOtherScans == true, 'a new player')
        local older = D.open({ schemaVersion = 20, settings = { learnBrowsing = false } })
        assert(older.settings.readOtherScans == true, 'an update from a version without the switch')
        local off = D.open({ schemaVersion = D.SCHEMA_VERSION, settings = { readOtherScans = false } })
        assert(off.settings.readOtherScans == false, 'turned off stays off')''')

    def test_turned_off_it_only_starts_the_countdown(self):
        run(BASE + '''F.db.settings.readOtherScans = false
        other(10); run(30)
        assert(not S.busy() and not S.last, 'left alone')
        assert(S.cooldown() > 0)
        assert(UI.common.scanHint():find("Read other addons' full scans", 1, true), 'the button says where to turn it on')
        F.db.settings.readOtherScans = true
        assert(not UI.common.scanHint():find("Read other addons' full scans", 1, true))''')

    def test_nothing_is_held_back_while_the_answer_is_on_its_way(self):
        run(BASE + '''replicateDeferred = true
        C_AuctionHouse.ReplicateItems()
        run(5)
        assert(not S.busy() and not S.blocking(), 'the player can go on')
        assert(S.othersTurn(), 'the sniper rests')
        assert(F.Sniper.canQuick(), 'and a quick scan can be started')''')

    def test_a_part_of_the_list_is_not_read(self):
        run(BASE + '''local whole = auctions
        replicateDeferred = true
        C_AuctionHouse.ReplicateItems()
        replicateDeferred = nil
        run(5)
        for i = #whole + 1, 1500 do addAuction(10, 100 + (i % 9), 1, 'S' .. (i % 50)) end
        replicateAnswer()
        local all = replicatedCount
        replicatedCount = 1024
        fire('REPLICATE_ITEM_LIST_UPDATE'); run(20)
        assert(not S.busy() and not S.last, 'the rest is on its way')
        replicatedCount = all
        fire('REPLICATE_ITEM_LIST_UPDATE')
        assert(begun())
        finish()
        assert(S.last.total == all, S.last.total)''')

    def test_stop_ends_it_for_good(self):
        run(BASE + '''other(10)
        assert(begun())
        S.stop(true)
        assert(not S.busy())
        fire('REPLICATE_ITEM_LIST_UPDATE'); run(30)
        assert(not S.busy() and not S.last)
        leave(); run(5); enter(); run(30)
        assert(not S.busy() and not S.last, 'nor on the next visit')''')

    def test_a_visit_cut_short_goes_on_with_the_next(self):
        run(BASE + '''other(10)
        assert(begun())
        leave()
        run(20)
        assert(not S.busy() and not S.last)
        enter()
        assert(begun())
        finish()
        assert(S.last and S.last.total == #auctions)''')

    def test_an_unanswered_request_is_no_miss_of_ours(self):
        run(BASE + '''replicateDeferred = true
        C_AuctionHouse.ReplicateItems()
        run(S.ANSWER_WAIT + 5)
        assert(not S.busy() and not F.db.scanMisses and S.window() == S.COOLDOWN)
        replicateDeferred = nil
        run(S.COOLDOWN)
        assert(S.start(), 'and our own scan is free to go')''')

    def test_one_sent_while_the_house_opens_is_read(self):
        run(BASE + '''leave()
        F.db.lastScan = nil
        replicateDeferred = true
        C_AuctionHouse.ReplicateItems() -- from its handler of the opening event
        replicateDeferred = nil
        enter()
        run(10)
        replicateAnswer(); fire('REPLICATE_ITEM_LIST_UPDATE')
        assert(begun())
        finish()
        assert(S.last and S.last.total == #auctions)''')

    def test_a_scan_our_hook_did_not_see_is_read(self):
        run(BASE + '''F.AH.replicating = true
        replicateDeferred = true
        C_AuctionHouse.ReplicateItems()
        replicateDeferred, F.AH.replicating = nil, false
        run(5)
        replicateAnswer(); fire('REPLICATE_ITEM_LIST_UPDATE')
        assert(begun())
        finish()
        assert(S.last and S.last.total == #auctions and S.cooldown() > 0)''')

    def test_the_list_waits_for_a_quick_scan_to_end(self):
        run(BASE + '''F.Sniper.quick = { at = now }
        other(5)
        assert(not begun(), 'one scan at a time')
        F.Sniper.quick = nil
        assert(begun() and S.job.other)
        finish()
        assert(S.last.total == #auctions)''')

    def test_the_answer_to_our_own_request_is_not_read_a_second_time(self):
        # Our scan waits over a reopening, and another addon asks while the house opens.
        run(BASE + '''replicateIgnored = true
        assert(S.start())
        run(5)
        leave(); AuctionHouseFrame:Show()
        C_AuctionHouse.ReplicateItems()
        fire('AUCTION_HOUSE_SHOW')
        assert(S.busy() and not S.job.other, 'our own is waited for again')
        replicateIgnored = false
        replicateAnswer(); fire('REPLICATE_ITEM_LIST_UPDATE')
        finish()
        local at = S.last.at
        run(30)
        assert(not S.busy() and S.last.at == at, 'one list, one reading')''')

    def test_a_list_asked_for_at_another_house_is_not_read_here(self):
        run(BASE + '''replicateDeferred = true
        C_AuctionHouse.ReplicateItems()
        replicateDeferred = nil
        run(2)
        leave()
        local scope = F.Engine.scope
        F.Engine.scope = function() return 'Elsewhere-Neutral' end
        enter()
        replicateAnswer(); fire('REPLICATE_ITEM_LIST_UPDATE'); run(30)
        assert(not S.busy() and not S.last, 'the auctions of the first house')
        F.Engine.scope = scope''')


if __name__ == "__main__":
    unittest.main()
