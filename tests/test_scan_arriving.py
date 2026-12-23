"""The full scan reads its list while the server still sends it (Scan.lua: readArriving, rowsMoved)."""

import unittest

from test_addon import run
from test_scan_reading import BASE, MANY

# 5,000 auctions of 30 items. ReplicateItems puts the whole list in the client; `sent(n)` shows only
# the first n of them, as the server's 1024-auction parts do.
HOUSE = BASE + MANY + '''for i=2001,5000 do addAuction(5000+(i%30)+1,100+(i%50),1,'S'..(i%7)) end
F.db.settings.keepScans=false
local function sent(n) replicatedCount=n; fire('REPLICATE_ITEM_LIST_UPDATE') end
local function begin(n) assert(S.start()); sent(n) end
local function ended() while S.busy() do run(0.05) end end
'''


class ArrivingTests(unittest.TestCase):
    def test_rows_are_read_while_the_rest_is_on_its_way(self):
        run(HOUSE + '''begin(1024); run(0.5)
        assert(S.job.state=='waiting' and not S.job.index, 'the first second only watches the list')
        sent(4096); run(2)
        assert(S.job.state=='waiting' and S.job.index==4096, tostring(S.job.index))
        assert(S.blocking() and S.reading(), 'searches stay held back, the frame share is the waited one')
        sent(5000); run(2.5)
        ended()
        assert(S.last.total==5000 and S.last.scope==F.Engine.scope())
        assert(F.db.scanLog[1].outcome=='read' and F.db.scanLog[1].count==5000)
        assert(not S.moves, 'nothing moved')''')

    def test_the_same_result_as_a_list_read_whole(self):
        read = '''local out={}
        for key in pairs(F.Data.market(F.db,F.Engine.scope()).history) do
            out[#out+1]=key..'='..tostring(S.listedUnits(key))
        end
        table.sort(out); return table.concat(out,';')..'|'..#(F.Engine.deals or {})'''
        whole = run(HOUSE + "begin(5000); ended()\n" + read)
        parts = run(HOUSE + '''begin(1024); run(2); sent(3072); run(2); sent(4096); run(2); sent(5000); run(1)
        ended()
        ''' + read)
        self.assertIn('=', whole)
        self.assertEqual(whole, parts)

    def test_rows_that_moved_are_read_again(self):
        run(HOUSE + '''begin(4096); run(2.5)
        assert(S.job.index==4096)
        -- the whole list has another auction in the place of the first one marked
        auctions[513].buyout=777
        sent(5000); run(2.2)
        assert(S.moves, 'a moved row is noticed')
        ended()
        assert(S.last.total==5000 and F.db.scanLog[1].count==5000)
        -- and no later scan of the session starts early
        run(S.cooldown()+1); begin(4096); run(3)
        assert(S.job.state=='waiting' and not S.job.index, 'the next list is read when it is whole')
        sent(5000); ended()
        assert(F.db.scanLog[1].outcome=='read')''')

    def test_a_seller_that_came_later_reads_the_rows_again(self):
        run(HOUSE + '''auctions[513].owner=nil
        begin(4096); run(2.5); assert(S.job.index==4096)
        auctions[513].owner='Tester'
        sent(5000); run(2.2)
        assert(S.moves, 'the lot could be the player\\'s own')
        ended(); assert(S.last.total==5000)''')

    def test_a_list_the_server_cleared_drops_what_was_read(self):
        run(HOUSE + '''begin(4096); run(2.5); assert(S.job.index==4096)
        sent(0); run(1.2)
        assert(S.busy() and not S.job.index and not S.job.groups, 'nothing of it is kept')
        sent(2048); run(2); assert(S.job.index==2048, tostring(S.job.index))
        sent(5000); ended()
        assert(S.last.total==5000 and F.db.scanLog[1].outcome=='read')''')

    def test_a_part_that_never_grew_is_not_used(self):
        run(HOUSE + '''fullScan(); local before=S.last
        now=now+S.cooldown()+1
        begin(2048); run(5); assert(S.job.index==2048)
        for _=1,S.ANSWER_WAIT+5 do run(1) end
        assert(not S.busy() and F.db.scanLog[1].outcome=='partial, not used', F.db.scanLog[1].outcome)
        assert(S.last==before, 'the last complete scan stays')''')

    def test_closing_the_auction_house_ends_the_early_reading(self):
        run(HOUSE + '''begin(4096); run(2.5); assert(S.job.index==4096)
        fire('AUCTION_HOUSE_CLOSED'); run(0.2)
        assert(not S.job, 'the reader stopped')''')

    def test_a_list_that_grew_after_the_reading_is_read_to_its_end(self):
        run(HOUSE + '''begin(4500)
        while S.job.state=='waiting' do run(0.05) end
        assert(S.job.total==4500, tostring(S.job.total))
        replicatedCount=5000
        ended()
        assert(S.last.total==5000 and F.db.scanLog[1].count==5000, F.db.scanLog[1].count)''')


class SettleTests(unittest.TestCase):
    def test_a_list_with_its_last_part_settles_sooner(self):
        run(HOUSE + '''assert(S.start()); replicatedCount=5000 -- no event, as often in the game
        local from=now
        while S.job.state=='waiting' do run(0.05) end
        assert(now-from<S.SETTLE and now-from>=S.SETTLE_LAST, now-from)''')

    def test_retail_keeps_the_longer_look(self):
        run(HOUSE + '''F.AH.isRetail=function() return true end
        assert(S.start()); replicatedCount=5000 -- no event, as often in the game
        local from=now
        while S.job.state=='waiting' do run(0.05) end
        assert(now-from>=S.SETTLE, now-from)''')


class ProgressTests(unittest.TestCase):
    def test_the_bar_says_what_came_and_what_is_read(self):
        run(HOUSE + '''fullScan(); now=now+S.cooldown()+1
        local L=F.Locale.text
        begin(4096); run(2.5)
        local key, _, _, share=S.progress()
        assert(key=='scan_waiting' and math.abs(share-4096/5000)<.001, tostring(share))
        local text=string.format(L('Receiving auctions · %d received · %d read'),4096,4096)
        assert(text=='Receiving auctions · 4096 received · 4096 read')
        F.Locale.current='uk'
        assert(L('Receiving auctions · %d received · %d read')=='Отримуємо лоти · отримано %d · прочитано %d')''')


class HeldFactsTests(unittest.TestCase):
    def test_a_slice_asks_the_game_for_the_wallet_once(self):
        run(BASE + '''local E, asked = F.Engine, 0
        GetMoney=function() asked=asked+1; return 500 end
        E.wallet(); E.wallet(); assert(asked==2, 'outside a slice the wallet is always fresh')
        E.hold(true); asked=0
        for _=1,5 do assert(E.wallet()==500) end
        assert(asked==1)
        E.hold(false); E.wallet(); assert(asked==2)''')

    def test_an_error_while_working_out_deals_lets_go(self):
        run(HOUSE + '''begin(5000)
        while S.job.state~='finishing' do run(0.05) end
        local real,asked=F.Raw.pack,0
        S.job.rawParts={}
        F.Raw.pack=function() error('broken') end
        assert(not pcall(S.step), 'the error is reported')
        F.Raw.pack=real
        GetMoney=function() asked=asked+1; return 500 end
        F.Engine.wallet(); F.Engine.wallet()
        assert(asked==2 and not S.job, 'the wallet is asked again and the scan is gone')''')


if __name__ == '__main__':
    unittest.main()
