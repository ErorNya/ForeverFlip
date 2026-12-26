"""DEV counts reads without keeping item keys, auction rows or decoded history alive."""

import unittest

from test_addon import SETUP, run, runtime
from test_classic_ui import classic
from test_site_demand import SITE


class CacheDiagnostics(unittest.TestCase):
    def test_estimates_count_shared_strings_and_cyclic_tables_once_without_retaining_them(self):
        run(SETUP + """
        local L = ForeverFlip.Log
        local function unexpected() error('lazy read') end
        local child = setmetatable({'price', 'price'}, {
            __index=unexpected, __pairs=unexpected, __len=unexpected, __tostring=unexpected
        })
        local root = {child, child}
        root[child] = root
        local weak = setmetatable({root, child}, {__mode='v'})
        local bytes, tables, strings, longest = L.estimateBytes(root)
        assert(bytes==2*56 + 4*16 + 40 + 24+5+1, bytes)
        assert(tables==2 and strings==1 and longest==5)
        root, child = nil, nil
        collectgarbage('collect')
        assert(not next(weak))
        local deep = {}
        for i=1,10000 do deep = {deep} end
        local _, count = L.estimateBytes(deep)
        assert(count==10001)
        """)

    def test_only_explicit_dev_memory_command_walks_roots_and_leaves_history_closed(self):
        run(SETUP + """
        local F = ForeverFlip
        local L = F.Log
        local h = {days={{d=math.floor(now/86400), m=10,min=9,n=4}}}
        assert(F.Data.packHistory(h,true) and rawget(h,'dz'))
        F.db.testRecord = h
        ForeverFlipRaw = {scans={{rows=string.rep('x',121)}}}
        ForeverFlipShared = {scans={test=string.rep('p',237)}}
        local estimate, roots = L.estimateBytes, 0
        L.estimateBytes = function(t) roots=roots+1 return estimate(t) end
        L.traceCommand('memory')
        L.setDev(true)
        L.memoryLines()
        L.traceCommand('load')
        L.traceCensus('login')
        assert(roots==0)
        local text = table.concat(L.traceCommand('memory'),' ')
        assert(roots==3)
        for _, name in ipairs({'ForeverFlipData','ForeverFlipRaw','ForeverFlipShared'}) do
            assert(text:find(name..' uses about ',1,true),text)
        end
        assert(text:find('Longest string is 121 bytes.',1,true),text)
        assert(text:find('Longest string is 237 bytes.',1,true),text)
        F.Locale.current='uk'
        local translated=table.concat(L.traceCommand('memory'),' ')
        assert(translated:find('ForeverFlipData займає близько ',1,true),translated)
        assert(rawget(h,'dz') and not rawget(h,'days'))
        """)

    def test_price_slots_are_counted_only_on_request_and_follow_eviction(self):
        run(SITE + """
        local L = F.Log
        L.setDev(true)
        assert(D.siteChance(key,100,2,now))
        assert(D.siteChance(key,100,2,now+2))
        D.otherEstimate(key,100,2,now)
        D.otherEstimate(key,100,2,now+2)
        local report = table.concat(L.memoryLines(),' ')
        for _, name in ipairs({'site','peer'}) do
            local c = assert(L.cacheStats[name],name)
            assert(c.hits==1 and c.misses==1 and c.size==1,report)
            assert(c.lifetime==2 and c.samples==1,report)
            assert(report:find(name..': 1 hits, 1 misses, 1 entries, average age 2.0 s',1,true),report)
        end
        D.siteChanceCache, D.itemPeerCache = {}, {}
        L.memoryLines()
        assert(L.cacheStats.site.size==0 and L.cacheStats.peer.size==0)
        for _, counts in pairs(L.cacheStats) do
            for _, value in pairs(counts) do assert(type(value)=='number') end
        end
        assert(not F.db.cacheStats)
        L.clearTrace()
        assert(not next(L.cacheStats))
        """)

    def test_decoder_counts_nested_reuse_and_releases_after_an_error(self):
        run(SETUP + """
        local F = ForeverFlip
        local L, Data = F.Log, F.Data
        local h = {days={{d=math.floor(now/86400), m=10,min=9,n=4}}}
        assert(Data.packHistory(h,true) and rawget(h,'dz'))
        Data.reading(function() assert(h.days[1].m==10) end)
        assert(not next(L.cacheStats))
        L.setDev(true)
        local ok, err=pcall(Data.reading,function()
            local days=h.days
            now=now+3
            Data.reading(function() assert(h.days==days) end)
            assert(Data.scratchSize()==1)
            error('stop here')
        end)
        assert(not ok and err:find('stop here'),err)
        assert(Data.scratchSize()==0 and rawget(h,'dz') and not rawget(h,'days'))
        L.memoryLines()
        local c=assert(L.cacheStats.decoder)
        assert(c.hits==1 and c.misses==1 and c.size==0 and c.lifetime==3)
        """)

    def test_name_and_icon_reuse_in_both_layouts(self):
        for build in (runtime, classic):
            with self.subTest(layout=build.__name__):
                build().execute("""
                    local L,UI=ForeverFlip.Log,ForeverFlip.UI
                    UI.show('deals:all')
                    local C=UI.common
                    local r=UI.dealTable.rows[1]
                    C.rememberName('i:711','Ring')
                    C.setRowIcon(r,100)
                    assert(not next(L.cacheStats))
                    L.setDev(true)
                    C.rememberName('i:712','Ore')
                    C.setRowIcon(r,101)
                    now=now+2
                    assert(C.cachedName('i:712')=='Ore')
                    C.setRowIcon(r,101)
                    L.memoryLines()
                    for _,name in ipairs({'names','row-icons'}) do
                        local c=assert(L.cacheStats[name])
                        assert(c.hits==1 and c.misses==1 and c.size>=1 and c.lifetime==2,name)
                    end
                    local before=L.cacheStats['row-icons'].size
                    C.setRowIcon(r,nil)
                    L.memoryLines()
                    assert(L.cacheStats['row-icons'].size==before-1)
                    L.setDev(false)
                    C.setRowIcon(r,102)
                    assert(L.cacheStats['row-icons'].misses==1)
                """)

    def test_the_trace_tells_when_the_game_is_late_with_an_icon(self):
        run(SETUP + """
        local L,UI=ForeverFlip.Log,ForeverFlip.UI
        UI.show('deals:all')
        local r=UI.dealTable.rows[1]
        local loaded=true
        r.icon.IsObjectLoaded=function() return loaded end
        L.setDev(true)
        L.clearTrace()
        UI.common.setRowIcon(r,100)
        now=now+2
        UI.common.setRowIcon(r,100)
        assert(not ForeverFlipData.traceStats['icon.late.ms'],'it is drawn')
        loaded=false
        UI.common.setRowIcon(r,101)
        now=now+30
        UI.common.setRowIcon(r,101)
        assert(ForeverFlipData.traceStats['icon.late.ms'].max==30000)
        """)

    def test_owned_index_keeps_order_and_is_discarded_on_replacement(self):
        run(SETUP + """
        local F=ForeverFlip
        local L,T=F.Log,F.Trade
        L.setDev(true)
        local function row(id,item)
            return {auctionID=id, itemKey={itemID=item},quantity=1,buyoutAmount=220,timeLeftSeconds=3600}
        end
        owned={row(71,10),row(72,30),row(73,10)}
        T.onOwned()
        local function ids(key)
            local list={}
            for a in T.eachOwned(key) do list[#list+1]=a.auctionID end
            return table.concat(list,',')
        end
        assert(ids('c:10')=='71,73')
        now=now+4
        assert(ids('i:30')=='72')
        local c=assert(L.cacheStats.owned)
        assert(c.misses==1 and c.hits>=1 and c.size==3 and c.lifetime>=4)
        local previous=setmetatable({T.owned,T.owned[1]},{__mode='v'})
        owned={row(74,30),row(75,10),row(76,30)}
        T.onOwned()
        assert(ids('c:10')=='75' and ids('i:30')=='74,76')
        collectgarbage('collect')
        assert(not previous[1] and not previous[2])
        assert(c.misses==2 and ids('c:999')=='')
        T.owned={{key='c:10',auctionID=101}}
        assert(ids('c:10')=='101')
        T.owned[1]={key='i:30',auctionID=102}
        assert(ids('i:30')=='102' and ids('c:10')=='')
        L.memoryLines()
        assert(c.size==0)
        """)
