"""Item data is asked for within a time budget each frame."""
import unittest

from test_addon import run


class ItemPumpTests(unittest.TestCase):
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
        A.pump(now)
        assert(#asked==2 and asked[1]==12 and asked[2]==13)
        assert(A.itemArrived(12) and not A.itemArrived(11))
        A.pump(now+0.2)
        assert(#asked==3 and asked[3]==14)
        """)

    def test_full_queue_only_checks_timeouts_when_a_slot_can_expire(self):
        run("""local A = ForeverFlip.AH
        local asked, checks, iterate = 0, 0, pairs
        C_Item.IsItemDataCachedByID = function() return false end
        C_Item.RequestLoadItemDataByID = function() asked=asked+1 end
        A.ITEM_IN_FLIGHT = 2
        for id=21,25 do A.requestItem(id) end
        A.pump(now)
        function pairs(t) checks=checks+1; return iterate(t) end
        for i=1,24 do A.pump(now+i*0.2) end
        assert(checks==0 and asked==2)
        A.pump(now+5)
        assert(checks==1 and asked==4)
        A.pump(now+5.25)
        assert(checks==1 and asked==4)
        A.pump(now+10)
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
        A.pump(now)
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
        E.frameMs, E.backgroundMs = nil, E.BACKGROUND_MS
        for _=1,20 do E.paceFrame(1/100) end
        assert(E.backgroundMs == E.BACKGROUND_MS and E.pace() == 1)
        E.paceFrame(1/10)
        assert(E.backgroundMs < E.BACKGROUND_MS)
        for _=1,20 do E.paceFrame(1/10) end
        assert(E.backgroundMs < E.BACKGROUND_MIN + 0.1, E.backgroundMs)
        local slow = E.backgroundMs
        E.paceFrame(5)
        assert(E.backgroundMs == slow, 'a loading screen is ignored')
        for _=1,30 do E.paceFrame(1/30) end
        assert(E.backgroundMs > 8.5 and E.backgroundMs < 9.5, E.backgroundMs)
        for _=1,40 do E.paceFrame(1/100) end
        assert(E.backgroundMs == E.BACKGROUND_MS)
        -- Item requests follow the same share, but never fewer than ten.
        local asked = 0
        C_Item.IsItemDataCachedByID = function() return false end
        C_Item.RequestLoadItemDataByID = function() asked = asked + 1 end
        for id=500001,500200 do A.requestItem(id) end
        E.backgroundMs = E.BACKGROUND_MIN
        A.pump(1e9)
        assert(asked == 25, asked)
        E.backgroundMs = E.BACKGROUND_MS
        A.pump(1e9 + 1)
        assert(asked == 125, asked)
        """)

    def test_item_batch_has_a_single_request_floor_when_the_pace_is_extremely_low(self):
        run("""local E, A = ForeverFlip.Engine, ForeverFlip.AH
        local asked = 0
        C_Item.IsItemDataCachedByID = function() return false end
        C_Item.RequestLoadItemDataByID = function() asked = asked + 1 end
        A.ITEM_BATCH, A.ITEM_IN_FLIGHT = 100, 1000
        E.backgroundMs = 0.01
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


if __name__ == '__main__':
    unittest.main()
