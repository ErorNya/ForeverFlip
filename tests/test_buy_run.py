"""Buy first (To vendor, Disenchant): the top row of the table as sorted, one lot per click, each checked just before."""
import unittest

from test_addon import SETUP, run
from test_classic_ui import classic, clean
from test_crafting import DE

PURCHASES = '''local function purchases()
    local n = 0
    for _, c in ipairs(calls) do
        if c[1] == 'StartCommoditiesPurchase' or c[1] == 'PlaceBid' then n = n + 1 end
    end
    return n
end
'''

RUN = SETUP + PURCHASES + '''local F, T, D, UI = ForeverFlip, ForeverFlip.Trade, ForeverFlip.Deals, ForeverFlip.UI
F.db.settings.autoVerify = false
fullScan()
UI.show('deals:vendor'); UI.refresh()
'''


class BuyRunTests(unittest.TestCase):
    def test_the_first_click_checks_the_best_vendor_deal_and_the_next_buys_it(self):
        run(RUN + '''assert(#T.runTargets() > 0)
        local ok, why = T.runClick()
        assert(not ok and why == 'run_checking' and T.run and D.pending(T.run.key), tostring(why))
        answer(); run(0.1)
        assert(T.runState() == 'ready', tostring(T.runState()))
        assert(T.runClick() and purchases() == 1)''')

    def test_a_commodity_is_confirmed_with_the_next_click(self):
        run(RUN + '''T.runStart()
        for _, x in ipairs(D.list) do if x.key ~= 'c:10' then T.run.skipped[x.key] = true end end
        T.run.key = nil; D.requests, D.queued = {}, {}; D.search = nil
        T.runStep(); run(0.5); answer(); run(0.1)
        local d = D.get(T.run.key)
        assert(d and d.kind == 'commodity', tostring(T.run.key))
        T.runClick()
        fire('COMMODITY_PRICE_UPDATED', d.cost / d.qty, d.cost)
        assert(T.runState() == 'confirm')
        UI.refresh()
        assert(UI.runButton:IsShown() and UI.runButton:IsEnabled())
        assert(UI.runButton:GetText():find('Confirm') and UI.runButton.ffVariant == 'primary')
        assert(not lastCall('ConfirmCommoditiesPurchase'))
        local ok, what = T.runClick()
        assert(ok and what == 'confirm' and lastCall('ConfirmCommoditiesPurchase'))''')

    def test_check_all_and_the_sniper_rest_during_the_run(self):
        run(RUN + '''T.runStart(); run(0.1)
        assert(D.holding(), 'background work waits')
        T.runStop(); assert(not T.run)''')

    def test_the_page_button_says_what_the_next_click_does(self):
        run(RUN + '''assert(UI.runButton:IsShown() and UI.runButton:GetText():find('Buy first'))
        UI.runButton:Click(); answer(); run(0.1); UI.refresh()
        assert(UI.runButton:GetText():find('Buy next'), UI.runButton:GetText())
        assert(UI.runStop:IsShown())
        UI.show('deals:flip'); UI.refresh()
        assert(not UI.runButton:IsShown(), 'only on To vendor and Disenchant')''')

    def test_buy_first_takes_buys_place_in_the_footer_until_a_lot_is_selected(self):
        # Above the footer the two buttons covered the chart's facts card.
        run(RUN + '''local bar = UI.buyButton:GetParent()
        assert(UI.runButton:GetParent() == bar and UI.runStop:GetParent() == bar)
        assert(UI.runButton:IsShown() and not UI.buyButton:IsShown(), 'nothing selected: Buy first')
        UI.selectDeal(D.list[1].key); UI.refresh()
        assert(UI.buyButton:IsShown() and not UI.runButton:IsShown(), 'a lot selected: Buy')
        UI.show('deals:all'); UI.refresh()
        assert(UI.buyButton:IsShown() and not UI.runButton:IsShown())''')

    def test_action_surfaces_follow_batch_selection_and_button_state(self):
        run(RUN + '''
        local b, slice = UI.runButton, UI.runButton.ffSlice
        assert(b:IsShown() and b:IsEnabled() and slice.name == 'btn-blue')
        b:SetEnabled(false)
        -- The test client has no secure post-hooks on SetEnabled.
        UI.theme.variant(b, b.ffVariant)
        assert(slice.name == 'btn-blue-off')
        UI.selectDeal(D.list[1].key); UI.refresh()
        assert(not b:IsShown())
        UI.selected = nil; UI.refresh()
        UI.theme.variant(b, b.ffVariant)
        assert(b:IsShown() and b:IsEnabled() and slice.name == 'btn-blue')
        assert(purchases() == 0)
        ''')

    def test_a_busy_moment_does_not_skip_a_checked_deal(self):
        run(RUN + '''T.runClick(); answer(); run(0.1)
        local key = T.run.key
        throttleReady = false
        for _ = 1, 5 do T.runStep() end
        throttleReady = true
        assert(T.run.key == key and not T.run.skipped[key], 'still the deal to buy')''')

    def test_the_run_ends_when_the_page_is_left_or_no_click_comes(self):
        run(RUN + '''T.runStart(); assert(T.run)
        UI.show('deals:flip'); T.runStep()
        assert(not T.run, 'left the page')
        UI.show('deals:vendor'); T.runStart()
        now = now + T.RUN_IDLE + 1; T.runStep()
        assert(not T.run, 'no click for a minute')''')

    def test_a_deal_that_stays_unconfirmed_is_skipped(self):
        run(RUN + '''T.runStart()
        local first = T.run.key
        for _ = 1, 3 do
            if D.search then D.search = nil end
            D.requests, D.queued = {}, {}
            T.runStep()
        end
        assert(T.run == nil or T.run.key ~= first, 'left out after two checks')''')


PRIORITY = SETUP + '''local F, T, D = ForeverFlip, ForeverFlip.Trade, ForeverFlip.Deals
F.UI.show('deals:vendor')
local function deal(key, kind, exit, lots, verified)
    local qty, cost = 0, 0
    for _, l in ipairs(lots) do qty = qty + l.qty; cost = cost + l.qty * l.unit end
    return {key=key, id=tonumber(key:match(':(%d+)')), kind=kind, mode='vendor',
        exit=exit, qty=qty, cost=cost, profit=qty*exit-cost, roi=(qty*exit-cost)/cost,
        lots=lots, verified=verified}
end
'''


class VendorClickPriorityTests(unittest.TestCase):
    def test_ranks_single_item_auction_profit_above_aggregate_and_roi(self):
        run(PRIORITY + '''D.replace({
            deal('i:20', 'item', 100, {{unit=80, qty=100, auctionID=101}}, now),
            deal('c:10', 'commodity', 100, {{unit=60, qty=10}}, nil),
            deal('i:30', 'item', 1000, {{unit=500, qty=1, auctionID=102}}, nil)
        }, F.Engine.scope())
        local targets = T.runTargets()
        assert(targets[1].key == 'i:30', '500 profit from one auction beats 400 commodity and 20 item profit')
        assert(targets[2].key == 'c:10')
        assert(T.runTargets(true)[1].key == 'i:30')''')

    def test_the_next_click_and_the_count_match_the_full_order_without_sorting_it(self):
        # The run asks for its next click every frame: it is found in one pass, and the button's
        # count needs no order at all. Both must agree with the sorted list.
        run(PRIORITY + '''D.replace({
            deal('i:20', 'item', 100, {{unit=80, qty=100, auctionID=101}}, now),
            deal('c:10', 'commodity', 100, {{unit=60, qty=10}}, nil),
            deal('i:30', 'item', 1000, {{unit=500, qty=1, auctionID=102}}, nil),
            deal('i:40', 'item', 1000, {{unit=500, qty=1, auctionID=103}}, nil),
            deal('i:50', 'item', 100, {{unit=200, qty=1, auctionID=104}}, nil)
        }, F.Engine.scope())
        local function same()
            local all = T.runTargets()
            assert(T.runCount() == #all, T.runCount() .. ' of ' .. #all)
            assert((T.runTargets(true)[1] and T.runTargets(true)[1].key) == (all[1] and all[1].key))
            return all
        end
        local all = same()
        assert(#all == 4 and all[1].key == 'i:30' and all[2].key == 'i:40', 'equal profit goes by key')
        local sort = table.sort
        table.sort = function() error('the next click sorted every deal') end
        assert(T.runTargets(true)[1].key == 'i:30')
        table.sort = sort
        F.UI.runOrder = { ['c:10'] = 1, ['i:20'] = 2 }
        assert(same()[1].key == 'c:10', 'a row of the table goes first')
        T.run = { skipped = { ['c:10'] = true } }
        assert(same()[1].key == 'i:20', 'a skipped deal is not counted')
        money = 0
        assert(T.runCount() == 0 and T.runTargets(true)[1] == nil)''')

    def test_buy_first_takes_the_top_row_as_the_table_is_sorted(self):
        run(PRIORITY + '''local UI = F.UI
        D.replace({
            deal('i:20', 'item', 1000, {{unit=100, qty=1, auctionID=101}}, now),
            deal('i:30', 'item', 1000, {{unit=500, qty=1, auctionID=102}}, now)
        }, F.Engine.scope())
        UI.dealSort, UI.dealDescending, UI.dealPage = 5, false, 1; UI.refresh()
        assert(UI.dealView().rows[1].key == 'i:20' and T.runTargets(true)[1].key == 'i:20', 'cheapest cost on top')
        UI.dealSort, UI.dealDescending, UI.dealPage = 5, true, 1; UI.refresh()
        assert(UI.dealView().rows[1].key == 'i:30' and T.runTargets(true)[1].key == 'i:30', 'dearest cost on top')
        assert(T.runClick() and T.op.key == 'i:30' and T.op.auctionID == 102, 'the top row is bought')
        local n = 0
        for _, c in ipairs(calls) do if c[1] == 'PlaceBid' then n = n + 1 end end
        assert(n == 1, 'one click buys one lot, not the whole list')''')

    def test_commodity_priority_uses_affordable_units_after_wallet_shrinks(self):
        run(PRIORITY + '''D.replace({
            deal('c:10', 'commodity', 100, {{unit=60, qty=100}}, now),
            deal('i:30', 'item', 1000, {{unit=500, qty=1, auctionID=102}}, now)
        }, F.Engine.scope())
        money=600
        local targets = T.runTargets()
        assert(#targets == 2 and targets[1].key == 'i:30', '500 beats ten affordable cloth yielding 400')
        assert(targets[2].key == 'c:10', 'affordable commodity subset remains eligible')''')

    def test_item_buy_affordability_uses_one_auction_when_bucket_exceeds_wallet(self):
        run(PRIORITY + '''D.replace({
            deal('i:30', 'item', 1000, {{unit=500, qty=100, auctionID=102}}, now)
        }, F.Engine.scope())
        money=500
        assert(T.runClick(), 'one auction affordable even though the bucket costs 50000')
        assert(T.op and T.op.cost == 500 and T.op.qty == 1)
        assert(lastCall('PlaceBid')[2] == 102 and lastCall('PlaceBid')[3] == 500)''')

    def test_next_click_reselects_when_another_deal_pays_more(self):
        run(PRIORITY + '''local a=deal('i:20','item',1000,{{unit=100,qty=1,auctionID=101}},now)
        local b=deal('i:30','item',1000,{{unit=500,qty=1,auctionID=102}},now)
        D.replace({a,b}, F.Engine.scope()); T.runStart()
        assert(T.run.key == 'i:20')
        a.lots[1].unit=900; a.cost=900; a.profit=100
        assert(T.runClick())
        assert(T.op.key == 'i:30' and T.op.auctionID == 102, 'rerank before spending')''')

    def test_a_queued_batch_check_is_promoted_for_the_buy_run(self):
        run(RUN + '''local key=T.runTargets(true)[1].key
        throttleReady=false
        assert(D.startBatch(F.Engine.scope(), {key}, true))
        assert(D.pending(key))
        T.runStart(); throttleReady=true; run(0.5)
        assert(D.search and D.search.key == key, 'run check must escape the background hold')
        answer(); run(0.1)
        assert(T.runState() == 'ready', tostring(T.runState()))
        assert(purchases() == 0, 'preparation never purchases automatically')''')

    def test_a_fresh_deal_with_queued_recheck_does_not_hold_its_own_buy_button(self):
        run(RUN + '''local d=T.runTargets(true)[1]
        d.verified=now
        throttleReady=false
        assert(D.startBatch(F.Engine.scope(), {d.key}, true))
        T.runStart(); throttleReady=true; run(0.5)
        assert(D.search and D.search.key == d.key, 'fresh deal still promotes its pending recheck')
        answer(); run(0.1)
        assert(T.runState() == 'ready', tostring(T.runState()))''')

    def test_completed_item_purchase_reranks_the_actual_next_auction(self):
        run(PRIORITY + '''D.replace({},F.Engine.scope())
        D.verifyCallback('i:30', {
            {unit=500,qty=1,auctionID=102,link=link(30)},
            {unit=1900,qty=1,auctionID=103,link=link(30)}
        },true)
        D.add(deal('c:10','commodity',100,{{unit=60,qty=10}},now),F.Engine.scope())
        assert(T.runClick() and T.op.auctionID == 102)
        money=money-500; fire('PLAYER_MONEY')
        assert(not T.op and D.get('i:30').lots[1].auctionID == 103)
        local ok, why=T.runClick()
        assert(ok and T.op.key == 'c:10' and T.op.qty == 10,
            '400 commodity profit beats remaining auction: '..tostring(why)..' '..tostring(T.run and T.run.key)..' '..tostring(T.op and T.op.key))''')

    def test_spend_limit_fits_commodity_to_one_click_budget(self):
        run(PRIORITY + '''D.replace({deal('c:10','commodity',100,{{unit=60,qty=100}},now)},F.Engine.scope())
        F.db.settings.spendLimit=0.1; F.Engine.spent=400
        assert(T.runClick(), 'remaining visit budget buys ten units')
        assert(T.op.qty == 10 and T.op.cost == 600)
        local n=0
        for _, c in ipairs(calls) do
            if c[1]=='StartCommoditiesPurchase' or c[1]=='ConfirmCommoditiesPurchase' or c[1]=='PlaceBid' then n=n+1 end
        end
        assert(n == 1, 'only one protected action from the hardware click')''')


class UncheckedGearTests(unittest.TestCase):
    def test_gear_of_a_full_scan_counts_before_it_is_checked(self):
        # A full scan names no auction IDs: on To vendor the button said (1) over a table of four deals
        # and bought the cloth, until Check all had read the gear.
        run(RUN + '''local gear
        for _, d in ipairs(T.runTargets()) do
            if d.kind == 'gear' then
                gear = gear or d
                assert(not d.verified and not d.lots[1].auctionID)
            end
        end
        assert(gear and T.runCount() == #D.visible('vendor'), T.runCount() .. ' of ' .. #D.visible('vendor'))
        T.runStart()
        for _, d in ipairs(D.list) do if d ~= gear then T.run.skipped[d.key] = true end end
        T.run.key = nil; D.requests, D.queued = {}, {}; D.search = nil
        assert(not T.runClick() and purchases() == 0, 'an unchecked lot is only read')
        run(0.5); answer(); run(0.1)
        assert(T.runState() == 'ready', tostring(T.runState()))
        assert(T.runClick() and purchases() == 1 and lastCall('PlaceBid')[2])''')

    def test_what_the_limits_of_the_profile_hide_is_not_bought(self):
        run(PRIORITY + '''D.replace({
            deal('i:20', 'item', 1000, {{unit=100, qty=1, auctionID=101}}, now),
            deal('i:30', 'item', 1000, {{unit=900, qty=1, auctionID=102}}, now)
        }, F.Engine.scope())
        for _, d in ipairs(D.list) do d.vendor = 1000 end
        local s = F.db.settings
        s.profileLimits, s.vendorMinDeal = true, 500
        F.UI.refresh()
        assert(#D.visible('vendor') == 1 and T.runCount() == 1, #D.visible('vendor') .. ' ' .. T.runCount())
        assert(T.runTargets(true)[1].key == 'i:20')''')


DISENCHANT = DE + PURCHASES + '''local T, D, UI = F.Trade, F.Deals, F.UI
F.db.settings.autoVerify = false
local function deal(id, unit, more)
    local d = {key='i:'..id, id=id, kind='gear', mode='disenchant', exit=3705, qty=1, cost=unit,
        profit=3705-unit, roi=(3705-unit)/unit, lots={{unit=unit, qty=1, auctionID=id+1000}}, verified=now}
    for k, v in pairs(more or {}) do d[k] = v end
    return d
end
'''


class DisenchantRunTests(unittest.TestCase):
    def test_the_button_checks_the_piece_then_buys_one_auction_a_click(self):
        run(DISENCHANT + '''addAuction(60,500,1,'Seller','Rough Boots')
        fullScan(); UI.show('deals:disenchant'); UI.refresh()
        assert(UI.runButton:IsShown() and not UI.buyButton:IsShown())
        assert(UI.runButton:GetText() == 'Buy first (1)' and UI.runButton:IsEnabled(), UI.runButton:GetText())
        UI.runButton:Click()
        assert(T.run and T.run.route == 'disenchant' and purchases() == 0, 'the first click only checks')
        answer(); run(0.1); UI.refresh()
        assert(UI.runButton:GetText():find('Buy next') and UI.runStop:IsShown(), UI.runButton:GetText())
        UI.runButton:Click()
        assert(purchases() == 1 and T.op.route == 'disenchant' and T.op.qty == 1 and T.op.cost == 400)
        local first = T.op.auctionID
        UI.runButton:Click()
        assert(purchases() == 1, 'the second waits for the answer to the first')
        money = money - 400; fire('PLAYER_MONEY'); run(0.1); UI.refresh()
        assert(T.runState() == 'ready', tostring(T.runState()))
        UI.runButton:Click()
        assert(purchases() == 2 and T.op.cost == 500 and T.op.auctionID ~= first, 'the next auction, no new search')
        money = money - 500; fire('PLAYER_MONEY'); run(0.1)
        local p = F.Engine.char().positions['g:60:#14323']
        assert(p and p.mode == 'disenchant' and p.qty == 2, 'booked as bought to disenchant')
        assert(not T.run and F.Engine.message == 'run_done_disenchant', tostring(F.Engine.message))''')

    def test_it_follows_the_table_and_leaves_vendor_deals_alone(self):
        run(DISENCHANT + '''UI.show('deals:disenchant')
        D.replace({ deal(70, 3000), deal(71, 500), deal(72, 100, {mode='vendor'}) }, F.Engine.scope())
        UI.dealSort, UI.dealDescending, UI.dealPage = 5, false, 1; UI.refresh()
        assert(UI.dealView().rows[1].key == 'i:70' and T.runTargets(true)[1].key == 'i:70', 'least profit on top')
        UI.dealSort, UI.dealDescending, UI.dealPage = 5, true, 1; UI.refresh()
        assert(UI.dealView().rows[1].key == 'i:71' and T.runTargets(true)[1].key == 'i:71', 'most profit on top')
        assert(T.runCount() == 2, T.runCount())''')

    def test_what_the_gold_limits_refuse_does_not_hold_the_run(self):
        # Buy refuses a piece over One deal's share of the gold, so the run would ask for it for ever.
        run(DISENCHANT + '''UI.show('deals:disenchant')
        D.replace({ deal(70, 3000), deal(71, 500), deal(73, 400, {over=true}) }, F.Engine.scope())
        D.budget = function() return 1000 end
        assert(T.runCount() == 1 and T.runTargets(true)[1].key == 'i:71')
        money = 499
        assert(T.runCount() == 0)''')

    def test_each_page_has_a_run_of_its_own(self):
        run(DISENCHANT + '''fullScan(); UI.show('deals:vendor'); T.runStart()
        assert(T.run.route == 'vendor')
        UI.show('deals:disenchant'); UI.refresh()
        assert(not UI.runStop:IsShown(), 'the run of To vendor is not this page\\'s')
        T.runStep(); assert(not T.run, 'left its page')
        UI.show('deals:vendor'); UI.refresh(); T.runStart()
        T.op = {key=T.run.key, route='vendor', kind='commodity', id=10, state='quoted', qty=1, cost=60, at=now}
        UI.show('deals:disenchant')
        T.runClick()
        assert(not lastCall('ConfirmCommoditiesPurchase') and not T.op, 'a click here confirms nothing of To vendor')
        assert(T.run and T.run.route == 'disenchant')''')

    def test_the_buy_next_key_takes_the_run_of_the_page(self):
        run(DISENCHANT + '''fullScan(); UI.show('deals:disenchant'); UI.refresh()
        F.Engine.keyBuyNext()
        assert(T.run and T.run.route == 'disenchant' and purchases() == 0)
        answer(); run(0.1)
        F.Engine.keyBuyNext()
        assert(purchases() == 1 and T.op.route == 'disenchant')''')

    def test_ready_to_buy_keeps_the_piece_the_run_checks(self):
        run(DISENCHANT + '''fullScan(); UI.show('deals:disenchant')
        F.db.settings.allReadyOnly = true
        UI.refresh(); assert(#UI.dealSorted == 0)
        T.runStart(); UI.refresh()
        assert(#UI.dealSorted == 1 and UI.dealSorted[1].key == T.run.key)''')

    def test_the_classic_look_has_the_button_too(self):
        lua = classic()
        lua.execute(DISENCHANT.replace(SETUP, ''))
        lua.execute('''fullScan(); UI.show('deals:disenchant'); UI.refresh()
        assert(UI.runButton:IsShown() and UI.runButton:GetText() == 'Buy first (1)', UI.runButton:GetText())
        UI.runButton:Click(); answer(); run(0.1); UI.refresh()
        assert(UI.runButton:GetText():find('Buy next') and UI.runStop:IsShown())
        UI.runButton:Click()
        assert(F.Trade.op.route == 'disenchant' and lastCall('PlaceBid'))
        UI.show('deals:flip'); UI.refresh(); assert(not UI.runButton:IsShown())''')
        clean(lua)


class BuyoutFigureTests(unittest.TestCase):
    def test_a_buyout_deal_shows_the_resale_profit_not_a_saving(self):
        run(SETUP + '''local UI, M = ForeverFlip.UI, ForeverFlip.Market
        local d = { mode = 'shop', key = 'i:30', qty = 1, cost = 1900, exit = 9900, resell = 9900,
            profit = M.net(9900, 1) - 1900 }
        local text = table.concat(UI.dealDetail(d, nil, nil, now), ' ')
        assert(text:find('resell at') and text:find('75s') and not text:find('saving'), text)''')


class ScrollTextTests(unittest.TestCase):
    def test_the_undercuts_text_of_classic_scrolls_like_its_tables(self):
        lua = classic()
        lua.execute('''UI.show('undercuts')
        local lines = {}
        for i = 1, 12 do lines[i] = 'line ' .. i end
        UI.fightBox.set(lines)
        local first = UI.fightText:GetText()
        UI.fightBox.bar.forward:Click()
        local shown = UI.fightText:GetText()
        assert(first:sub(1, 6) == 'line 1' and shown:sub(1, 6) == 'line 2' and first ~= shown, shown)
        assert(UI.fightBox.full():find('line 12'), 'the whole text stays readable')''')
        clean(lua)


class UndercutsHoldTests(unittest.TestCase):
    def test_background_searches_rest_on_the_undercuts_page(self):
        run(SETUP + '''local UI = ForeverFlip.UI
        UI.show('undercuts')
        assert(ForeverFlip.Deals.holding())''')


if __name__ == '__main__':
    unittest.main()
