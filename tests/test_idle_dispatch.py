"""Work that can start during a frame and deadlines that can expire after the house closes."""

import unittest

from test_addon import QUIET_SETUP, run


START = QUIET_SETUP + """
local E, S, Sh, A, Log = F.Engine, F.Scan, F.Share, F.Analytics, F.Log
E.update(.01)
Log.setDev(true)
Log.clearTrace()
"""


class IdleDispatchTests(unittest.TestCase):
    def test_idle_queues_and_diagnostics_do_not_retain_completed_work(self):
        run(START + """
        for i = 1, 120 do E.update(1/60) end
        for _, name in ipairs({'Scan.step','Sniper.step','Deals.step','Analytics.step','Share.step'}) do
            assert(Log.skipped[name]==120, name)
            assert(not F.db.traceStats['part.'..name..'.ms'], name)
        end
        assert(not F.db.skipped)
        ForeverFlipRaw={scans={{rows='abc'}, {rows='de'}, {}}}
        F.Sniper.backlog={false,{},{}}
        F.Sniper.backlogAt=2
        S.last={groups={a={},b={}},profileGroups={b={}}}
        local text=table.concat(Log.memoryLines(),' ')
        assert(text:find('Deals.step 120',1,true) and text:find('Raw scans: 2 (5 bytes)',1,true),text)
        assert(text:find('Scan groups: 2. Preset groups: 1. Browse rows left: 2.',1,true),text)
        Log.clearTrace()
        assert(not next(Log.skipped))
        Log.setDev(false)
        assert(not table.concat(Log.memoryLines(),' '):find('Raw scans:',1,true))
        """)

    def test_callbacks_reschedule_the_first_wait_and_wake_a_later_service_this_frame(self):
        run(START + """
        A.SYNC=0
        F.Data.market(F.db,E.scope()).history['c:10'] = {}
        local calls={}
        Sh.later(8,function() calls[#calls+1]='last' end)
        Sh.later(2,function()
            calls[#calls+1]='first'
            A.market()
            Sh.later(1,function() calls[#calls+1]='next' end)
        end)
        now=now+1
        E.update(.01)
        assert(not next(calls) and Log.skipped['Share.step']==1)
        now=now+1
        E.update(.01)
        assert(table.concat(calls)== 'first')
        assert(not A.stepDue() and F.db.traceStats['part.Analytics.step.ms'].n==1)
        now=now+1
        E.update(.01)
        assert(table.concat(calls)=='firstnext')
        now=now+5
        E.update(.01)
        assert(table.concat(calls)=='firstnextlast' and not Sh.stepDue(now))
        """)

    def test_first_click_after_idle_and_first_ready_frame_keep_priority(self):
        run(START + """
        throttleReady=false
        E.update(.01)
        T.checkPrice('c:10')
        assert(D.pending('c:10') and not D.search)
        throttleReady=true
        E.update(.01)
        assert(D.search and D.search.key=='c:10')
        answer()
        E.update(.01)
        assert(T.prices['c:10'] and not D.pending('c:10'))
        assert(Log.skipped['Deals.step']==2)
        """)

    def test_scan_groups_expire_without_a_new_event_or_a_visible_window(self):
        run(START + """
        fullScan()
        local last = S.last
        AuctionHouseFrame:Hide()
        fire('AUCTION_HOUSE_CLOSED')
        now=last.at+300
        E.update(.01)
        assert(last.groups)
        now=last.at+301
        E.update(.01)
        assert(not last.groups and not last.checkedGroups)
        for i=1,5 do E.update(.01) end
        assert(not S.stepDue())
        """)

    def test_house_quick_check_and_sniper_wake_on_their_own_deadlines(self):
        run(START + """
        enableBrowse(50)
        fullScan()
        now = D.listAt + D.QUICK_AGE - 1
        assert(not D.stepDue(true))
        now=now+1
        assert(D.stepDue(true))
        E.update(.01)
        assert(D.pre and D.pre.quick)
        browseAnswer()
        E.update(.01)
        F.db.settings.sniper=true
        F.Sniper.nextRound, F.Sniper.lastKeys=GetTime()+.25, GetTime()
        E.update(.01)
        assert(not F.Sniper.query)
        now=now+.25
        E.update(.01)
        assert(F.Sniper.query,'the next round is due before the one-second key check')
        """)
