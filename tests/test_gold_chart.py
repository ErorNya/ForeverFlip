"""Gold and stock at cost, day by day, of all characters of the realm."""
import unittest

from test_addon import SETUP, run
from test_classic_ui import classic

BOOKS = '''local F = ForeverFlip
local A, D, E, UI = F.Analytics, F.Data, F.Engine, F.UI
local now, today = E.clock(), math.floor(E.clock() / 86400)
local me = E.char()
wallet = 1000
E.wallet = function() return wallet end
'''


class GoldChartTests(unittest.TestCase):
    def test_buying_stock_is_no_loss(self):
        run(SETUP + BOOKS + '''A.recordGold(now - 86400)
        D.addPosition(me, 'c:10', 'Cloth', 4, 400, 'resale', nil, now)
        wallet = 600; A.recordGold(now)
        local s = A.goldDays(7, now)
        assert(#s == 7 and s[7].day == today and s[1].day == today - 6)
        assert(s[6].gold == 1000 and s[6].stock == 0, tostring(s[6].stock))
        assert(s[7].gold == 600 and s[7].stock == 400)
        assert(s[5].gold == nil, 'nothing was written down that day')''')

    def test_a_day_without_a_visit_keeps_the_day_before(self):
        run(SETUP + BOOKS + '''A.recordGold(now - 3 * 86400); wallet = 1500; A.recordGold(now)
        local s = A.goldDays(7, now)
        assert(s[4].gold == 1000 and s[5].gold == 1000 and s[6].gold == 1000 and s[7].gold == 1500)''')

    def test_other_characters_count_and_do_not_look_like_a_gain(self):
        run(SETUP + BOOKS + '''local alt = E.realmName() .. '-Alt'
        F.db.chars[alt] = { positions = { ['c:10'] = { qty = 2, cost = 300 } } }
        F.db.gold = { [alt] = { [today - 2] = 5000 } }
        F.db.gold['Elsewhere-Alt'] = { [today] = 9e6 }
        F.db.chars['Elsewhere-Alt'] = { positions = {} }
        A.recordGold(now - 4 * 86400); A.recordGold(now)
        local s = A.goldDays(7, now)
        assert(s[3].gold == 6000 and s[7].gold == 6000, 'the first amount known counts from the start')
        assert(s[7].stock == 300 and s[5].stock == 300, 'its stock did not change since its last visit')''')

    def test_days_before_stock_was_kept_say_so(self):
        run(SETUP + BOOKS + '''F.db.gold = { [E.owner()] = { [today - 3] = 800 } }
        A.recordGold(now)
        local s = A.goldDays(7, now)
        assert(s[4].gold == 800 and s[4].stock == nil and s[7].stock == 0)''')

    def test_nothing_left_is_an_amount_too(self):
        run(SETUP + BOOKS + '''me.positions['c:10'] = { qty = 2, cost = 300 }
        me.stockDays = { [today - 2] = 0 }
        F.db.gold = { [E.owner()] = { [today - 9] = 500, [today - 1] = 0 } }
        local s = A.goldDays(7, now)
        assert(s[1].gold == 500 and s[5].gold == 500 and s[6].gold == 0 and s[7].gold == 0)
        assert(s[4].stock == nil and s[5].stock == 0 and s[7].stock == 0, tostring(s[7].stock))''')

    def test_old_days_and_own_use_are_left_out(self):
        run(SETUP + BOOKS + '''A.recordGold(now - 61 * 86400)
        me.positions['c:11'] = { qty = 5, cost = 900, mode = 'shop' }
        A.recordGold(now)
        assert(me.stockDays[today - 61] == nil and me.stockDays[today] == 0)''')

    MODERN = '''A.recordGold(now - 86400); D.addPosition(me, 'c:10', 'Cloth', 4, 400, 'resale', nil, now)
        wallet = 600; A.recordGold(now)
        UI.show('analytics'); UI.overview.goldTime:Click()
        local chart = UI.overview.goldChart
        assert(chart:IsShown() and not UI.overview.strategyBars:IsShown())
        assert(#chart.gold == 7 and chart.stock[7]:IsShown() and not chart.stock[6]:IsShown())
        UI.overview.projections:Click()
        assert(not chart:IsShown() and UI.overview.strategyBars:IsShown())'''

    def test_the_summary_counts_a_new_character_as_the_chart_does(self):
        run(SETUP + BOOKS + '''F.db.gold = { [E.realmName() .. '-Alt'] = { [today - 2] = 5000, [today] = 8500 } }
        A.recordGold(now - 10 * 86400); A.recordGold(now)
        local r, s = A.realm(7, now), A.goldDays(7, now)
        assert(r.gold - r.before == 3500 and s[7].gold - s[1].gold == 3500, r.gold - r.before)''')

    def test_the_overview_draws_it(self):
        run(SETUP + BOOKS + self.MODERN)

    def test_classic_draws_it_in_place_of_the_profit(self):
        classic().execute(BOOKS + '''A.recordGold(now - 86400)
        D.addPosition(me, 'c:10', 'Cloth', 4, 400, 'resale', nil, now); wallet = 600; A.recordGold(now)
        UI.show('analytics')
        local before = UI.chartTitle:GetText()
        UI.goldTime:Click()
        assert(UI.chartTitle:GetText() ~= before and UI.goldChart:IsShown() and not UI.chart:IsShown())
        assert(UI.goldChart.stock[7]:IsShown())
        UI.goldTime:Click()
        assert(UI.chartTitle:GetText() == before and UI.chart:IsShown() and not UI.goldChart:IsShown())''')


if __name__ == '__main__':
    unittest.main()
