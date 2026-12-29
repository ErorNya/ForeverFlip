"""What the sniper leaves out: the price of a unit and the units on sale (Settings, Scanning) and the kinds of items (Buying)."""
import unittest

from test_addon import SETUP, run
from test_classic_ui import classic, clean

LIMITS = '''local F = ForeverFlip
local S, R, s = F.Sniper, F.Rules, F.db.settings
S.threshold = function() return 100000 end
local CLASS = { [11] = 7, [12] = 0, [13] = 9, [14] = 1, [15] = 2, [16] = 7 }
F.Compat.itemClass = function(id) return CLASS[id], 0, '', true end
for id in pairs(CLASS) do addItem(id, 'Item ' .. id, 5, 'commodity') end
local function judge(id, price, qty)
    S.judged, S.candidates = {}, {}
    return S.judge('c:' .. id, id, price, {}, false, { qty = qty })
end
'''


class SniperLimitTests(unittest.TestCase):
    def test_the_price_of_a_unit_stays_in_the_range(self):
        run(SETUP + LIMITS + '''assert(judge(11, 5, 1), 'no limits: everything is looked at')
        R.apply(s, { sniperMinPrice = 100, sniperMaxPrice = 500 }, { sniperMinPrice = 'exact', sniperMaxPrice = 'exact' })
        assert(not judge(11, 99, 9) and judge(11, 100, 9) and judge(11, 500, 9) and not judge(11, 501, 9))
        F.Engine.wallet = function() return 1000 end
        R.apply(s, { sniperMaxPrice = .2, sniperMinPrice = 0 }, { sniperMaxPrice = 'percent', sniperMinPrice = 'exact' })
        assert(judge(11, 200, 9) and not judge(11, 201, 9), 'a share of the wallet')
        assert(F.Shopping.add('c:11', 100000, 5, 'Item 11'))
        assert(judge(11, 9000, 9), 'the shopping list has its own price')''')

    def test_units_count_for_goods_that_stack(self):
        run(SETUP + LIMITS + '''R.apply(s, { sniperMinUnits = 20 }, { sniperMinUnits = 'exact' })
        assert(not judge(11, 50, 19) and judge(11, 50, 20))
        assert(judge(11, 50, nil), 'the number is not known: it is looked at')
        S.judged = {}
        assert(S.judge('i:15', 15, 50, {}, false, { qty = 1 }), 'gear is sold one by one')
        F.Util.itemInfo = function() return 'x', nil, 1, 1, 1, '', '', 40 end
        R.apply(s, { sniperMinUnits = .25 }, { sniperMinUnits = 'percent' })
        assert(not judge(11, 50, 9) and judge(11, 50, 10), 'a quarter of a stack of 40')''')

    def test_each_kind_can_be_left_out(self):
        run(SETUP + LIMITS + '''for id, key in pairs({ [11] = 'sniperNoMaterials', [12] = 'sniperNoConsumables',
                [13] = 'sniperNoRecipes', [14] = 'sniperNoOther' }) do
            assert(judge(id, 50, 9), key)
            s[key] = true
            assert(not judge(id, 50, 9), key .. ' is off')
            for other in pairs(CLASS) do
                if CLASS[other] ~= CLASS[id] then assert(judge(other, 50, 9), key .. ' took ' .. other) end
            end
            s[key] = false
        end
        s.sniperNoOther = true
        assert(judge(15, 50, 9), 'weapons and armor have their own switch')''')

    def test_a_limit_drops_what_waits_for_its_check(self):
        run(SETUP + LIMITS + '''assert(judge(11, 50, 9) and #S.candidates == 1)
        S.judge('c:12', 12, 900, {}, false, { qty = 9 })
        R.apply(s, { sniperMaxPrice = 500 }, { sniperMaxPrice = 'exact' })
        S.dropSkipped()
        assert(#S.candidates == 1 and S.candidates[1].key == 'c:11', #S.candidates)
        s.sniperNoMaterials = true; S.dropSkipped()
        assert(#S.candidates == 0)''')

    def test_the_page_saves_them_in_both_windows(self):
        code = '''local F, UI = ForeverFlip, ForeverFlip.UI
        UI.show('settings:sniper') -- the page they had before
        assert(UI.settingsTab == 'scan' and not UI.settingFrames.sniper and UI.settingsBar:IsShown())
        local box = UI.common.form.byKey
        assert(box.sniperMinPrice:IsVisible() and box.sniperMaxPrice:IsVisible() and box.sniperMinUnits:IsVisible())
        box.sniperMaxPrice:SetText('2g'); box.sniperMinUnits:SetText('20')
        UI.saveButton:Click()
        assert(F.db.settings.sniperMaxPrice == 20000 and F.db.settings.sniperMinUnits == 20)
        UI.show('settings')
        local found = {}
        for _, b in ipairs(UI.settingFrames.general.optionBoxes) do found[b.setting] = b end
        for _, key in ipairs({'sniperNoGear', 'sniperNoMaterials', 'sniperNoConsumables', 'sniperNoRecipes', 'sniperNoOther'}) do
            assert(found[key] and found[key]:IsVisible(), key)
            found[key]:SetChecked(true); found[key]:Click()
            assert(F.db.settings[key] == true, key)
        end
        local pack = F.Rules.import(UI.common.form.package and UI.common.form.package() or F.Rules.export(F.db.settings))
        assert(pack and pack.settings.sniperNoRecipes == true, 'the settings package carries them')'''
        run(SETUP + code)
        classic().execute(code)


# The deals and reviews a full scan would leave: a sword to resell, a robe that also disenchants, an axe,
# cloth, and reviews of a shield and of scrap to disenchant.
DEALS = '''local F, UI, D, s = ForeverFlip, ForeverFlip.UI, ForeverFlip.Deals, ForeverFlip.db.settings
s.allReadyOnly, s.allHideWeak, s.profileLimits, s.allMinSaleChance, s.allMaxGold = false, false, false, 0, 0
s.allFlip, s.allVendor, s.allDisenchant, s.disenchantKnown = true, true, true, false
money = 1000000
local CLASS = { [21] = 2, [22] = 4, [23] = 7, [24] = 4, [25] = 4, [26] = 2 }
F.Compat.itemClass = function(id) return CLASS[id], 0, '', true end
F.Disenchant.active = function() return true end
for id, class in pairs(CLASS) do addItem(id, 'Item ' .. id, 100, class == 7 and 'commodity' or 'gear') end
local function deal(key, id, mode, profit, more)
    local d = { key = key, id = id, mode = mode, qty = 1, cost = 100, profit = profit,
        roi = profit / 100, exit = 100 + profit, kind = key:sub(1, 1) == 'c' and 'commodity' or 'gear', risk = 0,
        verified = now, lots = { { unit = 100, qty = 1, auctionID = id } } }
    for k, v in pairs(more or {}) do d[k] = v end
    return d
end
local SWORD, ROBE, CLOTH, SHIELD = 'g:21:item 21', 'g:22:item 22', 'c:23', 'g:24:item 24'
local SCRAP, AXE = 'g:25:item 25', 'i:26'
D.replace({
    deal(SWORD, 21, 'vendor', 900),
    deal(ROBE, 22, 'flip', 800, { others = { deal(ROBE, 22, 'disenchant', 300) } }),
    deal(AXE, 26, 'vendor', 700),
    deal(CLOTH, 23, 'vendor', 50),
}, F.Engine.scope())
F.Scan.last = { at = now, scope = F.Engine.scope(), total = 1, read = 1, skipped = 0, own = 0,
    stats = { items = 1, vendorKnown = 1, belowVendor = 1, collecting = 0 }, reviews = {
    vendor = { [SHIELD] = deal(SHIELD, 24, 'vendor', 20, { review = true }) }, flip = {},
    disenchant = { [SCRAP] = deal(SCRAP, 25, 'disenchant', 10, { review = true }) } } }
local ALL = table.concat({ CLOTH, SWORD, ROBE, SHIELD, SCRAP, AXE }, ' ')
local function on(filter)
    local keys = {}
    for _, d in ipairs(UI.dealsForView(filter)) do keys[#keys + 1] = d.key end
    table.sort(keys)
    return table.concat(keys, ' ')
end
'''


class KindsInDealsTests(unittest.TestCase):
    """A player skipped weapons and armor and still had them in Deals > All: only the sniper obeyed the switch."""

    def test_a_kind_switched_off_leaves_all_and_the_strategy_pages(self):
        run(SETUP + DEALS + '''assert(on('all') == ALL, on('all'))
        assert(UI.dealCount('all') == 6)
        UI.optionSet('sniperNoGear', true)
        assert(on('all') == CLOTH, on('all'))
        assert(on('vendor') == CLOTH, on('vendor'))
        assert(on('flip') == '', on('flip'))
        assert(UI.dealCount('all') == 1 and UI.dealCount('vendor') == 1 and UI.dealCount('flip') == 0)
        assert(F.DealAll.countRoutes().vendor == 1 and F.DealAll.countRoutes().flip == nil)
        assert(D.appendReviews('all') == 0 and D.appendReviews('vendor') == 0)
        UI.optionSet('sniperNoGear', false)
        assert(on('all') == ALL, 'all of them back, without a scan')''')

    def test_the_disenchant_page_keeps_its_gear(self):
        run(SETUP + DEALS + '''UI.optionSet('sniperNoGear', true)
        assert(on('disenchant') == ROBE .. ' ' .. SCRAP, on('disenchant'))
        assert(UI.dealCount('disenchant') == 2)
        local counts = {}
        UI.dealsForView('all', nil, nil, counts)
        assert(counts.disenchant == 1 and counts.vendor == 0, 'the tabs count what their pages list')''')

    def test_what_is_on_the_shopping_list_stays(self):
        run(SETUP + DEALS + '''UI.optionSet('sniperNoGear', true)
        assert(F.Shopping.add(SWORD, 50, 1, 'Item 21'))
        assert(on('all') == CLOTH .. ' ' .. SWORD, on('all'))''')

    def test_another_kind_leaves_gear_alone(self):
        run(SETUP + DEALS + '''UI.optionSet('sniperNoMaterials', true)
        assert(on('vendor') == table.concat({ SWORD, SHIELD, AXE }, ' '), on('vendor'))''')

    def test_nothing_that_buys_or_checks_takes_a_skipped_item(self):
        run(SETUP + DEALS + '''F.Trade.overLimit = function() return false end
        assert(D.best('vendor').key == SWORD and #F.Trade.runTargets() == 3)
        UI.optionSet('sniperNoGear', true)
        assert(D.best('vendor').key == CLOTH, D.best('vendor').key)
        assert(D.best('disenchant').key == ROBE, 'its page still has it')
        local run = F.Trade.runTargets()
        assert(#run == 1 and run[1].key == CLOTH, #run)
        for _, d in ipairs(F.Advisor.fastDeals(9)) do assert(d.deal.key == CLOTH, d.deal.key) end
        assert(select(2, D.progress()) == 1)
        UI.optionSet('sniperNoMaterials', true)
        assert(D.best('vendor') == nil and #F.Trade.runTargets() == 0)''')

    def test_the_bids_of_a_skipped_kind_leave_all(self):
        run(SETUP + DEALS + '''s.allBids = true
        F.Bids.current = function() return { { key = SHIELD, id = 24 }, { key = CLOTH, id = 23 } } end
        F.Bids.figures = function() return { qty = 1, cost = 10, exit = 100, profit = 90, route = 'vendor' } end
        F.Engine.changed()
        local before = #F.DealAll.info(UI.common.allView(), now)
        UI.optionSet('sniperNoGear', true)
        local left = F.DealAll.info(UI.common.allView(), now)
        assert(before == 2 and #left == 1 and left[1].itemKey == CLOTH, before .. ' ' .. #left)''')

    def test_both_windows_say_which_setting_hides_them(self):
        code = DEALS + '''UI.optionSet('sniperNoGear', true)
        local counts = {}
        UI.dealsForView('all', nil, nil, counts)
        local note = UI.common.hiddenNote(counts.hidden)
        assert(note == 'Of the kinds you skip in Settings > Buying: 3 deals, not listed.', tostring(note))
        UI.show('deals:all'); UI.refresh()'''
        run(SETUP + code)
        lua = classic()
        lua.execute(code)
        clean(lua)

    def test_lists_without_a_page_leave_them_out(self):
        run(SETUP + DEALS + '''UI.optionSet('sniperNoGear', true)
        local shown = D.shown()
        assert(#shown == 1 and shown[1].key == CLOTH, #shown)
        s.sniperNoGear = false
        assert(D.shown() == D.list, 'no copy when nothing is skipped')''')


class IgnoredTests(unittest.TestCase):
    def test_an_item_ignored_after_the_sniper_saw_it_is_not_checked(self):
        run(SETUP + '''local F = ForeverFlip
        local D, Sh, S = F.Deals, F.Shopping, F.Sniper
        D.replace({}, F.Engine.scope()); enableBrowse(); F.db.settings.sniper = true
        assert(Sh.add('c:10', 90, 15, 'Linen Cloth'))
        assert(S.judge('c:10', 10, 60, {}))
        Sh.block('c:10', 'Linen Cloth')
        assert(not D.snipe() and not D.search, 'its candidate left with it')''')


if __name__ == '__main__':
    unittest.main()
