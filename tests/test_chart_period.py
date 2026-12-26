"""A chart left on 24 H opens on a longer period for an item that has only daily prices
(Market.widerRange, UIInsight.lua: view.fitRange)."""

import unittest

from test_addon import run
from test_classic_ui import classic, clean


ITEMS = r"""
local F, UI, M = ForeverFlip, ForeverFlip.UI, ForeverFlip.Market
local history = F.Data.market(F.db, F.Engine.scope()).history
local hour, day = math.floor(now / 3600), math.floor(now / 86400)
local function days(...)
    local out = {}
    for i, price in ipairs({...}) do out[i] = { d = day - select('#', ...) + i, m = price, min = price, n = 1 } end
    return out
end
-- Daily prices and one scan in the last 24 hours, as with public Sync or scans once a day.
history['g:20:alpha'] = { days = days(90000, 21000, 16000, 14800), hr = M.ringPut(nil, hour, 14800, 24),
    scan = { at = now, low = 14800, market = 14800 }, siteSoldDays = M.ringPut(nil, day - 2, 3, 30) }
history['c:10'] = { days = days(90, 100), hr = M.ringPut(M.ringPut(nil, hour - 1, 90, 24), hour, 100, 24),
    scan = { at = now, low = 100, market = 100 } }
history['i:30'] = { days = days(500), hr = M.ringPut(nil, hour, 500, 24), scan = { at = now, low = 500, market = 500 } }
"""

MODERN = ITEMS + r"""
local v = UI.dealInsight
v.spark.GetWidth = function() return 300 end
v.spark.GetHeight = function() return 70 end
local function open(key) UI.previewMarket(v, key, nil, true) end
local on
for _, b in ipairs(v.ranges) do
    local mark = b.mark
    b.mark = function(lit, ...) on = lit and b.range or on mark(lit, ...) end
end
local function lit() return on end
"""


class ChartPeriodTests(unittest.TestCase):
    def test_an_item_with_one_price_today_opens_on_its_week(self):
        run(MODERN + r"""
        open('c:10') v.ranges[1]:Click()
        assert(#v.drawn == 2 and lit() == 'hours')
        open('g:20:alpha')
        assert(#v.drawn == 4 and lit() == 'week' and v.metrics[1]:GetText() ~= '—', 'with its times to buy and sell')
        assert(UI.chartChoice.detail.range == 'hours', 'the choice stays')
        open('c:10')
        assert(#v.drawn == 2 and lit() == 'hours')
        """)

    def test_a_click_shows_the_period_even_when_it_is_empty(self):
        run(MODERN + r"""
        UI.chartChoice.detail.range = 'hours'
        open('g:20:alpha')
        assert(lit() == 'week')
        v.ranges[1]:Click()
        assert(#v.drawn == 1 and lit() == 'hours')
        F.Engine.changed() open('g:20:alpha')
        assert(#v.drawn == 1 and lit() == 'hours', 'the next redraw keeps it')
        """)

    def test_a_click_on_the_lit_period_makes_it_the_choice(self):
        run(MODERN + r"""
        UI.chartChoice.detail.range = 'hours'
        open('g:20:alpha')
        v.ranges[2]:Click()
        assert(lit() == 'week' and UI.chartChoice.detail.range == 'week')
        open('c:10')
        assert(lit() == 'week')
        """)

    def test_sales_alone_look_for_sales(self):
        run(MODERN + r"""
        UI.chartChoice.detail.range, UI.chartChoice.detail.mode = 'hours', 'sales'
        open('g:20:alpha')
        assert(lit() == 'week' and #v.drawn == 1 and v.drawn[1].v == 3)
        open('c:10')
        assert(lit() == 'hours' and v.empty:IsShown(), 'no sales anywhere: the chosen period stays')
        """)

    def test_an_item_with_one_price_in_all_keeps_the_chosen_period(self):
        run(MODERN + r"""
        UI.chartChoice.detail.range = 'hours'
        open('i:30')
        assert(lit() == 'hours' and #v.drawn == 1)
        """)

    def test_the_classic_window_does_the_same(self):
        lua = classic()
        lua.execute(ITEMS + r"""
        UI.showHistory('c:10')
        local w = UI.historyFrame
        w.ranges.hours:Click()
        UI.showHistory('g:20:alpha')
        assert(w.range == 'week' and not w.ranges.week:IsEnabled(), w.range)
        w.ranges.hours:Click()
        assert(w.range == 'hours')
        UI.showHistory('c:10')
        assert(w.range == 'hours')
        UI.showHistory('g:20:alpha')
        assert(w.range == 'week')
        """)
        clean(lua)


if __name__ == '__main__':
    unittest.main()
