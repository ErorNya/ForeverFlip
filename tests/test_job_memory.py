"""Memory diagnostics must leave the price packs and saved histories untouched."""

import unittest

from test_addon import QUIET_SETUP, run


class JobMemoryTests(unittest.TestCase):
    def test_packed_byte_counts_leave_every_field_closed(self):
        run(QUIET_SETUP + """
        local h = setmetatable({z='abc', dz='defg', wz='12', sz='xyz'}, {
            __index=function() error('census tried to open a history') end,
        })
        local m = {history={a=h, b={}, c={days={{d=1}}, sales={}}}, hz={'abc'}, hz2={'newer'}}
        local c = F.Data.census({markets={test=m}})[1]
        assert(c.items==3 and c.open==1 and c.dayRows==1 and c.packedDays==1 and c.cold==1)
        assert(c.coldBytes==3 and c.dayBytes==4 and c.warmBytes==2 and c.scanBytes==3)
        assert(c.chunks==2 and c.chunkBytes==8 and c.packedBytes==20 and c.largest==5)
        """)

    def test_live_import_and_unread_counts_are_local_to_the_session(self):
        run(QUIET_SETUP + """
        local Log = F.Log
        F.Raw.job = {phase='merge', current=2, total=3}
        ForeverFlipShared={scans={'abc','de',false}, sales={home='fghi',other=false}}
        F.Scan.job={state='recovering',waitLeft=4,recoverRows={1,2,3},recoverRowAt=2,unread={[99]=true}}
        F.Sniper.quick={pending={[2]={a={},b={}},[3]={c={}}}}
        F.Deals.batch={resolving={left=2,count=12,cursor=9}}
        local function report() return table.concat(Log.memoryLines(), ' ') end
        assert(report():find('Merging prices. Scan 2 of 3.',1,true))
        assert(not report():find('scan bytes',1,true))
        Log.setDev(true)
        local text = report()
        assert(text:find('5 scan bytes, 4 sales bytes',1,true),text)
        assert(text:find('Full scan: 6 rows waiting, 1 unread items.',1,true),text)
        assert(text:find('Quick scan: 3 rows waiting. Check all: 6 unresolved items.',1,true),text)
        assert(ForeverFlipShared.scans[1]=='abc' and ForeverFlipShared.sales.home=='fghi')
        for _, name in ipairs({'scan','decode','merge','sales','pack'}) do
            F.Raw.job.phase=name
            assert(F.Locale.uk[Log.jobPhase('Raw.step')])
        end
        for _, name in ipairs({'waiting','reading','recovering','unread','finishing'}) do
            F.Scan.job.state=name
            assert(F.Locale.uk[Log.jobPhase('Scan.step')])
        end
        assert(report():find('Full scan: 0 rows waiting, 1 unread items.',1,true))
        F.Raw.job = nil
        assert(not report():find('Scan 2 of 3',1,true))
        """)

    def test_per_step_budget_and_peak_use_the_phase_at_entry_and_reset(self):
        run(QUIET_SETUP + """
        local Log = F.Log
        F.Engine.update(.01)
        assert(not next(Log.jobs))
        Log.setDev(true)
        Log.clearTrace()
        F.Raw.job={phase='decode',current=1,total=1,resume=function() F.Raw.job.phase='merge' end}
        F.Engine.update(.01)
        assert(Log.jobs['Reading price packs'].calls==1 and not Log.jobs['Merging prices'])
        Log.jobSlice('Merging prices',1,5,50,2048,4)
        Log.jobSlice('Merging prices',6,9,512,1024,4)
        local s=Log.jobs['Merging prices']
        assert(s.calls==2 and s.ms==7 and s.slowest==4 and s.late==4 and s.peak==2048)
        assert(not F.db.jobs)
        printed={}
        SlashCmdList.FOREVERFLIP('memory'); printed={F.UI.exportFrame.box:GetText()}
        local text=table.concat(printed,' ')
        assert(text:find('Merging prices: 2 steps, 7.0 ms total',1,true),text)
        assert(text:find('2.0 MiB',1,true),text)
        Log.clearTrace()
        assert(not next(Log.jobs))
        """)

    def test_dense_saved_logs_keep_order_when_many_entries_arrive_at_once(self):
        run(QUIET_SETUP + """
        for _, n in ipairs({0, 1, 39, 40, 41, 42, 1000}) do
            local list={}
            for i=1,n do list[i]=i end
            F.Util.keepNewest(list,40)
            assert(#list==math.min(40,n))
            for i,v in ipairs(list) do assert(v==n-#list+i) end
        end
        local h, counts, lots = {}, {}, {}
        for i=1,130 do counts[i]=3 lots[i]=1 end
        local expected={}
        for p in pairs(counts) do
            expected[#expected+1]=now..':'..p..':1:l'
            expected[#expected+1]=now..':'..p..':2:p'
        end
        F.Market.recordSales(h,counts,3600,now,lots)
        assert(#h.sales.log==30)
        for i,v in ipairs(h.sales.log) do assert(v==expected[#expected-30+i]) end
        for i=1,20 do F.Market.recordSales(h,{[1]=i},3600,now+i) end
        assert(#h.sales.rates==12 and #h.sales.log==30)
        for i,v in ipairs(h.sales.rates) do assert(v==8+i) end
        """)

    def test_owned_checks_leave_a_rejected_request_at_the_head(self):
        run(QUIET_SETUP + """
        local D,T=F.Deals,F.Trade
        T.checkQueue={'i:30','c:10','c:40'}
        local seen={}
        D.enqueue=function(key) seen[#seen+1]=key return #seen~=2 end
        T.stepChecks()
        assert(not D.pending('i:30') and D.pending('c:10') and D.pending('c:40'))
        T.stepChecks()
        assert(D.pending('c:10') and D.pending())
        T.stepChecks()
        T.stepChecks()
        assert(table.concat(seen,',')=='i:30,c:10,c:10,c:40')
        assert(#T.checkQueue==0 and not D.pending())
        T.checkQueue={'i:30'}
        D.enqueue=function() T.checkQueue={'c:10'} return true end
        T.stepChecks()
        assert(D.pending('c:10'))
        """)
