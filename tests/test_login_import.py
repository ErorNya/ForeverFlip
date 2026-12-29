"""The shared scans are merged a slice a frame at login: all at once they froze the game."""

import unittest

from test_addon import run

BASE = '''local F=ForeverFlip;local R,S=F.Raw,F.Share
local scope=F.Engine.scope()
local function scan(at)
    local items={}
    for id=1,50 do items[#items+1]='c:'..id..','..S.enc(100+id)..','..S.enc(90+id)..',5' end
    return 'FF1|'..scope..'|'..S.enc(at)..'|'..table.concat(items,';')
end
ForeverFlipShared={ generated=now, scans={ scan(now-600), scan(now-300) } }
F.db.settings.shareReceive=true
debugprofilestop=nil
R.RECORDS=10
local history=F.Data.market(F.db,scope).history
'''

# A pack of the site with four commodities, 11 to 14, at 10 copper.
SITE = BASE + '''
local at = now - 60
local text = 'FF3|' .. scope .. '|' .. S.enc(at) .. '|c:11,a,8,3,;c:12,a,9,4,;c:13,a,9,2,;c:14,a,8,2,'
ForeverFlipShared = { scans = { text }, official = { [scope] = at }, revisions = { [scope] = 'ab.11' },
    siteBlocks = { [scope .. '@' .. at] = { version = 1, bytes = #text, rows = 4, checksum = R.hash(text) } } }
R.IMPORT_BATCH, R.RECORDS = 4, 1
'''


class LoginImportTests(unittest.TestCase):
    def test_login_releases_only_consumed_pack_bodies_and_keeps_status(self):
        run(BASE + '''
        local pack, at = ForeverFlipShared, now - 60
        local other = "OtherRealm-Alliance"
        local prefix = "FF3|"..scope.."|"..S.enc(at).."|"
        local site = prefix.."c:10,a,9,2,0.8.a.2.1/t.8.9.2.2//0.a"
        local foreign = "FF1|"..other.."|"..S.enc(at).."|c:11,b,9,2"
        local own = scope.."@"..(now-600)
        pack.scans = {site, foreign, "bad header", scan(now-600)}
        pack.official = {[scope]=at, [other]=at}
        pack.revisions = {[scope]="ab.01"}
        pack.sales = {[scope]="c:10,8,6o", [other]="c:11,1,a"}
        pack.uploaded, pack.latest = {[own]=true}, {version="99.0.0"}
        pack.status = {[scope]={checked_at=at, published_at=at, uploaders=7}}
        F.db.settings.shareReceive=false
        R.startImport()
        while R.job do R.step() end
        assert(pack.scans[1]==prefix and #pack.scans==4)
        assert(pack.scans[2]==foreign and pack.scans[3]=="bad header" and pack.scans[4]==scan(now-600))
        assert(pack.sales[scope]==nil and pack.sales[other]=="c:11,1,a")
        assert(R.community.scans==4 and R.community.scopes[scope].sharers==7)
        assert(R.official(scope)==at and R.uploaded()[own] and R.update()==pack.latest)
        assert(pack.revisions[scope]=="ab.01" and pack.status[scope].published_at==at)
        local h = history["c:10"]
        assert(h.shared.m==10 and h.community.s==8)
        assert(#F.Market.rangePrices(h,now,"month")==2)
        -- New sales at the same price revision only need the scan header.
        pack.revisions[scope], pack.sales[scope]="ab.02", "c:10,6,6o"
        R.startImport()
        while R.job do R.step() end
        assert(h.shared.m==10 and h.community.s==6 and pack.sales[scope]==nil)
        assert(F.db.markets[scope].siteSalesRevision=="ab.02")
        -- A reload restores the full pack from the companion addon.
        pack.scans[1], pack.sales[scope]=site, "c:10,6,6o"
        S.decodeBegin=function() error("cached pack decoded twice") end
        R.officialSales=function() error("cached sales parsed twice") end
        R.startImport()
        while R.job do R.step() end
        assert(pack.scans[1]==prefix and pack.sales[scope]==nil and R.community.merged==0)
        ''')

    def test_sales_failure_keeps_the_whole_pack_for_retry(self):
        run(BASE + '''
        local pack, at = ForeverFlipShared, now-300
        local text = pack.scans[2]
        pack.official, pack.revisions = {[scope]=at}, {[scope]="ab.01"}
        pack.sales = {[scope]="c:10,8,6o"}
        local apply = R.officialSales
        R.officialSales = function() return false end
        R.startImport()
        while R.job do R.step() end
        assert(not F.db.communitySignature and not F.db.markets[scope].siteSalesRevision)
        assert(pack.scans[2]==text and pack.sales[scope]=="c:10,8,6o")
        R.officialSales = apply
        R.startImport()
        while R.job do R.step() end
        assert(F.db.communitySignature and F.db.markets[scope].siteSalesRevision=="ab.01")
        assert(history["c:10"].community.s==8 and not pack.sales[scope] and #pack.scans[2]<#text)
        ''')

    def test_sales_pair_retry_keeps_both_inputs_and_reports_scan_progress(self):
        run(BASE + '''
        local pack = ForeverFlipShared
        pack.scans[2]=pack.scans[2]:gsub(",5",",3")
        local first, second = pack.scans[1], pack.scans[2]
        local apply = R.communitySales
        R.communitySales = function() return false end
        R.startImport()
        while R.job do R.step() end
        assert(pack.scans[1]==first and pack.scans[2]==second and not F.db.communitySignature)
        R.communitySales = apply
        F.db.sharedSeen=nil
        R.startImport()
        local phases, last = {}, 0
        while R.job do
            local j = R.job
            phases[j.phase] = true
            assert(j.total==2 and j.current>=last and j.current<=2)
            last=j.current
            assert(pack.scans[1]==first and pack.scans[2]==second)
            R.step()
        end
        assert(last==2 and phases.scan and phases.decode and phases.merge and phases.sales)
        assert(history["c:10"].community.s==2 and #pack.scans==2)
        assert(#pack.scans[1]<#first and #pack.scans[2]<#second)
        assert(R.importCommunity()==0 and history["c:10"].community.s==2)
        ''')

    def test_stop_during_sales_or_new_pack_during_yield_never_erases_input(self):
        run(BASE + '''
        local pack = ForeverFlipShared
        local first, second = pack.scans[1], pack.scans[2]
        pack.sales = {[scope]="c:10,8,6o"}
        R.startImport()
        while R.job.phase~="sales" do R.step() end
        R.stopImport()
        assert(pack.scans[1]==first and pack.scans[2]==second and pack.sales[scope]=="c:10,8,6o")
        R.startImport()
        while R.job.phase~="sales" do R.step() end
        local replacement = first.."0"
        pack.scans[1], pack.sales[scope] = replacement, "c:10,4,6o"
        while R.job do R.step() end
        assert(pack.scans[1]==replacement and pack.sales[scope]=="c:10,4,6o")
        ''')

    def test_import_packs_each_newly_read_history_without_touching_an_open_one(self):
        run(BASE + '''
        history['c:1']={scan={at=now-900,market=101},days={{d=math.floor(now/86400),m=101,min=91,n=1}},sales={pairs=1,at=now-900}}
        history['c:2']={scan={at=now-900,market=102},days={{d=math.floor(now/86400),m=102,min=92,n=1}},sales={pairs=1,at=now-900}}
        F.Data.packHistories(F.db)
        local kept=history['c:2']; local _=kept.days
        assert(F.Data.isOpen(kept))
        R.importCommunity()
        assert(history['c:1'].dz and history['c:1'].z and not rawget(history['c:1'],'days'))
        assert(F.Data.isOpen(kept),'a history already in use must stay open')
        assert(F.Data.reading(function() return history['c:1'].shared end).m)
        ''')

    def test_records_the_merge_unpacked_are_packed_again_when_it_ends(self):
        run(BASE + '''for id=1,50 do
            history['c:'..id]={ scan={at=now-900,market=100}, days={{d=math.floor(now/86400),m=100,min=90,n=1}},
                sales={pairs=1,at=now-900} }
        end
        F.Data.packHistories(F.db)
        local kept=history['c:7']
        local _=kept.days -- in use when the merge begins: it stays as it is
        assert(F.Data.isOpen(kept))
        R.startImport()
        while R.job do R.step() end
        local open=0
        for id=1,50 do if F.Data.isOpen(history['c:'..id]) then open=open+1 end end
        assert(open==1 and F.Data.isOpen(kept),'merged and packed again: '..open)
        local shared=F.Data.reading(function() return history['c:50'].shared end)
        assert(shared and shared.m,'what was merged reads back')''')

    def test_it_takes_many_frames_and_merges_everything(self):
        run(BASE + '''R.startImport()
        R.step()
        assert(R.job and not R.community,'one frame does not finish it')
        local frames=1
        while R.job do R.step();frames=frames+1;assert(frames<500) end
        assert(frames>10,frames)
        assert(R.community.merged==2 and history['c:50'] and history['c:50'].shared,R.community.merged)''')

    def test_a_logout_in_the_middle_leaves_the_scan_to_the_next_login(self):
        run(BASE + '''R.startImport()
        while not R.merging do R.step() end
        local ident=R.merging.snap.scope..'@'..R.merging.snap.at
        assert(F.db.sharedSeen[ident])
        R.stopImport()
        assert(not F.db.sharedSeen[ident] and not R.job)
        assert(R.importCommunity()==2,'taken whole next time')''')

    def test_a_failed_frame_does_not_mark_an_unfinished_import_as_complete(self):
        run(BASE + '''R.startImport()
        while not R.merging do R.step() end
        local ident = R.merging.snap.scope..'@'..R.merging.snap.at
        local resume = S.mergeSome
        S.mergeSome = function() error("interrupted import") end
        assert(not pcall(R.step))
        S.mergeSome = resume
        assert(not R.job and not R.merging and not F.db.sharedSeen[ident])
        assert(R.importCommunity()==2 and history['c:50'].shared)''')

    def test_gear_named_in_another_language_is_not_stored(self):
        run(BASE + '''ForeverFlipShared.scans={ 'FF1|'..scope..'|'..S.enc(now-300)..'|'
            ..'g:7:iron sword,'..S.enc(100)..','..S.enc(90)..',1;g:7:8888819],'
            ..S.enc(100)..','..S.enc(90)..',1' }
        R.importCommunity()
        assert(history['g:7:iron sword'],'this client reads it')
        assert(not history['g:7:8888819]'],'a Russian name on an English client')''')

    def test_the_same_scans_merged_before_are_not_read_again(self):
        run(BASE + '''assert(R.importCommunity()==2)
        local decoded=0
        local begin=S.decodeBegin
        S.decodeBegin=function(...) decoded=decoded+1 return begin(...) end
        local before=history['c:50'].community
        assert(R.importCommunity()==0 and decoded==0, 'nothing decoded: '..decoded)
        assert(history['c:50'].community==before, 'the sales made of them stay')
        -- A new scan comes: everything is read again, so the sales are made of all of them.
        ForeverFlipShared.scans[3]=scan(now-100)
        assert(R.importCommunity()==1 and decoded==3, decoded)
        -- A scan the history no longer holds is read again too.
        decoded=0
        F.db.sharedSeen[scope..'@'..(now-600)]=nil
        assert(R.importCommunity()==1 and decoded==3, decoded)''')


class FailedRowTests(unittest.TestCase):
    PACK = SITE + '''
    local usual, failing = F.Market.usual, 0
    history['c:12'] = { scan = { at = at - 80, market = 9 } }
    F.Market.usual = function(h, ...)
        if failing > 0 and h == history['c:12'] then failing = failing - 1; error('one item') end
        return usual(h, ...)
    end
    local function import()
        R.startImport()
        return pcall(function() while R.job do R.step() end end)
    end
    local function price(id)
        local h = history['c:' .. id]
        return h and h.shared and h.shared.m
    end
    '''

    def test_the_import_goes_on_with_the_item_an_error_stopped_at(self):
        run(self.PACK + '''failing = 1
        assert(not import() and price(11) == 10 and not price(12))
        assert(import())
        for id = 11, 14 do assert(price(id) == 10, id) end''')

    def test_an_item_that_fails_twice_is_left_out(self):
        run(self.PACK + '''failing = 2
        assert(not import() and not import())
        assert(import() and not price(12))
        assert(price(11) == 10 and price(13) == 10 and price(14) == 10, 'the rest of the pack is in')''')


class DamagedScanTests(unittest.TestCase):
    SCANS = BASE + '''
    local function pack(after, damaged)
        local out = { scans = {}, blocks = {} }
        for i, at in ipairs({ now - 900, now - 300 }) do
            local text = 'FF1|' .. scope .. '|' .. S.enc(at) .. '|c:11,a,8,' .. (i == 1 and '9' or after) .. ';c:12,a,9,4'
            out.scans[i] = text
            out.blocks[scope .. '@' .. at] = { version = 1, rows = 2, checksum = R.hash(text),
                bytes = #text + (damaged == i and 1 or 0) }
        end
        ForeverFlipShared = out
        R.startImport()
        while R.job do R.step() end
        return history['c:11'].community and history['c:11'].community.s
    end
    assert(pack('3') == 6)
    '''

    def test_a_scan_that_did_not_arrive_whole_keeps_the_sales_known(self):
        run(self.SCANS + '''assert(pack('3', 2) == 6)
        assert(F.db.communitySignature == nil, 'and is read again')
        assert(pack('5') == 4, 'the whole one counts')''')

    def test_a_row_without_its_count_is_not_a_sale_of_everything(self):
        run(self.SCANS + "local s = pack('') assert(s == 6, tostring(s))")


if __name__ == '__main__':
    unittest.main()
