"""Check my list: one click asks the auction house for every starred and listed item, 100 to a request."""

import unittest

from test_addon import run
from test_buy_advice import ORE
from test_buy_navigation import BUY
from test_buy_versions import STARS
from test_retail_levels import RETAIL


LOGIC = BUY + ORE + """
local S = F.Shopping
local asked = {}
local plainSearch = C_AuctionHouse.SearchForItemKeys
C_AuctionHouse.SearchForItemKeys = function(keys, sorting)
    local ids = {}
    for i, k in ipairs(keys) do ids[i] = k.itemID end
    asked[#asked + 1] = ids
    return plainSearch(keys, sorting)
end
local function list(t) local out = {} for i, k in ipairs(t) do out[i] = k end table.sort(out) return table.concat(out, ' ') end
-- Every page of every request, as the server sends them.
local function answers()
    for _ = 1, 400 do
        if browsePendingNow() then browseAnswer() end
        run(0.1)
        if not S.lookup then return end
    end
    error('the check never ended')
end
"""


class Keys(unittest.TestCase):
    def test_starred_and_listed_items_come_once(self):
        run(LOGIC + """
        addItem(72, 'Tin Ore', 8, 'commodity')
        S.add('c:71', 100, nil, 'Copper Ore')
        S.add('c:72', 100, nil, 'Tin Ore')
        assert(list(S.watchKeys({ ['c:71'] = true, ['c:73'] = true, ['c:74'] = false })) == 'c:71 c:72 c:73')
        """)

    def test_gear_starred_by_name_is_asked_by_its_number(self):
        run(LOGIC + """
        addItem(20, 'Northern Shortsword', 1070, 'gear')
        local new = U.key('gear', 20, 'Northern Shortsword of Healing')
        U.currentKey = function(key) return key == 'g:20:northern shortsword of healing' and 'g:20:#9' or key end
        assert(list(S.watchKeys({ ['g:20:northern shortsword of healing'] = true })) == 'g:20:#9')
        assert(new)
        """)

    def test_ignored_items_are_left_out(self):
        run(LOGIC + """
        S.block('c:71')
        assert(#S.watchKeys({ ['c:71'] = true }) == 0)
        """)


class Request(unittest.TestCase):
    def test_a_hundred_items_to_a_request(self):
        run(LOGIC + """
        S.LIST_PAGES = 60 -- the simulated server sends two rows to a page
        local keys = {}
        for i = 1, 101 do
            addItem(1000 + i, 'Item ' .. i, 1, 'commodity')
            addAuction(1000 + i, 100 + i, 2)
            keys[i] = 'c:' .. (1000 + i)
        end
        local got
        assert(S.checkList(keys, function(r) got = r end))
        answers()
        assert(#asked == 2 and #asked[1] == 100 and #asked[2] == 1, #asked)
        for i, key in ipairs(keys) do
            assert(got.prices[key].price == 100 + i and got.prices[key].qty == 2, key)
        end
        assert(got.scope == scope and got.at)
        """)

    def test_two_endings_of_one_item_are_one_key_of_the_request(self):
        run(LOGIC + """
        addItem(20, 'Northern Shortsword', 1070, 'gear')
        addAuction(20, 500, 1, 'Seller', 'Northern Shortsword of Healing')
        assert(S.checkList({ 'g:20:#1', 'g:20:#2', 'c:71' }, function() end))
        run(0.2)
        assert(#asked[1] == 2, #asked[1])
        """)

    def test_an_item_nobody_sells_is_answered_too(self):
        run(LOGIC + """
        addItem(72, 'Tin Ore', 8, 'commodity')
        addAuction(71, 900, 5)
        local got
        S.checkList({ 'c:71', 'c:72' }, function(r) got = r end)
        answers()
        assert(got.prices['c:71'].price == 900 and got.prices['c:72'] == nil and #got.keys == 2)
        """)

    def test_your_own_lowest_auction_is_marked(self):
        run(LOGIC + """
        addAuction(71, 900, 5, 'Me')
        local got
        S.checkList({ 'c:71' }, function(r) got = r end)
        answers()
        assert(got.prices['c:71'].own)
        """)

    def test_an_unanswered_request_says_so_and_frees_the_channel(self):
        run(LOGIC + """
        local got, why = 'none', nil
        S.checkList({ 'c:71' }, function(r, _, message) got, why = r, message end)
        run(0.2)
        assert(#asked == 1 and F.AH.queryHeld('browse', 5) == 'shopping')
        run(S.LOOKUP_TIMEOUT + 1)
        assert(got == nil and why == 'search_failed', tostring(why))
        assert(not S.lookup and not F.AH.queryHeld('browse', 5))
        """)

    def test_it_waits_for_the_full_scan_check_all_and_quick_scan(self):
        run(LOGIC + """
        F.Scan.busy = function() return true end
        assert(S.listBusy() and not S.checkList({ 'c:71' }, error))
        F.Scan.busy = function() return false end
        assert(not S.listBusy())
        D.batch = { active = true }
        assert(S.listBusy())
        D.batch = nil
        F.Sniper.quick = {}
        assert(S.listBusy())
        F.Sniper.quick = nil
        S.lookup = {}
        assert(S.listBusy())
        S.lookup = nil
        assert(not S.listBusy() and not S.checkList({}, error), 'an empty list asks nothing')
        """)

    def test_the_sniper_waits_and_goes_on(self):
        run(LOGIC + """
        addAuction(71, 900, 5)
        F.db.settings.sniper = true
        UI.win.show('deals') -- the Buy tab keeps the sniper back whatever it does
        F.Sniper.nextRound = 0
        local got
        S.checkList({ 'c:71' }, function(r) got = r end)
        run(0.3)
        local n = 0
        for _, c in ipairs(calls) do if c[1] == 'SendBrowseQuery' then n = n + 1 end end
        assert(#asked == 1 and n == 0, 'no round of the sniper while the list is asked')
        browseAnswer()
        assert(got)
        run(60)
        assert(lastCall('SendBrowseQuery'), 'its round follows')
        """)

    def test_the_answer_to_another_search_is_not_taken_for_the_lists(self):
        run(LOGIC + """
        addItem(72, 'Tin Ore', 8, 'commodity')
        addAuction(71, 900, 5)
        addAuction(72, 50, 5)
        local got = 'none'
        S.checkList({ 'c:71' }, function(r) got = r end)
        run(0.2)
        browseShown = { { itemKey = { itemID = 72, itemLevel = 0, itemSuffix = 0 }, minPrice = 50, totalQuantity = 5 } }
        fire('AUCTION_HOUSE_BROWSE_RESULTS_UPDATED')
        run(0.2)
        assert(got == 'none' and S.lookup, 'a late answer about Tin Ore says nothing of Copper Ore')
        browseShown = {}
        browseAnswer()
        assert(got.prices['c:71'].price == 900)
        """)

    def test_a_closed_auction_house_forgets_it(self):
        run(LOGIC + """
        S.checkList({ 'c:71' }, error)
        run(0.2)
        AuctionHouseFrame:Hide()
        fire('AUCTION_HOUSE_CLOSED')
        assert(not S.lookup and S.listBusy())
        """)


class Retail(unittest.TestCase):
    CODE = RETAIL + """
    enableBrowse(50)
    F.AH.browseHooked = false
    F.AH.hookBrowse()
    local S = F.Shopping
    C_AuctionHouse.GetItemKeySampleLink = function(k) return link(k.itemID, 'Oilskin Vest@' .. k.itemLevel) end
    local function answer()
        browseShown = {}
        for i, r in ipairs({ { 610, 20000 }, { 623, 900000 } }) do
            browseShown[i] = { itemKey = { itemID = 81, itemLevel = r[1], itemSuffix = 0, battlePetSpeciesID = 0 },
                minPrice = r[2], totalQuantity = 1 }
        end
        fire('AUCTION_HOUSE_BROWSE_RESULTS_UPDATED')
    end
    """

    def test_gear_is_read_by_item_level(self):
        run(self.CODE + """
        local got
        S.checkList({ LOW, HIGH }, function(r) got = r end)
        run(0.2)
        answer()
        run(3)
        assert(got.prices[LOW].price == 20000 and got.prices[HIGH].price == 900000)
        """)

    def test_a_rule_for_every_level_takes_the_lowest(self):
        run(self.CODE + """
        local whole = U.wholeKey(LOW)
        local got
        S.checkList({ whole }, function(r) got = r end)
        run(0.2)
        answer()
        run(3)
        assert(got.prices[whole].price == 20000, whole)
        """)


class Verdict(unittest.TestCase):
    def test_the_limit_is_the_one_of_the_calculator(self):
        run(LOGIC + """
        local s = { minROI = 0.2, minProfit = 0 }
        local item = { id = 71, key = 'c:71', kind = 'commodity', measured = true }
        local v = M.listVerdict(4900, 7800, item, s)
        assert(v.sells == 7800 and v.buyUpTo == M.maxBuy(M.unitNet(71, 'commodity', 'c:71', 7800), 'flip', s, true))
        assert(v.pays and M.listVerdict(v.buyUpTo, 7800, item, s).pays)
        assert(not M.listVerdict(v.buyUpTo + 1, 7800, item, s).pays)
        """)

    def test_no_usual_price_never_pays(self):
        run(LOGIC + """
        local v = M.listVerdict(1, nil, { id = 71, key = 'c:71', kind = 'commodity', measured = true }, {})
        assert(v.sells == nil and v.buyUpTo == nil and not v.pays)
        assert(not M.listVerdict(nil, 7800, { id = 71, key = 'c:71', kind = 'commodity', measured = true }, {}).pays)
        """)

    def test_a_price_nobody_was_seen_paying_does_not_pay(self):
        run(LOGIC + """
        local v = M.listVerdict(100, 7800, { id = 71, key = 'c:71', kind = 'commodity' }, { minROI = 0 })
        assert(v.buyUpTo and not v.pays)
        """)

    def test_your_own_auction_does_not_pay(self):
        run(LOGIC + """
        assert(not M.listVerdict(100, 7800, { id = 71, key = 'c:71', kind = 'commodity', measured = true, own = true },
            { minROI = 0 }).pays)
        """)

    def test_the_shopping_lists_own_price_is_the_limit(self):
        run(LOGIC + """
        local item = { id = 71, key = 'c:71', kind = 'commodity', max = 500 }
        assert(M.listVerdict(500, 7800, item, {}).pays and M.listVerdict(500, 7800, item, {}).buyUpTo == 500)
        assert(not M.listVerdict(501, 7800, item, {}).pays)
        assert(M.listVerdict(400, nil, item, {}).pays, 'the player named the price')
        """)


PAGE = LOGIC + STARS + """
local fav = F.db.settings.favorites
addItem(72, 'Tin Ore', 8, 'commodity')
addItem(73, 'Iron Ore', 8, 'commodity')
sold('c:71', 7800, 30)
addAuction(71, 900, 5)
addAuction(72, 5000, 3)
fav['c:71'], fav['c:72'] = true, true
S.add('c:73', 200, nil, 'Iron Ore')
local function plain(text) return (tostring(text):gsub('|c%x%x%x%x%x%x%x%x', ''):gsub('|r', '')) end
local function cells(title)
    local r = buyRow(title)
    if not r then return nil end
    local out = {}
    for i, c in ipairs(r.cells) do out[i] = plain(c:GetText()) end
    return out
end
"""


class Page(unittest.TestCase):
    def test_one_click_reads_the_whole_list(self):
        run(PAGE + """
        assert(not visible('Check my list'), 'only with the star on')
        favorites()
        button('Check my list'):Click()
        answers()
        assert(#asked == 1 and #asked[1] == 3)
        local copper, tin, iron = cells('Copper Ore'), cells('Tin Ore'), cells('Iron Ore')
        local v = M.listVerdict(900, D.sellPriceOf('c:71', F.Data.market(F.db, scope).history),
            { id = 71, key = 'c:71', kind = 'commodity', measured = true }, F.db.settings)
        assert(copper[1] == '9s' and copper[3] == '5' and copper[6] == 'Pays', table.concat(copper, '|'))
        assert(copper[4] == plain(U.exactMoney(v.buyUpTo, true)) and copper[5] == plain(U.exactMoney(v.sells, true)), copper[4])
        assert(tin[1] == '50s' and tin[4] == '—' and tin[5] == '—' and tin[6] == '', table.concat(tin, '|'))
        assert(iron and iron[1] == '—' and iron[3] == '0' and iron[4] == '2s', 'on the list and not on sale')
        assert(visible('Checked 3 items • 1 worth buying now'))
        """)

    def test_the_button_is_off_while_something_else_asks(self):
        run(PAGE + """
        favorites()
        assert(button('Check my list'):IsEnabled())
        F.Scan.busy = function() return true end
        UI.refreshHousePage()
        assert(not button('Check my list'):IsEnabled())
        F.Scan.busy = function() return false end
        for k in pairs(fav) do fav[k] = nil end
        S.remove('c:73')
        UI.refreshHousePage()
        assert(not button('Check my list'):IsEnabled(), 'nothing to ask for')
        """)

    def test_no_answer_is_said(self):
        run(PAGE + """
        favorites()
        button('Check my list'):Click()
        run(S.LOOKUP_TIMEOUT + 2)
        UI.refreshHousePage()
        assert(visible('The auction house is busy. Try again in a moment.'))
        assert(button('Check my list'):IsEnabled())
        """)

    def test_the_ladder_and_back_keep_the_answer(self):
        run(PAGE + """
        favorites()
        button('Check my list'):Click()
        answers()
        buyRow('Copper Ore'):Click()
        run(1)
        answer()
        assert(UI.buyAdvice.line:IsVisible() and visible('Back'))
        button('Back'):Click()
        assert(cells('Copper Ore')[6] == 'Pays' and cells('Iron Ore') and #asked == 1)
        """)

    def test_old_prices_no_longer_pay(self):
        run(PAGE + """
        favorites()
        button('Check my list'):Click()
        answers()
        now = now + D.FRESH + 1
        UI.refreshHousePage()
        assert(cells('Copper Ore')[6] == '' and visible('These prices are over 5 minutes old. Check the list again.'))
        """)

    def test_the_star_view_without_a_check_shows_the_saved_prices(self):
        run(PAGE + """
        fullScan()
        favorites()
        local copper = cells('Copper Ore')
        assert(copper[1] == '9s' and copper[4] ~= '—' and copper[6] == '', table.concat(copper, '|'))
        assert(not cells('Iron Ore'), 'the shopping list joins with the check')
        """)

    def test_sorting_by_a_figure(self):
        run(PAGE + """
        favorites()
        button('Check my list'):Click()
        answers()
        local heading = label('BUY UP TO').parent
        heading:Click()
        heading:Click()
        local first
        for _, w in ipairs(widgets) do
            local e = w:IsVisible() and rawget(w, 'entry')
            if type(e) == 'table' and e.title then first = e.title break end
        end
        assert(first == 'Copper Ore', first)
        """)

    def test_an_item_starred_after_the_check_shows_its_saved_price(self):
        run(PAGE + """
        fullScan()
        fav['c:72'] = nil
        favorites()
        button('Check my list'):Click()
        answers()
        assert(not cells('Tin Ore'))
        fav['c:72'] = true
        favorites()
        favorites()
        local tin = cells('Tin Ore')
        assert(tin and tin[1] == '50s' and tin[6] == '', 'saved, so it never pays')
        """)

    def test_an_answer_that_comes_on_another_tab_waits_for_the_page(self):
        run(PAGE + """
        favorites()
        button('Check my list'):Click()
        run(0.2)
        UI.win.show('deals')
        answers()
        UI.win.show('buy')
        assert(cells('Copper Ore')[6] == 'Pays')
        """)

    def test_the_next_visit_asks_again(self):
        run(PAGE + """
        fullScan()
        favorites()
        button('Check my list'):Click()
        answers()
        UI.housePage()
        UI.win.show('buy')
        assert(cells('Copper Ore')[6] == '' and not cells('Iron Ore'))
        """)


if __name__ == '__main__':
    unittest.main()
