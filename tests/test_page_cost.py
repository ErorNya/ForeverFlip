"""What a redraw of Deals, Advisor and Buy may cost. The limits count Lua steps and calls, not time, so a slow
computer does not fail them."""

import unittest

from test_addon import QUIET_SETUP, run
from test_buy_navigation import BUY
from test_buy_versions import STARS
from test_essences import PAIR


STEPS = """
local function steps(fn)
    fn()
    local n = 0
    debug.sethook(function() n = n + 1 end, '', 100)
    for _ = 1, 10 do fn() end
    debug.sethook()
    return n * 10
end
"""

# A scan of 300 materials that sell, every one of them a deal.
HOUSE = QUIET_SETUP + STEPS + """
local A, D, E, M, U = F.Advisor, F.Deals, F.Engine, F.Market, F.Util
money = 50000000
F.db.settings.minProfit, F.db.settings.minROI, F.db.settings.allMinSaleChance = 100, 0.1, 0
local history = F.Data.market(F.db, E.scope()).history
for id = 1001, 1300 do
    local p = 1000 + id * 7919 % 9000
    addItem(id, 'Ware ' .. id, 50, 'commodity')
    for i = 1, 6 do addAuction(id, math.floor(p * (0.5 + i * 0.1)), 5, 'S' .. i) end
    local h = { days = {}, scan = { at = now, low = p, market = p, above = { 20, 20, 20, 20 } } }
    for i = 1, 14 do h.days[i] = { d = math.floor(now / 86400) - 15 + i, m = p, min = p - 10, n = 40, s = 10 } end
    for _ = 1, 6 do M.recordSales(h, { [p] = 10 }, 3600 * 4, now) end
    history['c:' .. id] = h
end
now = now + 1200
fullScan()
for _ = 1, 40 do run(0.05) end
assert(#D.list >= 300, #D.list)
"""

# Resales the plan reads as they are: `gold` is what each is expected to bring.
FOUND = QUIET_SETUP + STEPS + """
local A, D, E, U = F.Advisor, F.Deals, F.Engine, F.Util
local function deal(id, gold)
    return { key = 'c:' .. id, id = id, mode = 'flip', profit = gold * 2, ev = gold, cost = 100, qty = 1, perDay = 24 }
end
local function buy()
    for _, a in ipairs(A.plan()) do if a.id == 'buy' then return a end end
end
local asked = 0
local itemInfo = U.itemInfo
U.itemInfo = function(id) asked = asked + 1 return itemInfo(id) end
"""


class Deals(unittest.TestCase):
    def test_a_redraw_costs_little_for_each_deal(self):
        run(HOUSE + """
        UI.show('deals:all')
        local function redraw() E.changed() E.hold(true) UI.refresh() E.hold(false) end
        for _ = 1, 40 do run(0.05) end
        local all, half = D.list, {}
        local whole = steps(redraw)
        for i = 1, 150 do half[i] = all[i] end
        D.list = half
        local each = (whole - steps(redraw)) / (#all - 150)
        assert(each < 880, each .. ' steps a deal')
        """)

    def test_the_kinds_are_asked_about_once_a_walk(self):
        run(HOUSE + """
        UI.show('deals:all')
        local asked, skips = 0, F.Sniper.skipsKinds
        F.Sniper.skipsKinds = function() asked = asked + 1 return skips() end
        E.changed() UI.refresh()
        assert(asked < 40, asked .. ' times for 300 deals')
        """)

    def test_a_kind_switched_off_still_leaves_the_page_and_its_count(self):
        run(HOUSE + """
        F.db.settings.sniperNoMaterials = true
        F.Compat.itemClass = function(id) return id <= 1100 and 7 or 0 end
        E.changed() F.DealAll.nextRound()
        local left = 0
        for _, d in ipairs(D.list) do left = left + (d.id > 1100 and 1 or 0) end
        assert(left >= 200 and left <= #D.list - 100 and #D.visible('flip') == left, #D.visible('flip'))
        assert(F.DealAll.countRoutes().flip == left, F.DealAll.countRoutes().flip)
        """)


class Plan(unittest.TestCase):
    def test_only_the_deals_a_hover_shows_are_named(self):
        run(FOUND + """
        for i = 1, 200 do addItem(1000 + i, 'Ware ' .. i, 1, 'commodity') D.list[i] = deal(1000 + i, 1000 + i) end
        local a = buy()
        assert(a.count == 200 and #a.items == 200, #a.items)
        for i = 1, 5 do assert(a.items[i].name == 'Ware ' .. 201 - i and a.items[i].gold == 1201 - i, i) end
        assert(asked < 20, asked .. ' names for five')
        """)

    def test_deals_that_bring_the_same_still_stand_by_name(self):
        run(FOUND + """
        for i, name in ipairs({ 'Pear', 'Apple', 'Quince', 'Fig' }) do
            addItem(1000 + i, name, 1, 'commodity')
            D.list[i] = deal(1000 + i, 500)
        end
        local items = buy().items
        assert(items[1].name == 'Apple' and items[2].name == 'Fig' and items[4].name == 'Quince', items[1].name)
        """)

    def test_the_first_five_are_those_a_full_sort_would_name(self):
        run(FOUND + """
        local seed = 7
        for round = 1, 60 do
            D.list = {}
            local want = {}
            for i = 1, round do
                seed = (seed * 1103515245 + 12345) % 2147483648
                local id, gold = 1000 + i, math.floor(seed / 65536) % 12 + 1
                addItem(id, 'Ware ' .. string.char(65 + i % 26) .. i, 1, 'commodity')
                D.list[i], want[i] = deal(id, gold), { name = 'Ware ' .. string.char(65 + i % 26) .. i, gold = gold }
            end
            table.sort(want, function(a, b) if a.gold ~= b.gold then return a.gold > b.gold end return a.name < b.name end)
            E.changed()
            local a, sum, whole = buy(), 0, 0
            for i, e in ipairs(want) do sum, whole = sum + e.gold, whole + a.items[i].gold end
            assert(#a.items == round and sum == whole, 'none is lost or doubled')
            for i = 1, math.min(5, round) do assert(a.items[i].name == want[i].name, round .. ' ' .. i) end
        end
        """)

    def test_a_reset_without_a_sale_chance_is_not_asked_again_at_once(self):
        run(FOUND + """
        local d = deal(1001, 500)
        addItem(1001, 'Ware', 1, 'commodity')
        d.strategy, d.exit, d.ev, d.forecast = 'median', 900, nil, { price = 900, bought = 1 }
        D.list[1] = d
        local calls, chance = 0, nil
        D.dealSaleChance = function() calls = calls + 1 return chance end
        assert(buy().gold == 0 and buy().gold == 0 and calls == 1, calls)
        d.exit, d.forecast = 950, { price = 950, bought = 1 }
        assert(buy().gold == 0 and calls == 2, 'another price is another question')
        chance = 1
        assert(buy().gold == 0)
        now = now + A.SILENT_KEEP
        assert(buy().gold == d.profit, buy().gold)
        """)

    def test_the_best_buys_are_kept_with_the_plan(self):
        run(FOUND + """
        for i = 1, 200 do addItem(1000 + i, 'Ware ' .. i, 1, 'commodity') D.list[i] = deal(1000 + i, 1000 + i) end
        money = 1000000
        UI.planExpanded = true
        UI.show('advisor:plan') UI.refresh()
        local built, fastDeals = 0, A.fastDeals
        A.fastDeals = function(n) built = built + 1 return fastDeals(n) end
        UI.refresh() UI.refresh()
        assert(built == 0, built)
        E.changed() UI.refresh()
        assert(built == 1, 'new data makes a new list')
        money = 500 fire('PLAYER_MONEY')
        assert(#A.shownBasket().deals == 5, #A.shownBasket().deals)
        """)

    def test_an_essence_dearer_than_what_it_makes_is_left_at_once(self):
        run(PAIR + """
        local asked, rateOf = {}, D.rateOf
        D.rateOf = function(key, ...) asked[#asked + 1] = key return rateOf(key, ...) end
        local found = DE.conversions()
        assert(#found == 1 and found[1].id == LESSER, #found)
        assert(#asked == 1 and asked[1] == 'c:' .. GREATER, table.concat(asked, ' '))
        """)


class Buy(unittest.TestCase):
    def test_a_list_of_favorites_costs_nothing_while_it_is_closed(self):
        run(BUY + STEPS + """
        UI.win.show('buy')
        local before = steps(UI.refresh)
        F.db.settings.favorites = F.db.settings.favorites or {}
        for i = 1, 400 do F.db.settings.favorites['c:' .. 1000 + i] = true end
        local after = steps(UI.refresh)
        assert(after < before + 200, before .. ' to ' .. after)
        """)

    def test_the_open_list_is_not_built_to_learn_that_it_has_an_item(self):
        run(BUY + STARS + """
        local S = F.Shopping
        F.db.settings.favorites = F.db.settings.favorites or {}
        for i = 1, 50 do F.db.settings.favorites['c:' .. 1000 + i] = true end
        UI.win.show('buy')
        favorites()
        local built, watchKeys = 0, S.watchKeys
        S.watchKeys = function(...) built = built + 1 return watchKeys(...) end
        UI.refresh() UI.refresh()
        assert(built == 0, built)
        """)

    def test_watching_agrees_with_the_list(self):
        run(BUY + """
        local S = F.Shopping
        local function same(fav, want)
            assert(S.watching(fav) == want and (#S.watchKeys(fav) > 0) == want, tostring(want))
        end
        same({}, false)
        same({ ['c:71'] = false }, false)
        same({ ['c:71'] = true }, true)
        S.block('c:71')
        same({ ['c:71'] = true }, false)
        S.add('c:72', 100, nil, 'Tin Ore')
        same({}, true)
        """)


class Scan(unittest.TestCase):
    def test_an_ending_as_dear_as_the_others_is_passed_over_without_a_table(self):
        run(QUIET_SETUP + """
        local M, D = F.Market, F.Deals
        for id = 2001, 2020 do
            addItem(id, 'Blade ' .. id, 500, 'gear')
            for i, ending in ipairs({ 'the Bear', 'the Owl', 'the Eagle', 'the Whale', 'the Boar' }) do
                local price = id == 2020 and i == 1 and 3000 or 10000 + i
                addAuction(id, price, 1, 'S' .. i, 'Blade ' .. id .. ' of ' .. ending)
            end
        end
        local asked, median = 0, M.median
        local endingLead, leads = M.endingLead, 0
        M.endingLead = function(...) leads = leads + 1 return endingLead(...) end
        M.median = function(list) if #list == 4 then asked = asked + 1 end return median(list) end
        fullScan()
        assert(leads == 1, leads)
        assert(asked <= 2, asked .. ' for the one cheap ending of 100')
        """)


if __name__ == "__main__":
    unittest.main()
