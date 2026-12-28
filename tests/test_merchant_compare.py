"""Whether a merchant or the auction house sells a material for less, with the discounts of the character."""

import unittest

from test_addon import run
from test_classic_ui import classic
from test_merchant_source import OPEN

# Coarse Thread costs 10 a piece and Fine Thread 100 without a discount (F.Static.supplies).
WINDOW = """local F = ForeverFlip; local C, V, UI, D = F.Crafting, F.Merchant, F.UI, F.Data
addItem(2320, 'Coarse Thread', 2, 'commodity'); addItem(2321, 'Fine Thread', 25, 'commodity')
addItem(4470, 'Simple Wood', 2, 'commodity'); addItem(159, 'Refreshing Spring Water', 1, 'commodity')
local who = 'Edna'
UnitName = function(unit) return unit == 'npc' and who or 'Tester' end
local function visit(name, goods)
    who, merchantItems = name, goods
    now = now + 60; fire('MERCHANT_SHOW'); run(1); fire('MERCHANT_CLOSED')
end
local function plain(s) return (s:gsub('|c%x%x%x%x%x%x%x%x', ''):gsub('|r', '')) end
"""


def both(code):
    for name, start in (('Modern', run), ('Classic', classic)):
        with unittest.TestCase().subTest(look=name):
            start(code)


class DiscountTests(unittest.TestCase):
    def test_a_supply_not_seen_yet_takes_the_discount_the_character_gets(self):
        run(WINDOW + """assert(C.merchantPrice(2321) == 100)
        visit('Edna', { { id = 2320, price = 45, quantity = 5 }, { id = 4470, price = 30 } })
        local price, guessed, off = C.merchantPrice(2321)
        assert(price == 90 and not guessed and off == 10, tostring(price) .. ' ' .. tostring(off))
        assert(C.merchantPrice(2320) == 9, 'this one was seen')""")

    def test_the_smallest_discount_counts_for_the_merchants_not_visited(self):
        run(WINDOW + """visit('Edna', { { id = 2320, price = 40, quantity = 5 } })
        assert(C.merchantPrice(2321) == 80)
        visit('Neutral', { { id = 159, price = 5, quantity = 1 }, { id = 2320, price = 45, quantity = 5 } })
        assert(C.merchantPrice(2321) == 90, 'some reputation is only with Edna: ' .. C.merchantPrice(2321))""")

    def test_another_character_pays_its_own_price(self):
        run(WINDOW + """visit('Edna', { { id = 2321, price = 80 } })
        assert(C.merchantPrice(2321) == 80)
        local me = F.Engine.owner
        F.Engine.owner = function() return 'Another-Realm' end
        F.Engine.char().discounts = { Edna = { off = 0, at = now } }
        assert(C.merchantPrice(2321) == 100, 'no reputation of its own: ' .. C.merchantPrice(2321))
        F.Engine.owner = me""")

    def test_only_the_last_visits_count(self):
        run(WINDOW + """visit('Old', { { id = 2321, price = 100 } })
        for i = 1, 5 do visit('New ' .. i, { { id = 2321, price = 85 } }) end
        local n = 0; for _ in pairs(F.Engine.char().discounts) do n = n + 1 end
        F.Engine.char().merchantPrices = nil
        assert(n == 5 and C.merchantPrice(2321) == 85, n .. ' ' .. C.merchantPrice(2321))""")


class MarkTests(unittest.TestCase):
    def test_which_of_the_two_is_cheaper(self):
        run(WINDOW + """C.rememberMerchantPrice(4470, 35)
        local where, less, shop = C.cheaperSource(4470, 40)
        assert(where == 'merchant' and less == 5 and shop == 35)
        where, less = C.cheaperSource(4470, 20)
        assert(where == 'auction' and less == 15)
        assert(C.cheaperSource(4470, 35) == 'same' and C.cheaperSource(4470, nil) == nil)
        assert(C.cheaperSource(5173, 20) == nil, 'a price that is only guessed decides nothing')
        F.db.settings.merchantCompare = false
        assert(C.cheaperSource(4470, 40) == nil, 'switched off')""")

    def test_the_materials_window_says_it(self):
        both(OPEN + """
        local w = open(200)
        row(w, 4470).from:Click() -- all of it at the auction house, at 20 against 35
        local detail = row(w, 4470).detail:GetText():gsub('|c%x%x%x%x%x%x%x%x', ''):gsub('|r', '')
        assert(detail:find('a merchant asks 35c', 1, true), detail)
        C.rememberMerchantPrice(4470, 15); F.Engine.changed(); w:Hide(); UI.craftSelected = nil
        w = open(200)
        if row(w, 4470).from:GetText() ~= 'Auction' then row(w, 4470).from:Click() end
        detail = row(w, 4470).detail:GetText():gsub('|c%x%x%x%x%x%x%x%x', ''):gsub('|r', '')
        assert(detail:find('cheaper at a merchant: 15c', 1, true), detail)""")

    def test_the_tooltip_says_it(self):
        both(WINDOW + """addAuction(4470, 40, 30); fullScan(); C.rememberMerchantPrice(4470, 35); F.Engine.changed()
        local function text()
            UI.tipCache = nil; tooltipLines = {}; GameTooltip.itemLink = link(4470)
            for _, fn in ipairs(tooltipCalls) do fn(GameTooltip) end
            return plain(table.concat(tooltipLines, ' ## '))
        end
        local said = text()
        assert(said:find('A merchant asks', 1, true) and said:find('35c', 1, true) and said:find('5c less than the auction house', 1, true), said)
        F.db.settings.merchantCompare = false
        assert(not text():find('A merchant asks', 1, true), 'switched off')""")

    def test_the_shopping_list_colours_the_cheaper_one(self):
        both(WINDOW + """addAuction(4470, 40, 30); fullScan(); C.rememberMerchantPrice(4470, 35)
        F.Shopping.add('c:4470', 50, 10, 'Simple Wood'); F.Engine.changed(); UI.show('shop'); UI.refresh()
        local cell
        for _, r in ipairs(UI.shopTable.rows) do if r:IsShown() then cell = r.cols[5]:GetText() break end end
        assert(cell and cell:find(UI.C.good, 1, true), tostring(cell))""")


if __name__ == '__main__':
    unittest.main()
