"""The checks a found offer must pass are settings (Market.CHECKS, Settings > Deal checks).

They start with the values the rules had before they were settings. All Deals lifts every one but those
marked Exclusive and the other profiles put them back. An offer a loosened check lets through is listed like
any other."""

import unittest

from test_addon import SETUP, clean, run, runtime
from test_classic_ui import classic
from test_median_resale import BASE as RESET

RULES = SETUP + '''local F, M, D, R, UI = ForeverFlip, ForeverFlip.Market, ForeverFlip.Deals, ForeverFlip.Rules, ForeverFlip.UI
local s = F.db.settings
'''

# A resale of item 10: `shelf(n)` units at 50s under a lot at 1g, and `demand`, its sales at 1g.
RESALE = RULES + '''
local rows
local function shelf(n) rows = { { unit = 5000, qty = n }, { unit = 10000, qty = 50 } } end
local demand = { perDay = 4, pairs = 5, sold = 40, known = true }
M.demandAt = function() return demand end
local function judge(settings, extra)
    settings = settings or {}
    settings.minProfit, settings.minROI = 1, 0.01
    local ctx = { kind = 'commodity', budget = 10000000, history = { days = {} }, market = 10000, now = now,
        deposit = function() return 0 end, settings = settings }
    for k, v in pairs(extra or {}) do ctx[k] = v end
    return M.evaluate(rows, ctx)
end
'''

# Whether the deal passes the checks a new install has but for the one named.
FAILS = '''
local function fails(d, key)
    local loose = false
    if type(M.CHECKS[key]) == 'number' then loose = key:find('^resale[DN]') and M.NO_LIMIT or 0 end
    return not M.passes(d, {}) and M.passes(d, { [key] = loose })
end
'''
RESALE = RESALE + FAILS


class ResaleCheckTests(unittest.TestCase):
    def test_without_settings_the_old_rules_count(self):
        run(RESALE + '''shelf(4)
        local d = assert(judge())
        assert(d.qty == 4 and M.passes(d, {}), 'a day of sales')
        shelf(5)
        assert(not judge(), 'more than a day of sales')
        demand = { perDay = 9, pairs = 1, sold = 9, known = true }
        shelf(2)
        assert(judge().qty == 2, 'one pair of scans: two units')
        shelf(3)
        assert(not judge(), 'and no more')
        shelf(1)
        assert(judge())
        demand = { perDay = 0.4, pairs = 5, sold = 3, known = true }
        assert(not judge(), 'too few sales a day')
        demand = { perDay = 0, pairs = 0, sold = 0, known = false }
        assert(not judge(), 'no data')''')

    def test_each_number_moves_its_own_limit(self):
        run(RESALE + '''shelf(8)
        local d = assert(judge({ resaleDays = 2 }))
        assert(d.qty == 8 and fails(d, 'resaleDays'), d.qty)
        assert(judge({ resaleDays = M.NO_LIMIT }).qty == 8)
        demand = { perDay = 0.4, pairs = 5, sold = 3, known = true }
        shelf(1)
        d = assert(judge({ resaleMinSales = 0.3 }))
        assert(fails(d, 'resaleMinSales'))
        demand = { perDay = 9, pairs = 1, sold = 9, known = true }
        assert(not judge({ resaleNewUnits = 0 }), '0 waits for a second pair')
        shelf(5)
        d = assert(judge({ resaleNewUnits = 5 }))
        assert(d.qty == 5 and fails(d, 'resaleNewUnits'), d.qty)''')

    def test_the_units_seen_sold_and_the_missing_data(self):
        run(RESALE + '''demand = { perDay = 6, pairs = 5, sold = 3, known = true }
        shelf(6)
        assert(not judge(), 'no more than buyers took')
        local d = assert(judge({ resaleSeenOnly = false }))
        assert(d.qty == 6 and fails(d, 'resaleSeenOnly'), d.qty)
        demand = { perDay = 0, pairs = 0, sold = 0, known = false }
        assert(not judge({ resaleNeedsData = false }), 'the units of a new item still count')
        shelf(2)
        d = assert(judge({ resaleNeedsData = false }))
        assert(d.qty == 2 and fails(d, 'resaleNeedsData'), d.qty)''')

    def test_the_stock_held_counts_only_with_its_switch(self):
        run(RESALE + '''shelf(4)
        local none, why = judge({}, { held = 4 })
        assert(not none and why == 'enough_stock', tostring(why))
        assert(judge({ countHeld = false }, { held = 4 }).qty == 4)''')

    def test_an_offer_over_the_gold_is_listed_when_nothing_within_it_pays(self):
        run(RESALE + '''shelf(4)
        assert(not judge({}, { budget = 12000 }))
        local d = assert(judge({ hideOverGold = false }, { budget = 12000 }))
        assert(d.over and d.qty == 4 and d.cost == 20000 and fails(d, 'hideOverGold'), d.qty)
        d = assert(judge({ hideOverGold = false }))
        assert(not d.over and M.passes(d, {}), 'within the gold it is a deal like any other')
        rows = { { unit = 3000, qty = 1 }, { unit = 6000, qty = 3 }, { unit = 20000, qty = 50 } }
        d = assert(judge({ hideOverGold = false }, { budget = 12000, market = 20000 }))
        assert(d.qty == 1 and not d.over, 'what the gold covers goes first')''')

    def test_the_usual_price_holds_until_a_sale_is_seen(self):
        run(RESALE + '''rows = { { unit = 5000, qty = 4 }, { unit = 90000, qty = 50 } }
        local days, today = {}, math.floor(now / 86400)
        for i = 1, 5 do days[i] = { d = today - 5 + i, m = 10000, min = 10000, n = 10 } end
        local seen = { market = 90000, history = { days = days } }
        local d = assert(judge({}, seen))
        assert(d.exit <= 10000, 'the usual price, not the next lot: ' .. d.exit)
        d = assert(judge({ capUsual = false }, seen))
        assert(d.exit > 80000, d.exit)''')


class ResetCheckTests(unittest.TestCase):
    def test_days_and_auctions_of_a_reset(self):
        run(RESET + '''local function with(h, settings)
            settings.minProfit, settings.minROI = 100, 0.01
            return judge(h, { settings = settings })
        end
        local h = history(8)
        local d = assert(judge(h))
        assert(M.passes(d, {}) and d.lotCount == 2 and d.lots, 'passes as before')
        local none, why = with(h, { resetMaxLots = 1 })
        assert(not none and why == 'too_much', tostring(why))
        local many = {}
        for i = 1, 41 do many[i] = { unit = 5000, qty = 1 } end
        rows = many
        d = assert(with(h, { resetMaxLots = M.NO_LIMIT, resetDays = M.NO_LIMIT, resetMaxCuts = M.NO_LIMIT,
            resetMinSaleChance = 0, resetNeedsGain = false }))
        assert(d.lotCount == 41)
        local loose = { resetDays = M.NO_LIMIT, resetMaxCuts = M.NO_LIMIT, resetMinSaleChance = 0, resetNeedsGain = false }
        assert(not M.passes(d, loose))
        loose.resetMaxLots = M.NO_LIMIT
        assert(M.passes(d, loose))''')

    def test_a_reset_over_its_gold_says_so(self):
        run(RESET + '''local none, why = judge(history(8), { budget = 100 })
        assert(not none and why == 'budget', tostring(why))
        local d = assert(judge(history(8), { budget = 100, settings = { minProfit = 100, minROI = 0.01, hideOverGold = false } }))
        assert(d.over and M.passes(d, { hideOverGold = false }) and not M.passes(d, {}))''')


class ProfileTests(unittest.TestCase):
    def test_all_deals_lifts_every_check_but_the_exclusive_ones(self):
        run(RULES + '''local all = F.Data.PRESETS.allDeals
        for key, value in pairs(M.CHECKS) do
            assert((all[key] == value) == (R.EXCLUSIVE[key] or false), key .. ' is either lifted or exclusive')
        end
        for key in pairs(R.EXCLUSIVE) do
            assert(M.CHECKS[key] ~= nil, key)
            for _, name in ipairs(UI.PRESET_ORDER) do
                assert(F.Data.PRESETS[name][key] == M.CHECKS[key], name .. ' turns on ' .. key)
            end
        end''')

    def test_the_other_profiles_put_the_checks_back(self):
        for load in (runtime, classic):
            with self.subTest(interface=load.__name__):
                load().execute(RULES + '''UI.show('settings:presets')
                for _, name in ipairs(UI.PRESET_ORDER) do
                    UI.applyPreset('allDeals')
                    assert(s.resetDays == M.NO_LIMIT and s.skipNeverSold == false and s.capPaid == true)
                    UI.applyPreset(name)
                    assert(UI.currentPreset() == name, name)
                    for key in pairs(M.CHECKS) do
                        assert(s[key] == F.Data.PRESETS[name][key], name .. ' ' .. key)
                    end
                end
                UI.applyPreset('balanced')
                for key, value in pairs(M.CHECKS) do assert(s[key] == value, 'balanced keeps the start of ' .. key) end
                s.capPaid = false
                assert(UI.currentPreset() == nil, 'an exclusive check turned off is a choice of the player')
                UI.applyPreset('allDeals')
                assert(s.capPaid == true and UI.currentPreset() == 'allDeals')''')

    def test_a_new_install_starts_with_the_old_rules(self):
        run(RULES + '''for key, value in pairs(M.CHECKS) do
            assert(s[key] == value and F.Data.DEFAULTS[key] == value, key)
        end''')


class MigrationTests(unittest.TestCase):
    def test_all_deals_gets_no_checks_and_every_other_player_keeps_theirs(self):
        run(RULES + '''local function old(preset, change)
            local settings = F.Util.copy(F.Data.DEFAULTS)
            for key, value in pairs(preset) do settings[key] = value end
            for key in pairs(M.CHECKS) do settings[key] = nil end
            for key, value in pairs(change or {}) do settings[key] = value end
            for key in pairs(M.CHECKS) do settings.settingsUnits[key] = nil end
            return settings
        end
        local all, balanced = F.Data.PRESETS.allDeals, F.Data.PRESETS.balanced
        local mine = R.capture(old(all))
        for key in pairs(M.CHECKS) do mine[key], mine.units[key] = nil, nil end
        local db = F.Data.open({ schemaVersion = 17, settings = old(all, { myProfile = mine }) })
        assert(db.schemaVersion == F.Data.SCHEMA_VERSION)
        for key in pairs(M.CHECKS) do
            assert(db.settings[key] == all[key], 'All Deals ' .. key)
            assert(db.settings.myProfile[key] == all[key], 'My profile ' .. key)
        end
        for name, settings in pairs({ balanced = old(balanced), own = old(all, { minROI = 0.07 }) }) do
            db = F.Data.open({ schemaVersion = 17, settings = settings })
            for key, value in pairs(M.CHECKS) do assert(db.settings[key] == value, name .. ' ' .. key) end
        end''')

    def test_a_package_of_an_earlier_version_brings_the_old_rules(self):
        run(RULES + '''UI.applyPreset('balanced')
        local lines = {}
        for line in (R.export(s) .. '\\n'):gmatch('(.-)\\n') do
            local key = line:match('^set (%S+)')
            if not (key and M.CHECKS[key] ~= nil) and not line:find('^end ') then lines[#lines + 1] = line end
        end
        while lines[#lines] == '' do lines[#lines] = nil end
        lines[#lines + 1] = 'end ' .. #lines
        UI.applyPreset('allDeals')
        local pack = assert(R.import(table.concat(lines, '\\n')))
        for key, value in pairs(M.CHECKS) do assert(pack.settings[key] == value, key) end''')

    def test_a_package_carries_every_check(self):
        run(RULES + '''UI.applyPreset('allDeals')
        s.capGap, s.bidTime = false, 2
        local pack = assert(R.import(R.export(s)))
        assert(pack.unknown == 0)
        for key in pairs(M.CHECKS) do assert(pack.settings[key] == s[key], key) end''')


class DealListTests(unittest.TestCase):
    LIST = RULES + '''local at = now
    local function deal(key, profit, extra)
        local d = { key = key, id = 10, kind = 'commodity', mode = 'flip', qty = 1, cost = 1000, exit = 5000,
            profit = profit, lots = { { unit = 1000, qty = 1 } }, found = at, perDay = 3, scanPairs = 4 }
        for k, v in pairs(extra or {}) do d[k] = v end
        return d
    end
    '''

    def test_the_list_is_in_the_order_of_the_chosen_column(self):
        run(self.LIST + '''local list = { deal('c:10', 100), deal('c:11', 900, { perDay = 0.1 }), deal('c:12', 300) }
        assert(not M.passes(list[2], {}))
        UI.show('deals')
        UI.dealSort, UI.dealDescending = 5, true
        local function none() return { perDay = 0 } end
        local sorted = UI.common.orderDeals(list, UI.dealView(), false, now, none, function() end)
        assert(sorted[1].key == 'c:11' and sorted[2].key == 'c:12' and sorted[3].key == 'c:10',
            sorted[1].key .. sorted[2].key .. sorted[3].key)''')

    def test_a_deal_found_later_takes_the_same_place(self):
        run(self.LIST + '''D.scope, D.list = F.Engine.scope(), {}
        local function order()
            local keys = {}
            for i, d in ipairs(D.list) do keys[i] = d.key end
            return table.concat(keys, ' ')
        end
        for _, d in ipairs({ deal('c:10', 100), deal('c:12', 50), deal('c:11', 80, { perDay = 0.1 }) }) do
            D.add(d, D.scope)
        end
        assert(order() == 'c:10 c:11 c:12', order())
        local sort, sorts = table.sort, 0
        table.sort = function(...) sorts = sorts + 1 return sort(...) end
        D.add(deal('c:13', 60), D.scope)
        D.add(deal('c:14', 90, { perDay = 0.1 }), D.scope)
        table.sort = sort
        assert(order() == 'c:10 c:14 c:11 c:13 c:12', order())
        assert(sorts == 0, 'the list was in order already')''')

    def test_buy_next_and_buy_leave_an_offer_over_the_gold(self):
        run(self.LIST + '''local d = deal('c:10', 900, { over = true, verified = now })
        D.list = { d }
        D.byKey = { ['c:10'] = d }
        assert(D.best('all') == nil, 'Buy next leaves it')
        local ok, why = F.Trade.buy('c:10')
        assert(not ok and why == 'spend_limit', tostring(why))''')

    def test_a_loosened_check_puts_no_label_on_a_deal(self):
        for load in (runtime, classic):
            with self.subTest(interface=load.__name__):
                text = clean(load().execute(self.LIST + '''UI.show('deals')
                local d = deal('c:10', 900, { perDay = 0.1, neverSold = true })
                return UI.dealStateText(d) .. ' ## ' .. table.concat(UI.dealDetail(d, nil, { days = {} }, now), ' ## ')'''))
                self.assertIn('from scan', text)
                self.assertNotIn('proven', text)


class PageTests(unittest.TestCase):
    def test_both_looks_show_every_check_and_mark_the_exclusive_ones(self):
        for load in (runtime, classic):
            with self.subTest(interface=load.__name__):
                load().execute(RULES + '''local Form = UI.common.form
                UI.show('settings:checks')
                assert(UI.settingsTab == 'checks' and UI.menuId == 'settings:checks')
                local boxes = {}
                for _, id in ipairs({ 'checks', 'scan' }) do
                    for _, box in ipairs(UI.settingFrames[id].optionBoxes) do boxes[box.setting] = box end
                end
                for key in pairs(M.CHECKS) do
                    if key ~= 'bidTime' then
                        local control = boxes[key] or Form.byKey[key]
                        assert(control, key .. ' has a control')
                    end
                end
                local marked = 0
                for _, id in ipairs({ 'checks', 'scan' }) do
                    for _, row in ipairs(UI.settingFrames[id].searchRows) do
                        if (row.name:GetText() or ''):find('Exclusive', 1, true) then marked = marked + 1 end
                    end
                end
                local wanted = 0
                for _ in pairs(R.EXCLUSIVE) do wanted = wanted + 1 end
                assert(marked == wanted, marked .. ' of ' .. wanted)''')

    def test_a_switch_and_the_time_left_are_saved_at_once(self):
        run(RULES + '''local calls = 0
        F.Scan.onSettings = function() calls = calls + 1 end
        UI.show('settings:checks')
        for _, box in ipairs(UI.settingFrames.checks.optionBoxes) do
            if box.setting == 'skipNeverSold' then box:SetChecked(false) box:Click() end
        end
        assert(s.skipNeverSold == false and calls == 1, calls)
        UI.bidTimeChoice.buttons[4]:Click()
        assert(s.bidTime == 3 and UI.bidTimeChoice.value == 3)''')


class ScanCheckTests(unittest.TestCase):
    def test_a_scan_keeps_the_bids_of_the_chosen_time(self):
        run(SETUP + '''local F, B = ForeverFlip, ForeverFlip.Bids
        enableTimeLeft()
        addItem(40, 'Ring', 50000, 'item')
        for band = 0, 3 do
            local a = addAuction(40, 0, 1, 'Seller' .. band)
            a.minBid, a.timeLeft = 500 + band, band + 1 -- the game counts from 1
        end
        local function found(time)
            F.db.settings.bidTime = time
            now = now + 1000
            fullScan()
            return #B.candidates
        end
        assert(found(1) == 2, 'two hours: ' .. #B.candidates)
        assert(found(0) == 1 and found(3) == 4)
        F.db.settings.bidsKept = 3
        assert(found(3) == 3, 'only as many as the setting keeps')''')


if __name__ == '__main__':
    unittest.main()
