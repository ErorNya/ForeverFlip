"""The saved trace: events, searches with what held them back, Check all batches and their stalls."""

import unittest

from test_addon import SETUP, run

TRACE = SETUP + '''local F=ForeverFlip
local D,Log=F.Deals,F.Log
fullScan()
Log.clearTrace()
local function has(pattern)
    for _, line in ipairs(F.db.trace or {}) do
        if line:find(pattern) then return line end
    end
end
'''


class TraceTests(unittest.TestCase):
    def test_a_check_all_is_traced_from_start_to_end_with_its_times(self):
        run(TRACE + '''assert(D.startBatch('sell',{'c:10','i:30'},false)==2)
        for _=1,2 do
            if not D.search then run(0.5) end
            answer()
        end
        assert(has('batch%.start sell 2 items'),'batch start')
        assert(has('search%.start c:10 source manual'),'search start')
        assert(has('search%.end c:10 [%d%.]+s complete'),'search end')
        assert(has('batch%.item i:30 2/2 ok'),'item done')
        assert(has('batch%.end sell 2 items in'),'batch end')
        assert(F.db.traceStats['search.batch.s'].n==2,'search time counted')
        assert(F.db.traceStats['batch.sell.s'].n==1,'batch time counted')''')

    def test_a_stuck_batch_says_what_holds_it(self):
        run(TRACE + '''throttleReady=false
        assert(D.startBatch('sell',{'c:10','i:30'},false)==2)
        run(D.STALL_TRACE+1)
        local stall=has('batch%.stall')
        assert(stall and stall:find('sell 0/2') and stall:find('search c:10') and stall:find('queue 1 head i:30'),stall)
        answer()
        local done=has('search%.end c:10')
        assert(done and done:find('sent 1'),done)''')

    def test_the_time_a_request_is_held_is_counted_by_reason(self):
        run(TRACE + '''F.Trade.busy=function() return true end
        assert(D.enqueue('c:10',function() end))
        run(3)
        assert(has('search%.held c:10 trade_busy'),'the reason it waits')
        F.Trade.busy=function() return false end
        run(0.1);answer()
        assert(F.db.traceStats['wait.trade_busy.s'].total>=2.9,'time held counted')
        local done=has('search%.end c:10')
        assert(done and done:find('waited: trade_busy'),done)''')

    def test_slow_searches_are_kept_slowest_first(self):
        run(TRACE + '''Log.slow(6000,'c:10','a');Log.slow(9000,'i:30','b');Log.slow(7000,'c:10','c')
        local s=F.db.traceSlow
        assert(#s==3 and s[1].ms==9000 and s[3].ms==6000)
        Log.SLOW_KEEP=2;Log.slow(1000,'c:10','d');assert(#F.db.traceSlow==3,'too fast for a full list')
        Log.slow(8000,'c:10','e');assert(#F.db.traceSlow==2 and F.db.traceSlow[2].ms==8000)''')

    def test_events_and_messages_are_traced_and_repeats_counted(self):
        run(TRACE + '''F.db.settings.dev=true
        fire('AUCTION_HOUSE_THROTTLED_SYSTEM_READY')
        fire('AUCTION_HOUSE_THROTTLED_SYSTEM_READY')
        local line=has('event AUCTION_HOUSE_THROTTLED_SYSTEM_READY')
        assert(line and line:find('%(x2%)'),line)
        fire('CHAT_MSG_SYSTEM','private text')
        assert(has('event CHAT_MSG_SYSTEM') and not has('private text'),'chat text stays out')
        Log.add('scan','hello');assert(has('log%.scan hello'))''')

    def test_events_that_come_by_the_thousand_are_counted_on_one_line(self):
        run(TRACE + '''F.db.settings.dev=true
        local before=#F.db.trace
        for i=1,3000 do
            fire('ITEM_KEY_ITEM_INFO_RECEIVED', i)
            fire('ITEM_DATA_LOAD_RESULT', i, i % 1000 ~= 0)
        end
        fire('REPLICATE_ITEM_LIST_UPDATE')
        fire('CHAT_MSG_ADDON','ForeverFlip','text')
        assert(#F.db.trace==before, 'nothing written while they come')
        fire('AUCTION_HOUSE_THROTTLED_SYSTEM_READY')
        assert(has('event ITEM_DATA_LOAD_RESULT 3000 items, 3 failed, ITEM_KEY_ITEM_INFO_RECEIVED x3000, '
            ..'REPLICATE_ITEM_LIST_UPDATE x1, CHAT_MSG_ADDON x1'))
        assert(#F.db.trace==before+2, 'one line for them, one for the next event')
        fire('ITEM_KEY_ITEM_INFO_RECEIVED', 1)
        now=now+F.Engine.COUNTED_EVERY
        fire('ITEM_KEY_ITEM_INFO_RECEIVED', 2)
        assert(has('ITEM_KEY_ITEM_INFO_RECEIVED x2$'), 'written after a few seconds without another event')''')

    def test_the_trace_is_bounded_and_can_be_turned_off(self):
        run(TRACE + '''Log.TRACE_KEEP=50
        for i=1,120 do Log.trace('x','%d',i) end
        assert(#F.db.trace<=50 and F.db.trace[#F.db.trace]:find('x 120'))
        local out=Log.traceCommand('off');assert(F.db.settings.trace==false,out[1])
        Log.trace('y');assert(not has(' y$'),'off writes nothing')
        Log.traceCommand('on');assert(F.db.settings.trace==nil)
        Log.traceCommand('clear');assert(#F.db.trace==0)''')

    def test_a_full_trace_is_not_copied_for_every_new_line(self):
        run(TRACE + '''Log.TRACE_KEEP=50
        for i=1,51 do Log.trace('x','%d',i) end
        local list=F.db.trace
        assert(#list==45 and list[45]:find('x 51'),#list)
        Log.trace('x','52');assert(F.db.trace==list and #list==46,'appended in place')''')

    def test_slash_command_shows_times_slowest_and_last_lines(self):
        run(TRACE + '''Log.stat('search.batch.s',2);Log.slow(6000,'c:10','why')
        Log.trace('hello')
        printed={}
        SlashCmdList.FOREVERFLIP('trace'); printed={F.UI.exportFrame.box:GetText()}
        local all=table.concat(printed,'\\n')
        assert(all:find('search%.batch%.s: 1 times') and all:find('6000 ms') and all:find('hello'),all)''')

    def test_events_wait_for_dev_mode_and_dev_traces_clicks_and_pages(self):
        run(TRACE + '''fire('AUCTION_HOUSE_THROTTLED_SYSTEM_READY')
        assert(not has('event '),'events only in DEV mode')
        printed={}
        SlashCmdList.FOREVERFLIP('dev')
        assert(F.db.settings.dev==true,'dev on');assert(table.concat(printed):find('DEV mode on'),table.concat(printed))
        fire('AUCTION_HOUSE_THROTTLED_SYSTEM_READY');assert(has('event AUCTION'))
        AuctionHouseFrame:Show(); fire('AUCTION_HOUSE_SHOW'); F.UI.show('settings:messages')
        assert(has('show settings:messages'))
        assert(F.UI.devBox:GetChecked() and F.UI.traceBox:GetChecked(),'boxes')
        F.UI.traceClearButton:Click()
        assert(has('action click Clear trace'),'a click and its time')
        F.UI.devBox:SetChecked(false);F.UI.devBox:Click()
        assert(F.db.settings.dev==nil and not F.Log.dev(),'dev off')
        F.UI.traceBox:SetChecked(false);F.UI.traceBox:Click()
        assert(F.db.settings.trace==false and not F.Log.tracing(),'trace off')
        assert(not printed[#printed+1])''')

    def test_dev_separates_frame_gaps_from_rendering_and_events(self):
        run(TRACE+'''
        Log.setDev(true)
        local ms=0
        Log.ms=function() ms=ms+14 return ms end
        F.UI.show('deals')
        F.frame.scripts.OnEvent(F.frame,'AUCTION_HOUSE_THROTTLED_SYSTEM_READY')
        F.Engine.update(.12)
        F.Engine.update(.12)
        assert(has('ui%.time deals switch') and has('ui%.time deals page'))
        assert(has('event%.slow AUCTION_HOUSE_THROTTLED_SYSTEM_READY'))
        assert(has('frame%.gap 120') and F.db.traceStats['frame.gap.ms'].n==2)
        assert(F.db.traceStats['ui.switch.deals.ms'] and F.db.traceStats['ui.toolbar.ms'])
        Log.setDev(false)
        F.Engine.update(.12)
        assert(F.db.traceStats['frame.gap.ms'].n==2)
        ''')

    def test_closing_with_an_unsent_queue_releases_callbacks_without_fake_search_failures(self):
        run(TRACE+'''
        throttleReady=false
        local keys,done={},0
        F.Scan.notListed=function() return false end
        for i=1,300 do keys[i]='c:'..(i+300) end
        D.startBatch('crafting',keys,false)
        D.enqueue(keys[1],function(k,rows,complete)
            assert(not rows and not complete)
            done=done+1
        end)
        D.clear()
        assert(done==1 and not D.pending() and not D.batch)
        assert(has('search%.cancel') and not has('search%.end') and not has('batch%.item'))
        assert(not F.db.traceStats or not F.db.traceStats['search.batch.s'])
        ''')

    def test_dev_times_each_action_until_the_window_draws_it_with_its_memory(self):
        run(TRACE + '''Log.setDev(true)
        local ms, kb = 0, 1000
        Log.ms=function() return ms end
        Log.kb=function() return kb end
        Log.action('click Buy (3)', function() ms=ms+20; kb=kb+40 end)
        assert(has('action click Buy %(3%) 20 ms, 40 KB'), 'handler time and memory')
        local s=F.db.traceStats['action.click Buy (#).ms']
        assert(s and s.n==1 and s.total==20 and s.kb==40, 'counted under its words without numbers')
        ms, kb = ms+30, kb+10
        Log.settle(true)
        assert(not has('action%.drawn'), 'waits while the window still has a repaint')
        Log.settle(false)
        assert(has('action%.drawn click Buy %(3%) 50 ms until drawn %(20 ms in its handler%), 50 KB'))
        assert(F.db.traceStats['action.click Buy (#).drawn.ms'].total==50)
        Log.action('click Buy (4)', function() kb=kb-500 end)
        assert(F.db.traceStats['action.click Buy (#).ms'].n==2, 'same kind')
        assert(F.db.traceStats['action.click Buy (#).ms'].kb==40, 'a collection in between counts nothing')''')

    def test_dev_counts_every_event_and_frame_part_with_its_memory(self):
        run(TRACE + '''Log.setDev(true)
        assert(D.enqueue('c:10'), 'a search is active on the measured frame')
        local kb=0
        Log.kb=function() kb=kb+3 return kb end
        F.frame.scripts.OnEvent(F.frame,'AUCTION_HOUSE_THROTTLED_SYSTEM_READY')
        assert(F.db.traceStats['event.AUCTION_HOUSE_THROTTLED_SYSTEM_READY.ms'].kb==3, 'a quick event counts too')
        F.frame.scripts.OnUpdate(F.frame, 0.016)
        assert(F.db.traceStats['frame.update.ms'].kb and F.db.traceStats['part.Deals.step.ms'].kb==3)''')

    def test_load_report_reads_the_game_profiler_and_lists_processes(self):
        run(TRACE + '''Log.setDev(true)
        local updated=false
        UpdateAddOnMemoryUsage=function() updated=true end
        GetAddOnMemoryUsage=function(name) assert(name=='ForeverFlip', name) return 20480 end
        Enum.AddOnProfilerMetric={ RecentAverageTime=1, SessionAverageTime=0, PeakTime=4,
            CountTimeOver5Ms=6, CountTimeOver10Ms=7, CountTimeOver50Ms=8, CountTimeOver100Ms=9 }
        C_AddOnProfiler={ IsEnabled=function() return true end,
            GetAddOnMetric=function(name, m) return ({[1]=0.5,[0]=0.25,[4]=120,[6]=12,[7]=4,[8]=1,[9]=0})[m] end,
            GetOverallMetric=function() return 2 end }
        Log.stat('part.Deals.step.ms', 30, 900)
        Log.stat('event.BAG_UPDATE.ms', 5, 2000)
        printed={}
        SlashCmdList.FOREVERFLIP('trace load'); printed={F.UI.exportFrame.box:GetText()}
        local all=table.concat(printed,'\\n')
        assert(updated and all:find('memory: 20.0 MB',1,true), all)
        assert(all:find('0.50 ms a frame lately (25% of all addons)',1,true) and all:find('120 ms',1,true), all)
        assert(all:find('12 / 4 / 1 / 0',1,true), all)
        local byKb=all:find('Processes by memory allocated')
        assert(all:find('event.BAG_UPDATE.ms',byKb,true) < all:find('part.Deals.step.ms',byKb,true), 'most memory first')
        C_AddOnProfiler=nil
        printed={}
        SlashCmdList.FOREVERFLIP('trace load'); printed={F.UI.exportFrame.box:GetText()}
        assert(table.concat(printed):find('profiler does not answer'), table.concat(printed))
        Log.sampleLoad(1000)
        assert(has('load memory 20480 KB %(first%)'))
        Log.sampleLoad(1010)
        GetAddOnMemoryUsage=function() return 21480 end
        Log.sampleLoad(1031)
        assert(has('load memory 21480 KB %(%+1000%)'))''')

    def test_game_fps_is_sampled_before_memory_and_shown_in_both_reports(self):
        run(TRACE + """local calls, refreshed = 0, false
        GetFramerate=function() calls=calls+1; return refreshed and 20 or 122.375 end
        UpdateAddOnMemoryUsage=function() refreshed=true end
        GetAddOnMemoryUsage=function() return 4096 end
        for _,cmd in ipairs({'trace cpu','trace load'}) do
            refreshed=false
            SlashCmdList.FOREVERFLIP(cmd)
            local text=F.UI.exportFrame.box:GetText()
            assert(text:find('Game frame rate now: 122.4 FPS.',1,true),text)
            assert(text:find('Forever Flip memory: 4.0 MB',1,true),text)
        end
        refreshed=false
        F.Locale.apply('uk')
        assert(table.concat(Log.cpuLines()):find('122.4 кадр/с',1,true))
        Log.setDev(true)
        refreshed=false
        local before=calls
        Log.sampleLoad(1000)
        Log.sampleLoad(1010)
        assert(calls==before+1 and has('game 122%.4 FPS'), 'one sample per interval')
        """)

    def test_an_unavailable_game_frame_rate_leaves_the_report_usable(self):
        run(TRACE + """GetFramerate=nil
        assert(Log.load().fps==nil)
        GetFramerate=function() error('unavailable') end
        assert(Log.load().fps==nil)
        issecretvalue=function(x) return x==99 end
        for _,v in ipairs({0,-1,'bad',0/0,math.huge,99}) do
            GetFramerate=function() return v end
            assert(Log.load().fps==nil)
        end
        assert(not table.concat(Log.cpuLines()):find('Game frame rate',1,true))
        """)

    def test_background_load_sampling_defers_the_expensive_refresh_while_busy(self):
        run(TRACE + """Log.setDev(true)
        local updated=false
        UpdateAddOnMemoryUsage=function() updated=true end
        GetAddOnMemoryUsage=function() return 20480 end
        local importing=F.Raw.importing
        F.Raw.importing=function() return true end
        Log.sampleLoad(1000)
        assert(not updated and Log.loadDeferred, 'memory refresh waits while a community import is active')
        F.Raw.importing=importing
        Log.sampleLoad(1031)
        assert(updated and not Log.loadDeferred and has('load memory 20480 KB %(first%)'))
        """)

    def test_the_player_actions_report_lists_clicks_and_page_changes(self):
        run(TRACE + '''Log.setDev(true)
        AuctionHouseFrame:Show(); fire('AUCTION_HOUSE_SHOW')
        F.UI.show('settings:developer')
        F.UI.traceClearButton:Click()
        F.Engine.update(0.016)
        local text=table.concat(Log.traceCommand('actions'),'\\n')
        assert(text:find('action click Clear trace') and text:find('Slowest actions'), text)
        assert(F.UI.loadButton and F.UI.actionsButton, 'buttons in Settings > Developer')''')

    def test_each_load_sample_says_what_the_last_seconds_went_on(self):
        run(TRACE + '''Log.setDev(true)
        GetAddOnMemoryUsage=function() return 20480 end
        Log.stat('part.Deals.step.ms', 500, 100)
        Log.sampleLoad(1000)
        assert(not has('load%.window'), 'the first sample only sets the base')
        Log.stat('frame.update.ms', 30, 600)
        Log.stat('frame.update.ms', 30, 600)
        Log.stat('part.Data.repack.ms', 4, 900)
        Log.stat('part.UI.refresh.ms', 40, 50)
        Log.stat('action.click Buy (#).drawn.ms', 999, 999)
        Log.stat('records.Raw.step', 120)
        Log.sampleLoad(1031)
        assert(has('load%.window frames 2, update 30%.00 ms and 600%.0 KB a frame'))
        local time=has('load%.window time ')
        assert(time:find('part.UI.refresh 40 ms (1x)',1,true) and time:find('part.Data.repack 4 ms',1,true), time)
        assert(not time:find('part.Deals.step',1,true), 'only what grew since the last sample')
        assert(not time:find('drawn',1,true) and not time:find('frame.update',1,true), time)
        local memory=has('load%.window memory ')
        assert(memory:find('part.Data.repack 900 KB') < memory:find('part.UI.refresh 50 KB'), memory)
        assert(has('load%.window work records%.Raw%.step 120'))
        Log.clearTrace()
        Log.stat('part.Deals.step.ms', 7, 1)
        Log.sampleLoad(1062)
        assert(has('load%.window time part%.Deals%.step 7 ms'), 'a cleared trace starts again from nothing')''')

    def test_dev_counts_record_reads_and_sale_chance_calculations(self):
        run(TRACE + '''Log.setDev(true)
        local H=F.Data.historyStats
        Log.action('click Deals', function() H.decoded=H.decoded+7; D.chanceComputed=D.chanceComputed+3 end)
        assert(has('action click Deals %d+ ms, %d+ KB, 7 records read back, 3 Sale chance worked out'))
        assert(F.db.traceStats['records.action.click Deals'].total==7)
        assert(F.db.traceStats['saleChance.action.click Deals'].total==3)
        local d0,p0,s0=Log.work()
        assert(Log.workSince('part.X', d0, p0, s0)=='', 'no work, no words')
        H.packed=H.packed+2
        assert(Log.workSince('part.X', d0, p0, s0)==', 2 records packed')
        F.UI.show('deals')
        local saleChance=D.chanceComputed
        F.UI.refresh()
        assert(D.chanceComputed>=saleChance)
        local text=table.concat(Log.traceCommand('load'),'\\n')
        assert(text:find('Item records read back, by process',1,true) and text:find('records.action.click Deals',1,true), text)''')

    def test_window_stages_record_their_memory(self):
        run(TRACE + '''Log.setDev(true)
        local kb=1000
        Log.kb=function() kb=kb+25 return kb end
        F.UI.show('deals')
        assert(has('ui%.time deals switch [%d%.]+ ms, %d+ KB, '), 'the switch with its memory')
        assert(F.db.traceStats['ui.switch.deals.ms'].kb > 0 and F.db.traceStats['ui.page.deals.ms'].kb)''')

    def test_a_tooltip_worked_out_anew_is_timed(self):
        run(TRACE + '''GameTooltip.GetItem=function() return 'Linen Cloth',link(10) end
        local function hover() tooltipCalls[1](GameTooltip,{id=10,hyperlink=link(10)}) end
        hover()
        assert(not (F.db.traceStats or {})['tooltip.ms'],'only in DEV mode')
        Log.setDev(true);F.Engine.changed();now=now+10
        hover();hover()
        local s=F.db.traceStats['tooltip.ms']
        assert(s and s.n==1,'the second one was still kept')''')

    def test_the_memory_report_counts_open_and_packed_records(self):
        run(TRACE + '''Log.setDev(true)
        local m=F.Data.market(F.db,F.Engine.scope())
        m.history['c:9001']={days={{d=20000,m=5,min=4,n=1},{d=20001,m=6,min=5,n=1}}}
        m.history['c:9002']={days={{d=20000,m=5,min=4,n=1}}}
        F.Data.packHistory(m.history['c:9002'])
        local c
        for _, x in ipairs(F.Data.census(F.db)) do if x.scope==F.Engine.scope() then c=x end end
        assert(c and c.items>=2 and c.open>=1 and c.dayRows>=2 and c.items-c.open>=1, c and c.open)
        local before=rawget(m.history['c:9002'],'days')
        printed={}
        SlashCmdList.FOREVERFLIP('trace memory'); printed={F.UI.exportFrame.box:GetText()}
        local all=table.concat(printed,'\\n')
        assert(all:find('Item records in memory',1,true) and all:find(F.Engine.scope()..': ',1,true), all)
        assert(all:find('Deals listed',1,true), all)
        assert(rawget(m.history['c:9002'],'days')==before, 'counting opens nothing')
        Log.traceCensus('test')
        assert(has('census test '..F.Engine.scope():gsub('%p','%%%0')..': %d+ items'))''')

    def test_the_logout_times_each_step(self):
        run(TRACE + '''Log.setDev(true)
        fire('PLAYER_LOGOUT')
        assert(has('logout%.step Scan%.save %d+ ms'))
        assert(has('logout%.step Data%.chunkHistories %d+ ms'))
        assert(has('logout%.step Data%.fitSave %d+ ms %(packing %d+ ms, counting %d+ ms%), %d+ constants, 0 items and 0 backups dropped'))
        assert(has('census logout '))''')

    def test_the_shared_import_says_what_it_merged_and_why(self):
        run(TRACE + '''local R,S=F.Raw,F.Share
        local scope=F.Engine.scope()
        local function scan(at)
            local items={}
            for id=1,20 do items[#items+1]='c:'..id..','..S.enc(100+id)..','..S.enc(90+id)..',5' end
            return 'FF1|'..scope..'|'..S.enc(at)..'|'..table.concat(items,';')
        end
        ForeverFlipShared={ generated=now, scans={ scan(now-600) } }
        F.db.settings.shareReceive=true
        F.db.sharedSeen=nil; F.db.communitySignature=nil
        R.startImport()
        while R.job do R.step() end
        assert(has('import%.scan '..scope:gsub('%p','%%%0')..' community [%d%-: ]+: whole scan, %d+ of 20 items merged'))
        assert(has('import%.end done: %d+ frames, %d+ ms in them, %d+ records read back'))
        R.startImport()
        while R.job do R.step() end
        assert(has('merged at an earlier login'), 'the second login skips it and says so')''')

    def test_a_slow_action_is_traced_even_without_dev(self):
        run(TRACE + '''local t=0
        Log.ms=function() return t end
        Log.action('slow thing',function() t=t+200 end)
        Log.action('quick thing',function() t=t+1 end)
        assert(has('slowaction slow thing 200 ms') and not has('quick thing'))
        assert(F.db.traceStats['slowaction.ms'].max==200)''')

    def test_a_check_whose_answer_is_lost_gives_it_up_and_finishes(self):
        run(TRACE + '''local calls=0
        assert(D.startBatch('sell',{'c:10','i:30'},function(key,complete)
            calls=calls+1
            if key=='c:10' then complete(key,{},true) end
            return true
        end)==2)
        run(D.STALL_GIVEUP-1);assert(D.batch.active,'not yet')
        run(2)
        assert(has('batch%.giveup i:30 lost'),'traced')
        run(1)
        local done,total,active=D.batchProgress('sell')
        assert(done==2 and total==2 and not active,done..' '..tostring(active))''')

    def test_a_queued_search_held_for_good_is_given_up_with_its_reason(self):
        run(TRACE + '''local hold=true
        local refuse=F.AH.ready
        F.AH.ready=function(peek) if hold then return false end return refuse(peek) end
        F.AH.available=function() return not hold end
        assert(D.startBatch('sell',{'c:10'},false)==1)
        for _=1,4 do run(D.STALL_GIVEUP/2); if D.search then answer() end end
        local line=has('batch%.giveup c:10')
        assert(line,'given up')
        assert(not D.batch.active,'the batch ended')''')

    def test_a_purchase_or_post_is_not_a_stall(self):
        run(TRACE + '''assert(D.startBatch('sell',{'i:30'},function() return true end)==1)
        F.Trade.busy=function() return true end
        run(D.STALL_GIVEUP*2)
        assert(D.batch.active and not has('batch%.giveup'),'buying holds it on purpose')
        F.Trade.busy=function() return false end
        run(D.STALL_GIVEUP+1)
        assert(not D.batch.active and has('batch%.giveup i:30 lost'))''')


class CpuReportTests(unittest.TestCase):
    def test_trace_reports_open_a_window_to_copy_and_short_answers_stay_in_the_chat(self):
        run(TRACE + '''for _, arg in ipairs({'trace','trace slow','trace cpu','trace load','trace stats'}) do
            if F.UI.exportFrame then F.UI.exportFrame:Hide() end
            printed={}
            SlashCmdList.FOREVERFLIP(arg)
            assert(F.UI.exportFrame:IsShown(), arg..' opens the window')
            assert(#F.UI.exportFrame.box:GetText()>20, arg)
            assert(#printed==0, arg..' prints nothing to the chat')
        end
        F.UI.exportFrame:Hide()
        printed={}
        SlashCmdList.FOREVERFLIP('trace clear')
        assert(not F.UI.exportFrame:IsShown() and #printed>0,'a one-line answer stays in the chat')''')

    def test_cpu_report_names_the_parts_events_and_heavy_frames(self):
        run(TRACE + '''Log.cpuReset()
        Log.frameStart()
        Log.cpuNote('part','Scan.step',40);Log.cpuNote('part','UI.refresh',9);Log.cpuNote('part','Trade.step',0.2)
        Log.cpuNote('event','BAG_UPDATE',3)
        Log.frameEnd(52)
        Log.frameStart();Log.cpuNote('part','UI.refresh',2);Log.frameEnd(5)
        local text=table.concat(Log.traceCommand('cpu'),'\\n')
        assert(text:find('Frame update: 2 frames',1,true) and text:find('50 / 100 ms: 1 / 1 / 1 / 0',1,true) or text:find('1 / 1 / 1 / 0',1,true), text)
        assert(text:find('Scan.step: 1 times, 40 ms in all',1,true), text)
        assert(text:find('UI.refresh: 2 times, 11 ms in all',1,true), text)
        assert(text:find('BAG_UPDATE',1,true), text)
        local heavy=text:find('52 ms: Scan.step 40 ms, UI.refresh 9 ms',1,true)
        assert(heavy, text)
        assert(not text:find('Trade.step 0',1,true),'parts under a millisecond are left out of a frame')
        assert(has('heavyframe 52 ms: Scan.step 40 ms'),'saved for after a reload')
        Log.clearTrace()
        assert(not table.concat(Log.traceCommand('cpu'),'\\n'):find('Scan.step',1,true),'clear resets the ledger')''')

    def test_the_parts_of_the_frame_update_are_counted_without_dev_mode(self):
        run(TRACE + '''assert(not Log.dev())
        Log.cpuReset()
        run(0.2)
        local text=table.concat(Log.traceCommand('cpu'),'\\n')
        assert(text:find('Trade.step: ',1,true) and text:find('AH.pump: ',1,true), text)''')

    def test_other_addons_are_ranked_by_the_game_profiler(self):
        run(TRACE + '''Enum.AddOnProfilerMetric={PeakTime=4,SessionAverageTime=0}
        C_AddOnProfiler={IsEnabled=function() return true end,
            GetTopKAddOnsForMetric=function(m,k) return {{addOnName='Platynator',metricValue=7.5},{addOnName='ForeverFlip',metricValue=3}} end}
        local text=table.concat(Log.traceCommand('cpu'),'\\n')
        assert(text:find('Platynator 7.5',1,true), text)
        C_AddOnProfiler=nil
        assert(F.Compat.topAddons('PeakTime',5)==nil,'no profiler, no ranking')''')


if __name__ == '__main__':
    unittest.main()
