"""The hover of a button that trades: one figure to a line, each said once."""
import unittest

from test_addon import SETUP, run
from test_status_ui import SETUP as DEALS

READ = r"""
-- The tooltip of `b`: its title, then its lines.
local function about(b)
    tooltipLines = {}
    local title
    GameTooltip.SetText = function(_, text) title = text end
    local card = b.ffHover()
    if type(card) == 'table' then ForeverFlip.UI.common.showCard(b, card) else title = card end
    local said = (title or '') .. '\n' .. table.concat(tooltipLines, '\n')
    return (said:gsub('|c%x%x%x%x%x%x%x%x', ''):gsub('|r', ''))
end
-- No label and no sentence stands twice.
local function once(said)
    local seen = {}
    for line in (said .. '\n'):gmatch('(.-)\n') do
        local key = line:match('^(.-) = ') or line
        assert(key:match('^%s*$') or not seen[key], key .. ' stands twice in:\n' .. said)
        seen[key] = true
    end
end
local function has(said, ...)
    for _, part in ipairs({ ... }) do assert(said:find(part, 1, true), part .. ' is missing in:\n' .. said) end
end
"""


class ButtonTipTests(unittest.TestCase):
    def test_buy_says_each_figure_of_a_resale_once(self):
        run(DEALS + READ + """
        local d = deal(10)
        d.mode, d.strategy, d.qty, d.cost, d.exit, d.risk, d.profit = 'flip', 'median', 1, 7199, 10360, 164, 2479
        d.weak, d.days, d.lots = true, 7, { { qty = 1, unit = 7199 } }
        D.list = { d }
        UI.show('deals:all')
        UI.selected = d.key
        UI.refreshDeals()
        local said = about(UI.buyButton)
        once(said)
        has(said, 'Estimated total = 71s 99c', 'Sells at = 1g 3s 60c', 'Deposit at risk = 1s 64c', 'Profit = +')
        assert(not said:find('Avg each', 1, true) and not said:find('Quantity', 1, true), 'one unit has one price')
        local check = about(UI.checkButton)
        has(check, 'Check price', 'Nothing is bought.')
        assert(not check:find('Profit', 1, true), check)
        """)

    def test_buy_says_what_a_merchant_pays_for_several_units(self):
        run(DEALS + READ + """
        local d = deal(10)
        d.qty, d.cost, d.exit, d.profit = 19, 38200, 2110, 1890
        D.list = { d }
        UI.show('deals:vendor')
        UI.selected = d.key
        UI.refreshDeals()
        local said = about(UI.buyButton)
        once(said)
        has(said, 'Quantity = 19', 'Avg each = ~20s 11c', 'Estimated total = 3g 82s', 'Merchant pays = 21s 10c each',
            'Profit = +18s 90c (5%)')
        assert(not said:find('Deposit', 1, true), said)
        """)

    def test_post_says_what_the_post_brings_and_the_limits_it_passes(self):
        run(SETUP + READ + r"""
        local F = ForeverFlip
        local T, UI, s = F.Trade, F.UI, F.db.settings
        T.wayFree = function() return true end
        T.wayShown = function() return true end
        C_AuctionHouse.GetAvailablePostCount = function() return 20 end
        putBag(0, 1, 10, 20)
        UI.show('sell:sale')
        T.prices['c:10'] = { at = F.Engine.clock(), rows = { { unit = 500, qty = 100 } } }
        UI.selectSell(F.AH.bagItems()[1])
        T.prices['c:10'] = { at = F.Engine.clock(), rows = { { unit = 500, qty = 100 } } }
        UI.sellQty:SetText('20')
        UI.sellQty:GetScript('OnTextChanged')(UI.sellQty, true) -- typed by the player
        UI.sellPrice:SetText('5s')
        UI.refresh()
        local said = about(UI.postButton)
        once(said)
        has(said, 'Quantity = 20', 'Price per unit = 5s', 'You receive = 95s', 'Cheapest seller = 5s')
        F.Rules.apply(s, { stackShare = 5 }, { stackShare = 'exact' })
        UI.refresh()
        said = about(UI.postButton)
        once(said)
        has(said, 'Approve once', 'Stack size: 5 units at most.', 'You receive = 95s')
        """)

    def test_no_button_of_any_page_fails_under_the_pointer(self):
        run(DEALS + READ + """
        local d = deal(10)
        D.list = { d }
        for _, group in ipairs(UI.GROUPS) do
            for _, page in ipairs(group.pages) do
                UI.show(page[1])
                UI.refresh()
                for i = 1, #widgets do
                    local w = widgets[i]
                    if w.kind == 'Button' and rawget(w, 'ffHover') and w:IsVisible() then once(about(w)) end
                end
            end
        end
        """)


if __name__ == '__main__':
    unittest.main()
