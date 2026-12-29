"""Craft takes only the units its product sells: the rest of the stack goes its next best way."""
import unittest

from test_addon import run
from test_vendor_consistency import CRAFTED_MATERIAL

SHARE = CRAFTED_MATERIAL + '''local C, M = F.Crafting, F.Market
local rate, onAuction = 3, true
local routes = C.materialRoutes
C.materialRoutes = function(id, limit)
    local list = routes(id, limit)
    for _, r in ipairs(list) do r.row.perDay, r.row.route = rate, onAuction and 'auction' or 'vendor' end
    return list
end
local function way() return T.sellWay('c:10', 10) end
local function quoted(net, best) -- the auction house leaves `net`, a merchant pays 20
    local quote = T.quote
    T.quote = function(...)
        local q = quote(...)
        if q then q.net, q.value, q.vendor, q.best, q.guess = net, math.max(net, 20), 20, best, nil end
        return q
    end
end
local function posting()
    for _, item in ipairs((T.toPostAll())) do if item.key == 'c:10' then return item end end
end
local function vendoring()
    local n = 0
    for _, v in ipairs(T.vendorSellList()) do if v.key == 'c:10' then n = n + v.count end end
    return n
end
'''


class CraftShareTests(unittest.TestCase):
    def test_only_what_the_product_sells_is_crafted(self):
        run(SHARE + '''local name, _, q = way()
        assert(name == 'craft' and q.craftUnits == 6, 'three sell a day, two cloth each: ' .. tostring(q.craftUnits))
        C.have = function() return 1 end
        F.Engine.changed()
        assert(select(3, way()).craftUnits == 4, 'one is made already')
        rate = 100; F.Engine.changed()
        assert(way() == 'craft' and not posting(), 'all fifteen fit')
        rate, onAuction = 0, false; F.Engine.changed()
        assert(way() == 'craft' and select(3, way()).craftUnits == nil, 'a merchant takes any number')
        rate, onAuction = 0.4, true; F.Engine.changed()
        assert(way() ~= 'craft', 'less than one sale a day: the next best way')''')

    def test_the_rest_is_posted_and_the_share_stays(self):
        run(SHARE + '''C.have = function() return 0 end
        T.prices['c:10'] = { at = now, rows = { { unit = 400, qty = 10 } } }
        quoted(300, 'auction')
        local name, _, q = way()
        assert(name == 'craft' and q.nextWay == 'auction' and q.craftUnits == 6, name .. tostring(q.nextWay))
        assert(posting(), 'nine of fifteen are to post')
        for _ = 1, 3 do T.postAll() end
        local last = T.lastPost
        assert(last and last.key == 'c:10' and last.qty == 9, last and last.qty)''')

    def test_simple_shows_and_posts_only_the_rest(self):
        for cap in (2, 1):
            with self.subTest(cap=cap):
                run(SHARE + '''C.have = function() return 0 end
                T.prices['c:10'] = { at = now, rows = { { unit = 400, qty = 10 } } }
                quoted(300, 'auction')
                F.Rules.apply(F.db.settings, { listingCap = %d }, { listingCap = 'exact' })
                owned = { { auctionID = 11, itemKey = { itemID = 10 }, quantity = 1, buyoutAmount = 399, status = 0,
                    timeLeftSeconds = 7200 } }
                fire('OWNED_AUCTIONS_UPDATED')
                UI.frame:Hide(); UI.setMode('simple'); UI.showSimple()
                UI.simple.tabs.sell:Click()
                T.prices['c:10'] = { at = now, rows = { { unit = 400, qty = 10 } } }
                UI.refresh()
                local w = UI.simple
                assert(w.main:GetText() == '%s', w.main:GetText())
                local total = w.total:GetText()
                w.main:Click()
                local p = lastCall('PostCommodity')
                assert(p[4] == 9, 'six stay for the recipe: ' .. p[4])
                assert(total:gsub('|c%%x%%x%%x%%x%%x%%x%%x%%x', ''):gsub('|r', '') == '5s 40c', total)''' % (cap, 'Post next' if cap == 2 else 'Approve once'))

    def test_the_rest_goes_to_the_merchant_in_whole_stacks(self):
        run(SHARE + '''C.have = function() return 0 end
        putBag(0, 1, 10, 5); putBag(0, 2, 10, 5); putBag(0, 3, 10, 5)
        F.AH.invalidateBags()
        quoted(10, 'vendor')
        local name, _, q = way()
        assert(name == 'craft' and q.nextWay == 'vendor', name .. tostring(q.nextWay))
        assert(vendoring() == 5, 'one stack: a second would take the share: ' .. vendoring())''')

    def test_my_items_says_how_many(self):
        code = SHARE + '''C.have = function() return 0 end
        UI.show('sell'); UI.sellSelected = F.AH.bagItems()[1]; UI.refreshSell()
        local text = UI.sellTable.rows[1].cols[3]:GetText()
        assert(text:find('Craft', 1, true) and text:find('6', 1, true), text)
        local lines = table.concat(UI.bestLines(UI.sellTable.rows[1].bestWay), ' ')
        assert(lines:find('only 6 of 15', 1, true), lines)'''
        run(code)


if __name__ == '__main__':
    unittest.main()
