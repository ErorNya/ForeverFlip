"""Classic 3.5 lays its pages out itself, but what a deal, a sale and an item's tooltip say is worked out once for both
windows. Each case here is one the Classic copy of a rule had fallen behind on."""

import re
import unittest

from test_addon import ADDON
from test_classic_ui import classic, clean

RESET = r"""
    local D, T = F.Deals, F.Trade
    local now = F.Engine.clock()
    local d = { key = 'c:10', id = 10, qty = 1, cost = 1000, exit = 2000, profit = 850, risk = 50, mode = 'flip',
        strategy = 'median', days = 3, maxUnit = 1000, lots = { {} }, found = now, verified = now }
"""


class ClassicRules(unittest.TestCase):
    def test_a_name_classic_keeps_is_not_written_again_by_it(self):
        keep = set(re.findall(r'^        (\w+) = true,', (ADDON / 'Classic/Classic.lua').read_text(encoding='utf-8'),
                              re.M))
        self.assertIn('dealDetail', keep)
        again = [f'{path.name}:{n} {name}' for path in sorted((ADDON / 'Classic').glob('Classic*.lua'))
                 for n, line in enumerate(path.read_text(encoding='utf-8').split('\n'), 1)
                 for name in re.findall(r'^\s+(?:function (?=UI\.\w+\()|(?=UI\.\w+ = ))UI\.(\w+)', line)
                 if name in keep]
        self.assertEqual(again, [], 'a second copy of a shared rule: change the shared one, or take it off `keep`')

    def test_a_deal_that_waits_says_so_in_its_status_and_its_lines(self):
        lua = classic()
        lua.execute(RESET + r"""
            assert(UI.dealStateText(d):find('ready') and UI.dealDetail(d, nil, nil, now)[1]:find('Relist'))
            d.limitsChanged = true
            assert(UI.dealStateText(d):find('check again'), 'its limits changed: the old check says nothing')
            assert(UI.dealDetail(d, nil, nil, now)[1]:find('Check the current listings', 1, true))
            d.limitsChanged, d.pendingDeposit = nil, true
            assert(UI.dealStateText(d):find('deposit') and UI.dealDetail(d, nil, nil, now)[1]:find('deposit', 1, true))
            d.pendingDeposit, d.verified, d.checkFailed = nil, nil, true
            assert(UI.dealStateText(d):find('retry'))
        """)
        clean(lua)

    def test_market_reset_details_show_the_sale_chance_of_the_row(self):
        lua = classic()
        lua.execute(RESET + r"""
            d.saleChance, d.ev = 0.9, 700
            D.dealSaleChance = function() return 0.42, false end
            local text = table.concat(UI.dealDetail(d, nil, nil, now), '\n')
            assert(UI.dealSaleChanceText(d, now):find('42%%') and text:find('Sale chance 42%%') and not text:find('90%%'), text)
        """)
        clean(lua)

    def test_an_item_held_for_a_strategy_can_be_sold_the_other_way(self):
        lua = classic()
        lua.execute(r"""
            local open = UI.common.routeOpen
            assert(open({ name = 'undecided' }) == true and open({ name = 'vendor', chosen = true }) == true)
            assert(open({ name = 'auction', routes = { preferred = 'auction', auction = {}, vendor = {} } }) == true)
            assert(open({ name = 'auction', routes = { preferred = 'auction', auction = {} } }) == false)
            assert(open({ name = 'auction' }) == false)
            -- Bought for a merchant and now worth more at auction: no word of a merchant.
            local item = { key = 'c:10', id = 10, count = 1, position = { mode = 'vendor' } }
            local lines = {}
            UI.common.saleNotes(lines, item, { name = 'auction' })
            assert(not table.concat(lines, '\n'):find('vendor deal'))
            UI.common.saleNotes(lines, item, { name = 'vendor' })
            assert(table.concat(lines, '\n'):find('vendor deal'))
        """)
        clean(lua)

    def test_the_price_names_the_players_own_cheapest_lot(self):
        lua = classic()
        lua.execute(r"""
            local lines = {}
            UI.show('sell:sale')
            UI.common.priceLines(lines, { key = 'c:10', id = 10, count = 1 }, 500, 100, 500, 'own', 0)
            assert(lines[#lines]:find('Your own auction is the cheapest', 1, true), lines[#lines])
        """)
        clean(lua)

    def test_two_stacks_of_one_item_have_their_own_vendor_price(self):
        lua = classic()
        lua.execute(r"""
            local market = F.Data.market(F.db, F.Engine.scope())
            market.scannedAt = F.Engine.clock()
            local link = '|cffffffff|Hitem:10::::::::60:::::|h[Thing]|h|r'
            F.AH.clientVendorPrice = function() return 7 end
            F.Trade.quote = function() return { best = 'vendor', vendor = 7, vendorHow = 'client' } end
            local shown
            UI.tipBlock = function(_, calls)
                shown = nil
                for _, c in ipairs(calls) do
                    for _, v in ipairs(c) do
                        if type(v) == 'string' and v:find('%d+ x ') then shown = v:match('(%d+) x ') end
                    end
                end
            end
            F.Compat.tooltipLink = function() return link end
            for _, n in ipairs({ 5, 20 }) do
                -- The game's Sell Price line is for the whole stack.
                UI.tooltipLines(GameTooltip, { lines = { { type = 11, price = 7 * n } } })
                assert(shown == tostring(n), n .. ' under the mouse, ' .. tostring(shown) .. ' in the tooltip')
            end
        """)
        clean(lua)


if __name__ == '__main__':
    unittest.main()
