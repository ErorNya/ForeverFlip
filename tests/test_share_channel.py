"""Review fixes in Share.lua: pacing and the client's throttle, receiving, the realm channel, trust."""

import unittest

from test_addon import SETUP, run

SHARE = SETUP + '''local F = ForeverFlip
local Sh = F.Share
sentMessages = {}
C_ChatInfo = { RegisterAddonMessagePrefix = function() end,
    SendAddonMessage = function(prefix, text, channel, target)
        sentMessages[#sentMessages + 1] = { prefix, text, channel, target } end }
function IsInGuild() return true end
function IsInGroup() return true end
local function joined() function GetChannelName(name) return name == 'ForeverFlipPrices' and 5 or 0 end end
local function sent(kind)
    for _, m in ipairs(sentMessages) do if m[2]:sub(1, #kind) == kind then return m end end
end
local function data()
    local n = 0
    for _, m in ipairs(sentMessages) do if m[2]:sub(1, 1) ~= '!' then n = n + 1 end end
    return n
end
-- `count` items of the house with a record for each of the last `days` days.
local function addHistory(count, days)
    local history = F.Data.market(F.db, F.Engine.scope()).history
    local day = math.floor(now / 86400)
    for i = 1, count do
        local h = { days = {} }
        for o = days - 1, 0, -1 do
            h.days[#h.days + 1] = { d = day - o, min = 120000 + i, m = 150000 + i, n = 40, s = 3 }
        end
        history['c:' .. (2000 + i)] = h
    end
end
local function request(who)
    Sh.onMessage(Sh.PREFIX, '!R|Me|' .. F.Engine.scope() .. '|' .. Sh.enc(F.Scan.last.at), 'CHANNEL', who)
end
'''


class SendingTests(unittest.TestCase):
    def test_sending_a_large_scan_keeps_one_cursor_per_destination(self):
        run(SHARE + '''local total=Sh.MAX_PARTS
        local scan={at=now,items=10000,total=total,text=string.rep('x',Sh.CHUNK*total)}
        Sh.build=function() return scan end
        assert(Sh.send('GUILD') and Sh.send('WHISPER','Friend'))
        assert(#Sh.outbox==2 and Sh.messagesLeft()==2*total)
        assert(Sh.outbox[1].text==scan.text and Sh.outbox[2].text==scan.text)
        local attempts={}
        C_ChatInfo.SendAddonMessage=function(_,text,channel,target)
            attempts[#attempts+1]={text,channel,target}
            if #attempts==1 then return 3 end
            if #attempts==4 then return 9 end
            return 0
        end
        Sh.step(now)
        assert(Sh.messagesLeft()==2*total)
        joined()
        assert(Sh.control('H',F.Engine.scope(),now))
        assert(Sh.messagesLeft()==2*total+1)
        for i=1,4 do Sh.step(now+i*Sh.PACE) end
        assert(attempts[2][1]:sub(1,2)=='!H' and attempts[1][1]==attempts[3][1])
        assert(attempts[4][1]:find(':2:') and attempts[4][2]=='GUILD')
        assert(attempts[5][1]:find(':1:') and attempts[5][2]=='WHISPER' and attempts[5][3]=='Friend')
        local left,items=Sh.messagesLeft()
        assert(left==total-1 and items==10000 and #Sh.outbox==1)''')

    def test_each_destination_sends_the_scan_it_queued_even_after_a_rebuild(self):
        run(SHARE + '''local scan={at=now,items=3,total=2,text=string.rep('a',Sh.CHUNK)..'tail'}
        Sh.build=function() return scan end
        assert(Sh.send('GUILD'))
        scan={at=now+1,items=4,total=1,text='next'}
        assert(Sh.send('PARTY'))
        local left,n=Sh.messagesLeft()
        assert(left==3 and n==3)
        for i=0,2 do Sh.step(now+i*Sh.PACE) end
        assert(sentMessages[1][2]:match(':1:2:(.*)$')==string.rep('a',Sh.CHUNK))
        assert(sentMessages[2][2]:match(':2:2:(.*)$')=='tail')
        assert(sentMessages[3][2]:match(':1:1:(.*)$')=='next')
        assert(Sh.messagesLeft()==0 and #Sh.outbox==0)''')

    def test_snapshot_items_are_distinct_and_keep_their_fields(self):
        run(SHARE + '''fullScan()
        local market=F.Data.market(F.db,F.Engine.scope())
        local day=math.floor(F.Scan.last.at/86400)
        market.history={
            ['c:2001']={scan={at=F.Scan.last.at,market=101},units=7,days={{d=day,m=101,min=91,lm=101,lmin=91,n=7,s=2}}},
            ['c:2002']={scan={at=F.Scan.last.at,market=202},units=8,days={{d=day,m=202,min=181,lm=202,lmin=181,n=8,s=3}}},
        }
        local snap=Sh.snapshot(); assert(#snap.items==2,#snap.items)
        local first,second=snap.items[1],snap.items[2]
        assert(first~=second and first.key=='c:2001' and second.key=='c:2002', first.key..'/'..second.key)
        assert(first.m==101 and first.min==91 and first.n==7 and first.days[1].s==2, tostring(first.m)..'/'..tostring(first.min)..'/'..tostring(first.n)..'/'..tostring(first.days[1].s))
        assert(second.m==202 and second.min==181 and second.n==8 and second.days[1].s==3, tostring(second.m)..'/'..tostring(second.min)..'/'..tostring(second.n)..'/'..tostring(second.days[1].s))
        first.key='changed'; assert(second.key=='c:2002' and second.days[1].m==202)''')

    def test_build_stops_at_first_oversized_record_without_ordering_or_sending_a_prefix(self):
        run(SHARE + '''fullScan()
        local scope=F.Engine.scope()
        local market=F.Data.market(F.db,scope)
        market.history={}
        addHistory(2000,7)
        for _,h in pairs(market.history) do assert(F.Data.packHistory(h)) end
        local before=F.Data.historyStats.inPlace
        local oldSort=table.sort
        table.sort=function(rows,...) assert(#rows<2000); return oldSort(rows,...) end
        Sh.MAX_PARTS=1
        local built=Sh.build()
        table.sort=oldSort
        assert(built and not built.text and built.total>Sh.MAX_PARTS and built.items<5)
        assert(F.Data.historyStats.inPlace-before==built.items)
        local ok,why=Sh.send('GUILD')
        assert(not ok and why=='share_too_large' and not Sh.building and #Sh.outbox==0)
        assert(not Sh.built and not Sh.building)
        for _,h in pairs(market.history) do assert(h.dz and not rawget(h,'days')) end''')

    def test_payload_limit_includes_header_separators_and_escaped_bytes(self):
        run(SHARE + '''fullScan()
        local scope,day=F.Engine.scope(),math.floor(now/86400)
        local m=F.Data.market(F.db,scope)
        m.history={
            ["g:20:синій,меч|%"]={days={{d=day,m=900,min=700,n=2,s=3}}},
            ["c:5"]={days={{d=day-7,m=900},{d=day-2,m=8,n=500},{d=day-5,m=4}}},
            ["i:72"]={days={{d=day,m=10,min=2,cm=10,cmin=2,n=999}}},
            ["c:50"]={scan={at=F.Scan.last.at,market=90,low=80},units=1},
            ["g:30:#7"]={days={{d=day,m=71,min=65,lm=70,lmin=63,cm=72,cmin=65,n=10,s=4,ls=1,cs=4}}},
            ["c:23"]={days={{d=day-9,m=700,min=400}}},
        }
        local expected=Sh.encode(Sh.snapshot())
        assert(expected:find("%%2C") and expected:find("%%7C") and expected:find("%%25"))
        for _,h in pairs(m.history) do F.Data.packHistory(h) end
        assert(Sh.encode(Sh.snapshot())==expected)
        Sh.MAX_PARTS=1
        Sh.CHUNK=#expected
        local fit=Sh.build(true)
        assert(fit.text==expected and fit.total==1 and fit.items==4)
        Sh.CHUNK=Sh.CHUNK-1
        local over=Sh.build(true)
        assert(not over.text and over.total==2 and #Sh.outbox==0)
        assert(Sh.encode(Sh.snapshot())==expected)''')

    def test_build_budgets_the_history_walk_and_resumes_after_import(self):
        run(SHARE + '''fullScan()
        local scope=F.Engine.scope()
        local market=F.Data.market(F.db,scope)
        market.history={}
        addHistory(2000,1)
        market.history[false]={}
        local oldNext,oldPairs,count=next,pairs,0
        function next(t,k)
            if t==market.history then count=count+1 end
            return oldNext(t,k)
        end
        function pairs(t)
            if t==market.history then return next,t,nil end
            return oldPairs(t)
        end
        debugprofilestop=nil
        local calls=0
        assert(Sh.exportText(function() calls=calls+1 end)=='share_writing' and count==400,count)
        next,pairs=oldNext,oldPairs
        local first=Sh.building
        local incoming={}
        for i=1,2500 do incoming[i]={key='c:'..(5000+i),m=200,min=100,n=5} end
        assert(Sh.merge({scope=scope,at=now-1200,items=incoming},'Other','import')==2500)
        assert(first.restart)
        assert(not Sh.build() and Sh.building~=first)
        local cursor=Sh.building.cursor
        market.history[cursor]=nil
        local expected=Sh.encode(Sh.snapshot())
        local built=Sh.build(true)
        assert(calls==1 and built.text==expected and not Sh.building)
        assert(built.items==2000 or built.items==1999)''')

    def test_build_holds_history_only_while_the_async_job_is_alive(self):
        run(SHARE + '''fullScan(); addHistory(2000,1)
        debugprofilestop=nil
        assert(not Sh.build() and Sh.building)
        local first,history=Sh.building,Sh.building.history
        assert(F.Data.held(history),'history held during build')
        Sh.historyChanged(history)
        assert(not F.Data.held(history),'restart releases old hold')
        assert(not Sh.build() and Sh.building~=first)
        local current=Sh.building; history=current.history
        assert(F.Data.held(history))
        while not Sh.build() do end
        assert(not F.Data.held(history) and not Sh.building,'completion releases hold')
        Sh.building={history=history,hold=F.Data.acquire(history,'share-build')}
        F.Scan.last=nil; Sh.build()
        assert(not F.Data.held(history),'invalid job releases hold')''')

    def test_mixed_daily_records_stay_independent_across_build_slices(self):
        run(SHARE + '''fullScan()
        local market=F.Data.market(F.db,F.Engine.scope())
        addHistory(1000,7)
        for i=1,1000 do
            local h=market.history['c:'..(2000+i)]
            for n=7,1,-1 do
                if n>i%8 then h.days[n]=nil
                elseif i%5==1 then h.days[n].n=nil
                elseif i%5==2 then h.days[n].s=nil end
            end
        end
        local expected=Sh.encode(Sh.snapshot())
        for _,h in pairs(market.history) do F.Data.packHistory(h) end
        local built=Sh.build()
        assert(not built and Sh.building)
        while not built do built=Sh.build() end
        assert(built.text==expected and Sh.encode(Sh.snapshot())==expected)
        assert(built.total==math.ceil(#expected/Sh.CHUNK))''')

    def test_multi_frame_order_matches_export_with_different_key_collation(self):
        run(SHARE + '''fullScan()
        local m=F.Data.market(F.db,F.Engine.scope())
        local names={"синій меч","зброя","étoile","短劍","#1","x,|%","hache"}
        for id=1,130 do
            for _,name in ipairs(names) do
                m.history["g:"..id..":"..name]={scan={at=F.Scan.last.at,market=id*100}}
            end
        end
        local expected=Sh.encode(Sh.snapshot())
        for _,reverse in ipairs({false,true}) do
            local sort=table.sort
            local flipped=false
            table.sort=function(rows,cmp)
                if reverse and not flipped and #rows>0 and type(rows[1])=="string" then
                    flipped=true
                    return sort(rows,function(a,b) return b<a end)
                end
                return sort(rows,cmp)
            end
            local built=Sh.build()
            local slices=0
            while not built do
                if Sh.building.group then slices=slices+1 end
                built=Sh.build()
            end
            table.sort=sort
            assert((not reverse or flipped) and slices>0 and built.text==expected)
        end''')

    def test_the_pace_stays_within_the_clients_allowance(self):
        # V17-e: 10 messages per prefix, then one a second; more are refused with 3.
        run(SHARE + '''addHistory(150, 7); fullScan()
        local tokens, last, accepted, refused = 10, now, {}, 0
        C_ChatInfo.SendAddonMessage = function(prefix, text)
            tokens = math.min(10, tokens + (now - last)); last = now
            if tokens < 1 then refused = refused + 1; return 3 end
            tokens = tokens - 1; accepted[#accepted + 1] = text; return 0
        end
        assert(Sh.send('GUILD')); local total = Sh.messagesLeft(); assert(total > 20, total)
        local frames = 0
        while #Sh.outbox > 0 do run(0.05); frames = frames + 1; assert(frames < 20000) end
        assert(refused == 0 and #accepted == total, refused .. ' refused, ' .. #accepted .. '/' .. total)''')

    def test_throttled_parts_are_sent_again_in_order(self):
        # V17-e: a client that refuses more than this pace (allowance back at one every 2 s).
        run(SHARE + '''addHistory(150, 7); fullScan()
        local tokens, last, accepted, refused = 10, now, {}, 0
        C_ChatInfo.SendAddonMessage = function(prefix, text)
            tokens = math.min(10, tokens + (now - last) / 2); last = now
            if tokens < 1 then refused = refused + 1; return 3 end
            tokens = tokens - 1; accepted[#accepted + 1] = text; return 0
        end
        assert(Sh.send('GUILD')); local total = Sh.messagesLeft()
        local frames = 0
        while #Sh.outbox > 0 do
            assert(F.Engine.message ~= 'share_sent', 'not sent before the last part is accepted')
            run(0.05); frames = frames + 1; assert(frames < 40000)
        end
        assert(refused > 0, 'the throttle was hit')
        assert(#accepted == total, #accepted .. '/' .. total)
        for i, text in ipairs(accepted) do assert(Sh.dec(text:match('^%w+:(%w+):')) == i, 'in order') end
        assert(F.Engine.message == 'share_sent')
        -- Another player of the realm, who does not hold the scan, gets every part.
        F.Scan.last, F.db.sharedSeen = nil, nil
        for _, text in ipairs(accepted) do Sh.onMessage(Sh.PREFIX, text, 'GUILD', 'Friend-Realm') end
        assert(#Sh.pending == 1, 'the receiver completes the scan')''')

    def test_a_refused_part_ends_the_transfer_without_share_sent(self):
        # V17-e: a result other than success or throttle (9: GeneralError) refuses the part for good.
        run(SHARE + '''addHistory(30, 7); fullScan()
        local calls = 0
        C_ChatInfo.SendAddonMessage = function() calls = calls + 1; if calls == 3 then return 9 end return 0 end
        assert(Sh.send('GUILD')); local total = Sh.messagesLeft(); assert(total > 4, total)
        run(total + 5)
        assert(#Sh.outbox == 0 and calls == 3, 'no part after the refused one: ' .. calls)
        assert(F.Engine.message == 'error' and not Sh.built, F.Engine.message)
        -- Older clients return true (or nothing) for a message sent.
        C_ChatInfo.SendAddonMessage = function() return true end
        assert(Sh.send('GUILD')); run(total + 5)
        assert(#Sh.outbox == 0 and F.Engine.message == 'share_sent')''')

    def test_control_messages_do_not_report_a_sent_scan(self):
        # V17-b
        run(SHARE + '''joined(); fullScan(); run(1)
        assert(not sent('!H'), 'a scan alone says nothing')
        assert(F.Engine.message == 'scan_done', F.Engine.message)
        F.Engine.notify('no_deal')
        Sh.onMessage(Sh.PREFIX, '!Q|' .. F.Engine.scope() .. '|0', 'CHANNEL', 'Peer-Realm'); run(6)
        assert(F.Engine.message == 'no_deal', 'an answer is not a sent scan: ' .. F.Engine.message)
        assert(Sh.send('GUILD')); run(5)
        assert(F.Engine.message == 'share_sent')''')


class ReceivingTests(unittest.TestCase):
    def test_a_scan_is_dropped_when_its_parts_stop_coming(self):
        # V17-a: one part a second, a long scan takes longer than S.TIMEOUT.
        run(SHARE + '''Sh.onMessage(Sh.PREFIX, 'slow:1:3:a', 'GUILD', 'Friend-Realm')
        now = now + 200; Sh.onMessage(Sh.PREFIX, 'slow:2:3:b', 'GUILD', 'Friend-Realm')
        now = now + 200; Sh.onMessage(Sh.PREFIX, 'slow:3:3:c', 'GUILD', 'Friend-Realm')
        assert(#Sh.pending == 1 and Sh.pending[1].text == 'abc', 'parts that keep coming complete it')
        Sh.onMessage(Sh.PREFIX, 'gone:1:2:a', 'GUILD', 'Other-Realm')
        now = now + Sh.TIMEOUT + 1
        Sh.onMessage(Sh.PREFIX, 'next:1:2:a', 'GUILD', 'Third-Realm')
        assert(not Sh.inbox['Other-Realm/gone'], 'no part for S.TIMEOUT seconds')''')

    def test_a_sender_has_one_scan_being_received(self):
        # V17-a: with no fixed end, a sender's new scan replaces its unfinished one.
        run(SHARE + '''Sh.onMessage(Sh.PREFIX, 'old:1:2:a', 'GUILD', 'Friend-Realm')
        Sh.onMessage(Sh.PREFIX, 'its:1:2:a', 'GUILD', 'Other-Realm')
        Sh.onMessage(Sh.PREFIX, 'new:1:2:a', 'GUILD', 'Friend-Realm')
        assert(not Sh.inbox['Friend-Realm/old'] and Sh.inbox['Friend-Realm/new'])
        assert(Sh.inbox['Other-Realm/its'], 'other senders keep theirs')''')

    def test_the_cheapest_price_and_the_sales_are_checked(self):
        # V17-c: a trusted usual price with 1c as the cheapest and 10^12 units sold yesterday.
        run(SHARE + '''fullScan()
        local scope, E = F.Engine.scope(), Sh.enc
        local h = F.Data.market(F.db, scope).history['c:10']
        local own, today = h.scan.market, math.floor(now / 86400)
        local text = 'FF3|' .. scope .. '|' .. E(now - 3600) .. '|c:10,' .. E(own) .. ',' .. E(1) .. ',' .. E(5) .. ','
            .. E(1) .. '.' .. E(1) .. '.' .. E(own) .. '.' .. E(5) .. '.' .. E(1e12)
        Sh.onMessage(Sh.PREFIX, 'x1:1:1:' .. text, 'GUILD', 'Evil-Realm'); run(0.5)
        assert(#Sh.received == 1, 'the trusted usual price is merged')
        local yesterday
        for _, d in ipairs(h.days) do if d.d == today - 1 then yesterday = d end end
        assert(h.days[#h.days].d == today and h.days[#h.days].min == own, 'cheapest today unchanged')
        assert(yesterday and yesterday.m == own and yesterday.min ~= 1, 'no 1c cheapest yesterday')
        assert(yesterday.s <= 5 * 96, 'sales bounded by the units listed: ' .. yesterday.s)
        local _, cheapest = ForeverFlipAPI.GetPrice(10); assert(cheapest == own, cheapest)''')

    def test_only_canonical_keys_and_the_realms_houses_are_merged(self):
        # V17-g
        run(SHARE + '''local scope, E = F.Engine.scope(), Sh.enc
        local function item(key) return key .. ',' .. E(500) .. ',' .. E(400) .. ',' .. E(5) .. ',' end
        local text = 'FF3|' .. scope .. '|' .. E(now - 3600) .. '|' .. table.concat({ item('c:10:junk'),
            item('i:30xyz'), item('c:77%00'), item('c:78%0Aboom'), item('c:010'), item('g:20:Upper Case'),
            item('g:20:odd%2C name'), item('c:11') }, ';')
        local keys = {}
        for _, it in ipairs(Sh.decode(text).items) do keys[#keys + 1] = it.key end
        assert(table.concat(keys, '|') == 'g:20:odd, name|c:11', table.concat(keys, '|'))
        local items = { { key = 'i:999', m = 5, min = 5, n = 1 } }
        local n, why = Sh.merge({ scope = 'Realm-Anything', at = now - 7200, items = items }, 'Evil', 'GUILD')
        assert(not n and why == 'share_invalid' and F.db.markets['Realm-Anything'] == nil, tostring(why))
        -- An item nobody here scanned needs a second player's price (Sh.vouched).
        assert(Sh.merge({ scope = 'Realm-Horde', at = now - 7300, items = items }, 'Peer', 'GUILD') == 0)
        assert(Sh.merge({ scope = 'Realm-Horde', at = now - 7200, items = items }, 'Friend', 'GUILD') == 1)
        -- Control characters never go out raw (an addon message cannot carry a NUL).
        local nul = 'g:20:a' .. string.char(0) .. 'b'
        local own = Sh.encode({ scope = scope, at = now, items = { { key = nul, m = 1, min = 1, n = 1 } } })
        assert(not own:find('%z') and own:find('%%00'))
        -- A malformed key already in the history is not shared on.
        fullScan()
        F.Data.market(F.db, scope).history['c:77' .. string.char(0)] =
            { scan = { at = F.Scan.last.at, market = 500 }, units = 5 }
        for _, it in ipairs(Sh.snapshot().items) do assert(not it.key:find('%z'), 'junk key shared') end''')

    def test_a_pasted_text_with_doubled_pipes_is_imported(self):
        # V23-f
        run(SHARE + '''fullScan()
        local snap = Sh.snapshot(); snap.at = snap.at + 600
        local text = Sh.encode(snap):gsub('|', '||')
        local reading, why = Sh.import(text); assert(reading, tostring(why))
        run(1); assert(Sh.received[1].items > 0)''')


class ChannelTests(unittest.TestCase):
    def test_announcements_from_the_future_are_not_believed(self):
        # V17-f
        run(SHARE + '''joined(); fullScan(); run(1)
        local scope = F.Engine.scope()
        sentMessages = {}
        Sh.onMessage(Sh.PREFIX, '!H|' .. scope .. '|zzzzzzzz', 'CHANNEL', 'Evil-Realm')
        Sh.onMessage(Sh.PREFIX, '!H|' .. scope .. '|' .. Sh.enc(now + 3600), 'CHANNEL', 'Ahead-Realm')
        Sh.onMessage(Sh.PREFIX, '!H|Realm-Anything|' .. Sh.enc(now), 'CHANNEL', 'Evil-Realm')
        run(3)
        assert(not sent('!R') and not Sh.busy())''')

    def test_receive_off_still_allows_one_manual_send(self):
        run(SHARE + '''F.db.settings.shareReceive = false; joined(); fullScan(); run(2)
        assert(not sent('!H'))
        request('Other-Realm'); run(3)
        assert(data() == 0 and not Sh.built, 'no scan on request')
        assert(Sh.send('CHANNEL')); run(1)
        assert(sent('!H'))
        request('Other-Realm'); run(12)
        assert(data() > 0 and not Sh.busy() and not Sh.built, 'the manual send ends')
        sentMessages = {}
        request('Late-Realm')
        Sh.onMessage(Sh.PREFIX, '!Q|' .. F.Engine.scope() .. '|0', 'CHANNEL', 'Newcomer-Realm'); run(6)
        assert(not sent('!H') and data() == 0 and not Sh.built, 'no automatic replies')
        sentMessages = {}; now = now + 1200
        Sh.onMessage(Sh.PREFIX, '!H|' .. F.Engine.scope() .. '|' .. Sh.enc(now - 60), 'CHANNEL', 'Holder-Realm')
        Sh.ask(); run(4)
        assert(not sent('!R') and not sent('!Q'), 'nothing is asked for')''')

    def test_one_copy_is_sent_at_a_time(self):
        # V17-d: a copy longer than the 120 s between two requests is not queued again.
        run(SHARE + '''fullScan(); addHistory(900, 7); joined()
        assert(Sh.send('CHANNEL')); run(1)
        request('Peer1-Realm'); run(10)
        local first = Sh.messagesLeft(); assert(first > 400, first)
        run(121); local left = Sh.messagesLeft()
        request('Peer2-Realm'); run(0.5)
        assert(Sh.messagesLeft() <= left, Sh.messagesLeft() .. ' > ' .. left)''')

    def test_realm_send_builds_in_slices_and_times_out_without_readers(self):
        run(SHARE + '''fullScan(); addHistory(900, 1); joined()
        assert(Sh.send('CHANNEL'))
        assert(Sh.building and #Sh.outbox == 0 and Sh.busy(), 'built a slice per frame')
        run(3); assert(sent('!H') and Sh.busy())
        run(20)
        assert(not Sh.busy() and not Sh.building and not Sh.built and data() == 0)
        request('Peer-Realm'); run(10)
        assert(data() == 0 and not Sh.busy() and not Sh.built)''')

    def test_leaving_the_channel_drops_the_manual_offer_and_queued_parts(self):
        run(SHARE + '''fullScan(); addHistory(900, 1); joined()
        assert(Sh.send('CHANNEL')); run(2)
        Sh.leave(); request('Other-Realm'); run(12)
        assert(data()==0 and not Sh.busy() and not Sh.built)
        assert(Sh.send('CHANNEL')); run(2)
        request('Peer-Realm'); run(10)
        assert(Sh.messagesLeft()>5 and data()>0)
        Sh.leave()
        assert(not Sh.busy() and not Sh.built and Sh.messagesLeft()==0)''')

    def test_cancel_during_build_releases_history_and_cannot_restart_a_send(self):
        run(SHARE + '''fullScan(); addHistory(2000,7); joined()
        local history=F.Data.market(F.db,F.Engine.scope()).history
        assert(Sh.send('CHANNEL'))
        assert(F.Data.held(history) and Sh.building)
        Sh.cancelBuild()
        run(15); request('Late-Realm'); run(10)
        assert(not F.Data.held(history) and not Sh.busy() and not Sh.building)
        assert(not Sh.built and not sent('!H') and data()==0)''')

    def test_leaving_during_build_drops_only_the_realm_destination(self):
        run(SHARE + '''fullScan(); addHistory(2000,7); joined()
        local history=F.Data.market(F.db,F.Engine.scope()).history
        assert(Sh.send('CHANNEL') and Sh.building)
        Sh.leave()
        assert(not F.Data.held(history) and not Sh.busy())
        assert(Sh.send('GUILD') and Sh.building)
        Sh.leave()
        run(2)
        assert(not sent('!H') and Sh.busy() and Sh.outbox[1].channel=='GUILD')''')

    def test_a_whisper_or_the_wrong_scan_cannot_select_a_realm_copy(self):
        run(SHARE + '''fullScan(); joined()
        assert(Sh.send('CHANNEL'))
        request('Early-Realm')
        run(1)
        local prefix = '!R|Me|' .. F.Engine.scope() .. '|'
        Sh.onMessage(Sh.PREFIX, prefix .. Sh.enc(F.Scan.last.at), 'WHISPER', 'Peer-Realm')
        Sh.onMessage(Sh.PREFIX, prefix .. Sh.enc(F.Scan.last.at-1), 'CHANNEL', 'Peer-Realm')
        run(12)
        assert(sent('!H') and data()==0 and not Sh.busy())''')

    def test_realm_reception_follows_both_switches(self):
        run(SHARE + '''joined()
        local source = '!H|Realm-Alliance|' .. Sh.enc(now-300)
        Sh.onMessage(Sh.PREFIX, source, 'CHANNEL', 'Holder-Realm')
        F.db.settings.shareReceive=false
        run(10); assert(not sent('!R'), 'the scheduled request was cancelled')
        F.db.settings.shareReceive,F.db.settings.shareChannel=true,false
        Sh.onMessage(Sh.PREFIX, 'x:1:1:example', 'CHANNEL', 'Holder-Realm')
        assert(#Sh.pending==0)
        Sh.onMessage(Sh.PREFIX, 'x:1:1:example', 'PARTY', 'Holder-Realm')
        assert(#Sh.pending==1)''')

    def test_new_scan_during_build_cannot_replace_the_history_chosen_by_click(self):
        run(SHARE + '''fullScan(); addHistory(2000,7); joined()
        assert(Sh.send('CHANNEL'))
        F.Scan.last.at=F.Scan.last.at+901
        run(15)
        assert(not Sh.busy() and not Sh.building and not Sh.built and not sent('!H'))
        assert(F.Engine.message=='share_changed', F.Engine.message)''')

    def test_realm_channel_must_be_enabled_and_available_before_build(self):
        run(SHARE + '''fullScan()
        assert(not Sh.send('CHANNEL'))
        joined(); F.db.settings.shareChannel=false
        assert(not Sh.send('CHANNEL'))
        assert(not Sh.busy() and not Sh.building and not Sh.built)''')

    def test_a_scan_receivers_cannot_take_is_neither_offered_nor_sent(self):
        # V24-a: the limit is what a receiver takes (S.MAX_PARTS), on both sides.
        run(SHARE + '''Sh.MAX_PARTS = 5; addHistory(30, 7); joined(); fullScan(); run(2)
        assert(not Sh.send('CHANNEL')); run(2)
        assert(not sent('!H'), 'not announced')
        request('Peer-Realm'); run(3)
        assert(data() == 0, 'not sent on request')
        local ok, why = Sh.send('GUILD'); assert(not ok and why == 'share_too_large', tostring(why))
        Sh.onMessage(Sh.PREFIX, 'big:1:6:x', 'GUILD', 'Friend-Realm')
        Sh.onMessage(Sh.PREFIX, 'fit:1:5:x', 'GUILD', 'Other-Realm')
        assert(not Sh.inbox['Friend-Realm/big'] and Sh.inbox['Other-Realm/fit'])''')

    def test_requests_are_forgotten_after_their_120_seconds(self):
        # Requests name anyone: what is kept of them stays bounded.
        run(SHARE + '''local scope = F.Engine.scope()
        Sh.onMessage(Sh.PREFIX, '!R|Someone|' .. scope .. '|' .. Sh.enc(now), 'CHANNEL', 'Peer-Realm')
        local old = 'Someone@' .. Sh.dec(Sh.enc(now)); assert(Sh.asked[old])
        now = now + 121
        Sh.onMessage(Sh.PREFIX, '!R|Other|' .. scope .. '|' .. Sh.enc(now), 'CHANNEL', 'Peer-Realm')
        assert(not Sh.asked[old])''')


class OlderRequestTests(unittest.TestCase):
    def test_an_older_request_does_not_take_the_answer_from_a_newer_one(self):
        # Both are answered after one wait, and it knew only the reader who had asked first.
        for first, second in ((3, 4), (4, 3)):
            for pause in (0, 3):
                with self.subTest(first=first, second=second, pause=pause):
                    run(SHARE + f'local first, second, pause = {first}, {second}, {pause}' + '''
                    fullScan(); joined()
                    F.Compat.canCompress = function() return true end
                    F.db.settings.shareChannel = true
                    local built = { id = F.Engine.scope() .. '@' .. F.Scan.last.at, scope = F.Engine.scope(),
                        at = F.Scan.last.at, items = 1, total = 3, packed = true, text = string.rep('x', Sh.CHUNK * 3) }
                    Sh.build = function() return built end
                    local function ask(who, reads)
                        Sh.onMessage(Sh.PREFIX, table.concat({ '!R|Me', F.Engine.scope(), Sh.enc(F.Scan.last.at),
                            reads == 3 and '' or Sh.enc(reads) }, '|'), 'CHANNEL', who)
                    end
                    assert(Sh.send('CHANNEL')); run(1)
                    ask('Old', first); run(pause); ask('New', second)
                    run(20)
                    assert(data() == 3, data() .. ' parts')''')


if __name__ == '__main__':
    unittest.main()
