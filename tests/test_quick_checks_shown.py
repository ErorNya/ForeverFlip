"""A quick scan checks only the finds a page of Deals shows with the filters of now. The server lets one check
through in about 1.2 seconds, and 163 finds took over three minutes with most of them hidden by the filters."""

import unittest

from test_addon import run

# Finds a merchant pays for: 60c lots for a price of 1s, and 10g lots for a price of 20g. `quick()` runs a
# whole quick scan and `searched` has the items that got an exact search.
BASE = r"""
local F = ForeverFlip
local D, S, s = F.Deals, F.Sniper, F.db.settings
enableBrowse(1000)
s.autoVerify, s.sniper, s.profileLimits = false, false, false
s.allMinSaleChance, s.allHideWeak, s.allReadyOnly = 0, false, false
money = 1000000000
local function cap(gold) F.Rules.apply(s, { allMaxGold = gold }, { allMaxGold = 'exact' }) end
cap(0)
local function cheap(id) addItem(id, 'Cloth ' .. id, 100, 'commodity'); addAuction(id, 60, 5) end
local function dear(id) addItem(id, 'Gem ' .. id, 200000, 'commodity'); addAuction(id, 100000, 1) end
local searched, order = {}, {}
local request = D.request
D.request = function(key, ...)
    searched[key] = (searched[key] or 0) + 1
    order[#order + 1] = key
    return request(key, ...)
end
local left
local function quick()
    assert(S.startQuick())
    local guard = 0
    while S.quick do
        if D.searching() then answer() elseif browsePendingNow() then browseAnswer() end
        run(0.5)
        left = left or select(3, S.quickProgress())
        guard = guard + 1
        assert(guard < 300, 'quick scan never ended')
    end
end
"""

# Resales without a history of sales: each has the profit and the Sale chance the test names.
RESALE = BASE + r"""
local chance = {}
local sale = D.dealSaleChance
D.dealSaleChance = function(d, now) if chance[d.key] then return chance[d.key] end return sale(d, now) end
local evaluate, threshold = D.evaluate, S.threshold
D.evaluate = function(g, ...)
    if not chance[g.key] then return evaluate(g, ...) end
    local unit = g.rows[1].unit
    return { key = g.key, id = g.id, kind = g.kind, mode = 'flip', qty = 1, cost = unit, maxUnit = unit,
        exit = unit * 3, profit = unit, roi = 1, lots = { { unit = unit, qty = 1 } } }
end
S.threshold = function(key, ...) if chance[key] then return 1000 end return threshold(key, ...) end
local function resale(id, p)
    addItem(id, 'Herb ' .. id, 1, 'commodity'); addAuction(id, 500, 5)
    chance['c:' .. id] = p
end
"""


class ShownFindsTests(unittest.TestCase):
    def test_finds_above_the_dearest_deal_shown_get_no_check(self):
        run(BASE + r"""
        cap(5)
        for id = 101, 105 do cheap(id) end
        for id = 201, 230 do dear(id) end
        quick()
        for id = 101, 105 do
            assert(searched['c:' .. id] == 1 and D.get('c:' .. id).verified, 'a find on the page was not checked')
        end
        assert(#order == 5, #order .. ' checks for 5 finds on the page')
        assert(left and left <= 5, 'the status counts checks that never come: ' .. tostring(left))
        assert(S.lastQuick.found == 35, 'every find is still counted')
        assert(F.Engine.message == 'quick_done', F.Engine.message)
        local d = D.get('c:201')
        assert(d and d.quick and not d.verified, 'a hidden find stays listed for another filter')
        """)

    def test_resales_below_minimum_sale_chance_get_no_check(self):
        run(RESALE + r"""
        s.allMinSaleChance = 0.45
        resale(301, 0.9); resale(302, 0.2); resale(303, 0.5); resale(304, 0.1)
        quick()
        assert(searched['c:301'] and searched['c:303'], 'a likely resale was not checked')
        assert(not searched['c:302'] and not searched['c:304'], 'a resale the page hides was checked')
        """)

    def test_hidden_finds_do_not_crowd_the_shown_ones_out_of_the_queue(self):
        run(BASE + r"""
        cap(5)
        S.KEPT, S.QUICK_KEPT = 5, 50
        for id = 201, 220 do addItem(id, 'Gem ' .. id, 500000, 'commodity'); addAuction(id, 100000, 1) end
        for id = 101, 107 do cheap(id) end
        quick()
        local checked = 0
        for id = 101, 107 do checked = checked + (searched['c:' .. id] and 1 or 0) end
        assert(checked == 5 and #order == 5, 'the best shown finds, as many as fit: ' .. table.concat(order, ' '))
        """)

    def test_stopping_early_leaves_the_sniper_its_usual_queue(self):
        run(BASE + r"""
        s.sniper = true
        S.KEPT, S.QUICK_KEPT = 5, 50
        for id = 101, 120 do cheap(id) end
        assert(S.startQuick())
        run(0.1); browseAnswer(); S.readBacklog()
        assert(#S.candidates == 20, #S.candidates)
        S.stopQuick()
        assert(#S.candidates == 5, #S.candidates)
        """)

    def test_the_queue_is_sifted_a_slice_a_frame(self):
        run(BASE + r"""
        cap(5)
        for id = 201, 210 do dear(id) end
        cheap(101)
        assert(S.startQuick())
        run(0.1); browseAnswer(); S.readBacklog()
        assert(S.quick.sift and #S.candidates == 11)
        local ms = 0
        debugprofilestop = function() ms = ms + 100 return ms end
        S.step(true)
        -- The queue is walked from its end: the merchant's cloth, the lowest return, comes first and stays.
        assert(S.quick.sift and #S.candidates == 11 and S.candidates[11].sifted and not S.candidates[10].sifted)
        S.step(true)
        assert(S.quick.sift and #S.candidates == 10, 'one find a frame when time is short: ' .. #S.candidates)
        assert(not D.snipe(), 'no check before the queue is sifted')
        for i = 1, 11 do S.step(true) end
        assert(not S.quick.sift and #S.candidates == 1 and S.candidates[1].key == 'c:101')
        """)

    def test_without_filters_every_find_is_checked(self):
        run(RESALE + r"""
        cheap(101); dear(201); resale(301, 0.1)
        quick()
        assert(searched['c:101'] and searched['c:201'] and searched['c:301'])
        """)

    def test_ready_to_buy_only_does_not_stop_the_checks(self):
        run(BASE + r"""
        s.allReadyOnly = true
        cheap(101); cheap(102)
        quick()
        assert(searched['c:101'] and searched['c:102'], 'only a check makes a find ready')
        """)

    def test_a_strategy_switched_off_in_all_is_checked_for_its_own_page(self):
        run(BASE + r"""
        s.allVendor = false
        cheap(101)
        quick()
        assert(searched['c:101'], 'To vendor still lists it')
        """)

    def test_the_shopping_list_and_the_chosen_row_are_checked_whatever_the_filters(self):
        run(BASE + r"""
        cap(5)
        for id = 201, 204 do dear(id) end
        F.Shopping.add('c:201', 150000, 1, 'Gem 201')
        local screen = F.Engine.screen
        F.Engine.screen = function()
            local out = screen()
            out.selected = 'c:202'
            return out
        end
        quick()
        assert(searched['c:201'], 'an item of the shopping list was not checked')
        assert(searched['c:202'], 'the row the player looks at was not checked')
        assert(not searched['c:203'] and not searched['c:204'])
        """)

    def test_a_find_that_needs_more_than_one_unit_is_checked_unless_its_sale_is_filtered(self):
        # One unit makes no deal here, so the find is not listed before its check.
        body = RESALE + r"""
        resale(301, 0.9); resale(302, 0.9)
        local built = D.evaluate
        D.evaluate = function(g, ...)
            if chance[g.key] and g.rows[1].qty == 1 then return nil, 'small' end
            return built(g, ...)
        end
        local at = { ['c:301'] = 0.9, ['c:302'] = 0.1 }
        D.saleChanceOf = function(key) return at[key], false end
        local history = F.Data.market(F.db, F.Engine.scope()).history
        for key in pairs(at) do history[key] = { scan = { market = 1500, at = now } } end
        F.Market.saleability = function() return { known = true, perDay = 9, pairs = 5 } end
        s.allMinSaleChance = @MINIMUM@
        quick()
        """
        run(body.replace("@MINIMUM@", "0.45") + r"""
        assert(searched['c:301'], 'a bulk find that sells was not checked')
        assert(not searched['c:302'], 'a bulk find the filter would hide was checked')
        """)
        run(body.replace("@MINIMUM@", "0") + "assert(searched['c:301'] and searched['c:302'])")

    def test_a_find_whose_kind_loads_late_is_judged_by_the_filters_too(self):
        run(BASE + r"""
        cap(5)
        dear(201); dear(202); cheap(101)
        items[202].cached = false
        assert(S.startQuick())
        run(0.1); browseAnswer(); run(0.1)
        assert(S.quick and S.quick.done and S.quick.pending)
        items[202].cached = true
        fire('ITEM_KEY_ITEM_INFO_RECEIVED', 202)
        fire('ITEM_DATA_LOAD_RESULT', 202, true)
        local guard = 0
        while S.quick do
            if D.searching() then answer() end
            run(0.5); guard = guard + 1; assert(guard < 100)
        end
        assert(#order == 1 and searched['c:101'], table.concat(order, ' '))
        """)

    def test_a_hidden_find_is_found_again_by_the_next_quick_scan(self):
        run(BASE + r"""
        cap(5)
        dear(201)
        quick()
        assert(#order == 0)
        cap(0)
        F.Engine.changed()
        quick()
        assert(searched['c:201'] == 1, 'the filter is gone, so the find is checked')
        """)


if __name__ == "__main__":
    unittest.main()
