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
local function craft(c, from, qty, into, made, at)
    D.convert(c, 'craft', { { key = from, qty = qty } }, { { key = into, name = into, qty = made } }, t0 + at)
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
        if d.buys > 0 or d.sales > 0 or d.profit ~= 0 then
            out[#out + 1] = 'day ' .. table.concat({ day, d.spent, d.buys, d.earned, d.profit, d.cost, d.sales, d.wins, d.auction }, ' ')
        end
    end
    for _, lot in ipairs(D.lots(c)) do
        local sales = 0
        for _, event in ipairs(lot.events) do sales = sales + (event.kind == 'sell' and 1 or 0) end
        out[#out + 1] = 'lot ' .. table.concat({ lot.key, lot.at - t0, lot.left, lot.sold, lot.received, sales }, ' ')
    end
    out[#out + 1] = 'journal ' .. #c.journal
    table.sort(out)
    return table.concat(out, '; ')
end
-- The journal does not keep how many deposits a sale took along, so working them back can round one copper off.
local function sameLost(a, b)
    for key, p in pairs(a.positions) do
        local other = b.positions[key]
        assert(math.abs((p.lost or 0) - (other.lost or 0)) <= 1, key .. ' lost ' .. (p.lost or 0) .. ' | ' .. (other.lost or 0))
    end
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

    def test_a_craft_after_a_sale_keeps_the_deposits_it_brought(self):
        # The materials had lost 600 in deposits. Units sold before the craft took none of them.
        for sold in (0, 1, 5, 9, 10):
            with self.subTest(sold=sold):
                run(SETUP + BOOKS + '''local a, b = fresh(), fresh()
                local wrong
                for _, c in ipairs({ a, b }) do
                    buy(c, 'c:12', 10, 1000, 0); lose(c, 'c:12', 10, 600, 1000)
                    buy(c, 'c:10', 10, 1000, 2000)
                    if c == a then wrong = buy(c, 'c:10', 10, 1000, 5000) end
                    if %d > 0 then sell(c, 'c:10', %d, 190 * %d, 5500) end
                    craft(c, 'c:12', 10, 'c:10', 10, 6000)
                end
                assert(D.removePurchase(a, wrong.id, t0 + 9000))
                assert(books(a) == books(b), books(a) .. ' | ' .. books(b))
                assert(a.positions['c:10'].lost == 600 and D.paidEach(a, 'c:10') == 100, a.positions['c:10'].lost)'''
                    % (sold, sold, sold))

    def test_the_stock_goes_back_to_what_it_was_bought_for(self):
        run(SETUP + BOOKS + '''buy(me, 'c:10', 10, 1000, 0)
        D.addPosition(me, 'c:10', 'Linen Cloth', 1, 500, 'shop', nil, t0 + 5000)
        D.log(me, { at = t0 + 5000, kind = 'buy', key = 'c:10', name = 'Linen Cloth', qty = 1, amount = 500, mode = 'shop' })
        local p = me.positions['c:10']
        assert(p.mode == 'shop')
        assert(D.removePurchase(me, me.lots[2].id, t0 + 6000))
        assert(p.mode == 'flip' and p.strategy == 'flip' and p.bought == t0, tostring(p.mode))
        -- The purchase removed decided nothing: the stock stays for the player's own use.
        D.addPosition(me, 'c:10', 'Linen Cloth', 1, 500, 'shop', nil, t0 + 7000)
        D.log(me, { at = t0 + 7000, kind = 'buy', key = 'c:10', name = 'Linen Cloth', qty = 1, amount = 500, mode = 'shop' })
        assert(D.removePurchase(me, me.lots[1].id, t0 + 8000))
        assert(p.mode == 'shop' and p.qty == 1, tostring(p.mode))''')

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

    def test_a_sale_does_not_move_to_a_purchase_made_after_it(self):
        run(SETUP + BOOKS + '''local a, b = fresh(), fresh()
        local wrong = buy(a, 'c:10', 10, 9000, 0)
        for _, c in ipairs({ a, b }) do
            sell(c, 'c:10', 10, 5000, 1000); buy(c, 'c:10', 10, 2000, 9000)
        end
        assert(D.removePurchase(a, wrong.id, t0 + 10000))
        assert(books(a) == books(b), books(a) .. ' | ' .. books(b))
        sell(a, 'c:10', 10, 3000, 12000)
        assert(a.lots[1].left == 0 and a.lots[1].received == 3000 and a.lots[1].soldAt == t0 + 12000)''')

    def test_each_sale_moves_to_what_was_in_stock_then(self):
        run(SETUP + BOOKS + '''local a, b = fresh(), fresh()
        local wrong = buy(a, 'c:10', 10, 9000, 0)
        for _, c in ipairs({ a, b }) do
            buy(c, 'c:10', 10, 1000, 2000); sell(c, 'c:10', 10, 5000, 4000)
            buy(c, 'c:10', 10, 2000, 6000); sell(c, 'c:10', 10, 3000, 8000)
        end
        assert(D.removePurchase(a, wrong.id, t0 + 10000))
        assert(books(a) == books(b), books(a) .. ' | ' .. books(b))
        assert(a.lots[1].soldAt == t0 + 4000 and a.lots[2].soldAt == t0 + 8000)
        assert(a.journal[2].lots[1].id == a.lots[1].id and a.journal[4].lots[1].id == a.lots[2].id)''')

    def test_a_deposit_lost_with_nothing_else_in_stock_counts_on_its_day(self):
        run(SETUP + BOOKS + '''local a, b = fresh(), fresh()
        local wrong = buy(a, 'c:10', 23, 80, 0)
        for _, c in ipairs({ a, b }) do lose(c, 'c:10', 23, 493, 100) end
        assert(D.removePurchase(a, wrong.id, t0 + 200))
        assert(a.journal[1].profit == -493 and books(a) == books(b), books(a) .. ' | ' .. books(b))''')

    def test_a_deposit_lost_before_found_items_sold_counts_on_its_day(self):
        run(SETUP + BOOKS + '''local a, b = fresh(), fresh()
        local wrong = buy(a, 'c:10', 13, 2263, 0)
        for _, c in ipairs({ a, b }) do lose(c, 'c:10', 13, 196, 1000); sell(c, 'c:10', 23, 7544, 5000) end
        assert(D.removePurchase(a, wrong.id, t0 + 6000))
        assert(a.journal[1].profit == -196 and a.journal[2].profit == 7544, a.journal[2].profit)
        assert(books(a) == books(b), books(a) .. ' | ' .. books(b))''')

    def test_units_crafted_after_it_stay_in_stock(self):
        run(SETUP + BOOKS + '''local a, b = fresh(), fresh()
        local wrong = buy(a, 'c:10', 10, 9000, 0)
        for _, c in ipairs({ a, b }) do
            sell(c, 'c:10', 10, 5000, 1000); buy(c, 'c:12', 5, 500, 2000); craft(c, 'c:12', 5, 'c:10', 4, 9000)
        end
        assert(D.removePurchase(a, wrong.id, t0 + 10000))
        assert(a.positions['c:10'] and a.positions['c:10'].qty == 4, 'the 4 made')
        assert(books(a) == books(b), books(a) .. ' | ' .. books(b))''')

    def test_units_crafted_and_used_up_again_leave_the_rest_in_stock(self):
        run(SETUP + BOOKS + '''local a, b = fresh(), fresh()
        local wrong = buy(a, 'c:10', 10, 9000, 0)
        for _, c in ipairs({ a, b }) do
            sell(c, 'c:10', 10, 5000, 1000); buy(c, 'c:12', 5, 500, 2000)
            craft(c, 'c:12', 5, 'c:10', 10, 9000); craft(c, 'c:10', 8, 'c:13', 1, 12000); sell(c, 'c:10', 1, 90, 15000)
        end
        assert(D.removePurchase(a, wrong.id, t0 + 20000))
        assert(books(a) == books(b), books(a) .. ' | ' .. books(b))''')

    def test_units_a_craft_used_do_not_keep_its_price_in_the_stock_left(self):
        run(SETUP + BOOKS + '''local a = fresh()
        buy(a, 'c:10', 10, 100, 0)
        local wrong = buy(a, 'c:10', 10, 9000, 3000)
        craft(a, 'c:10', 5, 'c:13', 1, 6000)
        assert(D.removePurchase(a, wrong.id, t0 + 9000))
        local p = a.positions['c:10']
        assert(p.qty == 5 and p.cost == 50, p.qty .. ' for ' .. p.cost)
        assert(#a.lots == 2 and a.lots[1].left == 5 and a.lots[1].converted == 5 and a.lots[1].convertedCost == 50)''')

    def test_a_craft_moves_to_what_was_in_stock_then(self):
        # Without the wrong ten, the sale took the first purchase and the craft the second.
        run(SETUP + BOOKS + '''local a = fresh()
        local wrong = buy(a, 'c:10', 10, 9000, 0)
        buy(a, 'c:10', 10, 1000, 2000); sell(a, 'c:10', 10, 5000, 4000)
        buy(a, 'c:10', 5, 600, 6000); craft(a, 'c:10', 5, 'c:13', 1, 8000); buy(a, 'c:10', 3, 300, 10000)
        assert(D.removePurchase(a, wrong.id, t0 + 12000))
        local first, second, last = a.lots[1], a.lots[2], a.lots[4]
        assert(first.sold == 10 and first.left == 0 and first.converted == 0, first.converted)
        assert(second.converted == 5 and second.left == 0 and last.left == 3, second.left)
        assert(a.positions['c:10'].qty == 3 and a.positions['c:10'].cost == 300, a.positions['c:10'].cost)''')

    def test_crafts_saved_before_their_stock_cost_was_kept_lose_no_units(self):
        run(SETUP + BOOKS + '''local a = fresh()
        buy(a, 'c:10', 10, 100, 0)
        local wrong = buy(a, 'c:10', 10, 9000, 3000)
        craft(a, 'c:10', 5, 'c:13', 1, 6000); buy(a, 'c:12', 5, 500, 7000); craft(a, 'c:12', 5, 'c:10', 4, 9000)
        for _, lot in ipairs(a.lots) do for _, e in ipairs(lot.events) do e.average = nil end end
        assert(D.removePurchase(a, wrong.id, t0 + 9000))
        assert(a.positions['c:10'].qty == 9, a.positions['c:10'].qty)''')

    def test_sales_an_older_version_moved_are_not_taken_back_twice(self):
        # It moved the units to the next purchase and left the sale naming the first one.
        run(SETUP + BOOKS + '''local a = fresh()
        local wrong = buy(a, 'c:10', 10, 9000, 0)
        buy(a, 'c:10', 10, 1000, 2000); buy(a, 'c:10', 10, 1000, 4000); sell(a, 'c:10', 10, 5000, 6000)
        local first, second = a.lots[1], a.lots[2]
        second.left, second.sold, second.received = 0, 10, 5000
        first.left, first.sold, first.received = 10, 0, 0
        assert(D.removePurchase(a, wrong.id, t0 + 10000))
        assert(#a.lots == 2 and a.lots[1].left + a.lots[2].left == a.positions['c:10'].qty, 'the 10 in stock')
        assert(a.lots[1].sold == 10 and a.lots[2].sold == 0, a.lots[2].sold)''')

    def test_a_deposit_lost_on_it_stays_with_the_item(self):
        run(SETUP + BOOKS + '''local a = fresh()
        local wrong = buy(a, 'c:10', 10, 9000, 0)
        buy(a, 'c:10', 10, 1000, 5000); lose(a, 'c:10', 20, 50, 6000)
        assert(wrong.lost == 25 and D.removePurchase(a, wrong.id, t0 + 7000))
        assert(#a.lots == 1 and a.lots[1].lost == 50, a.lots[1].lost)
        assert(a.positions['c:10'].cost == 1050 and a.positions['c:10'].qty == 10)''')

    def test_the_deposits_sold_units_took_along_leave_the_price_paid(self):
        run(SETUP + BOOKS + '''local a = fresh()
        buy(a, 'c:10', 10, 1000, 0)
        local wrong = buy(a, 'c:10', 10, 1000, 4000)
        lose(a, 'c:10', 20, 200, 5000); sell(a, 'c:10', 5, 900, 6000)
        assert(D.removePurchase(a, wrong.id, t0 + 7000))
        local p = a.positions['c:10']
        assert(p.qty == 5 and p.cost == 600 and p.lost == 100, p.lost)
        assert(D.paidEach(a, 'c:10') == 100, D.paidEach(a, 'c:10'))''')

    def test_the_deposits_leave_with_the_units_when_a_profit_is_unknown(self):
        run(SETUP + BOOKS + '''local a = fresh()
        buy(a, 'c:10', 10, 1000, 0)
        local wrong = buy(a, 'c:10', 10, 1000, 4000)
        lose(a, 'c:10', 20, 200, 5000); sell(a, 'c:10', 5, 900, 6000)
        a.journal[#a.journal].profit = nil
        assert(D.removePurchase(a, wrong.id, t0 + 7000))
        local p = a.positions['c:10']
        assert(p.qty == 5 and p.lost == 50, p.lost)
        assert(D.paidEach(a, 'c:10') == 100, D.paidEach(a, 'c:10'))''')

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
        for seed in range(60):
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
                if rng.random() < 0.7:
                    n = rng.randint(1, held + 3)  # more than is held: found items
                    held = max(0, held - n)
                    line = f"sell(%s, 'c:10', {n}, {rng.randint(10, 9000)}, {i * 3000 + 1000})"
                    code += [line % 'a', line % 'b']
                if rng.random() < 0.3:
                    n = rng.randint(1, 9)
                    held += n
                    line = f"buy(%s, 'c:12', 3, {rng.randint(3, 900)}, {i * 3000 + 1500}); craft(%s, 'c:12', 2, 'c:10', {n}, {i * 3000 + 1700})"
                    code += [line.replace('%s', 'a'), line.replace('%s', 'b')]
                if rng.random() < 0.5:
                    line = f"lose(%s, 'c:10', {rng.randint(1, 20)}, {rng.randint(1, 600)}, {i * 3000 + 2000})"
                    code += [line % 'a', line % 'b']
            with self.subTest(seed=seed):
                run(SETUP + BOOKS + 'local a, b, wrong = fresh(), fresh()\n' + '\n'.join(code) + '''
                assert(D.removePurchase(a, wrong.id, t0 + 30000))
                assert(books(a) == books(b), books(a) .. ' | ' .. books(b))
                sameLost(a, b)''')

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
