"""The advice above the listings on the Buy page: one evaluation answers it and Deals, so the two
cannot name different figures for the same auctions."""

import sys
import unittest

from test_addon import HERE, run
from test_buy_navigation import BUY


# Copper Ore sells at 78s: nine units stand far under that price, then the wall.
ORE = """
local D, U, M = F.Deals, F.Util, F.Market
local scope = F.Engine.scope()
local function sold(key, price, units, usual)
    local h = {}
    M.recordSales(h, { [price] = units }, 24 * 3600, now)
    h.sales.pairs = 4
    h.scan = { market = usual or price, at = now }
    F.Data.market(F.db, scope).history[key] = h
    return h
end
addItem(71, 'Copper Ore', 8, 'commodity')
local LADDER = { { unit = 900, qty = 2 }, { unit = 998, qty = 5 }, { unit = 999, qty = 1 }, { unit = 4900, qty = 1 },
    { unit = 7800, qty = 16 }, { unit = 9000, qty = 10 } }
local function ladder() return U.copy(LADDER) end
"""

LOGIC = BUY + ORE


class Advice(unittest.TestCase):
    def test_advice_matches_the_deal(self):
        run(LOGIC + """
        sold('c:71', 7800, 30)
        local a = assert(D.advise('c:71', ladder(), scope))
        D.verifyCallback('c:71', ladder(), true)
        local d = assert(D.route(D.get('c:71', 'all'), 'flip'), 'the live check lists the resale')
        for _, field in ipairs({ 'mode', 'qty', 'cost', 'maxUnit', 'exit', 'profit', 'perDay' }) do
            assert(a[field] == d[field], field .. ' ' .. tostring(a[field]) .. ' ' .. tostring(d[field]))
        end
        assert(a.qty == 9 and a.maxUnit == 4900 and a.exit == 7799, a.qty .. ' ' .. a.maxUnit)
        """)

    def test_advice_changes_nothing(self):
        run(LOGIC + """
        addAuction(71, 900, 2)
        fullScan()
        local reviews = F.Scan.last.reviews
        reviews.flip['c:71'] = { key = 'c:71', mode = 'flip', review = true }
        sold('c:71', 7800, 30)
        local before, alerts = {}, 0
        for i, d in ipairs(D.list) do before[i] = d end
        D.alert = function() alerts = alerts + 1 end
        local version = F.Engine.version
        assert(D.advise('c:71', ladder(), scope))
        assert(#D.list == #before and reviews.flip['c:71'] and alerts == 0 and F.Engine.version == version)
        for i, d in ipairs(D.list) do assert(d == before[i]) end
        """)

    def test_advice_needs_the_whole_search(self):
        run(LOGIC + """
        sold('c:71', 7800, 30)
        assert(D.advise('c:71', nil, scope) == nil)
        assert(D.advise('c:71', {}, scope) == nil)
        assert(D.advise('c:71', ladder(), 'another house') == nil, 'the auctions of a house the player has left')
        """)

    def test_advice_skips_ignored_sellers_and_items(self):
        run(LOGIC + """
        sold('c:71', 7800, 30)
        F.Shopping.block('c:71')
        local a, why = D.advise('c:71', ladder(), scope)
        assert(not a and why == 'blocked', tostring(why))
        addItem(72, 'Rusty Hatchet', 18, 'item')
        sold('i:72', 7800, 30)
        local rows = { { unit = 900, qty = 1, auctionID = 1, owner = 'First' },
            { unit = 950, qty = 1, auctionID = 2, owner = 'Second' }, { unit = 7800, qty = 1, auctionID = 3, owner = 'Third' } }
        assert(D.advise('i:72', rows, scope).qty == 2)
        F.Sellers.set('First', true)
        a, why = D.advise('i:72', rows, scope)
        assert(not a and why, 'an ignored lot is not bought and still stands under the price')
        F.Sellers.set('Second', true)
        F.Sellers.set('Third', true)
        a, why = D.advise('i:72', rows, scope)
        assert(not a and why == 'blocked', tostring(why))
        """)

    def test_a_merchant_who_pays_more_is_the_advice(self):
        run(LOGIC + """
        F.db.settings.vendorMargin = 0
        addItem(73, 'Iron Ore', 1000, 'commodity')
        local rows = { { unit = 600, qty = 5 }, { unit = 5000, qty = 5 } }
        local a = assert(D.advise('c:73', rows, scope))
        D.verifyCallback('c:73', rows, true)
        local d = D.get('c:73', 'all')
        assert(a.mode == 'vendor' and a.exit == 1000 and a.qty == d.qty and a.profit == d.profit, a.mode)
        """)

    def test_the_reason_is_the_resale_one(self):
        run(LOGIC + """
        local function why(rows, setup)
            local a, reason = D.advise('c:71', rows or ladder(), scope)
            return not a and reason or 'a deal'
        end
        assert(why() == 'collecting', why())
        sold('c:71', 7800, 0)
        F.Data.market(F.db, scope).history['c:71'].sales.seconds = 5 * 86400
        assert(why() == 'not_selling', why())
        sold('c:71', 7800, 30)
        assert(why({ { unit = 7800, qty = 3 }, { unit = 7801, qty = 3 } }) == 'no_gap', why())
        """)


class Calculator(unittest.TestCase):
    def test_a_typed_price_uses_the_sniper_and_bids_rule(self):
        run(LOGIC + """
        local s = { minROI = 0.2, minProfit = 0 }
        local item = { id = 71, key = 'c:71', kind = 'commodity', settings = s }
        local r = M.flipAt(ladder(), 7800, item)
        local limit = M.maxBuy(M.unitNet(71, 'commodity', 'c:71', 7800), 'flip', s, true)
        assert(r.maxUnit == limit and r.exit == 7800, r.maxUnit)
        assert(r.qty == 9 and r.cost == 2 * 900 + 5 * 998 + 999 + 4900, r.qty)
        assert(r.profit == M.net(7800, 9) - r.cost - M.postDeposit(71, 'commodity', 9), r.profit)
        """)

    def test_a_neutral_house_takes_fifteen_percent(self):
        run(LOGIC + """
        local item = { id = 71, key = 'c:71', kind = 'commodity', settings = { minROI = 0, minProfit = 0 } }
        local rows = { { unit = 8000, qty = 10 }, { unit = 9000, qty = 10 } }
        M.CUT = 0.05
        local city = M.flipAt(rows, 10000, item)
        M.CUT = 0.15
        M.resetUnitDeposits()
        local neutral = M.flipAt(rows, 10000, item)
        assert(city.qty == 20 and neutral.qty == 10, city.qty .. ' ' .. neutral.qty)
        assert(neutral.profit == 85000 - 80000 - M.postDeposit(71, 'commodity', 10), neutral.profit)
        """)

    def test_nothing_under_the_limit_still_names_it(self):
        run(LOGIC + """
        local item = { id = 71, key = 'c:71', kind = 'commodity', settings = { minROI = 0.2, minProfit = 0 } }
        local r = M.flipAt(ladder(), 500, item)
        assert(r.qty == 0 and r.cost == 0 and r.profit == 0 and r.maxUnit > 0 and r.maxUnit < 500)
        assert(M.flipAt(ladder(), 0, item) == nil and M.flipAt(ladder(), nil, item) == nil)
        """)

# The same ladder on sale, opened from a search as the player does.
PAGE = LOGIC + """
for _, r in ipairs(LADDER) do addAuction(71, r.unit, r.qty) end
local function plain(text) return (tostring(text):gsub('|c%x%x%x%x%x%x%x%x', ''):gsub('|r', '')) end
local function open(name)
    input:SetText(name or 'Copper')
    search:Click()
    browseAnswer()
    label(name or 'Copper Ore').parent:Click()
    run(1)
    answer()
end
-- The strip above the listings: its two lines, or '' while it has nothing to say.
local function strip() return UI.buyAdvice end
local function said()
    local s = strip()
    local out = {}
    for _, fs in ipairs({ s.line, s.under }) do
        if fs:IsVisible() and fs:GetText() ~= '' then out[#out + 1] = plain(fs:GetText()) end
    end
    return table.concat(out, ' / ')
end
local function has(text) assert(said():find(text, 1, true), 'no "' .. text .. '" in: ' .. said()) end
local function lacks(text) assert(not said():find(text, 1, true), '"' .. text .. '" in: ' .. said()) end
"""


class Page(unittest.TestCase):
    def test_the_line_names_the_deal(self):
        run(PAGE + """
        sold('c:71', 7800, 30)
        open()
        local a = D.advise('c:71', ladder(), scope)
        assert(strip().price:GetText() == U.tradeMoney(a.exit), strip().price:GetText())
        has('buy up to ' .. plain(U.exactMoney(a.maxUnit)))
        has(a.qty .. ' under it for ' .. plain(U.exactMoney(a.cost)))
        has('profit ' .. plain(U.exactMoney(a.profit)))
        has('sell a day')
        """)

    def test_single_auctions_have_it_too(self):
        run(PAGE + """
        addItem(74, 'Rusty Hatchet', 18, 'item')
        sold('i:74', 7800, 30)
        addAuction(74, 900, 1, 'First')
        addAuction(74, 7800, 1, 'Second')
        open('Rusty Hatchet')
        has('1 under it for 9s')
        """)

    def test_it_goes_with_the_listings_it_was_read_from(self):
        run(PAGE + """
        sold('c:71', 7800, 30)
        assert(not strip() or not strip().line:IsVisible())
        open()
        has('buy up to')
        button('Back'):Click()
        assert(not strip().line:IsVisible())
        addItem(75, 'Tin Ore', 8, 'commodity')
        addAuction(75, 5000, 3)
        input:SetText('Tin')
        search:Click()
        browseAnswer()
        label('Tin Ore').parent:Click()
        assert(said() == '', 'nothing of the other item while this one loads: ' .. said())
        run(1)
        answer()
        lacks('buy up to')
        button('Back'):Click()
        open()
        has('buy up to')
        now = now + D.FRESH + 1
        UI.refreshHousePage()
        assert(said() == '', 'listings too old to buy from advise nothing: ' .. said())
        """)

    def test_a_purchase_ends_it(self):
        run(PAGE + """
        sold('c:71', 7800, 30)
        open()
        button('Buy (2 clicks)'):Click()
        fire('COMMODITY_PRICE_UPDATED', 900, 900)
        assert(T.op and T.op.state == 'quoted')
        T.confirm()
        fire('COMMODITY_PURCHASE_SUCCEEDED')
        UI.refreshHousePage()
        assert(said() == '', said())
        """)

    def test_half_a_ladder_advises_nothing(self):
        run(PAGE + """
        sold('c:71', 7800, 30)
        C_AuctionHouse.HasFullCommoditySearchResults = function() return false end
        C_AuctionHouse.RequestMoreCommoditySearchResults = function() return false end
        open()
        assert(visible('Incomplete results. Press Refresh to try again.') and said() == '', said())
        """)


class Reasons(unittest.TestCase):
    SENTENCES = {
        'no_gap': 'Nothing is listed far enough under the selling price.',
        'collecting': 'Not enough sales seen yet.',
        'thin': 'It sells, but too few purchases were seen to buy this many.',
        'not_selling': 'It has not been selling.',
        'enough_stock': 'You already hold as many as it sells in time.',
        'budget': 'It costs more than you allow for one item.',
        'small': 'The profit is under your smallest deal.',
        'carried': 'You cannot carry more of it.',
        'blocked': 'The item or its sellers are ignored.',
    }

    def test_each_reason_has_its_sentence(self):
        cases = ''.join("open() UI.refreshHousePage() code='%s' button('Refresh'):Click() run(1) answer() "
                        "assert(said()=='%s', code..': '..said()) button('Back'):Click()\n" % pair
                        for pair in self.SENTENCES.items())
        run(PAGE + """
        local code
        D.advise = function() return nil, code end
        """ + cases)

    def test_an_unknown_reason_says_nothing(self):
        run(PAGE + """
        D.advise = function() return nil, 'refused' end
        open()
        assert(said() == '', said())
        """)

    def test_a_real_item_without_sales(self):
        run(PAGE + """
        open()
        has('Not enough sales seen yet.')
        """)


class FillAndMarks(unittest.TestCase):
    def test_fill_writes_the_units_and_buys_nothing(self):
        run(PAGE + """
        sold('c:71', 7800, 30)
        open()
        button('Fill quantity'):Click()
        assert(quantityField():GetText() == '9', quantityField():GetText())
        assert(D.browseOffer.qty == 9 and not T.op and not lastCall('StartCommoditiesPurchase'))
        """)

    def test_single_auctions_fill_the_price_check(self):
        run(PAGE + """
        addItem(74, 'Rusty Hatchet', 18, 'item')
        sold('i:74', 7800, 30)
        for i = 1, 3 do addAuction(74, 900 + i, 1, 'First') end
        addAuction(74, 7800, 1, 'Second')
        open('Rusty Hatchet')
        button('Fill quantity'):Click()
        assert(quantityField():GetText() == '3' and not lastCall('PlaceBid'), quantityField():GetText())
        """)

    def test_no_units_leave_the_button_off(self):
        run(PAGE + """
        open()
        assert(not button('Fill quantity'):IsEnabled())
        """)

    def test_the_marked_rows_are_those_at_or_under_the_limit(self):
        run(PAGE + """
        sold('c:71', 7800, 30)
        open()
        local green, amber = UI.theme.rgb.green, UI.theme.rgb.amber
        local function is(fs, c) return fs.rgb[1] == c[1] and fs.rgb[2] == c[2] and fs.rgb[3] == c[3] end
        for _, w in ipairs(widgets) do
            for _, fs in ipairs(rawget(w, 'cells') or {}) do
                fs.SetTextColor = function(self, ...) self.rgb = { ... } end
            end
        end
        UI.refreshHousePage()
        local n = 0
        for _, w in ipairs(widgets) do
            local e = rawget(w, 'entry')
            if e and e.through and w:IsVisible() then
                n = n + 1
                assert(is(w.cells[1], green) == (e.price <= 4900), 'price ' .. e.price)
                assert(is(w.cells[2], amber) == (e.count == 16), 'units ' .. e.count)
            end
        end
        assert(n == 6, n)
        """)


class TypedPrice(unittest.TestCase):
    def test_a_typed_price_moves_the_limit_and_the_profit(self):
        run(PAGE + """
        sold('c:71', 7800, 30)
        open()
        local first = said()
        strip().price:SetText('1g 50s')
        local r = M.flipAt(ladder(), 15000, { id = 71, key = 'c:71', kind = 'commodity', settings = F.db.settings })
        has('buy up to ' .. plain(U.exactMoney(r.maxUnit)))
        has('profit ' .. plain(U.exactMoney(r.profit)))
        assert(r.qty == 35)
        button('Fill quantity'):Click()
        assert(quantityField():GetText() == '35')
        for _, text in ipairs({ '', 'abc' }) do
            strip().price:SetText(text)
            assert(said() == first, 'the price of the addon again: ' .. said())
        end
        strip().price.scripts.OnEditFocusLost(strip().price)
        assert(strip().price:GetText() == U.tradeMoney(7799), strip().price:GetText())
        """)

    def test_it_works_without_an_answer_of_the_addon(self):
        run(PAGE + """
        open()
        assert(strip().price:GetText() == '')
        strip().price:SetText('10s')
        has('Nothing is listed far enough under the selling price.') -- 9s is over the limit at 10s less the cut
        strip().price:SetText('1g')
        has('25 under it for')
        """)

    def test_another_item_starts_with_its_own_price(self):
        run(PAGE + """
        sold('c:71', 7800, 30)
        open()
        strip().price:SetText('1g 50s')
        button('Back'):Click()
        open()
        assert(strip().price:GetText() == U.tradeMoney(7799), strip().price:GetText())
        """)


class FloorAndHours(unittest.TestCase):
    def test_what_a_merchant_gives_back(self):
        run(PAGE + """
        sold('c:71', 7800, 30)
        open()
        local a = D.advise('c:71', ladder(), scope)
        has('If it never sells, a merchant gets you back ' .. plain(U.exactMoney(8 * a.qty)) .. ' of '
            .. plain(U.exactMoney(a.cost)))
        """)

    def test_no_sentence_without_a_merchant_price(self):
        run(PAGE + """
        addItem(76, 'Mithril Ore', 0, 'commodity')
        sold('c:76', 7800, 30)
        for _, r in ipairs(LADDER) do addAuction(76, r.unit, r.qty) end
        open('Mithril Ore')
        has('buy up to')
        lacks('merchant')
        """)

    def test_a_merchant_deal_needs_no_floor(self):
        run(PAGE + """
        F.db.settings.vendorMargin = 0
        addItem(77, 'Thorium Ore', 1000, 'commodity')
        addAuction(77, 600, 5)
        addAuction(77, 5000, 5)
        open('Thorium Ore')
        assert(visible('A MERCHANT PAYS') and strip().price:GetText() == '10s')
        has('5 under it for')
        lacks('never sells')
        """)

    def test_the_deals_details_say_it_too(self):
        run(PAGE + """
        sold('c:71', 7800, 30)
        D.verifyCallback('c:71', ladder(), true)
        local d = D.route(D.get('c:71', 'all'), 'flip')
        local want = 'If it never sells, a merchant gets you back ' .. plain(U.exactMoney(8 * d.qty)) .. ' of '
            .. plain(U.exactMoney(d.cost)) .. '.'
        local found
        for _, l in ipairs(UI.dealDetail(d, nil, F.Data.market(F.db, scope).history['c:71'], now)) do found = found or plain(l) == want end
        assert(found, want)
        """)

    def test_the_hour_is_named_where_the_tooltip_names_it(self):
        run(PAGE + """
        sold('c:71', 7800, 30)
        local timing = { ready = true, hours = true, low = { from = 2, to = 4 }, high = { from = 18, to = 20 } }
        M.timing = function() return timing end
        open()
        has('Usually cheapest: 2 AM - 4 AM')
        timing.ready = false
        button('Refresh'):Click()
        run(1)
        answer()
        lacks('Usually cheapest')
        """)


class Fits(unittest.TestCase):
    """The strip in the renderer's real font, with sums of five figures, in both languages."""

    def test_nothing_leaves_or_covers_anything(self):
        sys.path.insert(0, str(HERE.parent / 'tools' / 'render'))
        import overlaps
        import render

        for language in ('en', 'uk'):
            lua = render.load()
            lua.execute("ForeverFlip.db.settings.language=...;ForeverFlip.Locale.apply(...)", language)
            render.build(lua, 'expert')
            lua.execute(FULL)
            render.settle(lua)
            lua.execute("ForeverFlip.UI.refreshHousePage()")
            frame = lua.eval("ForeverFlip.UI.buyAdvice.frame")
            found = overlaps.boxes(lua, frame, 0.12)
            x0, y0, x1, y1 = render.Layout(lua).rect(frame)
            self.assertGreater(len(found), 4, language)
            for kind, text, box in found:
                self.assertLessEqual(box[2], max(x0, x1), (language, kind, text))
                self.assertGreaterEqual(box[0], min(x0, x1), (language, kind, text))
            for i, (kind, text, a) in enumerate(found):
                for other, words, b in found[i + 1:]:
                    across = min(a[2], b[2]) - max(a[0], b[0])
                    down = min(a[3], b[3]) - max(a[1], b[1])
                    inside = {kind, other} & {'Button', 'EditBox'}
                    self.assertFalse(across > 1 and down > 3 and not inside, (language, text, words))


FULL = """
local F = ForeverFlip
local D, UI, M = F.Deals, F.UI, F.Market
addItem(71, 'Copper Ore', 1234, 'commodity')
enableBrowse(2)
UI.win.show('buy')
D.advise = function()
    return { mode = 'flip', exit = 1234567, maxUnit = 1123456, qty = 12345, cost = 987654321, profit = 98765432, perDay = 1234 }
end
D.rateOf = function() return { known = true, perDay = 1234 } end
D.enqueue = function(key, fn) fn(key, { { unit = 1123456, qty = 12345 } }, true) return true end
M.timing = function() return { ready = true, hours = true, low = { from = 22, to = 24 }, high = {} } end
assert(UI.openHouseItem('c:71', 12345))
"""


if __name__ == '__main__':
    unittest.main()
