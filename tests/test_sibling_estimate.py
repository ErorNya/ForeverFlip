"""Est./day and Sale chance of a gear ending with no sales data of its own, from the item's other endings."""

import unittest

from test_addon import SETUP, run

BASE = SETUP + r'''local F, D, UI = ForeverFlip, ForeverFlip.Deals, ForeverFlip.UI
local history = F.Data.market(F.db, F.Engine.scope()).history
history['g:500:sword of the owl'] = { scan = { at = now, market = 10000 } }
history['g:500:sword of the bear'] = { scan = { at = now, market = 20000 } }
history['g:500:sword of the whale'] = { scan = { at = now, market = 30000 } }
history['g:501:axe of the owl'] = { scan = { at = now, market = 50000 } }
local perDay = { [10000] = 1, [20000] = 3, [30000] = 2 }
F.Market.usual = function(h) return h and h.scan and h.scan.market end
F.Market.saleability = function(h, price)
    if perDay[price] then return { known = true, perDay = perDay[price] } end
    return { known = false }
end
D.siblingCache = {}
-- The login's merge of the site's prices runs in frames the tests do not run: finished here.
while F.Raw.job do F.Raw.step() end
'''


class SiblingEstimateTests(unittest.TestCase):
    def test_the_estimates_wait_for_the_site_prices_to_be_merged(self):
        run(BASE + r'''local job = { resume = function() F.Raw.job = nil end }
        F.Raw.job = job
        assert(D.siblingEstimate('g:500:sword of the eagle', now) == nil, 'not built while the merge runs')
        F.Raw.step()
        assert(not F.Raw.job)
        local e = D.siblingEstimate('g:500:sword of the eagle', now)
        assert(e and e.n == 3, 'built once it is done')
        F.Raw.job = job
        assert(D.siblingEstimate('g:500:sword of the eagle', now + 1) == e, 'the last one kept meanwhile')''')

    def test_the_endings_of_the_gear_on_the_page_are_read_before_it_asks(self):
        run(BASE + r'''local reads, usual = 0, F.Market.saleability
        F.Market.saleability = function(...) reads = reads + 1 return usual(...) end
        for i = 1, 150 do history['g:600:ending ' .. i] = { scan = { at = now, market = 10000 } } end
        D.PEER_SAMPLE = 0 -- no price band reads them first
        D.list = { { key = 'c:10' }, { key = 'g:600:ending 1' }, { key = 'g:601:nothing alike' } }
        local steps = 0
        F.Scan.last = { at = now }
        while not D.siblingEstimate('g:600:ending 1', now) do
            steps = steps + 1
            assert(steps < 20, 'the averages are never ready')
            D.step()
        end
        reads = 0
        assert(D.siblingEstimate('g:600:ending 2', now).n == 149 and reads == 0, 'read by the page')''')

    def test_a_job_that_spans_frames_reads_many_endings_in_parts(self):
        run(BASE + r'''for i = 1, 150 do history['g:600:ending ' .. i] = { scan = { at = now, market = 10000 } } end
        F.Market.quality = function() return { reliable = false } end
        F.Market.lotDemand = function() return nil end
        D.peerRate = function() end
        F.Scan.last = { at = now }
        D.PEER_SAMPLE = 0
        local key = 'g:600:ending 1'
        while not D.siblingEstimate(key, now) do D.step() end
        local whole = D.saleability(key, history[key], 10000, now).perDay
        F.Scan.last = { at = now + 1 }
        while not D.siblingEstimate('g:500:sword of the owl', now) do D.step() end
        D.siblingCache = {}
        local parts, sale = 0, nil
        repeat
            local left = 40
            parts = parts + 1
            sale = D.saleability(key, history[key], 10000, now, history, {}, function()
                left = left - 1
                return left <= 0
            end)
        until sale or parts > 10
        assert(sale and parts == 4, parts)
        assert(sale.perDay == whole, tostring(sale.perDay) .. ' ' .. tostring(whole))''')

    def test_a_new_ending_takes_the_average_demand_of_the_others(self):
        run(BASE + r'''local e = D.siblingEstimate('g:500:sword of the eagle', now)
        assert(e and e.n == 3 and math.abs(e.perDay - 2) < 1e-9 and e.saleChance == nil, e and e.perDay)
        local own = D.siblingEstimate('g:500:sword of the owl', now)
        assert(own.n == 2, 'an ending does not count itself')
        assert(D.siblingEstimate('g:501:axe of the owl', now) == nil, 'no other ending: nothing')
        assert(D.siblingEstimate('c:10', now) == nil, 'only gear')''')

    def test_gear_with_no_other_ending_takes_gear_of_about_its_price(self):
        run(BASE + r'''history['g:502:pauldrons of the champion'] = { scan = { at = now, market = 18000 } }
        local e = D.siblingEstimate('g:502:pauldrons of the champion', now)
        assert(e and e.peers and e.n == 3 and e.saleChance == nil, e and e.n)
        history['g:503:lonely'] = { scan = { at = now, market = 9000000 } }
        D.siblingCache = {}
        assert(D.siblingEstimate('g:503:lonely', now) == nil, 'nothing alike: nothing')''')

    def test_the_deals_page_shows_an_estimate_with_a_status_colour_and_tilde(self):
        run(BASE + r'''local d = { key = 'g:500:sword of the eagle', mode = 'flip', strategy = 'median', qty = 1, exit = 25000 }
        local s, approx = UI.dealSaleChance(d, now)
        assert(s == 0.6 and approx)
        local text = UI.dealSaleChanceText(d, now)
        assert(text:find('~60%', 1, true) and text:find(UI.C.warn, 1, true), text)''')

    def test_an_ending_named_later_joins_its_item_without_a_new_build(self):
        run(BASE + r'''local U = F.Util
        F.db.gearEndings = {}
        U.endingsChanged()
        history['g:500:#77'] = { scan = { at = now, market = 20000 } }
        history['g:501:#78'] = { scan = { at = now, market = 30000 } }
        local reads, usual = {}, F.Market.saleability
        F.Market.saleability = function(h, ...)
            for key, record in pairs(history) do if record == h then reads[key] = (reads[key] or 0) + 1 end end
            return usual(h, ...)
        end
        assert(D.siblingEstimate('g:500:sword of the eagle', now).n == 3, 'no name, no peer')
        assert(D.siblingEstimate('g:501:axe of the owl', now) == nil)
        reads = {}
        U.learnEnding(500, 77, 'Sword of the Boar')
        local e = D.siblingEstimate('g:500:sword of the eagle', now)
        assert(e.n == 4 and math.abs(e.perDay - 9 / 4) < 1e-9, 'the named ending counts: ' .. e.n)
        assert(reads['g:500:#77'] == 1)
        assert(not reads['g:501:axe of the owl'] and not reads['g:501:#78'], 'the other items are not read again')
        U.learnEnding(501, 78, 'Axe of the Boar')
        assert(D.siblingEstimate('g:501:axe of the owl', now).n == 1)
        U.endingsChanged()
        reads = {}
        assert(D.siblingEstimate('g:500:sword of the eagle', now).n == 4)
        assert(reads['g:501:#78'], 'all pairs changed: everything is read again')''')


class TooltipTests(unittest.TestCase):
    def test_gear_without_data_of_its_own_shows_its_other_versions(self):
        out = run(BASE + r'''fullScan()
        F.Market.usual = function(h) return type(h) == 'table' and h.scan and h.scan.market or nil end
        F.Trade.quote = function() return { why = 'similar', post = 19900, best = 'auction' } end
        tooltipLines = {}
        GameTooltip.itemLink = '|cff1eff00|Hitem:500::::::::::|h[Sword of the Eagle]|h|r'
        F.AH.keyFor = function() return 'g:500:sword of the eagle' end
        for _, fn in ipairs(tooltipCalls) do fn(GameTooltip) end
        return table.concat(tooltipLines, ' ## ')''')
        self.assertIn('Demand', out)
        self.assertIn('other versions', out)
        self.assertIn('~2.0', out)
        self.assertIn('~60%', out)

class BidSaleChanceTests(unittest.TestCase):
    def test_versions_that_never_sold_leave_it_to_the_items_own_listings(self):
        run(BASE + r'''for price in pairs(perDay) do perDay[price] = 0 end
        local key, falls = 'g:500:sword of the eagle', nil
        history[key] = { scan = { at = now, market = 10000 } }
        D.churnEstimate = function() return falls end
        local e = D.otherEstimate(key, 10000, 1, now)
        assert(e.perDay == 0 and e.n == 3 and e.saleChance == 0, tostring(e.saleChance))
        falls = { perDay = .5, saleChance = .2, churn = true }
        assert(D.otherEstimate(key, 10000, 1, now) == falls)''')

    def test_bid_sale_chance_uses_vendor_sales_or_other_versions(self):
        run(BASE + r'''F.AH.vendorPrice = function(id) return id == 7 and 500 or nil end
        local s, approx = F.Bids.saleChance({ key = 'i:7', id = 7, count = 2, value = 1000 }, now)
        assert(s == 1 and not approx, 'a merchant pays the worth')
        F.Deals.saleChanceAt = function() return 0.7 end
        s, approx = F.Bids.saleChance({ key = 'g:500:sword of the owl', id = 500, count = 1, value = 9000 }, now)
        assert(s == 0.7 and not approx, 'its own Sale chance at the usual price')
        F.Deals.saleChanceAt = function() return nil end
        s, approx = F.Bids.saleChance({ key = 'g:500:sword of the eagle', id = 500, count = 1, value = 9000, route = 'auction', exit = 10000 }, now)
        assert(s == 0.6 and approx, 'the other endings, marked')''')



class MyItemsSaleChanceTests(unittest.TestCase):
    def test_my_items_uses_other_versions_when_sale_chance_is_missing(self):
        from test_hidden_items import HIDE
        run(HIDE + r'''F.db.settings.vendorMargin = 0
        F.Data.market(F.db, F.Engine.scope()).history['i:30'] = { scan = { at = now, market = 5000 } }
        T.prices['i:30'] = { rows = { { unit = 4500, qty = 1 } }, at = now }
        T.setRouteChoice('i:30', 'auction')
        F.Deals.saleChanceAt = function() return nil end
        F.Deals.otherEstimate = function() return { saleChance = 0.5, perDay = 1, n = 2 } end
        UI.refresh()
        local text = row('i:30').cols[6]:GetText()
        assert(text:find('~50%', 1, true) and text:find(UI.C.warn, 1, true), text)''')

if __name__ == '__main__':
    unittest.main()
