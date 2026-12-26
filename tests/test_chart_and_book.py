"""The price chart's scale and normal range, the order book beside it and the best time to post."""
import unittest

from test_addon import SETUP, run


class ChartAndBookTests(unittest.TestCase):
    def test_scale_range_and_levels(self):
        run(SETUP + """local M = ForeverFlip.Market
        local low, high = M.chartScale(995, 1005, 1000)
        assert(low == 900 and high == 1100, low .. ' ' .. high)
        assert(M.chartScale(5, 5) == 4)
        local a, b, mid = M.normalRange({ { v = 10 }, { v = 20 }, { v = 30 }, { v = 40 }, { v = 50 } })
        assert(a == 20 and b == 40 and mid == 30 and M.normalRange({ { v = 1 } }) == nil)
        local levels = M.levels({ { unit = 20, qty = 1 }, { unit = 10, qty = 2 }, { unit = 20, qty = 4 } })
        assert(#levels == 2 and levels[1].total == 2 and levels[2].qty == 5 and levels[2].total == 7)""")

    def test_best_time_to_post(self):
        run(SETUP + """local M = ForeverFlip.Market
        local h = {}
        local base = os.time({ year = 2026, month = 11, day = 1, hour = 3 })
        for d = 0, 13 do
            for part = 0, 3 do
                local dear = part == 3
                M.recordTiming(h, dear and 130 or 100, base + d * 86400 + part * 21600, dear and 50 or 100)
            end
        end
        local best = M.postTime(h, base)
        assert(best.part == 4 and best.price > 1.1 and best.listed < 1, best.part)
        assert(M.postTime({}, base) == nil)
        assert(ForeverFlip.UI.postTimeText(h, base):find('6 PM - 12 AM', 1, true))""")

    def test_the_window_lists_levels_and_a_click_shops(self):
        run(SETUP + """local F, UI = ForeverFlip, ForeverFlip.UI
        F.db.shopping = {}
        F.Trade.prices['c:100'] = { at = F.Engine.clock(), rows = { { unit = 10, qty = 3 }, { unit = 12, qty = 2 } } }
        UI.showHistory('c:100')
        local rows = UI.historyFrame.book.rows
        assert(rows[1].level.total == 3 and rows[2].level.total == 5)
        rows[2]:GetScript('OnClick')(rows[2])
        assert(F.db.shopping['c:100'].max == 12 and F.db.shopping['c:100'].qty == 5)
        assert(#UI.historyFrame.view.drawn == 0 and UI.historyFrame.view.empty:IsShown(), 'no price history yet')""")

    # An item with 40 price levels, 10 to 49 copper, a unit each, and another one with two.
    LONG = """local F, UI = ForeverFlip, ForeverFlip.UI
        local many = {}
        for i = 1, 40 do many[i] = { unit = 9 + i, qty = 1 } end
        F.Trade.prices['c:100'] = { at = F.Engine.clock(), rows = many }
        F.Trade.prices['c:10'] = { at = F.Engine.clock(), rows = { { unit = 60, qty = 1 }, { unit = 5400, qty = 2 } } }
        local history = F.Data.market(F.db, F.Engine.scope()).history
        history['c:10'] = history['c:10'] or {}
        history['c:10'].shared = { m = 60, at = F.Engine.clock() + 1 }
        UI.showHistory('c:100')
        local book = UI.historyFrame.book
        local size = #book.rows
        local function wheel(delta) book:GetScript('OnMouseWheel')(book, delta) end
        """

    def both(self, scenario):
        from test_classic_ui import classic, clean

        run(SETUP + self.LONG + scenario)
        lua = classic()
        lua.execute(self.LONG + scenario)
        clean(lua)

    def test_the_book_scrolls_to_the_last_level_in_both_layouts(self):
        self.both("""assert(size < 40 and book.bar:IsShown() and book.rows[1].level.unit == 10)
        wheel(-1)
        assert(book.rows[1].level.unit == 13, 'three levels a notch')
        for _ = 1, 40 do wheel(-1) end
        assert(book.rows[size].level.unit == 49 and book.rows[size].level.total == 40, 'stops at the last one')
        F.db.shopping = {}
        book.rows[size]:GetScript('OnClick')(book.rows[size])
        assert(F.db.shopping['c:100'].max == 49 and F.db.shopping['c:100'].qty == 40, 'a click takes the row shown')
        UI.showHistory('c:100')
        assert(book.rows[size].level.unit == 49, 'the same item keeps its place')
        for i = 40, 31, -1 do many[i] = nil end
        UI.showHistory('c:100')
        assert(book.rows[size].level.unit == 39, 'fewer levels leave no empty rows')
        for _ = 1, 40 do wheel(1) end
        assert(book.rows[1].level.unit == 10)""")

    def test_another_item_starts_from_its_cheapest_level(self):
        self.both("""wheel(-1)
        UI.showHistory('c:10')
        assert(book.rows[1].level.unit == 60 and book.rows[2].level.unit == 5400 and not book.rows[3]:IsShown())
        assert(not book.bar:IsShown(), 'two levels need no scrollbar')
        wheel(-1)
        assert(book.rows[1].level.unit == 60)""")

    def test_a_fake_price_is_red_and_the_note_says_so(self):
        self.both("""assert(not book.note:GetText():find('fake', 1, true), book.note:GetText())
        local red = {}
        for i, row in ipairs(book.rows) do
            row.price.SetTextColor = function(_, r, g) red[i] = r == 1 and g < .7 end
        end
        UI.showHistory('c:10')
        assert(not red[1] and red[2], 'only the 54 silver lot')
        assert(book.note:GetText():find('Red prices are fake', 1, true), book.note:GetText())
        UI.showHistory('c:100')
        assert(not red[2], 'a row loses the colour with the price')""")


if __name__ == "__main__":
    unittest.main()
