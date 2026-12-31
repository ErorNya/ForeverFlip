"""Sales that left the 500-entry journal keep their item, units and hour for the 30 days Analytics shows."""

import unittest

from test_addon import SETUP, run

BASE = SETUP + '''local F = ForeverFlip
local A, D, U = F.Analytics, F.Data, F.Util
local c = D.char(F.db, F.Engine.owner())
local start = A.dayStart(now)
local today = U.localDay(now)
local function log(at, kind, key, qty, amount, profit)
    D.log(c, { at = at, kind = kind, key = key, name = 'Linen Cloth', qty = qty, amount = amount, profit = profit })
end
local function push(n, at) -- posts fill the journal and move the sales out of it
    for _ = 1, n or 500 do log(at or now, 'post', 'c:99', 1, 0) end
end
-- What Analytics shows of the period, as text: two results are alike when it is.
local function shown(r)
    local out = {}
    for _, list in ipairs({ r.items, r.selectedItems or {} }) do
        for _, e in ipairs(list) do
            out[#out + 1] = table.concat({ e.key, e.sales, e.earned, e.profit, tostring(e.roi) }, ' ')
        end
        out[#out + 1] = '/'
    end
    for hour = 0, 23 do out[#out + 1] = r.saleHours[hour] end
    for _, d in ipairs(r.days) do out[#out + 1] = d.profit .. ':' .. d.sales .. ':' .. tostring(d.units) end
    return table.concat(out, ' ')
end
local two = start - 2 * 86400
'''

SALES = '''log(two + 7200, 'sell', 'c:20', 5, 900, 400)
log(two + 7300, 'sell', 'c:20', 3, 600, 300)
log(two + 3 * 3600, 'sell', 'c:20', 1, 200, -50)
log(two + 7400, 'sell', 'c:30', 2, 5000000000, 4000000000)
log(two + 7500, 'vendor', 'c:20', 4, 40, -10)
log(two + 7600, 'expired', 'c:40', 1, 70, -70)
log(two + 7700, 'expired', 'c:50', 1, 70)
log(two + 7800, 'buy', 'c:20', 9, 700)
log(start - 6 * 86400 + 60, 'sell', 'g:7:of the Bear', 1, 100, 100)
'''


class PastSalesTests(unittest.TestCase):
    def test_a_full_journal_changes_nothing_analytics_shows(self):
        run(BASE + SALES + '''local day, hour = today - 2, tonumber(date('%H', two + 7200))
        local whole, atHour, onDay = shown(A.results(7, now)), shown(A.results(7, now, nil, hour)),
            shown(A.results(30, now, nil, nil, day))
        push(495)
        assert(#c.journal == 500 and shown(A.results(7, now)) == whole, 'half of the sales left the journal')
        push(500)
        assert(c.journal[1].kind == 'post', 'all of them did')
        assert(shown(A.results(7, now)) == whole, shown(A.results(7, now)) .. '\\n' .. whole)
        assert(shown(A.results(7, now, nil, hour)) == atHour)
        assert(shown(A.results(30, now, nil, nil, day)) == onDay)
        assert(shown(A.results(7, now, true)) == whole, 'the same with every character')''')

    def test_the_name_of_an_item_comes_from_its_totals(self):
        run(BASE + '''D.itemStats(c, 'g:7:of the Bear', 'Boots of the Bear')
        log(two, 'sell', 'g:7:of the Bear', 1, 100, 100)
        push()
        assert(A.results(7, now).items[1].name == 'Boots of the Bear')''')

    def test_today_counts_a_sale_once(self):
        run(BASE + '''log(start + 1, 'sell', 'c:20', 5, 900, 400)
        push()
        for _, days in ipairs({ 1, 7, 30 }) do
            local r = A.results(days, now)
            assert(#r.items == 1 and r.items[1].sales == 5 and r.profit == 400, days .. ' days')
        end''')

    def test_a_day_with_lost_sales_counts_at_least_a_unit_for_each(self):
        run(BASE + '''log(two, 'sell', 'c:20', 5, 900, 400)
        log(two, 'vendor', 'c:20', 2, 10, 1)
        local r = A.results(7, now)
        assert(r.days[5].units == 7 and not r.days[5].partial and r.days[4].units == 0 and not r.days[4].partial)
        c.journal[1] = nil; c.journal = { c.journal[2] } -- a sale dropped by an earlier version
        local day = A.results(7, now).days[5]
        assert(day.units == 3 and day.partial, day.units)''')

    def test_sales_older_than_the_longest_period_go(self):
        run(BASE + '''log(start - 29 * 86400 + 60, 'sell', 'c:20', 5, 900, 400)
        push()
        assert(A.results(30, now).items[1].sales == 5, 'the first of the 30 days')
        now = now + 86400
        push(1)
        assert(next(c.pastSales) == nil, 'no longer shown')
        log(now - 40 * 86400, 'sell', 'c:20', 5, 900, 400)
        push()
        assert(next(c.pastSales) == nil, 'never kept')''')

    def test_a_damaged_record_is_passed_over(self):
        run(BASE + '''log(two, 'sell', 'c:20', 5, 900, 400)
        push()
        for _, bad in ipairs({ 'x', { [today - 2] = 5 }, { x = {}, [today - 2] = '30 1 1 1 c:20;07 1 x;;07 2 5' } }) do
            c.pastSales = bad
            A.results(7, now); A.results(7, now, true)
            log(two, 'sell', 'c:20', 1, 1, 1)
            push()
            assert(A.results(7, now).items[1].sales >= 1)
        end''')

    def test_the_day_says_how_many_units_were_sold(self):
        run(BASE + '''local UI = F.UI
        log(two + 7200, 'sell', 'c:20', 5, 900, 400)
        log(two + 7300, 'sell', 'c:20', 3, 600, 300)
        push()
        UI.show('analytics')
        local o = UI.overview
        tooltipLines = {}
        o.days[5]:GetScript('OnEnter')(o.days[5])
        local tip = table.concat(tooltipLines, '|')
        assert(tip:find('Units sold  8', 1, true), tip)
        o.days[5]:Click()
        assert(o.items[1].item.key == 'c:20' and o.items[1].item.sales == 8 and not o.itemsEmpty:IsShown())''')


if __name__ == "__main__":
    unittest.main()
