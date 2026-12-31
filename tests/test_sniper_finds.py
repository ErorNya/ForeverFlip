"""The sniper lists what a full scan would: resales the site saw sell, market resets, and finds of a first visit."""
import unittest

from test_addon import SETUP, run

HOUSE = SETUP + '''enableBrowse(50)
local F = ForeverFlip
local Sn, D, M, E, s = F.Sniper, F.Deals, F.Market, F.Engine, F.db.settings
money = 100000000
s.median, s.medianItemGold, s.medianDayGold, s.medianShare, s.itemGold = true, 1000, 1000, 1, 1000
addItem(40, 'Herb', 1, 'commodity')
for i = 1, 6 do addAuction(40, 10000 + i, 5) end
local function serve(seconds)
    for _ = 1, seconds * 2 do
        if D.searching() then answer() elseif browsePendingNow() then browseAnswer() end
        run(0.5)
    end
end
local function shows(page, key)
    for _, d in ipairs(D.visible(page)) do if d.key == key then return true end end
    return false
end
local function reopen(seconds)
    AuctionHouseFrame:Hide(); fire('AUCTION_HOUSE_CLOSED')
    now = now + (seconds or 1); E.update(0.01)
    AuctionHouseFrame:Show(); fire('AUCTION_HOUSE_SHOW')
end
'''
# One full scan, so the player's own scans have a price and no sales yet.
SCANNED = HOUSE + '''fullScan()
local hist = F.Data.market(F.db, E.scope()).history
local h, today = hist['c:40'], math.floor(now / 86400)
h.days = {}
for i = 1, 5 do h.days[i] = { d = today - (5 - i), m = 10000, min = 10000, n = 10 } end
D.chanceCache = {}
'''


class SniperFindTests(unittest.TestCase):
    def test_a_resale_sold_on_the_site_is_found_without_own_sales(self):
        run(SCANNED + '''h.community = { s = 60, h = 24 }
        addAuction(40, 5000, 3)
        s.sniper = true
        serve(30)
        local d = D.get('c:40', 'all')
        assert(d and d.verified, 'the full scan and the exact check list it, so the sniper must look at it')
        assert(shows('flip', 'c:40') and shows('median', 'c:40'))''')

    def test_a_market_reset_that_sells_too_slowly_for_a_resale_is_found(self):
        run(SCANNED + '''s.resaleMinSales, s.resetDays, s.resetMinSaleChance = 5, 3, 0
        for _ = 1, 5 do M.recordSales(h, { [10000] = 2 }, 86400, now) end
        addAuction(40, 5000, 1)
        s.sniper = true
        serve(30)
        assert(not shows('flip', 'c:40') and shows('median', 'c:40'))''')

    def test_a_reset_nobody_was_seen_buying_takes_no_check(self):
        run(SCANNED + '''assert(D.evaluateMedian({ key = 'c:40', id = 40, kind = 'commodity', market = 10000,
            rows = { { unit = 5000, qty = 1 } } }, h, now), 'a full scan offers one unit on trust')
        assert(not Sn.threshold('c:40', 40, hist, nil, 5000))''')

    def test_the_reset_settings_and_site_sales_count_at_once(self):
        run(SCANNED + '''s.resaleMinSales = 1000
        assert(not Sn.threshold('c:40', 40, hist, nil, 5000))
        F.db.markets[E.scope()].siteAt = now - 600 -- the site's hourly data arrives
        h.community = { s = 60, h = 24, at = now - 600 }
        local limit = Sn.threshold('c:40', 40, hist, nil, 5000)
        assert(limit and limit > 5000 and limit < 10000, tostring(limit))
        s.medianShare = 0
        assert(not Sn.threshold('c:40', 40, hist, nil, 5000), 'Market reset is off')
        s.resaleMinSales = 0.5
        assert(Sn.threshold('c:40', 40, hist, nil, 5000), 'the resale stays')''')

    def test_the_first_visit_without_a_full_scan_checks_its_finds(self):
        run(HOUSE + '''s.sniper = true
        reopen()
        serve(30)
        local d = D.get('c:10', 'all')
        assert(d and d.verified and shows('vendor', 'c:10'), #Sn.candidates .. ' finds wait for a scan')''')

    def test_a_find_not_checked_before_the_house_closed_is_found_again_at_once(self):
        run(SCANNED + '''h.community = { s = 60, h = 24 }
        s.sniper = true
        Sn.read({ { id = 40, minPrice = 5000, qty = 3 } })
        assert(#Sn.candidates == 1)
        reopen(5)
        assert(#Sn.candidates == 0)
        Sn.read({ { id = 40, minPrice = 5000, qty = 3 } })
        assert(#Sn.candidates == 1, 'passed over for two minutes after a short trip outside')''')


if __name__ == '__main__':
    unittest.main()
