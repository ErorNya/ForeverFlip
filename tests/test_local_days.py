"""The player's own days begin at their midnight: profit, gold, limits of a day and the year in review."""
import unittest

from test_addon import run

# 30 December 2026, 17:30 for a player seven hours behind UTC; UTC is already at 00:30 on the 31st.
# The clock is the test's own, so the time zone of the computer running it does not matter.
ZONE = '''local F = ForeverFlip
local A, D, U, E, T = F.Analytics, F.Data, F.Util, F.Engine, F.Trade
local offset = -7 * 3600
function date(fmt, t)
    if fmt:sub(1, 1) == '!' then return os.date(fmt, t) end
    return os.date('!' .. fmt, (t or now) + offset)
end
local DAY = 86400
local evening = 20818 * DAY + 30 * 60
now = evening
local function label(day) return os.date('!%d.%m', day * DAY) end
local c = E.char()
c.journal, c.daily, c.earlierToday = {}, nil, nil
local function sale(at, profit) return { at = at, kind = 'sell', key = 'c:10', name = 'Linen Cloth', qty = 1, amount = profit + 100, profit = profit } end
'''


class LocalDayTests(unittest.TestCase):
    def test_the_day_number_is_the_date_on_the_players_clock(self):
        run(ZONE + '''assert(label(U.localDay(evening)) == '30.12', label(U.localDay(evening)))
        offset = 5.5 * 3600
        assert(label(U.localDay(evening)) == '31.12')
        offset = 0
        for day = 10957, 10957 + 1500 do -- from 1 January 2000, over a leap year
            assert(U.localDay(day * DAY) == day and U.localDay(day * DAY + DAY - 1) == day, day)
        end
        offset = -7 * 3600
        assert(U.localDay(nil) == 0 and U.localDay(0) == 0, 'an entry without a time')''')

    def test_an_evening_sale_counts_on_the_same_evening(self):
        run(ZONE + '''D.log(c, sale(now, 500))
        for _, days in ipairs({ 7, 30 }) do
            local r = A.results(days, now)
            local last = r.days[#r.days]
            assert(label(last.day) == '30.12' and last.profit == 500, label(last.day) .. ' ' .. last.profit)
            assert(r.profit == 500)
        end
        assert(T.summary(1).profit == 500 and A.results(1, now).profit == 500)
        now = now + DAY
        assert(T.summary(1).profit == 0 and T.summary(2).profit == 500)
        local r = A.results(7, now)
        assert(r.days[6].profit == 500 and r.days[7].profit == 0)''')

    def test_the_items_of_a_week_and_its_chart_cover_the_same_days(self):
        run(ZONE + '''local start = A.dayStart(now)
        D.log(c, sale(start - 6 * DAY - 60, 900)) -- 23:59 on the eighth day
        D.log(c, sale(start - 6 * DAY + 60, 300)) -- 00:01 on the seventh
        local r = A.results(7, now)
        assert(r.profit == 300 and r.days[1].profit == 300, r.profit)
        assert(r.items[1].profit == 300, 'the item list counts the same sales: ' .. r.items[1].profit)''')

    def test_a_sale_costed_again_corrects_its_own_day(self):
        # An expired post came back and was booked as two purchases, so the sale after it cost too much.
        run(ZONE + '''c.positions, c.stats, c.lots = {}, {}, nil
        local function book(at, kind, qty, amount, mode)
            local e = { at = at, kind = kind, key = 'c:10', name = 'Linen Cloth', qty = qty, amount = amount }
            if kind == 'buy' then
                D.addPosition(c, e.key, e.name, qty, amount, mode or 'other', nil, at)
            elseif kind == 'sell' then
                e.profit = amount - D.sale(c, e.key, e.name, qty, amount, at)
            end
            D.log(c, e)
            return e
        end
        book(now - 90, 'buy', 40, 4000, 'flip')
        book(now - 80, 'post', 40, 8000)
        book(now - 50, 'buy', 20, 4000)
        book(now - 45, 'buy', 20, 4000)
        local sold = book(now - 30, 'sell', 40, 8000)
        assert(sold.profit == 2000)
        D.markReturns(c.journal)
        assert(D.recount(c, function() return 0 end))
        local d = c.daily[U.localDay(now)]
        assert(sold.profit == 4000 and d.profit == 4000 and d.cost == 4000, d.profit)
        assert(d.spent == 4000 and d.buys == 1, 'the returns are no purchases of that day: ' .. d.spent)''')

    def test_gold_is_written_down_for_the_local_day(self):
        run(ZONE + '''local owner, day = E.owner(), U.localDay(now)
        F.db.gold = { [owner] = { [day - 1] = 100, [day + 1] = 5 } } -- the UTC day an earlier version wrote
        money = 700
        A.recordGold(now)
        local kept = F.db.gold[owner]
        assert(kept[day] == 700 and kept[day - 1] == 100 and not kept[day + 1], 'no day from the future')
        local list = A.goldDays(2, now)
        assert(label(list[2].day) == '30.12' and list[2].gold == 700)''')

    def test_buys_a_day_of_a_plan_start_again_at_the_local_midnight(self):
        run(ZONE + '''local S = F.Shopping
        assert(S.add('c:10', 1000, 5, 'Linen Cloth'))
        local e = S.saved('c:10')
        e.plan = { perDay = 1 }
        now = evening - 3600 -- 16:30, still the 30th in UTC too
        S.planBought('c:10', 10)
        now = evening
        assert(S.waiting('c:10', now) == 'today', 'UTC midnight does not give the buy back')
        now = A.dayStart(now) + DAY + 60
        assert(S.waiting('c:10', now) == nil, 'the next local day does')''')

    def test_the_last_evening_of_the_year_belongs_to_the_year(self):
        run(ZONE + '''now = 20819 * DAY + 2 * 3600 -- 31 December, 19:00; UTC is in January
        D.log(c, sale(now, 500))
        D.itemStats(c, 'c:10', 'Linen Cloth').profit = 500
        local y = F.Season.year(now)
        assert(y and y.year == 2026 and y.profit == 500 and label(y.best.day) == '31.12')
        assert(y.item and y.item.profit == 500, 'the item keeps the sale of that evening')''')


class LocalDayMigrationTests(unittest.TestCase):
    # What an earlier version saved: every entry of the journal in the total of its UTC day, and more from
    # entries the journal has dropped since.
    SAVED = ZONE + '''local utc = math.floor(now / DAY)
    local function day(t)
        local d = { spent = 0, buys = 0, earned = 0, profit = 0, cost = 0, sales = 0, wins = 0, vendor = 0, auction = 0 }
        for k, v in pairs(t) do d[k] = v end
        return d
    end
    local function open(char)
        return D.open({ schemaVersion = 20, salesModel = D.SALES_MODEL, settings = {}, chars = { ['Realm-Me'] = char } }).chars['Realm-Me']
    end
    '''

    def test_the_journal_moves_to_its_local_days_and_the_sum_stays(self):
        run(self.SAVED + '''local char = open({ journal = {
                { at = now - 8 * 3600, kind = 'buy', key = 'c:10', qty = 1, amount = 40 },
                { at = now, kind = 'buy', key = 'c:10', qty = 1, amount = 60 },
                sale(now, 500),
                { at = now, kind = 'cancel', key = 'c:10', qty = 1, amount = 7, profit = -7 },
            }, daily = {
                [utc - 1] = day({ spent = 1040, buys = 3 }),
                [utc] = day({ spent = 60, buys = 1, earned = 600, profit = 493, cost = 100, sales = 1, wins = 1, auction = 500 }),
            }, stats = {}, positions = {}, lots = {} })
        local d = char.daily[utc - 1]
        assert(not char.daily[utc], 'nothing is left on the 31st')
        assert(d.spent == 1100 and d.buys == 4 and d.earned == 600 and d.profit == 493, d.spent .. ' ' .. d.profit)
        assert(d.cost == 100 and d.sales == 1 and d.wins == 1 and d.auction == 500 and d.vendor == 0)''')

    def test_a_total_of_dropped_entries_stays_where_it_was(self):
        run(self.SAVED + '''local char = open({ journal = { sale(now, 500) }, daily = {
                [utc] = day({ earned = 1600, profit = 1400, cost = 200, sales = 3, wins = 3, auction = 1400 }) },
            stats = {}, positions = {}, lots = {} })
        assert(char.daily[utc].profit == 900 and char.daily[utc].sales == 2)
        assert(char.daily[utc - 1].profit == 500 and char.daily[utc - 1].sales == 1)''')

    def test_an_entry_the_totals_do_not_hold_is_not_taken_out(self):
        run(self.SAVED + '''local char = open({ journal = { sale(now, 500) }, daily = { [utc] = day({ spent = 20, buys = 1 }) },
            stats = {}, positions = {}, lots = {} })
        assert(char.daily[utc].spent == 20 and char.daily[utc].sales == 0 and not char.daily[utc - 1])''')

    def test_a_total_of_the_first_versions_gets_the_figures_it_lacks(self):
        run(self.SAVED + '''local char = open({ journal = { sale(now, 500) }, stats = {}, positions = {}, lots = {},
            daily = { [utc] = { earned = 600, profit = 500, sales = 1 }, [utc - 1] = { spent = 40 } } })
        local d = char.daily[utc - 1]
        assert(d.spent == 40 and d.buys == 0 and d.profit == 500 and d.wins == 1 and d.auction == 500)''')

    def test_it_runs_once_and_leaves_a_player_at_utc_alone(self):
        run(self.SAVED + '''offset = 0
        local saved = { journal = { sale(now, 500) }, daily = { [utc] = day({ earned = 600, profit = 500, cost = 100, sales = 1, wins = 1, auction = 500 }) },
            stats = {}, positions = {}, lots = {} }
        local char = open(saved)
        assert(char.daily[utc].profit == 500 and not char.daily[utc - 1])
        local bare = open({ journal = { sale(now, 500) }, stats = {}, positions = {}, lots = {} })
        assert(bare.daily == nil, 'totals not built yet are built by the local day later')''')


if __name__ == '__main__':
    unittest.main()
