"""The trading profiles as one standard: what each sets, how they compare, and that none empties All."""

import unittest

from test_addon import run, runtime
from test_classic_ui import classic
from test_preferences import OldScanTests

SCAN = OldScanTests.SCAN
del OldScanTests  # its own module runs it

BASE = r'''local F = ForeverFlip
local UI, R, D, s = F.UI, F.Rules, F.Data, F.db.settings
local NO_LIMIT = F.Market.NO_LIMIT
UI.show('settings:presets')
local Form = UI.common.form
'''


class ProfileTests(unittest.TestCase):
    def test_a_profile_sets_every_control_of_its_pages(self):
        for load in (runtime, classic):
            with self.subTest(interface=load.__name__):
                load().execute(BASE + r'''
                local keys, n = { bidTime = true, scanRows = true }, 0
                for _, id in ipairs({ 'settings:presets', 'settings', 'settings:checks', 'settings:safety' }) do
                    UI.show(id)
                end
                for group, fields in pairs(Form.FIELDS) do
                    for _, key in ipairs(group == 'sniper' and {} or fields) do keys[key] = true end
                end
                for id, frame in pairs(UI.settingFrames) do
                    if id == 'general' or id == 'checks' or id == 'safety' or id == 'presets' then
                        for _, box in ipairs(frame.optionBoxes or {}) do keys[box.setting] = true end
                    end
                end
                for key in pairs(UI.strategySwitches) do keys[key] = true end
                for _, name in ipairs(UI.PRESET_ORDER) do
                    for key in pairs(keys) do assert(D.PRESETS[name][key] ~= nil, name .. ' leaves out ' .. key) end
                    for key in pairs(D.PRESETS[name]) do assert(D.DEFAULTS[key] ~= nil, key) end
                end
                for _ in pairs(keys) do n = n + 1 end
                assert(n >= 60, n)
                -- My profiles hold the same settings.
                local mine = R.capture(s)
                for key in pairs(D.PRESETS.balanced) do assert(mine[key] ~= nil, 'Remember leaves out ' .. key) end''')

    def test_a_profile_leaves_nothing_of_the_one_before(self):
        run(BASE + r'''
        s.dealMinProfit, s.dealMinROI, s.allBids, s.leaveLots, s.matchPrice, s.scanRows = 90000, 2, false, 5, true, 5
        s.allReadyOnly, s.allHideWeak, s.sellHideNoHistory, s.skipOwn, s.adaptivePrice = true, true, true, false, true
        assert(UI.currentPreset() == nil)
        for _, name in ipairs(UI.PRESET_ORDER) do
            UI.applyPreset(name)
            for key, value in pairs(D.PRESETS[name]) do assert(s[key] == value, name .. ' ' .. key) end
            assert(UI.currentPreset() == name, name)
        end''')

    def test_limits_go_from_strict_to_loose(self):
        run(BASE + r'''local P = D.PRESETS
        local function value(name, key)
            local v = P[name][key]
            return (v == NO_LIMIT or v == 0 and (key == 'allMaxGold' or key == 'spendLimit' or key == 'listingCap')) and math.huge or v
        end
        -- What the number asks for: more of it is stricter, or less of it is.
        local least = { 'minProfit', 'minROI', 'vendorMinDeal', 'vendorMinProfit', 'vendorMinROI', 'alertMinProfit', 'allMinSure',
            'resaleMinSales', 'tripMinReturn', 'resetMinSure', 'bidMinSales', 'sellMinReturn', 'minPricePercent', 'reserveShare', 'relistGain' }
        local most = { 'disenchantMaxLoss', 'spendShare', 'itemShare', 'allMaxGold', 'spendLimit', 'medianItemGold', 'medianDayGold',
            'medianShare', 'resaleDays', 'resaleNewUnits', 'resetDays', 'resetMaxLots', 'resetMaxCuts', 'bidTime', 'bidsKept', 'listingCap', 'scanRows' }
        local steps = { 'hardcore', 'balanced', 'aggressive', 'allDeals' }
        for i = 2, #steps do
            for _, key in ipairs(least) do assert(value(steps[i], key) <= value(steps[i - 1], key), steps[i] .. ' ' .. key) end
            for _, key in ipairs(most) do assert(value(steps[i], key) >= value(steps[i - 1], key), steps[i] .. ' ' .. key) end
        end
        for _, key in ipairs({ 'vendorMinDeal', 'vendorMinProfit', 'vendorMinROI', 'vendorMargin', 'leaveLots' }) do
            assert(P.vendorHunter[key] == 0, 'Vendor hunter leaves no vendor deal out: ' .. key)
        end
        assert(P.vendorHunter.scanRows == P.allDeals.scanRows)
        for _, name in ipairs(UI.PRESET_ORDER) do
            local p = P[name]
            assert(p.vendorMinDeal <= P.balanced.vendorMinDeal and p.vendorMinProfit <= P.balanced.vendorMinProfit
                and p.vendorMinROI <= P.balanced.vendorMinROI, name .. ': a merchant pays for sure')
            assert(p.resetMaxLots == NO_LIMIT or p.scanRows >= p.resetMaxLots, name .. ' keeps the lots of its largest reset')
            assert(value(name, 'itemShare') <= value(name, 'allMaxGold') and value(name, 'allMaxGold') <= value(name, 'spendShare'), name)
            assert(value(name, 'spendShare') <= value(name, 'spendLimit') and value(name, 'medianItemGold') <= value(name, 'medianDayGold'), name)
            assert(p.flagStale == (p.belowMin == 'hold'), name .. ' flags what is below the floor it waits for')
            assert(not (p.allReadyOnly or p.allHideWeak or p.sellHideNoHistory or p.sellHideBelowFloor), name .. ' hides nothing')
        end''')

    def test_no_profile_empties_all_after_a_scan(self):
        for name in ("balanced", "aggressive", "allDeals", "hardcore", "vendorHunter"):
            with self.subTest(profile=name):
                run(SCAN + rf'''UI.applyPreset('{name}') settle()
                assert(#D.list > 0)
                for _, d in ipairs(D.list) do d.verified = nil end
                F.Engine.changed()
                assert(#UI.dealsForView('all') > 0, 'a deal of the scan nobody checked yet is listed')''')


class VendorHunterTests(unittest.TestCase):
    # One copper under the merchant's price, as nearly all such lots of a real scan are.
    COPPER = r'''local F = ForeverFlip
        local UI, D, S = F.UI, F.Deals, F.Scan
        auctions = {}
        addItem(21, 'Crisp Spider Meat', 50, 'commodity')
        addAuction(21, 49, 30)
        local function settle() for i = 1, 2000 do S.step() if not S.repricing then return end end error('never ends') end
        local function listed(name)
            UI.applyPreset(name) settle()
            return #UI.dealsForView('vendor')
        end
    '''

    def test_vendor_hunter_lists_every_vendor_deal_all_deals_does(self):
        run(self.COPPER + r'''fullScan()
        assert(listed('allDeals') == 1)
        assert(listed('vendorHunter') == 1, 'one copper a unit')
        assert(listed('balanced') == 0)
        now = S.last.at + 301
        while not S.last.packed do S.step() end
        assert(listed('allDeals') == 1 and listed('vendorHunter') == 1, 'and once the lots of the scan are packed')''')

    def test_an_empty_vendor_page_does_not_claim_deals_within_the_limits_of_now(self):
        run(self.COPPER + r'''UI.applyPreset('allDeals')
        fullScan()
        assert(S.last.stats.vendorDeals == 1, S.last.stats.vendorDeals)
        assert(listed('balanced') == 0)
        local text = UI.noVendorText(S.last.stats)
        assert(text:find('1 vendor deals', 1, true) and text:find('None of them is listed now', 1, true), text)
        assert(not text:find('current limits', 1, true), text)
        S.last.stats.vendorDeals = 0
        assert(not UI.noVendorText(S.last.stats):find('None of them', 1, true))''')


if __name__ == '__main__':
    unittest.main()
