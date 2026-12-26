"""A full scan reads commodities and plain items of a known kind before their data loads
(AH.lua: keptKinds, replicateRead)."""

import unittest

from test_addon import SETUP, run

BASE = SETUP + '''local F, S = ForeverFlip, ForeverFlip.Scan
local ids = { 10, 20, 30 }
F.Compat.tooltipSellLine = function(id) return items[id].cached or nil end
local function scan()
    F.db.lastScan = 0
    assert(S.start()); fire('REPLICATE_ITEM_LIST_UPDATE')
    local waited
    while S.busy() do
        run(0.05)
        if S.job and S.job.state == 'recovering' then
            waited = math.max(waited or 0, S.job.waitLeft or 0)
            for _, id in ipairs(ids) do items[id].cached = true end
        end
    end
    return waited or 0
end
local function unload() for _, id in ipairs(ids) do items[id].cached = false end end
local function figures()
    local out = {}
    for _, d in ipairs(F.Deals.list) do
        out[#out + 1] = table.concat({ d.key, d.mode, d.qty, d.cost, d.profit, tostring(d.vendor) }, ' ')
    end
    table.sort(out)
    for _, key in ipairs({ 'c:10', 'i:30' }) do out[#out + 1] = key .. '=' .. tostring(S.listedUnits(key)) end
    return table.concat(out, '; ') .. ' own ' .. S.last.own
end
'''


class KeptKindTests(unittest.TestCase):
    def test_an_immediate_reply_refreshes_known_kinds_once_without_holding_rows(self):
        run(BASE + '''scan(); run(5); unload()
        F.db.lastScan=0
        local before=F.AH.queueStats()
        assert(S.start()); fire('REPLICATE_ITEM_LIST_UPDATE')
        while S.job.state=='reading' do S.step() end
        local after=F.AH.queueStats()
        assert(after.enqueued-before.enqueued==3,'ask only for the three IDs read')
        assert(S.job.waitBy[20] and not S.job.waitBy[10] and not S.job.waitBy[30])
        assert(S.job.keptRows==5)
        ''')

    def test_only_gear_waits_once_the_kinds_are_known(self):
        run(BASE + '''scan()
        local kinds = F.db.itemKinds.kinds
        assert(kinds[10] == 'c' and kinds[30] == 'i' and kinds[20] == nil)
        local loaded = figures()
        run(5); unload()
        local waited = scan()
        local gear = 0
        for i = 0, C_AuctionHouse.GetNumReplicateItems() - 1 do
            gear = gear + (select(17, C_AuctionHouse.GetReplicateItemInfo(i)) == 20 and 1 or 0)
        end
        assert(waited > 0 and waited <= gear, 'only gear waits: ' .. waited)
        assert(S.last.skipped == 0)
        assert(figures() == loaded, loaded .. '\\n' .. figures())''')

    def test_a_row_without_its_seller_waits(self):
        # The seller tells the player's own lots apart, and may come with the item only.
        run(BASE + '''scan(); run(5); unload()
        local read = C_AuctionHouse.GetReplicateItemInfo
        C_AuctionHouse.GetReplicateItemInfo = function(i)
            local out = { read(i) }
            if out[17] and not items[out[17]].cached then out[14] = nil end
            return unpack(out, 1, 18)
        end
        assert(scan() >= 4 and S.last.skipped == 0)''')

    def test_another_client_build_forgets_the_kinds(self):
        run(BASE + '''scan()
        assert(F.AH.keptKind(10) == 'commodity')
        F.Compat.clientBuild = function() return 'next' end
        assert(F.AH.keptKind(10) == nil and next(F.db.itemKinds.kinds) == nil)''')

    def test_an_item_without_a_settled_vendor_price_is_not_kept(self):
        # Its tooltip tells whether a merchant takes it, and only a loaded item has one.
        run(BASE + '''scan()
        F.AH.sellLines[10] = now
        F.AH.keepKind(10)
        assert(F.AH.keptKind(10) == nil)
        F.AH.sellLines[10] = true
        F.AH.keepKind(10)
        assert(F.AH.keptKind(10) == 'commodity')''')

    def test_the_data_of_a_known_item_is_still_asked_for_after_the_others(self):
        run(BASE + '''scan(); run(5); unload()
        local asked, request = {}, F.AH.requestItem
        F.AH.requestItem = function(id, visible) asked[#asked + 1] = id return request(id, visible) end
        F.db.lastScan = 0
        assert(S.start()); run(1)
        assert(asked[1] == 20, 'gear first: ' .. tostring(asked[1]))
        local seen = {} for _, id in ipairs(asked) do seen[id] = true end
        assert(seen[10] and seen[30], 'names and vendor prices still load')''')


if __name__ == '__main__':
    unittest.main()
