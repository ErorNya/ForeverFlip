"""The four filters of Settings > Buying on the page of every strategy of Deals, not on All alone."""
import unittest

from test_addon import SETUP, run, runtime
from test_classic_ui import classic
from test_transfer import TWO_HOUSES

WINDOWS = (runtime, classic)

# One deal of each strategy below and one above every filter: cheap and likely to sell, dear or not.
BASE = r'''
local F, D, T, UI = ForeverFlip, ForeverFlip.Deals, ForeverFlip.Trade, ForeverFlip.UI
local A, R, s = F.DealAll, F.Rules, F.db.settings
s.profileLimits, s.allReadyOnly, s.allHideWeak, s.allMinSaleChance = false, false, false, 0
money = 100000000
R.apply(s, { allMaxGold = 0 }, { allMaxGold = 'exact' })
local chance = {}
D.dealSaleChance = function(d) return chance[d.key] end
D.list = {}
local function deal(id, mode, more)
    addItem(id, 'Item ' .. id, 500, 'commodity')
    local d = { key = 'c:' .. id, id = id, kind = 'commodity', link = link(id), mode = mode, qty = 1,
        cost = 10000, profit = 400, maxUnit = 10000, exit = 20000, verified = now,
        lots = { { unit = 10000, qty = 1 } } }
    for k, v in pairs(more or {}) do d[k] = v end
    D.list[#D.list + 1] = d
    chance[d.key] = .9
    return d
end
local function cap(gold) R.apply(s, { allMaxGold = gold }, { allMaxGold = 'exact' }) end
local function redraw() F.Engine.changed(); now = now + 1; for _, d in ipairs(D.list) do
    if d.verified then d.verified = now end end; UI.refresh() end
local function keys(page)
    local out = {}
    for _, d in ipairs(UI.dealsForView(page)) do out[#out + 1] = d.key end
    table.sort(out)
    return table.concat(out, ' ')
end
local function badge(page) -- only the Modern menu has numbers
    return (A.count(UI.common.allView(), page))
end
'''


class PageTests(unittest.TestCase):
    def test_simple_buy_uses_the_same_buying_filters_as_all(self):
        for build in WINDOWS:
            with self.subTest(window=build.__name__):
                build().execute(BASE + r'''
                deal(1, 'flip'); deal(2, 'flip', { cost = 90000 }); deal(3, 'flip')
                chance['c:3'] = .2
                cap(5); s.allMinSaleChance = .6
                UI.showSimple(); UI.refreshSimple()
                assert(#UI.simpleState.visible == 1 and UI.simpleState.visible[1] == 'c:1',
                    'Simple ignored cost or Sale chance')
                assert(UI.simple.rows[1].key == 'c:1' and not (UI.simple.rows[2] and UI.simple.rows[2]:IsShown()))
                s.allMinSaleChance = .1
                F.Engine.changed(); UI.refreshSimple()
                local seen = {}
                for _, key in ipairs(UI.simpleState.visible) do seen[key] = true end
                assert(seen['c:1'] and seen['c:3'] and not seen['c:2'], 'Simple did not refresh filters')''')

    def test_the_cost_and_the_sale_chance_hold_on_every_strategy(self):
        for build in WINDOWS:
            with self.subTest(window=build.__name__):
                build().execute(BASE + r'''
                deal(1, 'flip'); deal(2, 'flip', { cost = 90000 }); deal(3, 'flip')
                deal(4, 'flip', { strategy = 'median' }); deal(5, 'flip', { strategy = 'median' })
                deal(6, 'vendor'); deal(7, 'vendor', { cost = 90000 })
                deal(8, 'disenchant'); deal(9, 'disenchant', { cost = 90000 })
                chance['c:3'], chance['c:5'], chance['c:6'], chance['c:8'] = .2, .2, nil, nil
                assert(keys('flip') == 'c:1 c:2 c:3' and keys('vendor') == 'c:6 c:7', 'no filter is on')
                cap(5); s.allMinSaleChance = .6
                UI.show('deals:flip'); redraw()
                for page, left in pairs({ flip = 'c:1', median = 'c:4', vendor = 'c:6', disenchant = 'c:8' }) do
                    assert(keys(page) == left, page .. ': ' .. keys(page))
                    assert(badge(page) == 1, page .. ' counts ' .. badge(page))
                    assert(A.countRoutes(nil, UI.common.allView())[page] == 1, page)
                end
                assert(keys('all'):find('c:1') and not keys('all'):find('c:2'), 'All as before')''')

    def test_the_whole_offer_of_a_vendor_deal_is_what_its_cost_is(self):
        run(BASE + r'''
        deal(1, 'vendor', { offer = { cost = 90000, qty = 9, profit = 900 } })
        cap(5)
        assert(keys('vendor') == '' and keys('all') == '')''')

    def test_a_lot_that_pays_two_ways_stays_on_the_page_its_route_passes(self):
        run(BASE + r'''
        local d = deal(1, 'vendor')
        d.alt = { key = d.key, id = 1, kind = 'commodity', mode = 'flip', qty = 1, cost = 10000, profit = 300,
            exit = 20000, verified = now }
        chance['c:1'], s.allMinSaleChance = .1, .6
        assert(keys('vendor') == 'c:1' and keys('flip') == '')''')

    def test_limited_data_hides_resales_on_their_pages(self):
        run(BASE + r'''
        deal(1, 'flip'); deal(2, 'flip', { strategy = 'median' }); deal(3, 'vendor')
        s.allHideWeak = true
        assert(keys('flip') == '' and keys('median') == '' and keys('vendor') == 'c:3')
        F.Market.saleability = function() return { known = true, pairs = 3 } end
        F.Data.market(F.db, F.Engine.scope()).history['c:1'] = {}
        F.Data.market(F.db, F.Engine.scope()).history['c:2'] = {}
        redraw(); A.nextRound()
        for _, d in ipairs(D.list) do d.checkedAt = now end -- the kept answers are asked again
        assert(keys('flip') == 'c:1' and keys('median') == 'c:2', keys('flip'))''')

    def test_crafting_levelling_and_the_shopping_list_have_no_filter(self):
        run(BASE + r'''
        cap(5); s.allReadyOnly, s.allHideWeak, s.allMinSaleChance = true, true, .9
        for _, page in ipairs({ 'crafting', 'levelling', 'shop' }) do
            local rules = A.rules(UI.common.allView(), page)
            assert(not rules.filters and not rules.readyOnly and not rules.cap, page)
        end
        local asked
        F.Shopping.keys = function() asked = true return { 'c:1', 'c:2' } end
        deal(1, 'shop', { cost = 90000 })
        assert(D.forPurchase('c:1', 'shop'), 'a deal of the list is bought from its own page')''')

    def test_the_page_says_what_it_hides_and_why_it_is_empty(self):
        for build in WINDOWS:
            with self.subTest(window=build.__name__):
                build().execute(BASE + r'''
                deal(1, 'flip'); deal(2, 'flip', { cost = 90000 })
                cap(5)
                UI.show('deals:flip')
                local said
                local set = UI.dealBox.set
                UI.dealBox.set = function(lines, key) said = table.concat(lines, ' ') return set(lines, key) end
                redraw()
                assert(said:find('Hidden by the filters: 1 over Maximum deal cost', 1, true), said)
                cap(.5); redraw()
                local why = UI.dealTable.empty:GetText()
                assert(why:find('2 over Maximum deal cost', 1, true), why)
                cap(0); redraw()
                assert(not said:find('Hidden', 1, true), said)''')

    def test_a_hidden_deal_is_not_kept_selected(self):
        for build in WINDOWS:
            with self.subTest(window=build.__name__):
                build().execute(BASE + r'''
                deal(1, 'flip'); deal(2, 'flip')
                UI.show('deals:flip')
                UI.selected = 'c:2'; redraw()
                assert(UI.selected == 'c:2')
                chance['c:2'], s.allMinSaleChance = .1, .6
                redraw()
                assert(UI.selected == nil, 'Buy never takes a lot out of sight')
                -- While its price is asked the row stays: the check clears the figures the filters read.
                D.queued['c:2'] = { key = 'c:2', source = 'manual' }
                UI.selected = 'c:2'; redraw()
                assert(UI.selected == 'c:2' and keys('flip') == 'c:1 c:2', keys('flip'))
                D.queued['c:2'] = nil; redraw()
                assert(UI.selected == nil and keys('flip') == 'c:1')''')

    def test_a_deal_opened_from_its_banner_shows_past_the_filters_while_it_is_chosen(self):
        for build in WINDOWS:
            with self.subTest(window=build.__name__):
                build().execute(BASE + r'''
                deal(1, 'flip'); deal(2, 'flip', { cost = 90000 })
                cap(5)
                assert(UI.openNoticeDeal('c:2'))
                assert(UI.filter == 'flip' and UI.selected == 'c:2', tostring(UI.selected))
                UI.refresh()
                assert(UI.selected == 'c:2' and keys('flip') == 'c:1 c:2', keys('flip'))
                UI.selectDeal('c:1')
                assert(keys('flip') == 'c:1', 'the next choice ends it')''')


class ReadyTests(unittest.TestCase):
    def test_check_all_reaches_the_offers_only_ready_hides(self):
        for build in WINDOWS:
            with self.subTest(window=build.__name__):
                build().execute(BASE + r'''
                deal(1, 'flip'); deal(2, 'flip', { verified = false }); deal(3, 'flip', { verified = false, cost = 90000 })
                s.allReadyOnly = true; cap(5)
                UI.show('deals:flip'); redraw()
                assert(keys('flip') == 'c:1', keys('flip'))
                local scope, found = UI.statusTargets()
                table.sort(found)
                assert(scope == 'deals:flip' and table.concat(found, ' ') == 'c:1 c:2', table.concat(found, ' '))
                D.list[1].verified = false; redraw()
                local why = UI.dealTable.empty:GetText()
                assert(why:find('2 not ready to buy', 1, true) and why:find('1 over Maximum', 1, true), why)
                cap(0); redraw()
                why = UI.dealTable.empty:GetText()
                assert(why:find('Waiting for a check: 3. Use Check all', 1, true), why)
                assert(UI.hasStatusTargets(), 'so the button has work')''')

    def test_the_text_filter_narrows_what_check_all_asks_for(self):
        run(BASE + r'''
        deal(1, 'flip', { verified = false }); deal(2, 'flip', { verified = false, profit = 90000 })
        s.allReadyOnly = true
        UI.show('deals:flip')
        UI.dealSearch:SetText('>5g'); redraw()
        local _, found = UI.statusTargets()
        assert(#found == 1 and found[1] == 'c:2', table.concat(found, ' '))''')


class BuyTests(unittest.TestCase):
    def test_buy_first_and_buy_next_pass_over_hidden_deals(self):
        for build in WINDOWS:
            with self.subTest(window=build.__name__):
                build().execute(BASE + r'''
                deal(1, 'vendor', { cost = 90000, profit = 9000, exit = 99000, lots = { { unit = 90000, qty = 1 } } })
                deal(2, 'vendor'); deal(3, 'vendor', { verified = false })
                UI.show('deals:vendor'); redraw()
                assert(T.runCount() == 3 and D.best().key == 'c:1')
                cap(5); redraw()
                assert(T.runCount() == 2 and T.runTargets(true)[1].key ~= 'c:1', T.runCount())
                assert(D.best().key == 'c:2', D.best().key)
                -- Both check a lot before they buy it, so a lot without a check is theirs to take.
                s.allReadyOnly = true; redraw()
                assert(keys('vendor') == 'c:2' and T.runCount() == 2, T.runCount())
                T.run = { route = 'vendor', key = 'c:3', skipped = {}, bought = 0, clicked = now }
                assert(keys('vendor') == 'c:2 c:3', 'the lot of the next click is on the page')
                T.run = nil''')


BIDS = BASE + r'''
local list = {}
for id = 1, 4 do
    addItem(id, 'Item ' .. id, 500, 'commodity')
    list[id] = { key = 'c:' .. id, id = id, kind = 'commodity', count = 1, value = 500, ends = now + 9999 }
end
local rows = {
    ['c:1'] = { qty = 1, cost = 10000, exit = 20000, profit = 400, route = 'auction' },
    ['c:2'] = { qty = 1, cost = 90000, exit = 99000, profit = 400, route = 'auction' },
    ['c:3'] = { qty = 1, cost = 10000, exit = 20000, profit = 400, route = 'auction' },
    ['c:4'] = { qty = 1, cost = 10000, exit = 20000, profit = 400, route = 'vendor' },
}
local bidChance = { ['c:1'] = .9, ['c:2'] = .9, ['c:3'] = .1 }
F.Bids.current = function() return list end
F.Bids.figures = function(c) local out = {} for k, v in pairs(rows[c.key]) do out[k] = v end return out end
F.Bids.saleChance = function(c, _, row) return row.route == 'vendor' and 1 or bidChance[c.key], false end
F.Sellers.status = function() return 'known' end
local function bids()
    local out = {}
    for _, c in ipairs(UI.bidTable.sorted) do out[#out + 1] = c.key end
    table.sort(out)
    return table.concat(out, ' ')
end
'''


class BidTests(unittest.TestCase):
    def test_bids_keep_to_the_filters_and_the_menu_counts_them(self):
        for build in WINDOWS:
            with self.subTest(window=build.__name__):
                build().execute(BIDS + r'''
                UI.show('bids'); redraw()
                assert(bids() == 'c:1 c:2 c:3 c:4', bids())
                cap(5); s.allMinSaleChance = .6; redraw()
                assert(bids() == 'c:1 c:4' and UI.common.bidCount() == 2, bids())
                s.allHideWeak = true; redraw()
                assert(bids() == 'c:4', 'a merchant needs no sales data: ' .. bids())''')

    def test_an_unchecked_bid_waits_for_check_all(self):
        for build in WINDOWS:
            with self.subTest(window=build.__name__):
                build().execute(BIDS + r'''
                s.allReadyOnly = true; cap(5)
                UI.show('bids'); redraw()
                assert(bids() == '', bids())
                local why = UI.bidTable.empty:GetText()
                assert(why:find('3 not ready to buy', 1, true), why)
                local _, found = UI.statusTargets()
                table.sort(found)
                assert(table.concat(found, ' ') == 'c:1 c:3 c:4', table.concat(found, ' '))
                rows['c:1'].offer = { bid = 10000, qty = 1 }
                redraw()
                assert(bids() == 'c:1', bids())''')


class TripTests(unittest.TestCase):
    TRIP = SETUP + TWO_HOUSES + r'''
    local R, s = F.Rules, F.db.settings
    s.profileLimits, s.allMinSaleChance, s.allReadyOnly = false, 0, false
    R.apply(s, { allMaxGold = 0 }, { allMaxGold = 'exact' })
    F.Data.market(F.db, home).history['c:100'] = {}
    F.Data.market(F.db, neutral).history['c:100'] = {}
    local sells, compared = .9, F.Advisor.houses()
    F.Advisor.houses = function() return compared, 2 end -- kept between redraws, as the comparison is
    F.Deals.houseSales = function() return 5, sells, false end
    local function plan() return F.Transfer.plan('out', 100000, 16) end
    '''

    def test_goods_over_the_cost_or_under_the_sale_chance_are_not_taken_along(self):
        run(self.TRIP + r'''
        assert(#plan().lines == 1 and plan().hidden == nil)
        R.apply(s, { allMaxGold = .05 }, { allMaxGold = 'exact' })
        assert(#plan().lines == 0 and plan().hidden.cost == 1)
        assert(not F.Transfer.start('out'), 'a hidden line is never on the shopping list')
        R.apply(s, { allMaxGold = 0 }, { allMaxGold = 'exact' })
        s.allMinSaleChance = .6
        assert(#plan().lines == 1)
        sells = .2
        assert(#plan().lines == 1, 'the answer is kept, since the menu asks on every redraw')
        now = now + F.Transfer.CHANCE_KEEP + 1
        assert(#plan().lines == 0 and plan().hidden.saleChance == 1 and F.Transfer.offerCount('out') == 0)''')

    def test_old_answers_are_asked_again_a_few_at_a_time(self):
        run(self.TRIP + r'''
        local rows, asked = {}, 0
        for i = 1, 40 do
            addItem(500 + i, 'Item ' .. i, 5, 'commodity')
            rows[i] = { from = home, to = neutral, key = 'c:' .. 500 + i, name = 'x', fresh = true, gain = 1, buy = 100,
                profit = 100, sell = 260, carry = 1, carryMost = 1, perDay = 5, listed = 0 }
        end
        F.Advisor.houses = function() return rows, 2 end
        F.Deals.houseSales = function() asked = asked + 1 return 5, sells, false end
        s.allMinSaleChance, sells = .6, .2
        assert(#plan().lines == 0 and asked == 40)
        plan()
        assert(asked == 40, 'kept')
        now, sells = now + F.Transfer.CHANCE_KEEP + 1, .9
        assert(#plan().lines == F.Transfer.CHANCE_ASKS and asked == 40 + F.Transfer.CHANCE_ASKS, asked)
        s.allMinSaleChance = .95
        assert(#plan().lines == 0, 'another minimum reads the kept answers')''')

    def test_all_names_what_the_trip_leaves_out(self):
        run(self.TRIP + r'''
        s.allMinSaleChance, sells = .95, .5
        F.Engine.changed()
        local hidden = {}
        local rows = F.DealAll.info(UI.common.allView(), now, {}, hidden)
        assert(#rows == 0 and hidden.saleChance == 1, tostring(hidden.saleChance))''')

    def test_only_ready_deals_leaves_the_plan_and_a_trip_under_way_is_never_filtered(self):
        run(self.TRIP + r'''
        s.allReadyOnly = true
        assert(#plan().lines == 1, 'nothing of a trip is checked before it starts')
        assert(F.Transfer.start('out'))
        s.allMinSaleChance, sells = .95, .1
        F.Engine.changed()
        UI.show('transfer')
        assert(UI.transferCount() == 1 and UI.transferState.table.rows[1]:IsShown())''')

    def test_the_page_says_which_filter_emptied_it(self):
        for build in WINDOWS:
            with self.subTest(window=build.__name__):
                build().execute((self.TRIP if build is runtime else self.TRIP.replace(SETUP, '')) + r'''
                s.allMinSaleChance, sells = .95, .5
                F.Engine.changed()
                UI.show('transfer'); UI.refresh()
                if UI.transferState then
                    local why = UI.transferState.table.empty:GetText()
                    assert(why:find('1 below Minimum sale chance 95%', 1, true), why)
                end''')


if __name__ == "__main__":
    unittest.main()
