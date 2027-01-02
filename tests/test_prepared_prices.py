"""Advisor > Plan and My items price the bags over the frames before they are drawn (Trade.prepareStep), so a full
bag does not stop the game for one long frame. What the pages show is what one pass would show."""

import unittest

from test_addon import QUIET_SETUP, run
from test_classic_ui import classic, clean


# 48 kinds of materials in the bags that sell on the auction house, one bought for a merchant, one hidden.
# `price` is how many milliseconds the clock of the test moves for each item priced.
GOODS = """
local A, E, M, T, U = F.Advisor, F.Engine, F.Market, F.Trade, F.Util
money = 50000000
local history = F.Data.market(F.db, E.scope()).history
for id = 1001, 1048 do
    local p = 1000 + id * 7919 % 9000
    addItem(id, 'Ware ' .. id, 50 + id % 7 * 300, 'commodity')
    for i = 1, 4 do addAuction(id, math.floor(p * (0.7 + i * 0.1)), 5, 'S' .. i) end
    local h = { days = {}, scan = { at = now, low = p, market = p, above = { 20, 20, 20, 20 } } }
    for i = 1, 14 do h.days[i] = { d = math.floor(now / 86400) - 15 + i, m = p, min = p - 10, n = 40, s = 10 } end
    for _ = 1, 6 do M.recordSales(h, { [p] = 10 }, 3600 * 4, now) end
    history['c:' .. id] = h
    local n = id - 1000
    putBag(math.floor((n - 1) / 16), (n - 1) % 16 + 1, id, 5 + id % 9)
end
E.char().positions['c:1003'] = { qty = 2, cost = 900, mode = 'vendor', since = now - 86400 }
E.char().positions['c:1004'] = { qty = 9, cost = 9000, mode = 'flip', since = now - 86400 }
now = now + 1200
fullScan()
fire('BAG_UPDATE_DELAYED')
for _ = 1, 40 do run(0.05) end
T.hide('c:1005', 'Ware 1005')

local price, clock = 1, 0
debugprofilestop = function() return clock end
local workQuote = M.advice
M.advice = function(...) clock = clock + price return workQuote(...) end
local function frame() local from = clock run(0.05) return clock - from end
local function settle() for _ = 1, 40 do run(0.3) end end
-- What is on the page: every text of the rows, and the labels of the buttons that act on them.
local function page(t)
    local out = {}
    for _, r in ipairs(t.rows) do
        if r:IsShown() then
            out[#out + 1] = r.name:GetText() or ''
            for _, c in ipairs(r.cols) do out[#out + 1] = c:GetText() or '' end
        end
    end
    for _, b in ipairs({ UI.postAll, UI.postAuction, UI.postNext }) do out[#out + 1] = b:GetText() end
    return table.concat(out, '|')
end
"""
BAGS = QUIET_SETUP + GOODS


class Redraw(unittest.TestCase):
    def test_no_frame_prices_the_whole_bag(self):
        for page in ('advisor:plan', 'sell'):
            with self.subTest(page=page):
                run(BAGS + f"""
                UI.show('{page}') settle()
                local redraws, refresh = 0, UI.refresh
                UI.refresh = function(...) redraws = redraws + 1 return refresh(...) end
                E.changed()
                local most, all, frames = 0, 0, 0
                repeat
                    local ms = frame()
                    most, all, frames = math.max(most, ms), all + ms, frames + 1
                until redraws > 0 or frames > 60
                assert(redraws == 1 and frames >= 8, frames .. ' frames')
                assert(all >= 40, all .. ' ms of prices')
                assert(most <= UI.PREPARE_MS + 4, most .. ' ms in one frame')
                assert(not T.prepared and not UI.preparing.job and not UI.preparing.done)
                """)

    def test_the_page_shows_what_one_pass_shows(self):
        for page, table in (('advisor:plan', 'UI.advisorTables.plan'), ('sell', 'UI.sellTable')):
            with self.subTest(page=page):
                run(BAGS + f"""
                UI.show('{page}') settle()
                T.prices['c:1010'] = {{ at = now, rows = {{ {{ unit = 4321, qty = 3 }} }} }}
                E.changed() settle()
                local split = page({table})
                E.changed() UI.refresh()
                assert(split == page({table}), split)
                assert(#split > 100, split)
                """)

    def test_every_way_of_the_pass_is_what_it_is_alone(self):
        run(BAGS + """
        for _, name in ipairs({ 'plan', 'sell' }) do
            local job = T.prepareStart(name)
            while not T.prepareStep(job, 3) do end
            local n = 0
            for _, w in ipairs(job.wanted) do
                n = n + 1
                T.prepared = job.slice
                local a = { w.count and T.sellWay(w.key, w.id, w.count, nil, w.loose) or T.quote(w.key, w.id).value }
                local q = T.quote(w.key, w.id)
                T.prepared = nil
                local b = { w.count and T.sellWay(w.key, w.id, w.count, nil, w.loose) or T.quote(w.key, w.id).value }
                local fresh = T.quote(w.key, w.id)
                assert(a[1] == b[1] and a[2] == b[2] and a[5] == b[5] and a[6] == b[6], w.key)
                assert(q ~= fresh and q.post == fresh.post and q.net == fresh.net and q.best == fresh.best, w.key)
            end
            assert(n >= 47, n)
            for _, w in ipairs(job.wanted) do assert(w.key ~= 'c:1005' or not w.count, 'a hidden item has no row') end
        end
        """)

    def test_a_change_starts_the_prices_over(self):
        run(BAGS + """
        UI.show('sell') settle()
        E.changed()
        frame() frame()
        local job = UI.preparing.job
        assert(job and job.next > 2)
        T.prices['c:1001'] = { at = now, rows = { { unit = 777, qty = 3 } } }
        E.changed()
        frame()
        assert(UI.preparing.job and UI.preparing.job ~= job, 'the first prices were of another moment')
        settle()
        local found
        for _, r in ipairs(UI.sellTable.sorted) do found = found or r.key == 'c:1001' end
        assert(found and T.quote('c:1001', 1001).cheapest == 777)
        """)

    def test_changes_in_every_frame_do_not_hold_the_page_back(self):
        run(BAGS + """
        UI.show('sell') settle()
        local redraws, refresh = 0, UI.refresh
        UI.refresh = function(...) redraws = redraws + 1 return refresh(...) end
        for _ = 1, 12 do E.changed() run(0.1) end
        assert(redraws >= 1, redraws)
        """)

    def test_a_click_draws_at_once_and_drops_the_prices_under_way(self):
        run(BAGS + """
        UI.show('sell') settle()
        E.changed() frame()
        assert(UI.preparing.job)
        local row = UI.sellTable.rows[2]
        local item = row.item
        row:Click()
        assert(UI.sellSelected and UI.sellSelected.key == item.key and not UI.preparing.job)
        local drawn = 0
        for _, r in ipairs(UI.sellTable.rows) do drawn = drawn + (r.selected:IsShown() and r.item.key == item.key and 1 or 0) end
        assert(drawn == 1, 'the row and the price box belong to one item')
        """)

    def test_a_click_never_reads_the_prices_of_a_redraw(self):
        run(BAGS + """
        UI.show('sell') settle()
        E.changed() settle()
        assert(T.prepared == nil)
        local before = clock
        T.toPostAll(true)
        assert(clock - before >= 40, clock - before)
        """)

    def test_another_page_ends_the_work(self):
        run(BAGS + """
        UI.show('sell') settle()
        E.changed() frame()
        assert(UI.preparing.job)
        UI.show('deals:all')
        assert(not UI.preparing.job)
        E.changed() settle()
        assert(not UI.preparing.job and not UI.preparing.done)
        """)

    def test_a_plan_that_still_stands_prices_nothing(self):
        run(BAGS + """
        UI.show('advisor:plan') settle()
        E.changed() UI.refresh()
        assert(A.planKept() and UI.preparePage('advisor') == nil)
        E.changed()
        assert(not A.planKept() and UI.preparePage('advisor') == 'plan')
        assert(UI.preparePage('advisor:houses') == nil and UI.preparePage('deals:all') == nil)
        """)

    def test_an_error_leaves_the_page_to_price_everything_itself(self):
        run(BAGS + """
        UI.show('sell') settle()
        local step = T.prepareStep
        T.prepareStep = function() error('broken') end
        local redraws, refresh = 0, UI.refresh
        UI.refresh = function(...) redraws = redraws + 1 return refresh(...) end
        E.changed() frame()
        T.prepareStep = step
        assert(redraws == 1 and T.prepared == nil)
        """)


class Menu(unittest.TestCase):
    OPEN = BAGS + """
    UI.show('deals:all') settle()
    local timers = {}
    C_Timer = { After = function(delay, fn) if delay == 0 then timers[#timers + 1] = fn end end }
    local function next_() local list = timers timers = {} for _, fn in ipairs(list) do fn() end return #list end
    """

    def test_the_old_page_stays_until_the_prices_are_there(self):
        for page, section in (('advisor:plan', 'advisor'), ('sell:sale', 'sell')):
            with self.subTest(page=page):
                run(self.OPEN + f"""
                UI.ensurePage('{section}')
                local most, n = 0, 0
                UI.menuKids['{page}']:Click()
                while UI.section ~= '{section}' do
                    local from = clock
                    assert(UI.pendingMenu and next_() == 1, 'the click is not lost')
                    most, n = math.max(most, clock - from), n + 1
                end
                assert(n >= 4 and not UI.pendingMenu and T.prepared == nil, n)
                assert(most <= UI.PREPARE_OPEN_MS + 4, most .. ' ms in one frame')
                """)

    def test_the_last_click_wins_while_prices_are_worked_out(self):
        run(self.OPEN + """
        UI.menuKids['sell:sale']:Click()
        next_()
        assert(UI.pendingMenu and UI.pendingMenu.job)
        UI.menuKids['crafting']:Click()
        next_()
        assert(UI.section == 'crafting' and not UI.pendingMenu and next_() == 0, UI.section)
        """)

    def test_a_purchase_or_a_closed_house_ends_the_wait(self):
        run(self.OPEN + """
        UI.menuKids['sell:sale']:Click()
        next_()
        fire('AUCTION_HOUSE_CLOSED')
        next_()
        assert(not UI.pendingMenu and UI.section == 'deals', UI.section)
        """)


class Classic(unittest.TestCase):
    def test_the_classic_look_splits_its_redraws_too(self):
        for page, table in (('advisor:plan', 'UI.advisorTables.plan'), ('sell', 'UI.sellTable')):
            with self.subTest(page=page):
                lua = classic()
                lua.execute('local D = F.Deals\n' + GOODS + f"""
                UI.show('{page}') settle()
                local redraws, refresh = 0, UI.refresh
                UI.refresh = function(...) redraws = redraws + 1 return refresh(...) end
                E.changed()
                local most, frames = 0, 0
                repeat most, frames = math.max(most, frame()), frames + 1 until redraws > 0 or frames > 60
                assert(redraws == 1 and frames >= 8 and most <= UI.PREPARE_MS + 4, frames .. ' frames, ' .. most)
                local split = page({table})
                E.changed() refresh()
                assert(split == page({table}) and #split > 100, split)
                """)
                clean(lua)


if __name__ == '__main__':
    unittest.main()
