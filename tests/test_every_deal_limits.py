"""Settings -> Every deal: one minimum profit and return that hold every kind of deal."""

import unittest

from test_addon import SETUP, run
from test_classic_ui import classic, clean


class EveryDealLimitTests(unittest.TestCase):
    def test_the_floors_raise_each_kinds_limit(self):
        run(SETUP + '''
        local M = ForeverFlip.Market
        local t = M.thresholds({ minProfit = 100, minROI = 0.2, vendorMinDeal = 50, vendorMinROI = 0.02 })
        assert(t.minProfit == 100 and t.minROI == 0.2 and t.vendorMinDeal == 50 and t.vendorMinROI == 0.02)
        t = M.thresholds({ minProfit = 100, minROI = 0.2, vendorMinDeal = 50, vendorMinROI = 0.02,
            dealMinProfit = 1000, dealMinROI = 0.3 })
        assert(t.minProfit == 1000 and t.minROI == 0.3 and t.vendorMinDeal == 1000 and t.vendorMinROI == 0.3)
        -- A lower floor leaves a stricter kind limit alone.
        t = M.thresholds({ minProfit = 5000, minROI = 0.5, dealMinProfit = 1000, dealMinROI = 0.1 })
        assert(t.minProfit == 5000 and t.minROI == 0.5)
        -- The most a deal may cost follows the floors too.
        local plain = M.maxBuy(10000, 'auction', { minProfit = 100, minROI = 0.2 })
        local held = M.maxBuy(10000, 'auction', { minProfit = 100, minROI = 0.2, dealMinProfit = 5000 })
        assert(held == 5000 and plain > held, plain .. ' ' .. held)''')

    def test_a_floor_holds_back_every_list(self):
        run(SETUP + '''
        local F = ForeverFlip
        local D, s = F.Deals, F.db.settings
        fullScan()
        local before = #D.list
        assert(before > 0, 'the scan found deals')
        assert(s.dealMinProfit == 0 and s.dealMinROI == 0, 'off by default')
        s.dealMinProfit = 10 ^ 9
        F.Scan.onSettings(false); run(10)
        assert(#D.list == 0, 'every kind held back: ' .. #D.list)
        s.dealMinProfit = 0
        s.dealMinROI = 10
        F.Scan.onSettings(false); run(10)
        assert(#D.list == 0, 'held back by the return: ' .. #D.list)
        s.dealMinROI = 0
        F.Scan.onSettings(false); run(10)
        assert(#D.list == before, 'all of them back: ' .. #D.list)''')

    def test_the_presets_page_shows_and_saves_them(self):
        run(SETUP + '''
        local F, UI = ForeverFlip, ForeverFlip.UI
        UI.ensurePage('settings')
        UI.show('settings:presets')
        local box = {}
        for _, e in ipairs(UI.generalBoxes) do box[e.field[1]] = e end
        assert(box.dealMinProfit and box.dealMinROI, 'both boxes')
        box.dealMinProfit:SetText('2s'); box.dealMinROI:SetText('25')
        UI.saveSettings()
        assert(F.db.settings.dealMinProfit == 200, tostring(F.db.settings.dealMinProfit))
        assert(math.abs(F.db.settings.dealMinROI - 0.25) < 1e-9, tostring(F.db.settings.dealMinROI))''')

    def test_classic_presets_page_has_them(self):
        lua = classic()
        lua.execute('''
        local box = {}
        for _, e in pairs(UI.settingBoxes or {}) do box[e.field and e.field[1] or ''] = e end
        assert(box.dealMinProfit and box.dealMinROI, 'both boxes in Classic')''')
        clean(lua)


if __name__ == "__main__":
    unittest.main()
