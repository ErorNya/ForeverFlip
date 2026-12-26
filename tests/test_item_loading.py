"""Item data is asked for within a time budget each frame."""
import unittest

from test_addon import run


class ItemPumpTests(unittest.TestCase):
    def test_queue_counts_distinguish_retries_duplicates_and_completed_requests(self):
        run("""
        local A = ForeverFlip.AH
        C_Item.IsItemDataCachedByID = function() return false end
        C_Item.RequestLoadItemDataByID = function() end
        local s = A.queueStats()
        A.requestItem(19091)
        A.requestItem(19091, true)
        A.beginVisible()
        A.endVisible()
        A.pump(GetTime())
        A.requestItem(19091)
        now = now + 6
        A.requestItem(19091)
        A.pump(GetTime())
        assert(A.itemArrived(19091))
        local t = A.queueStats()
        assert(t.queued==0 and t.inFlight==0)
        assert(t.enqueued-s.enqueued==2 and t.deduplicated-s.deduplicated==2)
        assert(t.demoted-s.demoted==1 and t.retried-s.retried==1 and t.completed-s.completed==1)
        local lines = table.concat(ForeverFlip.Log.memoryLines(), ' ')
        assert(lines:find('Packed history:',1,true) and lines:find('Duplicates skipped:',1,true))
        """)

    def test_early_replies_only_skip_items_still_cached_when_their_turn_arrives(self):
        run("""local A = ForeverFlip.AH
        local loaded, asked = {}, {}
        C_Item.IsItemDataCachedByID = function(id) return loaded[id] end
        C_Item.RequestLoadItemDataByID = function(id) asked[#asked+1]=id end
        A.ITEM_IN_FLIGHT = 2
        for id=11,14 do A.requestItem(id) end
        loaded[11], loaded[12] = true, true
        fire('ITEM_DATA_LOAD_RESULT',11,true)
        fire('ITEM_DATA_LOAD_RESULT',12,true)
        fire('ITEM_DATA_LOAD_RESULT',13,false)
        loaded[12] = false
        A.pump(GetTime())
        assert(#asked==2 and asked[1]==12 and asked[2]==13)
        assert(A.itemArrived(12) and not A.itemArrived(11))
        A.pump(GetTime()+0.2)
        assert(#asked==3 and asked[3]==14)
        """)

    def test_full_queue_only_checks_timeouts_when_a_slot_can_expire(self):
        run("""local A = ForeverFlip.AH
        local asked, checks, iterate = 0, 0, pairs
        C_Item.IsItemDataCachedByID = function() return false end
        C_Item.RequestLoadItemDataByID = function() asked=asked+1 end
        A.ITEM_IN_FLIGHT = 2
        for id=21,25 do A.requestItem(id) end
        A.pump(GetTime())
        function pairs(t) checks=checks+1; return iterate(t) end
        for i=1,24 do A.pump(GetTime()+i*0.2) end
        assert(checks==0 and asked==2)
        A.pump(GetTime()+5)
        assert(checks==1 and asked==4)
        A.pump(GetTime()+5.25)
        assert(checks==1 and asked==4)
        A.pump(GetTime()+10)
        assert(checks==2 and asked==5)
        """)

    def test_a_slow_frame_stops_the_batch(self):
        run("""local A = ForeverFlip.AH
        local asked, ms = 0, 0
        C_Item = C_Item or {}
        C_Item.IsItemDataCachedByID = function() return false end
        C_Item.RequestLoadItemDataByID = function() asked, ms = asked + 1, ms + 1 end
        debugprofilestop = function() return ms end
        for id = 900001, 900050 do A.requestItem(id) end
        A.pump(1e9)
        assert(asked == A.ITEM_MS, asked)
        A.pump(1e9 + 1)
        assert(asked == 2 * A.ITEM_MS, 'the rest follow in later frames')""")

    def test_visible_rows_load_first_and_scrolled_items_still_finish(self):
        run("""local A = ForeverFlip.AH
        local asked = {}
        C_Item.IsItemDataCachedByID = function() return false end
        C_Item.RequestLoadItemDataByID = function(id) asked[#asked+1]=id end
        A.ITEM_BATCH, A.ITEM_IN_FLIGHT = 10, 1000
        for id=101,140 do A.requestItem(id) end
        local t = GetTime()
        GetTime = function() return t end
        A.requestItem(135, true); A.requestItem(136, true)
        A.pump(GetTime())
        assert(asked[1]==135 and asked[2]==136 and asked[3]==101, table.concat(asked, ','))
        -- A new screen replaces the old priority; the earlier row waits at the back.
        GetTime = function() return t + 1 end
        A.requestItem(120, true)
        A.requestItem(139, true)
        GetTime = function() return t + 2 end
        A.requestItem(138, true)
        A.pump(now + 0.2)
        assert(asked[11]==138, table.concat(asked, ','))
        for i=1,6 do A.pump(now + 0.2 * (i + 1)) end
        local seen = {}
        for _, id in ipairs(asked) do
            assert(not seen[id], 'asked twice: '..id)
            seen[id] = true
        end
        for id=101,140 do assert(seen[id], 'never asked: '..id) end
        """)

    def test_slow_frames_shrink_background_work_and_recover(self):
        run("""local E, A = ForeverFlip.Engine, ForeverFlip.AH
        E.frameMs, E.paceMs = nil, E.BACKGROUND_MS
        for _=1,20 do E.paceFrame(1/100) end
        assert(E.paceMs == E.BACKGROUND_MS and E.pace() == 1)
        E.paceFrame(1/10)
        assert(E.paceMs < E.BACKGROUND_MS)
        for _=1,20 do E.paceFrame(1/10) end
        assert(E.backgroundMs < E.BACKGROUND_MIN + 0.1, E.backgroundMs)
        local slow = E.backgroundMs
        E.paceFrame(5)
        assert(E.backgroundMs == slow, 'a loading screen is ignored')
        for _=1,30 do E.paceFrame(1/30) end
        assert(E.backgroundMs > 8 and E.backgroundMs < 9, E.backgroundMs)
        for _=1,40 do E.paceFrame(1/100) end
        assert(E.paceMs == E.BACKGROUND_MS)
        -- A share of the frame on a fast screen: 12 ms at any frame rate made 55 FPS of 160.
        for _, fps in ipairs({ 60, 100, 160 }) do
            for _=1,60 do E.paceFrame(1/fps) end
            local share = 1000 / fps * E.BACKGROUND_SHARE
            assert(math.abs(E.backgroundMs - share) < 0.05, fps .. ': ' .. E.backgroundMs)
            assert(E.pace() == 1, 'the game is asked for as many items as before')
        end
        -- Item requests follow the same share, but never fewer than ten.
        local asked = 0
        C_Item.IsItemDataCachedByID = function() return false end
        C_Item.RequestLoadItemDataByID = function() asked = asked + 1 end
        for id=500001,500200 do A.requestItem(id) end
        E.paceMs = E.BACKGROUND_MIN
        A.pump(1e9)
        assert(asked == 25, asked)
        E.paceMs = E.BACKGROUND_MS
        A.pump(1e9 + 1)
        assert(asked == 125, asked)
        """)

    def test_item_batch_has_a_single_request_floor_when_the_pace_is_extremely_low(self):
        run("""local E, A = ForeverFlip.Engine, ForeverFlip.AH
        local asked = 0
        C_Item.IsItemDataCachedByID = function() return false end
        C_Item.RequestLoadItemDataByID = function() asked = asked + 1 end
        A.ITEM_BATCH, A.ITEM_IN_FLIGHT = 100, 1000
        E.paceMs = 0.01
        for id=700001,700100 do A.requestItem(id) end
        A.pump(1e9)
        assert(asked == 1, asked)
        """)

    def test_visible_priority_is_bounded_and_keeps_the_newest_rows_first(self):
        run("""local A = ForeverFlip.AH
        local asked = {}
        C_Item.IsItemDataCachedByID = function() return false end
        C_Item.RequestLoadItemDataByID = function(id) asked[#asked + 1] = id end
        A.ITEM_PRIORITY, A.ITEM_BATCH, A.ITEM_IN_FLIGHT = 2, 10, 1000
        for id=801,804 do A.requestItem(id) end
        A.requestItem(803, true); A.requestItem(804, true); A.requestItem(805, true)
        A.pump(1e9)
        assert(asked[1] == 804 and asked[2] == 805, table.concat(asked, ','))
        """)

    def test_promoted_and_demoted_visible_items_are_not_lost_when_ordinary_queue_is_full(self):
        run("""local A = ForeverFlip.AH
        local asked = {}
        C_Item.IsItemDataCachedByID = function() return false end
        C_Item.RequestLoadItemDataByID = function(id) asked[#asked + 1] = id end
        A.ITEM_QUEUE, A.ITEM_BATCH, A.ITEM_IN_FLIGHT = 2, 20, 100
        A.requestItem(901); A.requestItem(902)
        A.requestItem(903, true)
        A.beginVisible() -- the old visible request must remain queued
        A.requestItem(904, true)
        A.pump(1e9)
        local seen = {}
        for _, id in ipairs(asked) do seen[id] = true end
        for _, id in ipairs({ 901, 902, 903, 904 }) do
            assert(seen[id], 'item request lost: ' .. id)
        end
        assert(#asked == 4, 'one request per item: ' .. #asked)
        """)

    def test_promoting_the_same_item_in_a_full_queue_keeps_one_request(self):
        run("""local A = ForeverFlip.AH
        local asked = {}
        C_Item.IsItemDataCachedByID = function() return false end
        C_Item.RequestLoadItemDataByID = function(id) asked[#asked+1]=id end
        A.ITEM_QUEUE, A.ITEM_PRIORITY, A.ITEM_BATCH = 2, 2, 1
        A.requestItem(901); A.requestItem(902)
        for i=1,100 do
            A.beginVisible(); A.requestItem(901,true); A.endVisible()
            assert(A.queueStats().queued==2)
        end
        A.beginVisible(); A.endVisible()
        A.requestItem(903,true); A.requestItem(904,true)
        assert(A.requestItem(905,true)==false)
        assert(A.queueStats().queued==4 and A.queueStats().visible==2)
        for i=1,4 do A.pump(GetTime()+i) end
        assert(table.concat(asked,',')=='903,904,902,901',table.concat(asked,','))
        assert(A.queueStats().queued==0)
        A.requestItem(905,true); A.pump(GetTime()+5)
        assert(asked[5]==905 and A.queueStats().queued==0)
        """)

    def test_the_trace_tells_how_long_items_waited_to_be_asked_for(self):
        run("""local F = ForeverFlip
        local A = F.AH
        C_Item.IsItemDataCachedByID = function() return false end
        C_Item.RequestLoadItemDataByID = function() end
        F.Log.setDev(true)
        F.Log.clearTrace()
        local stats = F.db.traceStats
        A.ITEM_BATCH = 1
        A.requestItem(911); A.requestItem(912)
        now = now + 1
        A.pump(GetTime())
        assert(stats['item.queue.ms'].n==1 and stats['item.queue.ms'].max==1000)
        -- On the screen from now on: the second it waited unseen is not the player's.
        A.beginVisible(); A.requestItem(912,true); A.endVisible()
        now = now + 0.5
        A.pump(GetTime())
        assert(stats['item.queue.ms'].n==1)
        assert(stats['item.queue.visible.ms'].n==1 and stats['item.queue.visible.ms'].max==500)
        """)

    def test_precise_timer_does_not_split_a_visible_frame(self):
        run("""local A = ForeverFlip.AH
        local asked, t = {}, now
        GetTimePreciseSec = function() t=t+.001;return t end
        C_Item.IsItemDataCachedByID = function() return false end
        C_Item.RequestLoadItemDataByID = function(id) asked[#asked+1]=id end
        A.requestItem(700)
        A.requestItem(701,true); A.requestItem(702,true)
        A.pump(GetTime())
        assert(table.concat(asked,',')=='701,702,700')
        """)


if __name__ == '__main__':
    unittest.main()
