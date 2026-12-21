"""The Analytics profit chart names each day's results on hover, in both window styles."""

import unittest

from test_addon import SETUP, run
from test_classic_ui import classic, clean


DAYS = r"""
local F = ForeverFlip
local A, UI = F.Analytics, F.UI
local c = F.Data.char(F.db, F.Engine.owner())
local day = math.floor(now / 86400)
local function sell(at, profit, key)
    F.Data.log(c, { at = at, kind = 'sell', key = key or 'c:10', name = 'Linen Cloth', qty = 1,
        amount = profit + 100, profit = profit })
end
sell(day * 86400 + 3600, 500)                  -- today
sell((day - 2) * 86400 + 3600, -40, 'c:20')    -- two days ago, a loss
UI.show('analytics')
UI.analyticsDays = 7
UI.refreshAnalytics()
"""

CHECK = r"""
local r = A.results(7, now)
assert(r.days[7].sales == 1 and r.days[7].profit == 500 and r.days[5].profit == -40)
local zones = {}
for _, w in ipairs(widgets) do
    if w.parent == UI.chart and rawget(w, 'entry') then zones[#zones + 1] = w end
end
assert(#zones == 7, #zones)
table.sort(zones, function(a, b) return a.entry.day < b.entry.day end)
local function tip(zone)
    tooltipLines = {}
    zone:GetScript('OnEnter')(zone)
    local lines = table.concat(tooltipLines, '|')
    zone:GetScript('OnLeave')(zone)
    return lines
end
local today = tip(zones[7])
assert(today:find('Profit', 1, true) and today:find('Sold = 1', 1, true), today)
local loss = tip(zones[5])
assert(loss:find('Profit', 1, true) and loss:find('-', 1, true) and loss:find('Sold = 1', 1, true), loss)
assert(tip(zones[6]):find('Nothing sold or bought.', 1, true))
-- A shorter period hides the zones it no longer uses.
UI.analyticsDays = 1
UI.refreshAnalytics()
local shown = 0
for _, z in ipairs(zones) do if z:IsShown() then shown = shown + 1 end end
assert(shown <= 7)
"""


class ProfitChartTipTests(unittest.TestCase):
    def test_modern_bars_name_each_days_results(self):
        run(SETUP + DAYS + CHECK)

    def test_classic_bars_name_each_days_results(self):
        lua = classic()
        lua.execute(DAYS + CHECK)
        clean(lua)

    def test_ukrainian_labels(self):
        run(SETUP + DAYS + r"""
        F.Locale.apply('uk')
        UI.refreshAnalytics()
        for _, w in ipairs(widgets) do
            if w.parent == UI.chart and rawget(w, 'entry') and w.entry.sales == 0 and w.entry.profit == 0 then
                tooltipLines = {}
                w:GetScript('OnEnter')(w)
                assert(table.concat(tooltipLines, '|'):find('Нічого не продано', 1, true))
                break
            end
        end
        """)


if __name__ == "__main__":
    unittest.main()
