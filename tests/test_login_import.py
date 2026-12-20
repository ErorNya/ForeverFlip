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


class LoginImportTests(unittest.TestCase):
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


if __name__ == '__main__':
    unittest.main()
