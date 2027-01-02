"""The chance that a disenchant deal brings less than it costs: worked out from each result an item can
give, shown before the purchase, and held under a limit of the player's own."""

import itertools
import unittest

from test_addon import SETUP, run
from test_classic_ui import classic, clean
from test_crafting import DE

# Item 40 is green armor of item level 10: 1 or 2 Strange Dust in 80 of 100, else 1 or 2 Lesser Magic
# Essence. After the 5% cut a dust brings 9500 and an essence 38000, so the average is 22800.
GEAR = '''
local F, UI = ForeverFlip, ForeverFlip.UI
local DE = F.Disenchant
local info, gear = F.Util.itemInfo, { [40] = { 2, 10, 4 } }
F.Util.itemInfo = function(id)
    local g = gear[id]
    if g then return 'Gear ' .. id, nil, g[1], g[2], 1, '', '', 1, '', 0, 100, g[3], 0, 1, g[4] end
    return info(id)
end
local h = F.Data.market(F.db, F.Engine.scope()).history
local function price(id, p) h['c:' .. id] = { scan = { market = p, at = now } } end
price(10940, 10000); price(10938, 40000)
local function near(got, want, what)
    assert(got and math.abs(got - want) < 1e-6, (what or '') .. ' ' .. tostring(got) .. ' for ' .. want)
end
local function lots(...)
    local out = {}
    for i, unit in ipairs({ ... }) do out[i] = { unit = unit, qty = 1, auctionID = i } end
    return out
end
'''
LOSS = SETUP + GEAR

LEARN = '''
local loot = {}
function GetNumLootItems() return #loot end
function GetLootSlotLink(i) return '|Hitem:' .. loot[i][1] .. ':|h[x]|h' end
function GetLootSlotInfo(i) return 0, 'x', loot[i][2] end
bags[0] = { [1] = { itemID = 40, stackCount = 1, isLocked = true } }
local function disenchant(...)
    loot = { ... }
    DE.onCast('UNIT_SPELLCAST_START', 'player', nil, DE.SPELL)
    DE.onCast('UNIT_SPELLCAST_SUCCEEDED', 'player', nil, DE.SPELL)
    assert(DE.onLoot())
end
'''


class ChanceTests(unittest.TestCase):
    def test_one_item_loses_on_the_results_worth_less_than_its_price(self):
        run(LOSS + '''
        near(DE.lossChance(40, 1, 9000), 0, 'under the poorest result')
        near(DE.lossChance(40, 1, 9500), 0, 'money back is no loss')
        near(DE.lossChance(40, 1, 15000), 0.4, 'one dust')
        near(DE.lossChance(40, 1, 20000), 0.8, 'one or two dust')
        near(DE.lossChance(40, 1, 100000), 1, 'over the best result')''')

    def test_several_items_are_judged_by_what_they_bring_together(self):
        # Under 30000: two single dust (16 of 100), and one dust with two (32 of 100).
        run(LOSS + "near(DE.lossChance(40, 2, 30000), 0.48)")

    def test_an_epic_gives_two_to_four_shards_evenly(self):
        run(LOSS + '''gear[41] = { 4, 42, 4 }; price(11177, 10000)
        near(DE.lossChance(41, 1, 20000), 1 / 3, 'two shards of two, three or four')''')

    def test_a_blue_gives_one_shard(self):
        run(LOSS + '''gear[41] = { 3, 21, 2 }; price(10978, 10000)
        near(DE.lossChance(41, 1, 9400), 0)
        near(DE.lossChance(41, 1, 9600), 1)''')

    def test_a_low_blue_is_worth_nothing_until_you_have_seen_what_it_gives(self):
        # The game keeps blue items up to level 15 and from 16 to 20 in groups of their own, and the
        # shard of Classic is not confirmed for them on WoW Forever: valued at it, a player overpays.
        for level, kind in ((8, 4), (15, 2), (16, 4), (20, 2)):
            with self.subTest(level=level, kind=kind):
                run(LOSS + LEARN + f'''gear[40] = {{ 3, {level}, {kind} }}; price(10978, 90000)
                assert(DE.value(40) == nil and DE.lossChance(40, 1, 5000) == nil, 'not known')
                for i = 1, DE.LEARN - 1 do disenchant({{ 10940, 2 }}) end
                assert(DE.value(40) == nil, 'too few to go by')
                disenchant({{ 10940, 2 }})
                near(DE.value(40), 19000, 'two Strange Dust each time, after the cut')
                near(DE.lossChance(40, 1, 19100), 1)
                assert(DE.value(41) == nil)''')

    def test_a_rare_shard_without_a_price_counts_as_nothing_like_in_the_value(self):
        run(LOSS + '''gear[41] = { 2, 20, 4 }; price(10939, 40000)
        near(DE.lossChance(41, 1, 5000), 0.05)''')

    def test_no_chance_without_the_price_of_a_common_material_or_the_item(self):
        run(LOSS + '''assert(DE.lossChance(999, 1, 5000) == nil, 'an item the game has not read')
        gear[41] = { 2, 33, 4 }
        assert(DE.value(41) == nil and DE.lossChance(41, 1, 5000) == nil, 'soul dust has no price')''')

    def test_a_large_deal_is_counted_exactly_and_a_huge_one_never_too_low(self):
        for qty, each in ((9, 21000), (12, 20000), (20, 22000), (30, 19000)):
            sums = {0: 1.0}
            for _ in range(qty):
                step = {}
                for (total, chance), (money, share) in itertools.product(
                        sums.items(), ((9500, .4), (19000, .4), (38000, .1), (76000, .1))):
                    step[total + money] = step.get(total + money, 0) + chance * share
                sums = step
            exact = sum(chance for total, chance in sums.items() if total < qty * each)
            got = run(LOSS + f"return DE.lossChance(40, {qty}, {qty * each})")
            with self.subTest(qty=qty, each=each):
                self.assertGreater(got, exact - 1e-9)
                self.assertLess(got, exact + (0.06 if qty > 20 else 1e-6))


class RetailTests(unittest.TestCase):
    RETAIL = "GetBuildInfo = function() return '12.0.1', '1', 'Nov 1 2026', 120001 end\n" + LOSS

    def test_a_midnight_blue_gives_one_shard_of_either_rank(self):
        run(self.RETAIL + '''gear[41] = { 3, 220, 2, 11 }; price(243602, 10000); price(243603, 20000)
        near(DE.lossChance(41, 1, 12000), 0.7)''')

    def test_a_midnight_green_has_no_chance_until_enough_of_your_own(self):
        # The logs say about two dust on average, never how often one or three.
        run(self.RETAIL + LEARN + '''gear[40] = { 2, 197, 4, 11 }; price(243599, 10000); price(243600, 20000)
        assert(DE.value(40) and DE.lossChance(40, 1, 12000) == nil)
        for i = 1, DE.LEARN do disenchant({ 243599, i <= 6 and 1 or 2 }) end
        near(DE.lossChance(40, 1, 12000), 6 / DE.LEARN)''')


class OwnResultTests(unittest.TestCase):
    def test_your_own_results_are_mixed_with_the_table(self):
        run(LOSS + LEARN + '''for _ = 1, 20 do disenchant({ 10940, 1 }) end
        local seen = F.db.deSeen['2:a:15']
        assert(seen.n == 20 and seen[10940] == 20 and seen.got['10940:1'] == 20, 'each result by its amount')
        near(DE.lossChance(40, 1, 15000), (20 + 20 * 0.4) / 40)''')

    def test_two_materials_of_one_disenchant_are_one_result(self):
        run(LOSS + LEARN + '''disenchant({ 10940, 1 }, { 10938, 1 })
        assert(F.db.deSeen['2:a:15'].got['10938:1+10940:1'] == 1)
        near(DE.lossChance(40, 1, 15000), 20 * 0.4 / 21, 'that one paid')''')

    def test_a_material_the_item_is_not_known_to_give_is_shown_and_changes_no_value(self):
        # An Arcane Salvager nearby adds one, and nothing in the loot tells which piece was the bonus.
        run(LOSS + LEARN + '''local before = DE.value(40)
        price(11083, 900000)
        printed, F.Log.say = {}, function(text) printed[#printed + 1] = text end
        disenchant({ 10940, 1 }, { 11083, 2 })
        local seen = F.db.deSeen['2:a:15']
        assert(DE.value(40) == before and seen.n == 0 and not seen.got, 'nothing learned')
        assert(seen.odd['10940:1+11083:2'] == 1, 'but kept for later')
        assert(#printed == 1 and printed[1]:find('Gear 40', 1, true) and printed[1]:find('x2', 1, true), printed[1])
        disenchant({ 10940, 1 })
        assert(#printed == 1 and seen.n == 1 and seen.got['10940:1'] == 1)''')

    def test_such_a_material_still_carries_the_cost_of_the_item(self):
        run(LOSS + LEARN + '''local key, keyFor, booked = 'g:40', F.AH.keyFor, nil
        F.AH.keyFor = function(id, link) return id == 40 and key or keyFor(id, link) end
        F.Data.convert = function(_, _, from, to) booked = { from = from, to = to } end
        F.Engine.char().positions[key] = { qty = 1, cost = 500, mode = 'disenchant' }
        F.Log.say = function() end
        disenchant({ 10940, 1 }, { 11083, 2 })
        run(F.Crafting.KIND_WAIT + 1) -- the game never says what kind of item the two are
        assert(booked and booked.from[1].key == key and #booked.to == 2)
        assert(booked.to[1].key == 'c:10940' and booked.to[2].key == 'c:11083', tostring(booked.to[1].key))''')

    def test_a_material_still_loading_gets_its_share_of_the_cost(self):
        run(LOSS + '''local c = F.Engine.char()
        for id = 10, 14 do addItem(id, 'Item ' .. id, 1, 'commodity') end
        F.Data.addPosition(c, 'c:10', 'Item', 1, 1000, 'disenchant', nil, now)
        items[14].cached = false
        DE.chain({ id = 10, link = link(10) }, { [13] = 1, [14] = 1 })
        assert(c.positions['c:10'], 'booked only when both are known')
        items[14].cached = true
        fire('ITEM_KEY_ITEM_INFO_RECEIVED', 14); run(2)
        assert(not c.positions['c:10'] and c.positions['c:13'] and c.positions['c:14'], 'both are stock')
        assert(c.positions['c:13'].cost + c.positions['c:14'].cost == 1000)''')

    def test_a_logout_books_what_still_waits(self):
        run(LOSS + '''local c = F.Engine.char()
        for id = 10, 14 do addItem(id, 'Item ' .. id, 1, 'commodity') end
        F.Data.addPosition(c, 'c:10', 'Item', 1, 1000, 'disenchant', nil, now)
        items[14].cached = false
        DE.chain({ id = 10, link = link(10) }, { [13] = 1, [14] = 1 })
        fire('PLAYER_LOGOUT')
        assert(not c.positions['c:10'] and c.positions['c:14'].cost + c.positions['c:13'].cost == 1000)''')

    def test_retail_learns_every_material(self):
        run(RetailTests.RETAIL + LEARN + '''gear[40] = { 2, 197, 4, 11 }
        disenchant({ 243599, 1 }, { 999001, 1 })
        assert(F.db.deSeen['x11:2:a'].n == 1 and F.db.deSeen['x11:2:a'][999001] == 1)''')

    def test_results_saved_before_amounts_were_kept_leave_the_table(self):
        run(LOSS + '''F.db.deSeen['2:a:15'] = { n = 40, [10940] = 80 }
        near(DE.lossChance(40, 1, 15000), 0.4)''')


class LimitTests(unittest.TestCase):
    def test_no_limit_by_default(self):
        run(LOSS + '''assert(F.db.settings.disenchantMaxLoss == 1)
        local d = assert(DE.evaluate(lots(9000, 18000), 40, 1e9))
        assert(d.qty == 2 and d.cost == 27000)''')

    def test_a_riskier_item_is_left_for_review(self):
        run(LOSS + '''F.db.settings.disenchantMaxLoss = 0.3
        local d, review = DE.evaluate(lots(15000), 40, 1e9)
        assert(not d and review.review == 'loss' and review.qty == 1 and review.cost == 15000)
        F.db.settings.disenchantMaxLoss = 0.4
        assert(DE.evaluate(lots(15000), 40, 1e9), 'the limit itself is allowed')''')

    def test_a_deal_stops_before_the_lot_that_breaks_the_limit(self):
        # Both together lose in 16 of 100: two single dust bring 19000 for 27000.
        run(LOSS + '''F.db.settings.disenchantMaxLoss = 0.1
        local d = assert(DE.evaluate(lots(9000, 18000), 40, 1e9))
        assert(d.qty == 1 and d.cost == 9000 and #d.lots == 1)
        F.db.settings.disenchantMaxLoss = 0.2
        assert(DE.evaluate(lots(9000, 18000), 40, 1e9).qty == 2)''')

    def test_a_listed_deal_is_held_back_once_the_limit_is_lowered(self):
        run(LOSS + '''local s = F.db.settings
        local d = assert(DE.evaluate(lots(15000), 40, 1e9)); d.id = 40
        assert(F.Deals.meetsLimits(d, F.Market.thresholds(s)))
        s.disenchantMaxLoss = 0.3
        assert(not F.Deals.meetsLimits(d, F.Market.thresholds(s)))''')

    def test_an_unknown_chance_is_not_held_back(self):
        run(RetailTests.RETAIL + '''F.db.settings.disenchantMaxLoss = 0.1
        gear[40] = { 2, 197, 4, 11 }; price(243599, 10000); price(243600, 20000)
        assert(DE.evaluate(lots(12000), 40, 1e9).qty == 1)''')

    def test_all_deals_takes_the_limit_away(self):
        run(LOSS + '''F.db.settings.disenchantMaxLoss = 0.1
        UI.applyPreset('allDeals')
        assert(F.db.settings.disenchantMaxLoss == 1)''')

    def test_the_disenchant_page_lists_it_for_review_and_names_the_limit(self):
        # The boots of the scan give 1 or 2 materials; at 2900 a single one does not pay for them.
        run(DE + '''local UI, D = F.UI, F.Deals
        local key = 'g:60:#14323'
        auctions[#auctions - 1].buyout = 2900
        fullScan()
        assert(D.forPurchase(key, 'disenchant'))
        F.db.settings.disenchantMaxLoss = 0.05
        F.Scan.onSettings(false); run(10)
        assert(not D.forPurchase(key, 'disenchant'), 'over the limit')
        local r = assert(D.review(key, 'disenchant'))
        assert(r.review == 'loss', tostring(r.review))
        local limit = UI.common.reviewLimits(r)[1]
        assert(limit.label == 'Disenchant risk' and limit.now == '5%' and limit.this:find('%%'), limit.this)
        local detail = table.concat(UI.dealDetail(r, nil, nil, now), ' | ')
        assert(detail:find('Resale limits: Disenchant risk 5%', 1, true), detail)''')

    def test_an_item_over_the_limit_can_still_be_approved_once(self):
        run(DE + '''local UI, D = F.UI, F.Deals
        local key = 'g:60:#14323'
        auctions[#auctions - 1].buyout = 2900
        F.db.settings.disenchantMaxLoss = 0.05
        fullScan()
        UI.show('deals:disenchant'); UI.selectDeal(key, true)
        now = now + 1; D.step(); answer(); UI.refresh()
        assert(D.review(key, 'disenchant').checkedAt and not F.Trade.buy(key, 'disenchant'))
        UI.approveVendor:Click()
        now = now + 1; D.step(); answer(); UI.refresh()
        assert(assert(D.forPurchase(key, 'disenchant')).cost == 2900)''')


# A deal of `qty` such boots at 15000 each, as both looks show it.
SHOWN = GEAR + '''
local function deal(qty)
    return { key = 'g:40', id = 40, kind = 'gear', mode = 'disenchant', qty = qty, cost = qty * 15000, exit = 22800,
        profit = qty * 7800, lots = { { unit = 15000, qty = qty } } }
end
local one = table.concat(UI.dealDetail(deal(1), nil, nil, now), ' | ')
assert(one:find('Chance of a loss: ~40%', 1, true), one)
local two = table.concat(UI.dealDetail(deal(2), nil, nil, now), ' | ')
assert(two:find('Chance of a loss: ~48% for all 2, ~40% for a single one', 1, true), two)
assert(UI.dealSaleChance(deal(1), now)==nil, 'a known cost risk is not a forecast of demand')
local measured = F.Deals.saleChanceOf
F.Deals.saleChanceOf = function(key, price, qty)
    if key=='c:10940' then assert(qty==2) return .8 end
    if key=='c:10938' then assert(qty==1) return .2 end
end
local saleChance, approx = UI.dealSaleChance(deal(1), now)
near(saleChance, 0.5, 'the two materials contribute equally by value'); assert(approx == true)
assert(UI.dealSaleChanceText(deal(1), now):find('~50%', 1, true))
F.Deals.saleChanceOf = measured
local card = UI.common.dealTip('x', deal(2), { brief = true, now = now })
local rows = {}
for _, r in ipairs(card.rows) do rows[#rows + 1] = table.concat({ tostring(r[1]), tostring(r[2]) }, '=') end
rows = table.concat(rows, ' | ')
assert(rows:find('Chance of a loss=.-~48%%  •  a single one ~40%%'), rows)
'''


class ShownTests(unittest.TestCase):
    def test_modern(self):
        run(SETUP + SHOWN)

    def test_classic(self):
        lua = classic()
        lua.execute(SHOWN)
        clean(lua)

    def test_an_unknown_chance_keeps_the_warning_in_words(self):
        run(LOSS + '''gear[40] = { 2, 33, 4 }
        local d = { key = 'g:40', id = 40, kind = 'gear', mode = 'disenchant', qty = 1, cost = 100, exit = 200, profit = 100 }
        local text = table.concat(UI.dealDetail(d, nil, nil, now), ' | ')
        assert(text:find('average over many disenchants', 1, true) and not text:find('Chance of a loss', 1, true), text)
        assert(UI.dealSaleChance(d, now) == nil)''')


class SettingTests(unittest.TestCase):
    def test_the_presets_page_saves_it_and_takes_no_limit(self):
        run(SETUP + '''local F, UI = ForeverFlip, ForeverFlip.UI
        UI.ensurePage('settings'); UI.show('settings:presets')
        local box = assert(UI.common.form.byKey.disenchantMaxLoss)
        assert(box:GetText() == 'no limit', box:GetText())
        box:SetText('30'); UI.saveSettings()
        assert(math.abs(F.db.settings.disenchantMaxLoss - 0.3) < 1e-9)
        box:SetText('no limit'); UI.saveSettings()
        assert(F.db.settings.disenchantMaxLoss == 1)''')

    def test_classic_has_it_too(self):
        lua = classic()
        lua.execute('''UI.show('settings:presets')
        assert(UI.common.form.byKey.disenchantMaxLoss:IsVisible())''')
        clean(lua)


if __name__ == "__main__":
    unittest.main()
