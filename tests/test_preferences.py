"""Settings: percent and exact numbers, the limits they become, what Selling keeps back, the settings
package and the seven strategies of Deals, All."""
import re
import unittest

from test_addon import ADDON, QUIET_SETUP, SETUP, run, runtime
from test_classic_ui import classic
from test_selling_rules import SELL
from test_transfer import TWO_HOUSES

RULES = r'''
local F = ForeverFlip
local M, R, D, UI = F.Market, F.Rules, F.Deals, F.UI
local s = F.db.settings
s.autoVerify, s.autoScan, s.sniper = false, false, false
local function near(a, b) return math.abs(a - b) < 1e-9 end
'''
FORM = RULES + r'''if UI.classic then UI.show('settings') else UI.ensurePage('settings') end
local Form = UI.common.form
local box = Form.byKey
'''


class FieldTests(unittest.TestCase):
    def test_every_field_names_its_denominator_range_and_zero(self):
        run(RULES + r'''local n = 0
        for key, f in pairs(R.FIELDS) do
            n = n + 1
            for _, unit in ipairs({ 'percent', 'exact' }) do
                local hint, range = R.hint(key, unit), R.range(key, unit)
                assert(#hint > 8 and #range > 8, key .. ' ' .. unit)
                assert(R.hint(key, 'percent') ~= R.hint(key, 'exact'), key .. ' says the same for both units')
                -- What is typed back from the box is the number it showed.
                local spec = f[unit]
                for _, value in ipairs({ spec.min, spec.max, f.none }) do
                    local shown = R.show(key, unit, value)
                    local back = R.read(key, unit, shown)
                    assert(back and math.abs(back - value) < 1e-6, key .. ' ' .. unit .. ' ' .. shown)
                end
                assert(not R.valid(key, unit, spec.max * 1.01 + 1) and not R.valid(key, unit, -2), key)
                for _, bad in ipairs({ '', 'abc', '-5', '1e5', '5 apples', 'nan', 'inf', '1..2' }) do
                    assert(R.read(key, unit, bad) == nil, key .. ' ' .. unit .. ' took ' .. bad)
                end
            end
            assert(R.valid(key, f.native, F.Data.DEFAULTS[key]), key .. ' has a default the box refuses')
        end
        assert(n == 43, n)''')

    def test_a_number_is_read_with_its_sign_and_never_cut_to_fit(self):
        run(RULES + r'''assert(R.read('minROI', 'percent', '12,5 %') == .125)
        assert(R.read('minProfit', 'exact', '5') == 500, 'a bare number is silver')
        assert(R.read('minProfit', 'exact', '1g 20s 5c') == 12005)
        assert(R.read('spendShare', 'exact', '5') == 50000, 'a bare number of a budget is gold')
        assert(R.read('spendLimit', 'exact', '1,25') == 1.25)
        assert(R.read('minROI', 'exact', '35') == .35, '35 silver of each gold')
        assert(R.read('leaveLots', 'exact', '3.7') == nil and R.read('vendorMargin', 'percent', '91') == nil)
        assert(R.read('minROI', 'percent', '5s') == nil and R.read('minProfit', 'percent', '1g') == nil)
        for _, text in ipairs({ 'no limit', 'No Limit', '-' }) do
            assert(R.read('spendShare', 'percent', text) == M.NO_LIMIT and R.read('allMaxGold', 'exact', text) == 0)
            assert(R.read('minProfit', 'exact', text) == nil, 'a least profit has no such word')
        end''')

    def test_a_box_takes_the_number_alone_and_with_its_unit(self):
        # The client lowers every byte with the system's code page; Lua here does too, or is made to.
        for language in ('en', 'uk'):
            with self.subTest(language=language):
                run(RULES + r'''s.language = '%s'
                local old = string.lower
                string.lower = function(t)
                    return (old(t):gsub('[\192-\222]', function(c) return string.char(c:byte() + 32) end))
                end
                local sample = { factor = 78, whole = 78, seconds = 5, minutes = 7, share = 6, units = 5,
                    money = 12345, budget = 120000, gold = 12.5, rate = .35 }
                for key in pairs(R.nativeUnits()) do
                    for _, unit in ipairs({ 'percent', 'exact' }) do
                        local spec = R.field(key)[unit]
                        local value = sample[spec.kind] or .5
                        local shown = R.show(key, unit, value)
                        for _, typed in ipairs({ shown, ' ' .. shown .. ' ', (shown:gsub(' ', '')) }) do
                            local got = R.read(key, unit, typed)
                            assert(got and math.abs(got - value) < 1e-6, key .. ' ' .. unit .. ' refused ' .. typed)
                        end
                    end
                end
                for _, typed in ipairs({ '0.78', '0,78', '0.78×', '0.78 ×', '0.78x', '0.78X', '0.78х', '.78x' }) do
                    local got = R.read('uiScalePercent', 'exact', typed)
                    assert(got and near(got, 78), 'refused ' .. typed)
                end
                assert(R.read('alertDuration', 'exact', '6') == 6 and R.read('alertDuration', 'exact', '6s') == 6)
                assert(R.read('allMinSaleChance', 'exact', '50%%') == .5)
                assert(R.read('minProfit', 'exact', '5с') == 5, 'the Cyrillic letter of the same key')
                for _, bad in ipairs({ '0.78y', 'x', '0.78xx', '78' }) do
                    assert(R.read('uiScalePercent', 'exact', bad) == nil, 'took ' .. bad)
                end''' % language)

    def test_the_scale_box_takes_its_letter_and_saves(self):
        run(FORM + r'''UI.ensurePage('settings:display')
        local e = UI.scaleBox
        Form.setUnit(e, 'exact')
        for _, typed in ipairs({ '0.85×', '0.8x', '0.9' }) do
            e:SetText(typed)
            local state, value = Form.read(e)
            assert(state == 'changed' and near(value, tonumber(typed:match('[%d.]+')) * 100), typed .. ' ' .. state)
        end''')

    def test_wallet_fields_convert_at_the_gold_there_is(self):
        run(RULES + r'''assert(R.convert('spendShare', .8, 'exact', 500000) == 400000)
        assert(near(R.convert('spendShare', 400000, 'percent', 500000), .8))
        assert(R.convert('spendLimit', .5, 'exact', 500000) == 25 and near(R.convert('spendLimit', 25, 'percent', 500000), .5))
        assert(R.convert('spendShare', 900000, 'percent', 500000) == 1, 'more than there is allows all of it')
        assert(R.convert('spendShare', M.NO_LIMIT, 'exact', 0) == M.NO_LIMIT and R.convert('spendLimit', 0, 'percent') == 0)
        assert(R.convert('spendShare', .8, 'exact', 0) == nil, 'nothing to take a share of')
        assert(R.convert('minProfit', 500, 'percent', 500000) == nil, 'each deal has a profit of its own')
        assert(R.convert('minROI', .35, 'exact') == .35, 'one number, two ways to write it')''')


class LimitTests(unittest.TestCase):
    def test_exact_limits_stay_and_shares_follow_the_wallet(self):
        run(RULES + r'''money = 500000
        R.apply(s, { spendShare = 200000, itemShare = .1, allMaxGold = .5, spendLimit = .5 },
            { spendShare = 'exact', itemShare = 'percent', allMaxGold = 'percent', spendLimit = 'percent' })
        F.Engine.visitGold, F.Engine.spent = 500000, 0
        assert(D.budget() == 200000 and D.itemBudget() == 50000 and D.visitLimit() == 250000)
        money = 1000000
        assert(D.budget() == 200000 and D.itemBudget() == 100000)
        assert(M.goldLimit(s, 'allMaxGold', money) == 500000)
        assert(D.visitLimit() == 250000, 'a visit counts from the gold it began with')
        money = 150000
        assert(D.budget() == 150000, 'never more than there is')
        F.Engine.spent = 240000
        assert(D.spendable() == 10000 and F.Trade.overLimit(10001) and not F.Trade.overLimit(10000))''')

    def test_no_limit_spends_the_wallet_and_zero_spends_nothing(self):
        run(RULES + r'''money = 500000
        s.spendShare, s.itemShare, s.spendLimit, s.allMaxGold = M.NO_LIMIT, M.NO_LIMIT, 0, 0
        assert(D.budget() == 500000 and D.itemBudget() == math.huge and D.visitLimit() == nil)
        assert(D.spendable() == 500000 and not F.Trade.overLimit(10 ^ 12))
        s.medianItemGold, s.medianDayGold, s.medianShare = M.NO_LIMIT, M.NO_LIMIT, M.NO_LIMIT
        assert(not D.medianOff() and D.medianRoom('c:10') == 500000)
        s.medianShare = 0
        assert(D.medianOff())
        s.spendShare = 0
        assert(D.budget() == 0)''')

    def test_a_profit_share_is_taken_of_the_income(self):
        run(RULES + r'''-- 20% of what the sale brings is a quarter of the cost.
        assert(near(M.returnOf(.2), .25) and M.returnOf(0) == 0)
        local limits = { minProfit = .2, minROI = 0, vendorMinProfit = .1, vendorMinDeal = .5, vendorMinROI = 0,
            settingsUnits = { minProfit = 'percent', vendorMinProfit = 'percent', vendorMinDeal = 'percent' } }
        local t = M.thresholds(limits, 1000)
        assert(t.minProfit == 0 and near(t.minROI, .25) and t.vendorMinProfit == 100 and near(t.vendorMinROI, 1))
        assert(M.maxBuy(1000, 'auction', limits) == 800)
        assert(M.thresholds(limits, 55).vendorMinProfit == 6, 'a share of a small price is rounded up')''')

    def test_the_alert_floor_and_the_vendor_margin_in_both_units(self):
        run(RULES + r'''s.alertMinProfit = 50
        assert(M.alertFloor(s, 10000) == 50)
        R.apply(s, { alertMinProfit = .1 }, { alertMinProfit = 'percent' })
        assert(M.alertFloor(s, 10000) == 1000)
        assert(M.vendorEstimate(1000, s) == 1000)
        R.apply(s, { vendorMargin = 10 }, { vendorMargin = 'percent' })
        assert(M.vendorEstimate(1000, s) == 900 and select(2, M.vendorEstimate(1000, s)))
        R.apply(s, { vendorMargin = 30 }, { vendorMargin = 'exact' })
        assert(M.vendorEstimate(1000, s) == 970 and M.vendorEstimate(20, s) == 1)
        assert(M.leftForOthers({ leaveLots = .5, settingsUnits = { leaveLots = 'percent' } }, 5) == 2)
        assert(M.leftForOthers({ leaveLots = 3 }, 5) == 3)''')


class ProfileLimitTests(unittest.TestCase):
    """Only deals within profile limits, for rows a scan did not price with the limits of now."""

    def test_the_limits_hold_in_both_units_and_with_the_limits_of_every_deal(self):
        run(RULES + r'''s.profileLimits = true
        local function limits(values, units)
            R.apply(s, { minProfit = 0, minROI = 0, vendorMinProfit = 0, vendorMinDeal = 0, vendorMinROI = 0,
                dealMinProfit = 0, dealMinROI = 0 })
            R.apply(s, values, units)
        end
        local function allowed(profit, mode)
            return D.profileAllows({ mode = mode or 'flip', qty = 1, cost = 1000, vendor = 1000 + profit,
                profit = profit })
        end
        limits({}) assert(allowed(1) and allowed(1, 'vendor') and allowed(1, 'disenchant'))
        -- 20% of what the sale brings is a quarter of the cost: 250.
        for _, key in ipairs({ 'minProfit', 'dealMinProfit' }) do
            limits({ [key] = .2 }, { [key] = 'percent' })
            assert(allowed(250) and not allowed(249), key)
            assert(allowed(250, 'disenchant') and not allowed(249, 'disenchant'), key)
            limits({ [key] = 300 }, { [key] = 'exact' })
            assert(allowed(300) and not allowed(299), key)
        end
        limits({ dealMinROI = .3 }, { dealMinROI = 'percent' })
        assert(allowed(300) and not allowed(299) and allowed(300, 'vendor') and not allowed(299, 'vendor'))
        for _, key in ipairs({ 'vendorMinDeal', 'dealMinProfit' }) do
            limits({ [key] = .2 }, { [key] = 'percent' })
            assert(allowed(250, 'vendor') and not allowed(249, 'vendor'), key)
        end
        limits({ vendorMinProfit = .2 }, { vendorMinProfit = 'percent' })
        assert(allowed(250, 'vendor') and not allowed(249, 'vendor'), 'a share of the vendor price of the item')
        s.profileLimits = false
        assert(allowed(1, 'vendor'))''')

    def test_a_review_names_the_setting_that_holds_it_back(self):
        run(RULES + r'''R.apply(s, { minProfit = 0, minROI = 0, vendorMinProfit = 0, vendorMinDeal = .2, vendorMinROI = .05,
            dealMinProfit = 0, dealMinROI = 0 }, { vendorMinDeal = 'percent' })
        local row = { mode = 'vendor', review = 'total', qty = 1, cost = 1000, vendor = 1100, profit = 100, roi = .1 }
        local function names()
            local out = {}
            for _, l in ipairs(UI.common.reviewLimits(row)) do out[#out + 1] = l.where .. '/' .. l.label .. ' ' .. l.now end
            return table.concat(out, ' ')
        end
        assert(names() == 'Vendor limits/Total profit 20%', names())
        R.apply(s, { vendorMinDeal = 0, dealMinProfit = 500 }, { vendorMinDeal = 'exact', dealMinProfit = 'exact' })
        assert(names() == 'Every deal/Minimum profit ' .. F.Util.money(500), names())
        R.apply(s, { dealMinProfit = 0, dealMinROI = .5 })
        assert(names() == 'Every deal/Return on cost 50%', names())''')

    def test_an_empty_page_shows_a_least_profit_set_as_a_share(self):
        for build in (runtime, classic):
            with self.subTest(window=build.__name__):
                build().execute(RULES + r'''UI.show('deals:flip')
                R.apply(s, { minProfit = .3, dealMinProfit = 0 }, { minProfit = 'percent' })
                assert(UI.common.leastProfit() == '30%', UI.common.leastProfit())
                assert(UI.noDisenchantText and UI.noMedianText({ medianReasons = { small = 3 } }):find('30%', 1, true))
                R.apply(s, { minProfit = 500 }, { minProfit = 'exact' })
                assert(UI.common.leastProfit() == F.Util.money(500))''')


class OldScanTests(unittest.TestCase):
    SCAN = QUIET_SETUP + r'''local S, R, s = F.Scan, F.Rules, F.db.settings
        local function settle() for i = 1, 2000 do S.step() if not S.repricing then return end end error('never ends') end
        fullScan()
        assert(D.get('c:10') and D.get('c:10').mode == 'vendor')
        UI.ensurePage('settings')
        local box = UI.common.form.byKey
    '''

    def test_vendor_hunter_lists_a_small_vendor_deal(self):
        run(self.SCAN + r'''UI.applyPreset('vendorHunter') settle()
        local d = D.route(D.get('c:10'), 'vendor')
        assert(d and d.profit >= 5 and d.profit < 1000, 'cloth that earns silvers, not 10 of them')
        assert(s.vendorMargin == 0 and s.vendorMinProfit == 0 and s.vendorMinDeal == 0 and s.vendorMinROI == 0)
        assert(s.minROI == .3 and s.minProfit == 200 and s.leaveLots == 0, 'a single lot is a deal too')''')

    def test_a_number_saved_wider_brings_deals_back_without_a_scan(self):
        run(self.SCAN + r'''box.vendorMinDeal:SetText('50g')
        UI.saveSettings() settle()
        assert(not D.route(D.get('c:10'), 'vendor'), 'the cloth earns 6 silver')
        now = S.last.at + 301
        while not S.last.packed do S.step() end
        assert(not S.last.groups)
        box.vendorMinDeal:SetText('0')
        UI.saveSettings() settle()
        assert(D.route(D.get('c:10'), 'vendor'), 'the rows of the scan are still there')''')

    def test_after_a_reload_a_profile_says_that_more_deals_need_a_scan(self):
        run(self.SCAN + r'''local told
        F.Engine.notify = function(what) told = what end
        UI.applyPreset('allDeals') settle()
        assert(told == 'saved', told)
        S.last.groups, S.last.profileGroups = nil, nil
        UI.applyPreset('balanced')
        assert(told == 'saved_old_scan', told)
        box.vendorMinDeal:SetText('7')
        UI.saveSettings()
        assert(told == 'saved_old_scan', told)''')


class SellingRuleTests(unittest.TestCase):
    def test_the_reserve_counts_auctions_and_rounds_down(self):
        run(SELL + r'''local s = F.db.settings
        putBag(0, 1, 10, 20); putBag(0, 2, 30, 1)
        local item = { key = 'c:10', kind = 'commodity' }
        assert(T.postQuantity(item, 20) == 20, 'nothing is kept until it is asked for')
        s.reserveShare = .25
        assert(T.postQuantity(item, 20) == 15)
        owned = { { auctionID = 5, itemKey = { itemID = 10 }, quantity = 20, buyoutAmount = 150, status = 0 } }
        fire('OWNED_AUCTIONS_UPDATED')
        assert(T.postQuantity(item, 20) == 10, '40 held, 10 of them stay')
        F.Rules.apply(s, { reserveShare = 30 }, { reserveShare = 'exact' })
        local qty, why = T.postQuantity(item, 20)
        assert(qty == 0 and why == 'reserve')
        F.Rules.apply(s, { reserveShare = .25 }, { reserveShare = 'percent' })
        assert(T.postQuantity({ key = 'i:30', kind = 'item' }, 1) == 1, 'a single item can still be sold')''')

    def test_units_per_post_and_the_listing_cap(self):
        run(SELL + r'''local s = F.db.settings
        putBag(0, 1, 10, 20); putBag(0, 2, 10, 20)
        putBag(1, 1, 30, 1); putBag(1, 2, 30, 1); putBag(1, 3, 30, 1)
        local item = { key = 'c:10', kind = 'commodity' }
        s.stackShare = .5
        assert(T.postQuantity(item, 40) == 20, 'one click posts half')
        F.Rules.apply(s, { stackShare = 15 }, { stackShare = 'exact' })
        assert(T.postQuantity(item, 40) == 15 and T.postQuantity(item, 7) == 7)
        s.listingCap = 2
        assert(T.postQuantity(item, 40) == 15)
        owned = {}
        for i = 1, 2 do
            owned[i] = { auctionID = i, itemKey = { itemID = 10 }, quantity = 15, buyoutAmount = 150, status = 0 }
        end
        fire('OWNED_AUCTIONS_UPDATED')
        local qty, why = T.postQuantity(item, 10)
        assert(qty == 0 and why == 'cap')
        -- Each unit of an item that does not stack is a lot of its own.
        assert(T.postQuantity({ key = 'i:30', kind = 'item' }, 3) == 2)''')

    def test_post_next_leaves_the_reserve_and_a_typed_quantity_is_the_players(self):
        run(SELL + r'''F.db.settings.maxPricePercent = 0
        F.db.settings.reserveShare = .5
        putBag(0, 1, 10, 20)
        F.Data.addPosition(c, 'c:10', 'Linen Cloth', 20, 1000, 'flip', 150, now)
        T.prices['c:10'] = { at = now, rows = { { unit = 150, qty = 100 } } }
        C_AuctionHouse.GetAvailablePostCount = function() return 20 end
        local ok, why = T.postNext()
        assert(ok, tostring(why))
        assert(lastCall('PostCommodity')[4] == 10, lastCall('PostCommodity')[4])''')
        run(SELL + r'''F.db.settings.maxPricePercent = 0
        F.db.settings.reserveShare = .5
        putBag(0, 1, 10, 20)
        local item = F.AH.bagItems()[1]
        local UI = F.UI
        assert(UI.common.suggestQuantity(item) == '10')
        assert(UI.common.quantityNote(item) == 'One post takes 10 of 20 (Settings > Selling).')
        C_AuctionHouse.GetAvailablePostCount = function() return 20 end
        local ok, why = T.post(item, 20, 149, 3)
        assert(ok, 'the quantity a player types is posted: ' .. tostring(why))
        assert(lastCall('PostCommodity')[4] == 20)''')

    def test_matching_at_the_floor_and_the_own_auction(self):
        run(SELL + r'''local s = F.db.settings
        s.maxPricePercent, s.undercutPercent = 0, .1
        F.Data.addPosition(c, 'c:10', 'Linen Cloth', 20, 2600, 'flip', 150, now)
        T.prices['c:10'] = { at = now, rows = { { unit = 150, qty = 100 } } }
        local item = { key = 'c:10', id = 10, kind = 'commodity' }
        local floor = T.floorFor(item)
        assert(floor > 135 and floor <= 150, floor)
        local price, _, _, why = T.suggest(item)
        assert(why == 'undercut' and price < floor, 'the page says it is below the floor')
        s.matchLowest = true
        price, _, _, why = T.suggest(item)
        assert(price == 150 and why == 'match', tostring(price) .. ' ' .. tostring(why))
        s.undercutPercent = 0
        s.matchLowest = false
        owned = { { auctionID = 5, itemKey = { itemID = 10 }, quantity = 5, buyoutAmount = 145, status = 0 } }
        fire('OWNED_AUCTIONS_UPDATED')
        assert(select(4, T.suggest(item)) ~= 'own', 'own auctions are skipped as before')
        s.skipOwn = false
        price, _, _, why = T.suggest(item)
        assert(price == 145 and why == 'own', 'a new post joins it: ' .. tostring(price) .. ' ' .. tostring(why))''')

    def test_items_without_history_or_below_the_floor_can_be_hidden(self):
        run(SELL + r'''local s = F.db.settings
        s.maxPricePercent = 0
        addItem(77, 'Strange Dust', 5, 'commodity')
        assert(T.concealed('c:77', 77) == nil)
        s.sellHideNoHistory = true
        assert(T.concealed('c:77', 77) == 'history' and T.concealed('c:10', 10) == nil)
        F.Data.addPosition(c, 'c:77', 'Strange Dust', 5, 10, 'vendor', 5, now)
        assert(T.concealed('c:77', 77) == nil, 'stock for a merchant stays in the list')
        s.sellHideBelowFloor = true
        F.Data.addPosition(c, 'c:10', 'Linen Cloth', 20, 20000, 'flip', 1500, now)
        T.prices['c:10'] = { at = now, rows = { { unit = 150, qty = 100 } } }
        assert(T.concealed('c:10', 10) == 'floor', tostring(T.concealed('c:10', 10)))
        s.sellHideBelowFloor = false
        assert(T.concealed('c:10', 10) == nil)''')

    def test_a_cheap_auction_is_marked_and_not_cancelled(self):
        run(SELL + r'''local s = F.db.settings
        F.Data.addPosition(c, 'c:10', 'Linen Cloth', 20, 20000, 'flip', 1500, now)
        local a = { key = 'c:10', price = 150, qty = 20, auctionID = 5 }
        assert(not T.stale(a))
        s.flagStale = true
        assert(T.stale(a) and not T.stale({ key = 'c:10', price = 15000, qty = 20, auctionID = 6 }))
        assert(not lastCall('CancelAuction'))''')

    def test_the_least_gain_of_a_new_post_blocks_the_undercut_plan(self):
        run(RULES + r'''assert(M.relistGain({ relistGain = .1 }, 95, 20) == 190)
        assert(M.relistGain({ relistGain = 5, settingsUnits = { relistGain = 'exact' } }, 95, 20) == 100)
        assert(M.relistGain({ relistGain = 0 }, 95, 20) == 0)''')


class FormTests(unittest.TestCase):
    def test_a_unit_there_and_back_is_the_same_text_and_no_change(self):
        for build in (runtime, classic):
            with self.subTest(window=build.__name__):
                build().execute(FORM + r'''money = 337777
                for key, e in pairs(box) do
                    local first, text = e.unit, e:GetText()
                    local other = first == 'percent' and 'exact' or 'percent'
                    e.units[other]:Click()
                    assert(e.unit == other, key)
                    e.units[first]:Click()
                    assert(e.unit == first and e:GetText() == text, key .. ': ' .. text .. ' > ' .. e:GetText())
                end
                assert(not UI.settingsChanged() and not UI.saveButton:IsEnabled())''')

    def test_an_item_field_starts_empty_in_the_other_unit_and_keeps_the_old_limit(self):
        run(FORM + r'''local e = box.minProfit
        e.units.percent:Click()
        assert(e:GetText() == '' and not UI.settingsChanged())
        assert(Form.note(e) == '1s until you type a value', Form.note(e))
        assert(UI.saveSettings() and s.minProfit == 100 and s.settingsUnits.minProfit == 'exact')
        e.units.percent:Click()
        e:SetText('5'); UI.saveButton:Click()
        assert(s.minProfit == .05 and s.settingsUnits.minProfit == 'percent' and e:GetText() == '5%')''')

    def test_switching_the_unit_of_a_wallet_limit_reprices_nothing(self):
        run(FORM + r'''money = 500000
        local scans, onSettings = 0, F.Scan.onSettings
        F.Scan.onSettings = function(...) scans = scans + 1 return onSettings(...) end
        box.spendShare.units.exact:Click()
        assert(box.spendShare:GetText() == '40g' and UI.settingsChanged(), box.spendShare:GetText())
        assert(s.spendShare == .8 and s.settingsUnits.spendShare == 'percent', 'a draft until Save')
        UI.saveButton:Click()
        assert(s.spendShare == 400000 and s.settingsUnits.spendShare == 'exact' and scans == 0)
        money = 1000000
        assert(D.budget() == 400000, '40g stays 40g')
        box.spendShare:SetText('45'); UI.saveButton:Click()
        assert(s.spendShare == 450000 and scans == 1)
        box.alertRepeatMinutes:SetText('20'); UI.saveButton:Click()
        assert(s.alertRepeatMinutes == 20 and scans == 1, 'a notice time changes no deal')''')

    def test_a_draft_and_its_unit_survive_a_redraw(self):
        run(FORM + r'''UI.show('settings')
        local e = box.medianShare
        e.units.exact:Click(); e:SetText('7g')
        for _, page in ipairs({ 'settings:keys', 'deals:all', 'settings:data', 'settings' }) do UI.show(page) end
        UI.refresh(); UI.refreshGeneralSettings(); Form.refresh()
        assert(e:GetText() == '7g' and e.unit == 'exact' and s.settingsUnits.medianShare == 'percent')
        UI.discardButton:Click()
        assert(e.unit == 'percent' and e:GetText() == R.show('medianShare', 'percent', s.medianShare))''')

    def test_one_wrong_number_saves_none(self):
        run(FORM + r'''local before = F.Util.copy(s)
        box.minROI:SetText('33'); box.spendShare.units.exact:Click(); box.leaveLots:SetText('1.5')
        assert(UI.saveSettings() == false)
        for key in pairs(R.FIELDS) do
            assert(s[key] == before[key] and s.settingsUnits[key] == before.settingsUnits[key], key)
        end
        local tip = Form.status()
        assert(tip:find('Leave for others', 1, true) and tip:find('whole number', 1, true), tip)''')

    def test_a_profile_asks_before_it_drops_a_draft(self):
        run(FORM + r'''
        local function asked() local w = UI.confirmFrame return w and w:IsShown() and w.which end
        box.minROI:SetText('33')
        UI.presetButtons.aggressive:Click()
        assert(asked() == 'FOREVERFLIP_APPLY_PRESET' and s.minROI == .2 and box.minROI:GetText() == '33')
        UI.confirmFrame.answer(true)
        assert(s.minROI == .1 and UI.currentPreset() == 'aggressive' and not UI.settingsChanged())
        box.alertDuration:SetText('9')
        UI.presetButtons.balanced:Click()
        assert(not asked() and UI.currentPreset() == 'balanced' and box.alertDuration:GetText() == '9')''')

    def test_all_deals_removes_every_limit_and_shows_every_strategy(self):
        run(FORM + r'''s.profileLimits, s.allReadyOnly, s.allFlip, s.dealMinROI = true, true, false, .5
        UI.presetButtons.allDeals:Click()
        assert(not s.profileLimits and not s.allReadyOnly and s.dealMinROI == 0)
        for _, strategy in ipairs(R.STRATEGIES) do assert(s[strategy[1]], strategy[1]) end
        assert(D.itemBudget() == math.huge and D.visitLimit() == nil and D.budget() == F.Engine.wallet())
        assert(box.spendShare:GetText() == 'no limit' and box.allMaxGold:GetText() == 'no limit')
        assert(Form.presetSummary('allDeals') == 'No limits · All strategies')
        assert(UI.currentPreset() == 'allDeals' and UI.profileStatus:GetText():find('All Deals', 1, true))
        UI.presetButtons.balanced:Click()
        assert(s.profileLimits and UI.currentPreset() == 'balanced')''')

    def test_why_these_values_tells_measured_from_assumed(self):
        run(FORM + r'''for _, name in ipairs(UI.PRESET_ORDER) do
            local why = Form.why(name)
            local measured, assumed = why:find('\nMeasured\n', 1, true), why:find('\nAssumed\n', 1, true)
            assert(measured and assumed and measured < assumed, why)
            for _, key in ipairs(R.PROFILE) do
                assert(why:find(F.Locale.text(R.FIELDS[key].label), 1, true), name .. ' ' .. key)
            end
            assert(why:find('Return = profit / cost', 1, true))
        end
        assert(Form.why('allDeals'):find('It is not a guarantee of profit', 1, true))
        s.minROI = .234
        assert(Form.why():find('^Custom') and Form.why():find('23.4%%'))''')

    def test_every_control_says_its_unit_and_switches_have_words(self):
        run(FORM + r'''local title, body = Form.unitTip(box.minProfit, 'percent')
        assert(title == 'Resale profit · Percent' and body:find('Click to type', 1, true), title)
        title, body = Form.unitTip(box.minProfit, 'exact')
        assert(title == 'Resale profit · Exact' and body:find('This unit is in use.', 1, true))
        for key, words in pairs(Form.SWITCHES) do
            assert(#words == 3 and #words[1] > 5 and #words[2] > 5 and #words[3] > 5, key)
            assert(F.Data.DEFAULTS[key] ~= nil, key .. ' is not a setting')
        end
        local strategies = {}
        for _, strategy in ipairs(R.STRATEGIES) do strategies[strategy[1]] = true end
        for _, key in ipairs(R.SWITCHES) do
            assert(Form.SWITCHES[key] or key == 'bidTime' or strategies[key], key)
        end''')


class PackageTests(unittest.TestCase):
    def test_a_package_brings_every_number_unit_and_switch_back(self):
        run(FORM + r'''UI.applyPreset('hardcore')
        UI.rememberProfile()
        UI.applyPreset('vendorHunter')
        R.apply(s, { spendShare = 123456, minProfit = .075, alertDuration = 6.5 },
            { spendShare = 'exact', minProfit = 'percent', alertDuration = 'exact' })
        s.allBids, s.belowMin, s.accent, s.openPage = false, 'min', 'emerald', 'shop'
        local text = R.export(s, UI.currentPreset(), 'x')
        local want = F.Util.copy(s)
        UI.resetSettings()
        s = F.db.settings
        assert(s.allBids and s.spendShare == .8 and s.myProfile == nil)
        assert(Form.import(text:gsub('\n', '\r\n  ')), 'line ends of another editor')
        s = F.db.settings
        for key in pairs(R.FIELDS) do
            assert(s[key] == want[key] and s.settingsUnits[key] == want.settingsUnits[key], key)
        end
        assert(want.openSimple == nil and s.openSimple == false, 'Expert, never chosen, is sent as Expert')
        want.openSimple = false
        for key in pairs(R.OPTIONS) do assert(s[key] == want[key], key) end
        assert(s.myProfile.minROI == .4 and s.myProfile.units.spendShare == 'percent')
        assert(box.spendShare:GetText() == '12g 34s 56c', box.spendShare:GetText())
        assert(F.Engine.message == 'settings_imported')''')

    def test_a_bad_package_changes_nothing(self):
        run(FORM + r'''local good = R.export(s)
        local before = F.Util.copy(s)
        local function refuse(text, why)
            local pack, got = R.import(text)
            assert(not pack and got == why, tostring(got) .. ' for ' .. text:sub(1, 60))
            assert(Form.import(text) == false)
        end
        refuse('', 'format'); refuse('hello', 'format'); refuse('FF3|x', 'format')
        refuse('return os.exit()', 'format')
        refuse((good:gsub('ForeverFlipSettings 1', 'ForeverFlipSettings 2')), 'version')
        refuse((good:gsub('\nset minROI[^\n]*', '')), 'cut')
        refuse(good:sub(1, #good - 20), 'cut')
        refuse((good:gsub('set minROI %S+', 'set minROI 99')), 'value')
        refuse((good:gsub('set minROI %S+', 'set minROI nan')), 'value')
        refuse((good:gsub('(set minROI %S+) %S+', '%1 gold')), 'value')
        refuse((good:gsub('set belowMin %S+', 'set belowMin print(1)')), 'value')
        refuse((good:gsub('set allFlip %S+', 'set allFlip 1')), 'value')
        for key, value in pairs(before) do
            if type(value) ~= 'table' then assert(s[key] == value, key) end
        end
        -- A line of a later version is left out and counted; nothing outside the lists is written.
        s.shareChannel = false
        local lines = good:gsub('\nend (%d+)', function(n) return '\nset shareChannel true\nend ' .. (n + 1) end)
        assert(Form.import(lines) and not s.shareChannel, 'sharing is never turned on by a text')
        assert(F.Engine.message:find('left out: 1', 1, true), F.Engine.message)''')


class MigrationTests(unittest.TestCase):
    def test_an_older_file_gets_units_and_keeps_every_value(self):
        run(RULES + r'''local old = { schemaVersion = 13, settings = { minROI = .27, spendLimit = 12, allFlip = false,
            myProfile = { minROI = .3, minProfit = 1, vendorMinProfit = 1, vendorMinDeal = 1, vendorMinROI = 0,
                spendShare = .5, itemShare = .5, alertMinProfit = 5 } } }
        local db = F.Data.open(old)
        local n = db.settings
        assert(db.schemaVersion == 19 and F.Data.SCHEMA_VERSION == 19)
        assert(n.minROI == .27 and n.spendLimit == 12 and n.allFlip == false and n.allMedian and n.allBids and n.allCraft == nil)
        for key, f in pairs(R.FIELDS) do assert(n.settingsUnits[key] == f.native, key) end
        local values, units = R.profile(n.myProfile)
        assert(values.minROI == .3 and units.minProfit == 'exact' and values.reserveShare == nil)
        n.settingsUnits.minProfit = 'percent'
        assert(F.Data.open(db).settings.settingsUnits.minProfit == 'percent' and n ~= F.Data.DEFAULTS)
        assert(F.Data.DEFAULTS.settingsUnits.minProfit == 'exact', 'the defaults are not the player\'s table')''')

    def test_a_reserve_switched_off_becomes_a_reserve_of_zero(self):
        run(RULES + r'''local core = { minROI = .3, minProfit = 1, vendorMinProfit = 1, vendorMinDeal = 1, vendorMinROI = 0,
            spendShare = .5, itemShare = .5, alertMinProfit = 5 }
        local function profile(share, on)
            local out = F.Util.copy(core)
            out.reserveShare, out.protectStock, out.units = share, on, { reserveShare = 'exact' }
            return out
        end
        local function open(share, on)
            return F.Data.open({ schemaVersion = 15, diag = { at = 1 }, settings = { reserveShare = share, protectStock = on,
                settingsUnits = { reserveShare = 'exact' }, tooltipCompact = true, allCraft = true, allLevel = false,
                myProfile = profile(7, false), myProfile2 = profile(7, true), myProfile3 = core } })
        end
        local db = open(5, false)
        local n = db.settings
        assert(n.reserveShare == 0 and F.Market.reserveUnits(n, 40) == 0, 'off stays off')
        assert(n.protectStock == nil and n.tooltipCompact == nil and n.allCraft == nil and n.allLevel == nil and db.diag == nil)
        assert(n.myProfile.reserveShare == 0 and n.myProfile2.reserveShare == 7 and n.myProfile3.reserveShare == nil)
        for _, key in pairs(R.SLOT_KEYS) do assert(n[key].protectStock == nil and R.profile(n[key]), key) end
        assert(open(5, true).settings.reserveShare == 5 and open(5).settings.reserveShare == 5, 'on keeps its number')
        for name, preset in pairs(F.Data.PRESETS) do assert(preset.protectStock == nil, name) end''')

    def test_a_package_of_an_earlier_version_keeps_its_reserve_switch(self):
        run(RULES + r'''local core = { minROI = .3, minProfit = 1, vendorMinProfit = 1, vendorMinDeal = 1, vendorMinROI = 0,
            spendShare = .5, itemShare = .5, alertMinProfit = 5 }
        local function package(on)
            local lines = { 'ForeverFlipSettings 1', 'set reserveShare 0.25 percent', 'set protectStock ' .. on }
            for key, value in pairs(core) do lines[#lines + 1] = ('mine %s %s %s'):format(key, value, R.FIELDS[key].native) end
            lines[#lines + 1] = 'mine protectStock ' .. on
            lines[#lines + 1] = 'mine reserveShare 0.25 percent'
            lines[#lines + 1] = 'end ' .. #lines
            return assert(R.import(table.concat(lines, '\n')))
        end
        local off, on = package('false'), package('true')
        assert(off.unknown == 0 and off.settings.reserveShare == 0 and off.mine.reserveShare == 0)
        assert(on.unknown == 0 and on.settings.reserveShare == .25 and on.mine.reserveShare == .25)
        assert(off.settings.protectStock == nil and on.mine.protectStock == nil)''')

    def test_an_old_profile_of_eight_numbers_still_works(self):
        run(FORM + r'''s.myProfile = { minROI = .3, minProfit = 7, vendorMinProfit = 6, vendorMinDeal = 5,
            vendorMinROI = 0, spendShare = .5, itemShare = .4, alertMinProfit = 5 }
        s.reserveShare, s.profileLimits = .2, false
        UI.useMyProfile()
        assert(s.minROI == .3 and s.minProfit == 7 and s.reserveShare == .2 and s.profileLimits)
        assert(UI.currentPreset() == 'mine')''')


ROUTES = RULES + r'''
local function entry(id, mode, more)
    addItem(id, 'Item ' .. id, 500, 'commodity')
    local d = { key = 'c:' .. id, id = id, kind = 'commodity', link = link(id), mode = mode, qty = 1,
        cost = 100, profit = 400, maxUnit = 100, exit = 600, verified = now }
    for k, v in pairs(more or {}) do d[k] = v end
    D.list[#D.list + 1] = d
    return d
end
entry(1, 'flip'); entry(2, 'flip', { strategy = 'median' }); entry(3, 'vendor'); entry(5, 'disenchant')
entry(6, 'flip', { transfer = true })
entry(4, 'shop')
addItem(7, 'Item 7', 500, 'commodity')
UI.common.transferOffers = function()
    return { { key = 'c:6', name = 'Item 6', qty = 2, cost = 100, sell = 600, profit = 400 } }
end
F.Bids.current = function()
    return { { key = 'c:7', id = 7, kind = 'commodity', route = 'vendor', count = 1, bid = 100, value = 500, exit = 500 } }
end
F.Bids.figures = function() return { qty = 1, cost = 100, exit = 500, profit = 400, route = 'vendor' } end
F.Engine.changed()
local function shown()
    local out, n = {}, 0
    for _, d in ipairs(UI.dealsForView('all')) do
        local route = d.info or D.routeOf(d)
        assert(not out[route], route .. ' twice')
        out[route], n = d, n + 1
    end
    return out, n
end
'''


class StrategyTests(unittest.TestCase):
    def test_seven_switches_in_order_each_hide_their_rows_only_in_all(self):
        run(ROUTES + r'''
        local names = {}
        for i, strategy in ipairs(R.STRATEGIES) do names[i] = strategy[2] end
        assert(table.concat(names, '|') == 'Resale|Market reset|Bids|To vendor|Between houses|Shopping list|Disenchant')
        UI.show('settings')
        local rows, n = shown()
        assert(n == 7, n)
        for _, strategy in ipairs(R.STRATEGIES) do assert(rows[strategy[3]], strategy[3]) end
        assert(UI.strategyCount:GetText() == '7 of 7 shown · Deals · 1 · All', UI.strategyCount:GetText())
        for _, strategy in ipairs(R.STRATEGIES) do
            local b = UI.strategySwitches[strategy[1]]
            b:SetChecked(false); b:Click()
            assert(s[strategy[1]] == false and UI.strategyCount:GetText():find('6 of 7 shown', 1, true))
            local left = shown()
            assert(not left[strategy[3]], strategy[3] .. ' is still in All')
            b:SetChecked(true); b:Click()
        end
        for _, strategy in ipairs(R.STRATEGIES) do s[strategy[1]] = false end
        assert(select(2, shown()) == 0 and #UI.dealsForView('flip') > 0 and #UI.dealsForView('vendor') > 0)
        UI.show('deals:all')
        assert(UI.dealTable.empty:GetText():find('Every strategy is off', 1, true), UI.dealTable.empty:GetText())
        ''')

    def test_a_trip_lot_is_listed_once(self):
        run(ROUTES + r'''
        local function rowsOf(key)
            local out = {}
            for _, d in ipairs(UI.dealsForView('all')) do
                if d.key == key or d.itemKey == key then out[#out + 1] = d.info or d.mode end
            end
            return table.concat(out, ' ')
        end
        assert(rowsOf('c:6') == 'transfer', rowsOf('c:6'))
        s.allTransfer = false
        assert(rowsOf('c:6') == '', rowsOf('c:6'))''')

    def test_rows_of_other_pages_are_never_bought_or_checked_from_all(self):
        for build in (runtime, classic):
            with self.subTest(window=build.__name__):
                build().execute(ROUTES + r'''UI.show('deals:all')
                UI.refresh()
                local _, keys = UI.statusTargets()
                for _, key in ipairs(keys) do assert(not key:find('^info:') and key ~= 'c:6', key) end
                for route, page in pairs({ bids = 'bids', transfer = 'transfer' }) do
                    UI.show('deals:all')
                    local row = assert(shown()[route], route)
                    UI.selected = nil
                    UI.common.openInfo(row)
                    assert(UI.section == page or UI.menuId == page, tostring(UI.section) .. ' for ' .. route)
                    assert(not UI.selected or not UI.selected:find('^info:'))
                end
                assert(not F.Trade.op and not lastCall('StartCommoditiesPurchase') and not lastCall('PlaceBid'))''')

    def test_the_filters_of_all_hold_every_kind_of_row(self):
        run(ROUTES + r'''s.allReadyOnly = true
        for _, d in ipairs(UI.dealsForView('all')) do assert(not d.info and d.verified) end
        s.allReadyOnly = false
        money = 1000000
        s.allMaxGold = .005 -- 50 copper
        assert(select(2, shown()) == 0, 'every row costs more')
        R.apply(s, { allMaxGold = .001 }, { allMaxGold = 'percent' })
        assert(select(2, shown()) == 7, 'a tenth of a percent of 100g is 10s')
        R.apply(s, { allMaxGold = 0 }, { allMaxGold = 'exact' })
        s.allMinSaleChance = .8
        local rows = shown()
        assert(not rows.flip and not rows.median, 'a market reset is a resale too')
        assert(not rows.transfer, 'the goods of a trip have to sell at the other house')
        assert(rows.bids and rows.vendor, 'a merchant always pays')
        F.Deals.houseSales = function() return 2, .9, false end
        F.Engine.changed()
        assert(shown().transfer, 'likely to sell there')
        s.allMinSaleChance = 0
        s.minProfit, s.profileLimits = 500, true
        rows = shown()
        assert(not rows.flip and not rows.bids and rows.vendor and rows.shop, 'the profile limits')''')

    def test_crafts_and_levelling_steps_stay_on_their_own_pages(self):
        for build in (runtime, classic):
            with self.subTest(window=build.__name__):
                build().execute(ROUTES + r'''local asked = 0
                F.Crafting.profits = function() asked = asked + 1 return {} end
                UI.levelling = UI.levelling or {}
                UI.levelling.plan = { steps = { { kind = 'craft', spell = 99, crafts = 3, costPerCraft = 50 } } }
                F.Engine.changed()
                UI.show('deals:all')
                UI.refresh()
                for _, d in ipairs(UI.dealsForView('all')) do assert(d.info ~= 'craft' and d.info ~= 'level') end
                assert(asked == 0, 'All no longer prices recipes')
                assert(R.OPTIONS.allCraft == nil and F.Data.DEFAULTS.allCraft == nil)
                assert(F.Data.PRESETS.allDeals.allCraft == nil and F.Data.PRESETS.allDeals.allLevel == nil)''')

    def test_all_lists_the_trips_the_between_houses_tab_counts(self):
        for build in (runtime, classic):
            with self.subTest(window=build.__name__):
                build().execute(SETUP + TWO_HOUSES + r'''
                local R, s = F.Rules, F.db.settings
                s.profileLimits, s.allMinSaleChance, s.allMaxGold = false, 0, 0
                money = 100000
                local markets = F.db.markets
                markets[home] = markets[home] or { history = {} }
                markets[neutral] = markets[neutral] or { history = {} }
                markets[home].history['c:100'], markets[neutral].history['c:100'] = {}, {}
                F.Engine.changed()
                local function trips()
                    local out = {}
                    for _, d in ipairs(UI.dealsForView('all')) do
                        if d.info == 'transfer' then out[#out + 1] = d end
                    end
                    return out
                end
                if not UI.classic then assert(UI.transferCount() == 1, 'the tab counts ' .. tostring(UI.transferCount())) end
                local rows = trips()
                assert(#rows == 1 and rows[1].itemKey == 'c:100' and rows[1].profit > 0, #rows)
                assert(rows[1].cost == rows[1].qty * 100 and rows[1].exit == 260)
                s.allTransfer = false
                assert(#trips() == 0)
                s.allTransfer, s.allMaxGold = true, .01
                assert(#trips() == 0, 'the cost cap holds for trips')
                s.allMaxGold = 0
                -- Under way it is the same row until its lots are bought.
                assert(F.Transfer.start('out'))
                assert(#trips() == 1)
                local e = F.Transfer.trip().items['c:100']
                e.bought = e.qty
                F.Engine.changed()
                assert(#trips() == 0, 'nothing is left to buy')''')

    def test_all_says_how_many_rows_its_filters_hide(self):
        for build in (runtime, classic):
            with self.subTest(window=build.__name__):
                build().execute(ROUTES + r'''money = 1000000
                UI.show('deals:all')
                local text, first
                local set = UI.dealBox.set
                UI.dealBox.set = function(lines, key)
                    text, first = table.concat(lines, ' '), lines[1]
                    return set(lines, key)
                end
                UI.refresh()
                assert(not text:find('Hidden', 1, true), text)
                s.allMinSaleChance = .6
                F.Engine.changed() UI.refresh()
                assert(text:find('Hidden by the filters: 3 below Minimum sale chance 60%', 1, true), text)
                -- The Modern window shows one line of the box and a count that stays with a deal selected.
                if not UI.classic then
                    assert(first:find('Hidden by the filters', 1, true), first)
                    assert(UI.kpis.tiles[1].sub:GetText():find('3 hidden', 1, true), UI.kpis.tiles[1].sub:GetText())
                end
                R.apply(s, { allMaxGold = .005 }, { allMaxGold = 'exact' })
                F.Engine.changed() UI.refresh()
                local why = UI.dealTable.empty:GetText()
                assert(why:find('over Maximum deal cost', 1, true), why)''')

    def test_the_review_button_finds_the_first_review_behind_other_rows(self):
        run(ROUTES + r'''for i = #D.list, 1, -1 do D.list[i] = nil end
        F.Scan.last = F.Scan.last or { at = now, scope = F.Engine.scope(), stats = {}, total = 1 }
        F.Scan.last.scope = F.Engine.scope()
        F.Scan.last.reviews = { flip = {}, disenchant = {}, vendor = { ['c:3'] = { key = 'c:3', id = 3, mode = 'vendor',
            review = 'total', qty = 1, cost = 100, profit = 50, exit = 300, kind = 'commodity', link = link(3) } } }
        F.Engine.changed()
        UI.show('deals:all')
        UI.refresh()
        assert(UI.dealSorted[1].info and UI.onlyReviews, 'a row of another page stands first')
        assert(UI.buyButton:GetText() == 'Review the first deal' and UI.buyButton:IsEnabled(), UI.buyButton:GetText())
        UI.buyButton:Click()
        assert(UI.selected == 'c:3' and not F.Trade.op, tostring(UI.selected))''')

    def test_a_strategy_switched_off_drops_the_selected_deal(self):
        run(ROUTES + r'''UI.show('deals:all')
        UI.selectDeal('c:3', true)
        s.allVendor = false
        UI.refresh()
        for _, d in ipairs(UI.dealSorted) do assert(d.key ~= 'c:3') end
        local _, keys = UI.statusTargets()
        for _, key in ipairs(keys) do assert(key ~= 'c:3') end''')


class HeaderAndWordsTests(unittest.TestCase):
    def test_the_active_tab_has_white_text_and_a_line_of_two_screen_pixels(self):
        run(RULES + r'''UI.show('deals:all')
        -- The design's own picture of the open tab stands only at one size: everywhere else it is drawn.
        UI.theme.filteredArt = function() return false end
        local line
        local rect = UI.theme.rect
        UI.theme.rect = function(parent, layer, ...)
            local made = rect(parent, layer, ...)
            if layer == 'ARTWORK' then line = made end
            return made
        end
        local tab = UI.win.headerTab(UI.frame, 'sell', 'Sell', function() end)
        local tall, color
        function line:SetHeight(h) tall = h end
        function tab.label:SetTextColor(...) color = { ... } end
        for _, ratio in ipairs({ 1, 1.25, .8 }) do
            UI.theme.pixelRatio = function() return ratio end
            tab:select(true)
            assert(near(tall, 2 / ratio), ratio .. ': ' .. tostring(tall))
            assert(line:IsShown())
            for i = 1, 3 do assert(near(color[i], UI.theme.rgb.white[i]), 'the design\'s white') end
            tab:select(false)
            assert(not line:IsShown())
        end''')

    def test_every_word_of_settings_has_ukrainian(self):
        lua = runtime(False)
        lua.execute(r'''
        local F = ForeverFlip
        F.UI.ensurePage('settings')
        F.Locale.apply('uk')
        missing = {}
        local text = F.Locale.text
        local function check(value)
            if type(value) == 'string' and #value > 0 and text(value) == value then missing[#missing + 1] = value end
        end
        for _, f in pairs(F.Rules.FIELDS) do check(f.label); check(f.percent.hint); check(f.exact.hint) end
        for _, strategy in ipairs(F.Rules.STRATEGIES) do check(strategy[2]) end
        local Form = F.UI.common.form
        for _, words in pairs(Form.SWITCHES) do for i = 1, 3 do check(words[i]) end end
        for _, body in pairs(Form.HELP) do check(body) end
        for _, p in pairs(Form.PRESETS) do check(p.about); check(p.risk); check(p.why) end
        for _, name in pairs(F.UI.PRESET_LABELS) do check(name) end
        for _, info in pairs(F.UI.common.INFO) do check(info.label); check(info.tip) end
        check('Exclusive'); check(Form.EXCLUSIVE_TIP)
        for _, words in ipairs(Form.BID_TIME) do check(words) end
        for _, item in ipairs(Form.BID_TIMES) do check(item[1]) end
        check(Form.STRATEGY_TIP); check(Form.STRATEGY_NOTE); check(Form.RESET_SETTINGS_TIP)
        missing = table.concat(missing, '\n')''')
        self.assertEqual(lua.globals().missing, '')

    def test_the_rules_file_never_runs_text(self):
        source = (ADDON / 'Core' / 'Rules.lua').read_text(encoding='utf-8')
        self.assertIsNone(re.search(r'\b(loadstring|RunScript|setfenv|load)\s*\(', source))


if __name__ == '__main__':
    unittest.main()
