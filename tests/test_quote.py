"""One price model (F.Trade.quote) behind the tooltip, the Sell page and its Best column."""
import re
import unittest

from test_addon import run
from test_hidden_items import HIDE


def plain(text):
    return re.sub(r'\|c[0-9a-fA-F]{8}|\|r|\|T[^|]*\|t', '', text)


class QuoteTests(unittest.TestCase):
    SETUP = HIDE + """F.db.settings.vendorMargin = 0
    local history = F.Data.market(F.db, F.Engine.scope()).history
    history['i:30'] = { scan = { at = now, market = 5000 } }
    F.Data.addPosition(c or F.Data.char(F.db, F.Engine.owner()), 'i:30', 'Linen Bag', 1, 3000, 'flip', 4900, now)
    T.prices['i:30'] = { rows = { { unit = 4500, qty = 1 } }, at = now }
    """

    def test_tooltip_price_box_and_best_column_agree(self):
        out = run(self.SETUP + """local q = T.quote('i:30', 30)
        assert(q.why == 'undercut' and q.live and q.post == 4499, tostring(q.post))
        assert(q.net == F.Market.net(q.post, 1) - q.lost, 'net = post - cut - lost deposits')
        assert(q.profit == q.net - 3000, 'profit against what the stock cost')
        UI.show('sell'); UI.refresh()
        local r = row('i:30'); r:Click(); UI.refresh()
        assert(UI.sellPrice:GetText() == U.plainMoney(q.post), UI.sellPrice:GetText())
        tooltipLines = {}
        GameTooltip.itemLink = link(30)
        for _, fn in ipairs(tooltipCalls) do fn(GameTooltip) end
        return r.cols[3]:GetText() .. ' @@ ' .. table.concat(tooltipLines, ' ## ') .. ' @@ ' .. UI.sellText:GetText()
            .. ' @@ ' .. U.money(q.post) .. ' @@ ' .. U.money(q.net)
            .. ' @@ ' .. r.cols[4]:GetText() .. ' @@ ' .. U.money(q.profit)""".replace('U.', 'F.Util.'))
        best, tip, sell, post, net, profit, expected = (plain(x) for x in out.split(' @@ '))
        self.assertEqual(best, 'AH', 'Best column names the route')
        self.assertEqual(profit, post, 'Sells at column shows the price the box gets')
        self.assertIn('Sells at', tip)
        self.assertIn(post, tip.split('Sells at')[1].split('##')[0], 'tooltip posts at the same price')
        self.assertIn(post, tip.split('Recommendation')[1].split('##')[0], 'tooltip names the price to post')
        self.assertIn(net, sell, 'Sell page shows what it brings')

    def test_deposit_comes_back_with_a_sale(self):
        run(self.SETUP + """F.Data.char(F.db, F.Engine.owner()).rates = { ['linen bag'] = { sold = 10, failed = 0 } }
        local q = T.quote('i:30', 30)
        assert(q.tries == 1 and q.lost == 0, 'sells on the first post: no deposit lost')
        F.Data.char(F.db, F.Engine.owner()).rates['linen bag'] = { sold = 1, failed = 3 }
        q = T.quote('i:30', 30)
        assert(q.tries == 4 and q.lost > 0, 'three expired posts lose three deposits')""")

    def test_without_a_check_the_usual_price_is_an_estimate(self):
        run(self.SETUP + """T.prices['i:30'] = nil
        local q = T.quote('i:30', 30)
        assert(q.why == 'estimate' and not q.live and q.post == 5000, tostring(q.why) .. ' ' .. tostring(q.post))""")

    def test_post_never_goes_below_break_even(self):
        run(self.SETUP + """T.prices['i:30'] = { rows = { { unit = 2000, qty = 1 } }, at = now }
        local q = T.quote('i:30', 30)
        assert(q.belowFloor and q.market == 1999, tostring(q.market))
        assert(q.post >= q.breakEven and q.post == q.floor, q.post .. ' ' .. tostring(q.floor))""")

    def test_a_slice_with_quotes_works_an_item_out_once(self):
        run(self.SETUP + """local slice = { quotes = {} }
        local q = T.quote('i:30', 30, slice)
        assert(q.post == T.quote('i:30', 30).post, 'the same answer')
        T.prices['i:30'] = { rows = { { unit = 4000, qty = 1 } }, at = now }
        assert(T.quote('i:30', 30, slice) == q, 'kept for the slice')
        assert(T.quote('i:30', 30).post == 3999, 'and only for it')
        assert(T.quote('nonsense', 1, slice) == nil and T.quote('nonsense', 1, slice) == nil)""")

    def test_the_lots_of_a_scan_are_kept_sorted_until_the_next_one(self):
        run(self.SETUP + """local M = F.Market
        local h = { lots = M.packLots({ 900, 2, 0, 500, 1, 0, 700, 4, 0 }) }
        local rows = T.scanRows(h)
        assert(#rows == 3 and rows[1].unit == 500 and rows[2].unit == 700 and rows[3].unit == 900)
        assert(T.scanRows(h) == rows)
        h.lots = M.packLots({ 300, 1, 0 })
        assert(#T.scanRows(h) == 1 and T.scanRows(h)[1].unit == 300, 'a new scan')
        h.lots = nil
        assert(#T.scanRows(h) == 0)""")

    def test_the_plan_shares_one_slice_of_quotes(self):
        run(self.SETUP + """putBag(0, 1, 30, 1)
        local asked, slices, n, quote = 0, {}, 0, T.quote
        T.quote = function(key, id, slice)
            if key == 'i:30' then
                assert(slice and slice.quotes, 'asked without the quotes of the plan')
                asked, slices[slice] = asked + 1, true
            end
            return quote(key, id, slice)
        end
        F.Advisor.plan()
        for _ in pairs(slices) do n = n + 1 end
        assert(asked >= 2 and n == 1, asked .. ' questions, ' .. n .. ' slices')""")


if __name__ == '__main__':
    unittest.main()
