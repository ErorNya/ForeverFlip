"""Est./day of a plain item or commodity leans on similar items: the same key type at about its usual
price with about as many units listed (Market.peerCell, Deals.peerRate). One sale in a few hours
read as several a day and none as 0; the similar items' geometric mean fills in, never past the
upper limit of the item's own sales."""

import unittest

from test_addon import SETUP, run

# Five commodities that sold 2 units each in 6 hours at their usual price 1000, 10 units listed:
# 2 / (6 + 4) * 24 = 4.8 a day each. c:99 is like them and sold none.
BASE = SETUP + r'''local F, M, D = ForeverFlip, ForeverFlip.Market, ForeverFlip.Deals
local history = F.Data.market(F.db, F.Engine.scope()).history
local function item(sold)
    local s = { hours = 6, watched = 6, pairs = 24, at = now, b = sold > 0 and { [10] = sold, [11] = 1000 } or {} }
    return { scan = { at = now, market = 1000, above = { 10, 10, 8, 4 } }, sales = s }
end
for id = 101, 105 do history['c:' .. id] = item(2) end
history['c:99'] = item(0)
local function near(a, b) return math.abs(a - b) < 1e-9 end
'''


class PeerRateTests(unittest.TestCase):
    def test_similar_items_are_averaged_geometrically(self):
        run(SETUP + r'''local M = ForeverFlip.Market
        local sum = 4 * M.peerValue(0) + M.peerValue(99.9)
        local rate = M.peerRate(sum, 5)
        assert(math.abs(rate - 0.298) < 0.001, 'one fast seller does not make four slow ones fast: ' .. rate)
        assert(M.peerRate(sum, 4) == nil, 'fewer than M.PEER_MIN similar items: none')
        local band, listed = M.peerCell({ scan = { above = { 7 } } }, 1000)
        assert(band == 10 and listed == 3, band .. ' ' .. listed)
        assert(M.peerCell({}, nil) == nil)
        assert(M.withPeers(0, 0, 6) == 6, 'nothing watched: the similar items')
        assert(math.abs(M.withPeers(0, 8, 6) - 3) < 1e-9, 'M.PEER_HOURS watched with none sold: half')''')

    def test_an_item_with_no_sale_yet_reads_what_its_own_hours_allow(self):
        run(BASE + r'''local before = M.saleability(history['c:99'], 1000, now)
        assert(before.known and before.perDay == 0, 'its own sales alone: 0')
        local peer, n = D.peerRate('c:99', history['c:99'])
        assert(n == 5 and near(peer, 4.8), n .. ' ' .. tostring(peer))
        local sale = D.saleability('c:99', history['c:99'], 1000, now)
        local _, high = M.rateRange(0, 6)
        assert(high < 4.8 and near(sale.prior, high), 'capped at its own upper limit: ' .. sale.prior)
        assert(near(sale.perDay, M.withPeers(0, 6, high)) and sale.perDay > 0, sale.perDay)
        local dear = D.saleability('c:99', history['c:99'], 2000, now)
        assert(near(dear.prior, 0.3), 'at twice the usual price a sixteenth of them sells: ' .. dear.prior)''')

    def test_an_item_does_not_count_itself_and_needs_five_others(self):
        run(BASE + r'''local _, n = D.peerRate('c:101', history['c:101'])
        assert(n == 5, 'four others and c:99: ' .. tostring(n))
        history['c:99'] = nil
        history['c:106'] = { scan = { at = now + 1, market = 1000, above = { 10, 10, 8, 4 } } }
        F.Scan.last = { at = now + 1 }
        -- The earlier cells stand while the new ones are read a part a frame.
        assert(select(2, D.peerRate('c:101', history['c:101'])) == 5 and D.stepDue(true))
        for _ = 1, 20 do D.step() end
        assert(D.peerRate('c:101', history['c:101']) == nil, 'four others: nothing')
        local own = M.saleability(history['c:101'], 1000, now)
        assert(D.saleability('c:101', history['c:101'], 1000, now).perDay == own.perDay, 'unchanged')''')

    # Forty-six items, a few of them read by the first frame after a login; `reads` counts the items.
    LOGIN = BASE + r'''for id = 201, 240 do history['c:' .. id] = item(2) end
        local t, reads, real = 0, 0, M.lotDemand
        debugprofilestop = function() t = t + 100 return t end
        M.lotDemand = function(...) reads = reads + 1 return real(...) end
        F.Data.keyAdded(history)
        F.Data.keysOf(history)
        assert(D.readCellsAhead() and D.stepDue(true))
        D.step()
        assert(reads > 0 and reads < 46, 'the frame read a part: ' .. reads)
        local function like(n, peer)
            assert(n == 45 and near(peer, 4.8), 'each of the others once: ' .. tostring(n) .. ' ' .. tostring(peer))
        end
        '''

    def test_an_item_asked_about_while_the_first_cells_are_read_takes_the_rest_of_them(self):
        run(self.LOGIN + r'''local peer, n = D.peerRate('c:99', history['c:99'])
        like(n, peer)
        assert(reads == 46, 'none read twice: ' .. reads)
        for _ = 1, 5 do D.step() end
        assert(reads == 46 and not D.estimatesDue(), 'and the frames are done with them: ' .. reads)''')

    def test_a_job_and_the_frames_read_the_first_cells_together(self):
        run(self.LOGIN + r'''local job, slices = {}, 0
        local peer, n, pending
        repeat
            peer, n, pending = D.peerRate('c:99', history['c:99'], history, job, function() return true end)
            slices = slices + 1
            D.step()
        until not pending
        like(n, peer)
        assert(reads == 46 and slices < 20, reads .. ' items read in ' .. slices .. ' slices')''')

    def test_the_first_cells_bring_the_share_of_falls_that_were_sales(self):
        run(BASE + r'''local today = math.floor(now / 86400)
        for id = 301, 330 do
            local h = item(2)
            -- Four units a day left the listings and one was sold.
            h.days = { { d = today - 2, n = 18 }, { d = today - 1, n = 14, s = 1 }, { d = today, n = 10 } }
            history['c:' .. id] = h
        end
        F.Data.keyAdded(history)
        F.Data.keysOf(history)
        assert(D.readCellsAhead())
        for _ = 1, 20 do D.step() end
        assert(not D.estimatesDue(), 'the frames are done')
        local visits, falls = 0, M.listingFalls
        M.listingFalls = function(...) visits = visits + 1 return falls(...) end
        assert(near(D.churnShare(history, now), 0.25), D.churnShare(history, now))
        assert(visits == 0, 'no item is read again: ' .. visits)
        assert(near(D.churnShare(history, now + D.CHURN_KEEP), 0.25) and visits >= 30, 'an hour later: ' .. visits)''')

    def test_an_item_added_after_the_rest_was_read_at_once_breaks_nothing(self):
        run(self.LOGIN + r'''D.peerRate('c:99', history['c:99'])
        history['c:500'] = item(2)
        F.Data.keyAdded(history, 'c:500')
        for _ = 1, 5 do D.step() end
        assert(not D.estimatesDue() and reads == 47, 'the new one is read: ' .. reads)''')

    def test_the_same_400_commodities_supply_the_share_in_each_reader(self):
        for reader in ('direct', 'at once', 'in slices'):
            with self.subTest(reader=reader):
                run(BASE + "local reader = '" + reader + "'\n" + r'''
                local today = math.floor(now / 86400)
                F.Data.keyAdded(history)
                F.Data.keysOf(history)
                local function add(key, sold)
                    local h = item(2)
                    h.days = { {d=today-2, n=18}, {d=today-1, n=14, s=sold}, {d=today, n=10} }
                    history[key] = h
                    F.Data.keyAdded(history, key)
                end
                -- Of four units gone, one sold in the first 400 commodities and three in the rest.
                add('i:200', 3)
                for id = 301, 1100 do add('c:' .. id, id <= 700 and 1 or 3) end
                if reader == 'at once' then
                    D.peerRate('c:99', history['c:99'])
                elseif reader == 'in slices' then
                    assert(D.readCellsAhead())
                    for _ = 1, 120 do D.step() end
                    assert(not D.estimatesDue())
                end
                local share = D.churnShare(history, now)
                assert(near(share, 0.25), share)
                assert(near(D.churnShare(history, now + D.CHURN_KEEP), share), 'changed an hour later')''')

    def test_a_tooltip_read_mid_pass_keeps_its_share_for_the_whole_hour(self):
        run(self.LOGIN + r'''local visits = 0
        M.listingFalls = function(h, at)
            visits = visits + 1
            return 4, 2, at == now and 1 or 3
        end
        assert(near(D.churnShare(history, now + 5), 0.75))
        for _ = 1, 20 do D.step() end
        assert(not D.estimatesDue())
        visits = 0
        assert(near(D.churnShare(history, now + 6), 0.75), 'the earlier pass replaced the newer share')
        D.churnShare(history, now + D.CHURN_KEEP)
        assert(visits == 0, 'expired with the earlier pass')
        D.churnShare(history, now + 5 + D.CHURN_KEEP)
        assert(visits == 46, visits)''')

    def test_other_kinds_and_far_cells_are_not_similar(self):
        run(BASE + r'''local far = { scan = { at = now, market = 1000, above = { 500, 500, 400, 200 } },
            sales = { hours = 6, watched = 6, pairs = 24, at = now, b = {} } }
        history['c:200'] = far
        assert(D.peerRate('c:200', far) == nil, 'fifty times as many listed: not alike')
        history['i:99'] = history['c:99']
        assert(D.peerRate('i:99', history['i:99']) == nil, 'items are not commodities')
        assert(D.peerRate('g:99:sword', history['c:99']) == nil, 'gear leans on its own kind')''')


if __name__ == '__main__':
    unittest.main()
