"""A purchase that never was leaves the books: stock, costs, profits and totals follow as if unbooked."""
import random
import unittest

from test_addon import SETUP, run
from test_classic_ui import classic

BOOKS = '''local F = ForeverFlip
local D, E, UI = F.Data, F.Engine, F.UI
local me = E.char()
local t0 = E.clock() - 40000
local function fresh() return D.char({ chars = {} }, 'Test-One') end
local function buy(c, key, qty, cost, at)
    D.addPosition(c, key, key, qty, cost, 'flip', nil, t0 + at)
    D.log(c, { at = t0 + at, kind = 'buy', key = key, name = key, qty = qty, amount = cost, mode = 'flip' })
    return c.lots[#c.lots]
end
local function sell(c, key, qty, amount, at)
    local cost = D.sale(c, key, key, qty, amount, t0 + at)
    D.log(c, { at = t0 + at, kind = 'sell', key = key, name = key, qty = qty, amount = amount, profit = amount - cost })
end
local function lose(c, key, qty, amount, at)
    D.addCost(c, key, amount, t0 + at, qty)
    D.log(c, { at = t0 + at, kind = 'expired', key = key, name = key, qty = qty, amount = amount })
end
local function books(c)
    local out = {}
    for key, p in pairs(c.positions) do out[#out + 1] = key .. ' stock ' .. p.qty .. ' ' .. p.cost end
    for key, s in pairs(c.stats) do
        if s.bought > 0 or s.sold > 0 then
            out[#out + 1] = key .. ' item ' .. table.concat({ s.bought, s.spent, s.sold, s.earned, s.profit }, ' ')
        end
    end
    for day, d in pairs(D.daily(c)) do
        if d.buys > 0 or d.sales > 0 then
            out[#out + 1] = 'day ' .. table.concat({ day, d.spent, d.buys, d.earned, d.profit, d.cost, d.sales, d.wins, d.auction }, ' ')
        end
    end
    local left, sold, received = 0, 0, 0
    for _, lot in ipairs(D.lots(c)) do left, sold, received = left + lot.left, sold + lot.sold, received + lot.received end
    out[#out + 1] = 'lots ' .. left .. ' ' .. sold .. ' ' .. received .. ' journal ' .. #c.journal
    table.sort(out)
    return table.concat(out, '; ')
end
'''


class RemovePurchaseTests(unittest.TestCase):
    def test_an_unsold_purchase_leaves_nothing_behind(self):
        run(SETUP + BOOKS + '''local a, b = fresh(), fresh()
        buy(a, 'c:10', 5, 500, 0); buy(b, 'c:10', 5, 500, 0)
        local wrong = buy(a, 'c:10', 20, 9000, 5000)
        assert(D.removePurchase(a, wrong.id, t0 + 6000))
        assert(books(a) == books(b), books(a) .. ' | ' .. books(b))
        assert(#a.removed == 1 and a.removed[1].amount == 9000 and a.removed[1].kind == 'buy')
        assert(a.removed[1].removedAt == t0 + 6000 and a.removed[1].booked == nil)''')

    def test_later_sales_get_their_real_cost_back(self):
        run(SETUP + BOOKS + '''local a, b = fresh(), fresh()
        local wrong
        for _, c in ipairs({ a, b }) do
            if c == a then wrong = buy(a, 'c:10', 10, 9000, 0) end
            buy(c, 'c:10', 10, 1000, 5000); buy(c, 'c:11', 3, 300, 5100)
            sell(c, 'c:10', 4, 800, 6000); sell(c, 'c:11', 3, 900, 6100)
        end
        assert(a.journal[4].profit < 0)
        assert(D.removePurchase(a, wrong.id, t0 + 7000))
        assert(books(a) == books(b), books(a) .. ' | ' .. books(b))
        assert(a.journal[3].profit == 400, a.journal[3].profit)''')

    def test_sales_nothing_else_covers_stay_as_sales_of_found_items(self):
        run(SETUP + BOOKS + '''local a, b = fresh(), fresh()
        local wrong = buy(a, 'c:10', 10, 9000, 0)
        for _, c in ipairs({ a, b }) do sell(c, 'c:10', 10, 800, 6000) end
        assert(a.journal[2].profit == -8200)
        assert(D.removePurchase(a, wrong.id, t0 + 7000))
        assert(#a.lots == 0, 'no row of 10 sold out of 0 bought')
        assert(a.journal[1].profit == 800 and books(a) == books(b), books(a) .. ' | ' .. books(b))''')

    def test_a_deposit_lost_on_it_stays_with_the_item(self):
        run(SETUP + BOOKS + '''local a = fresh()
        local wrong = buy(a, 'c:10', 10, 9000, 0)
        buy(a, 'c:10', 10, 1000, 5000); lose(a, 'c:10', 20, 50, 6000)
        assert(wrong.lost == 25 and D.removePurchase(a, wrong.id, t0 + 7000))
        assert(#a.lots == 1 and a.lots[1].lost == 50, a.lots[1].lost)
        assert(a.positions['c:10'].cost == 1050 and a.positions['c:10'].qty == 10)''')

    def test_purchases_joined_in_one_row_leave_together(self):
        run(SETUP + BOOKS + '''local a, b = fresh(), fresh()
        buy(a, 'c:10', 5, 500, 0); local wrong = buy(a, 'c:10', 5, 600, 60)
        assert(#a.lots == 1 and D.removePurchase(a, wrong.id, t0 + 100))
        assert(books(a) == books(b) and #a.removed == 2, books(a))''')

    def test_what_cannot_be_worked_back_is_refused_untouched(self):
        run(SETUP + BOOKS + '''local a = fresh()
        local old = buy(a, 'c:10', 5, 500, 0)
        table.remove(a.journal, 1)
        local before = books(a)
        assert(not D.removePurchase(a, old.id, t0) and books(a) == before, 'its entry left the journal')
        local used = buy(a, 'c:12', 5, 500, 5000)
        D.convert(a, 'craft', { { key = 'c:12', qty = 5 } }, { { key = 'c:13', name = 'X', qty = 1 } }, t0 + 5100)
        before = books(a)
        assert(not D.removePurchase(a, used.id, t0) and not D.removePurchase(a, a.lots[#a.lots].id, t0))
        assert(books(a) == before and a.removed == nil, 'used in a craft, and its product')''')

    def test_the_removed_list_is_bounded(self):
        run(SETUP + BOOKS + '''local a = fresh()
        for i = 1, 110 do D.removePurchase(a, buy(a, 'c:10', 1, i, i * 1000 % 30000).id, t0 + i) end
        assert(#a.removed == 100 and a.removed[100].amount == 110 and next(a.positions) == nil)''')

    def test_any_history_ends_as_if_it_was_never_booked(self):
        """Units of a sale are given to the lots in turn, so only the sums are compared."""
        for seed in range(25):
            rng = random.Random(seed)
            code, held, wrong = [], 0, rng.randrange(6)
            for i in range(6):
                qty, cost = rng.randint(1, 20), rng.randint(20, 5000)
                line = f"buy(%s, 'c:10', {qty}, {cost}, {i * 3000})"
                if i == wrong:
                    code.append('wrong = ' + line % 'a')
                else:
                    held += qty
                    code += [line % 'a', line % 'b']
                if held and rng.random() < 0.7:
                    n = rng.randint(1, held)
                    held -= n
                    line = f"sell(%s, 'c:10', {n}, {rng.randint(10, 9000)}, {i * 3000 + 1000})"
                    code += [line % 'a', line % 'b']
            with self.subTest(seed=seed):
                run(SETUP + BOOKS + 'local a, b, wrong = fresh(), fresh()\n' + '\n'.join(code) + '''
                assert(D.removePurchase(a, wrong.id, t0 + 30000))
                assert(books(a) == books(b), books(a) .. ' | ' .. books(b))''')

    PAGE = '''buy(me, 'c:10', 5, 500, 0); buy(me, 'c:11', 2, 700, 5000)
        UI.show('journal')
        local asked
        UI.common.ask = function(_, q) asked = q end
        local row
        for _, r in ipairs(UI.lotTable.rows) do if r:IsShown() and r.key == 'c:11' then row = r end end
        row:Click()
        UI.journalRemove:Click()
        assert(asked and #me.journal == 2, 'it asks first')
        assert(asked.item.detail:find('Bought 2 for'), 'which of the item\\'s purchases')
        asked.onAccept()
        assert(#me.journal == 1 and me.journal[1].key == 'c:10' and not me.positions['c:11'])
        assert(not UI.journalSelected)'''

    def test_the_journal_page_asks_first(self):
        run(SETUP + BOOKS + self.PAGE)
        classic().execute(BOOKS + self.PAGE)

    def test_a_purchase_that_grew_while_the_question_was_open_stays(self):
        # A second purchase of the item within D.LOT_MERGE joins the row that is about to be removed.
        code = BOOKS + '''buy(me, 'c:10', 2, 700, 39000)
        UI.show('journal')
        local asked
        UI.common.ask = function(_, q) asked = q end
        for _, r in ipairs(UI.lotTable.rows) do if r:IsShown() and r.key == 'c:10' then r:Click() end end
        UI.journalRemove:Click()
        buy(me, 'c:10', 20, 9000, 39001)
        assert(#D.lots(me) == 1, 'one row for both')
        asked.onAccept()
        assert(#me.journal == 2 and me.positions['c:10'].qty == 22, 'nothing was removed')
        assert(E.message:find('changed while you were asked', 1, true), E.message)
        UI.journalRemove:Click()
        asked.onAccept()
        assert(#me.journal == 0 and not me.positions['c:10'], 'the next question names all 22')'''
        run(SETUP + code)
        classic().execute(code)


if __name__ == '__main__':
    unittest.main()
