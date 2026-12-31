"""Analytics, Modern: over 7 and 30 days the card beside Earned by item shows each day's profit, or the hours."""

import unittest

from test_addon import SETUP, run

BASE = SETUP + '''local F = ForeverFlip
local A, U, UI = F.Analytics, F.Util, F.UI
local c = F.Data.char(F.db, F.Engine.owner())
local start = A.dayStart(now)
local today = U.localDay(now)
local function sell(at, profit, key, kind)
    F.Data.log(c, { at = at, kind = kind or 'sell', key = key or 'c:10', name = 'Linen Cloth', qty = 2,
        amount = math.max(0, profit) + 100, profit = profit })
end
sell(start + 60, 50000)
sell(start - 2 * 86400 + 7200, 20000, 'c:20')
sell(start - 2 * 86400 + 7300, 3000, 'c:30', 'vendor')
sell(start - 4 * 86400 + 7200, -9000)
UI.show('analytics')
local o = UI.overview
local function shown(list)
    local n = 0
    for _, w in pairs(list) do if w:IsShown() then n = n + 1 end end
    return n
end
-- The simulated client lays nothing out: the plot gets its size here, and a bar's anchor is kept.
o.plot.GetWidth, o.plot.GetHeight = function() return 460 end, function() return 128.9 end
for _, bar in pairs(o.dayBars or {}) do
    bar.SetPoint = function(self, point) self.stands = point end
end
UI.refresh()
local function height(i) return o.dayBars[i].height end
local function title() return o.hoursCard.lbl:GetText():lower() end
'''


class ProfitByDayTests(unittest.TestCase):
    def test_seven_and_thirty_days_draw_a_bar_for_each_day(self):
        run(BASE + '''assert(UI.analyticsDays == 7)
        assert(shown(o.dayBars) == 7 and shown(o.days) == 7 and shown(o.hourBars) == 0 and shown(o.hours) == 0)
        assert(title() == 'profit by day', title())
        assert(o.byDay.chosen and not o.byHour.chosen and o.byDay:IsShown() and o.byHour:IsShown())
        UI.periodButtons[30]:Click()
        assert(shown(o.dayBars) == 30 and shown(o.days) == 30 and shown(o.hourBars) == 0)
        UI.periodButtons[7]:Click()
        assert(shown(o.dayBars) == 7, 'the other bars are put away')''')

    def test_the_bars_follow_the_profit_and_a_loss_hangs_under_the_line(self):
        run(BASE + '''assert(height(7) > height(5) and height(5) > height(3) and height(3) > height(6), 'today, 2 days ago, a loss, nothing')
        assert(math.abs(height(5) / height(7) - 23 / 50) < 0.02, 'merchant sales count as in Classic')
        assert(o.dayZero:IsShown(), 'a loss needs the line')
        assert(o.dayBars[3].stands == 'TOPLEFT' and o.dayBars[7].stands == 'BOTTOMLEFT')
        assert(o.hourReadout:GetText():find(date('!%d.%m', today * 86400), 1, true), o.hourReadout:GetText())''')

    def test_a_day_names_its_figures_and_picks_the_items_beside_it(self):
        run(BASE + '''tooltipLines = {}
        o.days[5]:GetScript('OnEnter')(o.days[5])
        local tip = table.concat(tooltipLines, '|')
        assert(tip:find('Profit', 1, true) and tip:find('Earned', 1, true) and tip:find('Sales', 1, true), tip)
        o.days[5]:GetScript('OnLeave')(o.days[5])
        o.days[5]:Click()
        assert(o.day == today - 2 and o.days[5].marker:IsShown() and o.resetDay:IsShown() and not o.resetHour:IsShown())
        assert(o.items[1].item.key == 'c:20' and o.items[2].item.key == 'c:30' and not o.items[3].item, 'merchant sales too')
        assert(o.earnedCard.lbl:GetText():find(date('!%d.%m', o.day * 86400), 1, true), o.earnedCard.lbl:GetText())
        o.days[6]:Click()
        assert(o.day == today - 1 and o.itemsEmpty:IsShown() and not o.items[1].item)
        o.days[6]:Click()
        assert(not o.day and o.items[1].item)
        o.days[5]:Click(); o.resetDay:Click()
        assert(not o.day and not o.resetDay:IsShown())
        o.days[5]:Click(); UI.periodButtons[30]:Click()
        assert(not o.day, 'another period starts without a choice')
        o.days[28]:Click(); UI.analyticsScope:Click()
        assert(not o.day and UI.characterScope)''')

    def test_an_empty_row_keeps_no_sum_of_the_item_before(self):
        # The figures and coins of a sum are regions of their own: hiding its text leaves them on the card.
        run(BASE + '''assert(o.items[3].item and o.items[3].value:GetText() ~= '')
        o.days[5]:Click()
        assert(not o.items[3].item and o.items[3].value:GetText() == '', o.items[3].value:GetText())''')

    def test_the_name_of_the_card_stays_whole_beside_a_long_best_hour(self):
        run(BASE + '''UI.textWidth = function(_, text) return #text * 6 end
        o.hoursCard.GetWidth = function() return 498 end
        o.byDay.GetWidth, o.byHour.GetWidth = function() return 55 end, function() return 63 end
        o.byHour:Click()
        local wide = o.hourReadout:GetText()
        assert(wide:find('Best hour', 1, true), wide)
        o.byDay.GetWidth, o.byHour.GetWidth = function() return 90 end, function() return 110 end
        UI.refresh()
        local short = o.hourReadout:GetText()
        assert(not short:find('Best hour', 1, true) and short:find('sold', 1, true), short)''')

    def test_a_day_the_journal_has_dropped_says_so(self):
        run(BASE + '''c.journal = {}
        UI.refresh()
        assert(height(7) > height(5), 'the daily totals outlive the journal')
        o.days[7]:Click()
        assert(o.itemsEmpty:IsShown())
        assert(o.itemsEmpty:GetText() == 'The journal no longer lists the sales of this day.', o.itemsEmpty:GetText())
        o.days[6]:Click()
        assert(o.itemsEmpty:GetText() == 'Nothing sold on this day.', o.itemsEmpty:GetText())''')

    def test_the_hours_are_one_click_away(self):
        run(BASE + '''o.days[5]:Click()
        o.byHour:Click()
        assert(not o.day and o.byHour.chosen and not o.byDay.chosen)
        assert(shown(o.hourBars) == 24 and shown(o.dayBars) == 0 and shown(o.days) == 0 and not o.dayZero:IsShown())
        assert(title() == 'when things sell', title())
        o.hours[2]:Click()
        assert(o.hour == 2 and o.items[1].item)
        UI.periodButtons[30]:Click()
        assert(o.byHour.chosen and shown(o.hourBars) == 24, 'the choice stays')
        o.hours[2]:Click(); o.byDay:Click()
        assert(not o.hour and shown(o.dayBars) == 30 and shown(o.hourBars) == 0)''')

    def test_today_has_hours_only(self):
        run(BASE + '''o.days[5]:Click()
        UI.periodButtons[1]:Click()
        assert(shown(o.hourBars) == 24 and shown(o.dayBars) == 0 and not o.byDay:IsShown() and not o.byHour:IsShown())
        assert(title() == 'when things sell', title())
        UI.periodButtons[7]:Click()
        assert(shown(o.dayBars) == 7 and o.byDay:IsShown())''')

    def test_a_period_without_a_sale_says_so(self):
        run(SETUP + '''local UI = ForeverFlip.UI
        UI.show('analytics')
        local o = UI.overview
        assert(o.hoursEmpty:IsShown())
        for _, w in pairs(o.dayBars) do assert(not w:IsShown()) end
        for _, w in pairs(o.days) do assert(not w:IsShown()) end''')


if __name__ == "__main__":
    unittest.main()
