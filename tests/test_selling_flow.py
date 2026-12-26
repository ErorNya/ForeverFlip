"""Selling: posting and its feedback, gear sales, reposts, the undercut answer and model, vendor
margins and paced vendor sales."""

import unittest

from test_addon import QUIET_SETUP, run, runtime
from test_classic_ui import classic


class SellingTests(unittest.TestCase):
    SELL = QUIET_SETUP + '''putBag(0, 1, 30, 1); putBag(0, 2, 10, 20)
    UI.show('sell')
    local function pick(key) for _, r in ipairs(UI.sellTable.rows) do if r.key == key then r:Click() return end end end
    '''

    def test_the_selected_item_follows_its_bag_slot(self):
        run(self.SELL + '''pick('c:10'); assert(UI.sellSelected.slot == 2)
        bags[0][2] = nil; putBag(0, 7, 10, 20)
        run(0.1); UI.refresh() -- the bags are read once per frame
        assert(UI.sellSelected and UI.sellSelected.slot == 7, 'the post goes to the slot the item is in now')
        bags[0][7] = nil; run(0.1); UI.refresh()
        assert(not UI.sellSelected, 'an item gone from the bags is no longer selected')''')

    def test_a_filled_in_price_follows_a_new_check_and_a_typed_one_is_kept(self):
        run(self.SELL + '''pick('i:30')
        T.prices['i:30'] = { rows = { { unit = 50000, qty = 1 } }, at = now }; UI.refresh()
        local first = UI.sellPrice:GetText(); assert(first ~= '', 'a price is filled in')
        T.prices['i:30'] = { rows = { { unit = 90000, qty = 1 } }, at = now }; UI.refresh()
        assert(UI.sellPrice:GetText() ~= first, 'the new check changed the price')
        UI.sellPrice:SetText('7g'); UI.sellPriceAuto = nil -- typed by the player
        T.prices['i:30'] = { rows = { { unit = 30000, qty = 1 } }, at = now }; UI.refresh()
        assert(UI.sellPrice:GetText() == '7g', 'a typed price is kept')''')

    def test_the_suggested_quantity_follows_the_bags_and_a_typed_one_is_kept(self):
        # A stack that came in after the pick was left out: Post put up 180 of 200.
        for old in (False, True):
            with self.subTest(classic=old):
                lua = classic() if old else runtime()
                lua.execute((self.SELL.replace(QUIET_SETUP, '') if old else self.SELL) + '''pick('c:10')
                assert(UI.sellQty:GetText() == '20', UI.sellQty:GetText())
                putBag(0, 3, 10, 180); run(0.1); UI.refresh()
                assert(UI.sellQty:GetText() == '200', UI.sellQty:GetText())
                UI.sellQty:SetText('200') -- the same number, typed by the player
                UI.sellQty:GetScript('OnTextChanged')(UI.sellQty, true)
                putBag(0, 4, 10, 50); run(0.1); UI.refresh()
                assert(UI.sellQty:GetText() == '200', UI.sellQty:GetText())''')

    def test_the_bar_says_what_the_lot_brings_and_hide_stands_under_the_list(self):
        run(self.SELL + '''pick('c:10')
        UI.sellQty:SetText('10'); UI.sellPrice:SetText('5s'); UI.refresh()
        assert(UI.sellReceive:GetText() == F.Util.tableMoney(F.Market.net(500, 10)), UI.sellReceive:GetText())
        UI.sellPrice:SetText('0'); UI.refresh()
        assert(UI.sellReceive:GetText() == '—', UI.sellReceive:GetText())
        local holder
        function UI.sellHide:SetParent(p) holder = p end
        UI.show('sell:hidden')
        assert(holder and holder ~= UI.sellFoot and UI.sellHide:GetText() == 'Show again')
        UI.show('sell:sale')
        assert(holder == UI.sellFoot and UI.sellHide:GetText() == 'Hide')''')

    def test_an_item_too_cheap_for_the_auction_house_still_has_its_sale_chance(self):
        run(self.SELL + '''
        local way = T.sellWay
        T.sellWay = function(key, ...)
            if key ~= 'c:10' then return way(key, ...) end
            return 'unknown', nil, { post = 1, net = 0, guess = false }
        end
        F.Deals.saleChanceOf = function() return 0.61, false end
        F.Engine.changed(); UI.refresh()
        local row
        for _, r in ipairs(UI.sellTable.rows) do if r.key == 'c:10' then row = r end end
        assert(row.cols[2]:GetText():find('AH?', 1, true), row.cols[2]:GetText())
        assert(row.cols[5]:GetText():find('61%', 1, true), row.cols[5]:GetText())
        assert(row.cols[6]:GetText() == 'Low value', row.cols[6]:GetText())''')

    def test_a_second_post_waits_for_the_first(self):
        run(self.SELL + '''T.lastPost = { ids = {}, auctions = 1, at = now, qty = 1, open = 1 }
        local item = F.AH.bagItems()[1]
        local ok, why = T.post(item, 1, 50000, 3)
        assert(not ok and why == 'busy', tostring(why))
        run(11)
        assert(not T.postingNow(), 'no answer in 10 seconds: posting is free again')''')

    def test_an_auction_is_cancelled_once(self):
        run(self.SELL + '''local a = { auctionID = 5, qty = 1 }
        T.checkPrice('i:30')
        assert(not T.cancelAuction(a), 'the selected item has a price check in flight')
        answer();run(1.1)
        assert(T.cancelAuction(a))
        assert(not T.cancelAuction(a), 'the same auction is not cancelled twice')''')

class PostFeedbackTests(unittest.TestCase):
    SELL = QUIET_SETUP + '''putBag(0, 1, 30, 1)
    local item = F.AH.bagItems()[1]
    '''

    def test_auction_created_only_when_the_game_says_so(self):
        run(self.SELL + '''local ok, why = T.post(item, 1, 50000, 3)
        assert(ok and why == 'post_sent', tostring(why))
        fire('AUCTION_HOUSE_AUCTION_CREATED', 77)
        assert(F.Engine.message == 'posted', 'confirmed by the game')''')

    def test_a_dropped_post_is_said_at_once(self):
        run(self.SELL + '''assert(T.post(item, 1, 50000, 3))
        fire('AUCTION_HOUSE_THROTTLED_MESSAGE_DROPPED')
        assert(F.Engine.message == 'post_dropped' and not T.postingNow(), 'press again works at once')''')

    def test_an_unconfirmed_post_is_said_after_ten_seconds(self):
        run(self.SELL + '''assert(T.post(item, 1, 50000, 3))
        run(12)
        assert(F.Engine.message == 'post_unconfirmed', tostring(F.Engine.message))''')

    def test_post_all_reads_queue_prices_when_requested(self):
        run(self.SELL + '''F.db.settings.vendorMargin = 0
        F.Data.market(F.db, F.Engine.scope()).history['i:30'] = { scan = { at = now, market = 90000 } }
        UI.show('sell'); UI.refresh()
        assert(not D.pending('i:30'), 'rendering does not start a bag-wide search')
        T.postAll(true)
        assert(D.pending('i:30'), 'Post all prepares the queue on request')''')

class GearSellTests(unittest.TestCase):
    GEAR = QUIET_SETUP + '''UnitClass = function() return 'Druid', 'DRUID' end
    C_Item.GetItemInfoInstant = function(id)
        local kinds = { [81] = { 'INVTYPE_2HWEAPON', 2, 1 }, [82] = { 'INVTYPE_WEAPON', 2, 15 },
            [83] = { 'INVTYPE_HOLDABLE', 4, 0 }, [84] = { 'INVTYPE_CHEST', 4, 3 } }
        local k = kinds[id]
        if not k then return id end
        return id, '', '', k[1], 0, k[2], k[3]
    end
    addItem(81, 'Battle Slayer of the Tiger', 2162, 'gear'); addItem(82, 'Tail Spike', 1854, 'gear')
    addItem(83, 'Buccaneer Orb', 1148, 'gear'); addItem(84, 'Chain Vest', 900, 'gear')
    putBag(0, 1, 81, 1); putBag(0, 2, 82, 1); putBag(0, 3, 83, 1); putBag(0, 4, 84, 1)
    bags[0][2].isBound = true; bags[0][3].isBound = true
    '''

    def test_gear_the_class_cannot_use(self):
        run(self.GEAR + '''assert(F.AH.unusableGear(81) == true, 'a druid cannot wield axes')
        assert(F.AH.unusableGear(82) == false, 'daggers are fine')
        assert(F.AH.unusableGear(83) == false, 'off-hand items fit every class')
        assert(F.AH.unusableGear(84) == true, 'no mail for a druid')''')

    def test_the_gear_button_sells_bound_and_unbound_pieces_the_class_cannot_use(self):
        run(self.GEAR + '''F.db.settings.vendorMargin = 0
        local ids = {}
        for _, v in ipairs(T.unusableGearList()) do ids[#ids + 1] = v.id end
        table.sort(ids)
        assert(table.concat(ids, ',') == '81,84', table.concat(ids, ','))
        MerchantFrame:Show(); fire('MERCHANT_SHOW')
        assert(UI.gearButton == nil, 'no gear button over the merchant tabs')
        UI.merchantSelect(true)
        assert(UI.merchantView.sellGear:IsEnabled(), 'sold from the Forever Flip tab')
        UI.merchantView.sellGear:Click()
        assert(#soldToVendor == 2)''')

    def test_bag_reads_leave_old_sellable_sets_alone_and_never_grow_one(self):
        run(QUIET_SETUP + '''local D=F.Data
        local old={[10]=true}
        F.db=D.open({schemaVersion=12,sellable=old})
        assert(F.db.schemaVersion>=13 and F.db.sellable==old)
        putBag(0,1,30,1)
        assert(F.AH.readBags()[1].id==30 and not old[30])
        putBag(0,1,10,2)
        C_AuctionHouse.IsSellItemValid=function() return false end
        assert(#F.AH.readBags()==0 and old[10])
        assert(F.AH.readBags(true)[1].id==10 and D.open(F.db).sellable==old)
        assert(D.open({schemaVersion=D.SCHEMA_VERSION+1,sellable=old}).sellable==old)
        F.db=D.open(nil)
        C_AuctionHouse.IsSellItemValid=function() return true end
        assert(F.AH.readBags()[1].count==2 and F.db.sellable==nil)''')

    def test_bag_items_stay_for_sale_while_a_full_scan_is_awaited(self):
        run(QUIET_SETUP + '''addItem(91, 'Battle Axe', 2000, 'item'); putBag(0, 1, 91, 1)
        C_AuctionHouse.IsSellItemValid = function() return false end -- what the game says meanwhile
        replicateIgnored = true; assert(F.Scan.start()); run(2)
        local found = false
        for _, b in ipairs(F.AH.bagItems()) do if b.id == 91 then found = true end end
        assert(found, 'still listed for sale')''')

class RepostTests(unittest.TestCase):
    def test_a_lot_posted_again_is_not_a_sale(self):
        run(QUIET_SETUP + '''local M = F.Market
        -- 65 s and 70 s lots vanish, the same price and count come back running longer: reposts.
        local prev = M.unpackLots('400:1:1,6500:1:1,7000:1:1')
        local cur = M.unpackLots('6500:1:3,7000:1:3')
        local sold, byPrice = M.trackSales(prev, cur, 900)
        assert(not byPrice[6500] and not byPrice[7000], 'reposts are not sales')
        assert(byPrice[400] == 1, 'the 4 silver lot that vanished sold')''')

    def test_the_resale_cap_stays_near_the_typical_sale(self):
        run(QUIET_SETUP + '''local M = F.Market
        local h = { sales = { b = {} } }
        M.bucketAdd(h.sales.b, 290, 3); M.bucketAdd(h.sales.b, 400, 2); M.bucketAdd(h.sales.b, 6500, 2); M.bucketAdd(h.sales.b, 8000, 1)
        local cap = M.saleCap(h)
        assert(cap <= 3 * 400, 'at most three times the median sale: ' .. tostring(cap))''')

class AntiUndercutTests(unittest.TestCase):
    PLAN = QUIET_SETUP + '''local T = F.Trade
    fullScan(); F.Scan.last.groups = nil
    owned = {{auctionID = 6, itemKey = {itemID = 30}, quantity = 1, buyoutAmount = 25000, status = 0, timeLeftSeconds = 43200}}
    fire('OWNED_AUCTIONS_UPDATED')
    T.prices['i:30'] = { rows = {{unit = 20000, qty = 2}}, at = now }
    local h = F.Data.market(F.db, F.Engine.scope()).history
    h['i:30'] = h['i:30'] or {}
    h['i:30'].flow = { hours = 24, sold = {6, 6, 6, 6, 6, 6, 6, 6, 6, 6}, pairs = 4, at = now, market = 25000 }
    '''

    def test_without_scan_pairs_the_plan_prices_its_chances_on_the_site_sales_and_hourly_cuts(self):
        run(QUIET_SETUP + '''local T, M = F.Trade, F.Market
        fullScan(); F.Scan.last.groups = nil
        owned = {{auctionID = 6, itemKey = {itemID = 30}, quantity = 1, buyoutAmount = 25000, status = 0, timeLeftSeconds = 43200}}
        fire('OWNED_AUCTIONS_UPDATED')
        T.prices['i:30'] = { rows = {{unit = 20000, qty = 2}}, at = now }
        local h = F.Data.market(F.db, F.Engine.scope()).history['i:30']
        h.flow, h.sales = nil, nil
        local hour = math.floor(now / 3600)
        for i = 0, 11 do
            h.siteHours = M.ringPut(h.siteHours, hour - 11 + i, i % 3 == 2 and 20000 or 21000, M.HOURS_KEPT)
        end
        F.Deals.rateOf = function() return { known = true, perDay = 4, siteAt = now } end
        local plan = T.fightPlans()[1]
        assert(plan.estimated == 'site' and plan.rate == 4 and not plan.thin, tostring(plan.estimated))
        assert(not plan.wait.unknown and plan.wait.p and plan.wait.p > 0, 'waiting has a chance')
        assert(not plan.undercut.guess and plan.undercut.p, 'so has an undercut')
        assert(plan.answersHourly and plan.answers > 0, 'rivals from the hourly prices')''')

    def test_the_line_over_the_undercuts_turns_red_only_while_someone_is_below(self):
        run(self.PLAN + """UI.show('undercuts')
        local bar, alert = UI.warBar, UI.theme.rgb.alert
        local tint
        bar.ffCard.m.SetVertexColor = function(_, r, g, b, a) tint = { r, g, b, a } end
        UI.refreshUndercuts()
        assert(tint[1] == alert[1] and tint[4] < 0.2 and bar.text:GetText() ~= '')
        T.fightPlans = function() return {} end
        UI.refreshUndercuts()
        assert(tint[1] == UI.theme.rgb.panel[1] and tint[4] == 1)
        assert(bar.text:GetText() == UI.shared.L('Nobody is below you.'))""")

    def test_the_first_undercut_is_open_until_its_panel_is_closed(self):
        run(self.PLAN + """UI.show('undercuts')
        local card,box=UI.fightCard,UI.fightBox
        local function prompt()
            assert(not UI.fightSelected and box.full()=='')
            assert(card.prompt:IsShown() and card.prompt:GetText():find('Select an item',1,true))
            assert(card.activeHeight<UI.UCARD and not card.body:IsShown() and not card.close:IsShown())
            for _, b in pairs(UI.fightButtons) do assert(not b:IsEnabled()) end
        end
        assert(UI.fightSelected == 6 and card.close:IsShown(), 'the first row is open at once')
        card.close:Click()
        prompt()
        UI.refreshUndercuts()
        prompt()
        UI.undercutTable.rows[1]:Click()
        assert(UI.fightSelected and UI.fightButtons.wait:IsEnabled())
        assert(not card.prompt:IsShown() and card.activeHeight==UI.UCARD and card.body:IsShown())
        assert(card.title:GetText()~='' and card.metrics:GetText():find('My price',1,true))
        local count, best = 0, 0
        for _, option in ipairs(card.options) do
            if option:IsShown() then
                assert(box.full():find(option.name:GetText(), 1, true))
                assert(option.value:GetText() ~= '' and option.note:GetText() ~= '')
                count = count + 1
                if option.mark:IsShown() then best=best+1 end
            end
        end
        assert(count == #T.fightPlans()[1].options and best==1)
        T.fightPlans=function() return {} end
        UI.refreshUndercuts()
        -- Nobody below: no empty panel and no dead buttons, but the way to check the prices.
        local t = UI.undercutTable
        assert(not UI.fightSelected and not card:IsShown() and not UI.fightNext:IsShown())
        for _, b in pairs(UI.fightButtons) do assert(not b:IsShown()) end
        assert(t.empty:IsShown() and t.stepButton:IsShown())
        t.stepButton:Click()
        assert(UI.section == 'auctions')""")

    def test_a_double_click_answers_one_auction(self):
        run(self.PLAN + """
        local at = 100
        GetTime = function() return at end
        local a = T.fightPlans()[1]
        local b = {}
        for k, v in pairs(a) do b[k] = v end
        b.auction = {}
        for k, v in pairs(a.auction) do b.auction[k] = v end
        b.auction.auctionID = 7
        T.owned = { a.auction, b.auction }
        local plans, answered = { a, b }, {}
        T.fightPlans = function() return plans end
        T.fight = function(plan) answered[#answered + 1] = plan.auction.auctionID; plans = { b }; return true end
        UI.show('undercuts')
        assert(UI.fightSelected == 6)
        UI.fightButtons.wait:Click()
        UI.refreshUndercuts()
        assert(UI.fightSelected == 7 and #answered == 1, 'the panel goes on to the next one')
        at = 100.2
        UI.fightButtons.wait:Click()
        assert(#answered == 1, 'the second click of a double click changes nothing')
        at = 101
        UI.fightButtons.wait:Click()
        assert(#answered == 2 and answered[2] == 7)""")

    def test_my_auctions_relists_only_an_undercut_auction(self):
        run(self.PLAN + """
        UI.show('auctions')
        assert(not UI.relistOwned:IsShown(), 'nothing selected')
        local row
        for _, r in ipairs(UI.auctionTable.rows) do local a = rawget(r, 'auction'); if a and a.auctionID == 6 then row = r end end
        row:Click()
        assert(UI.relistOwned:IsShown() and UI.relistOwned:IsEnabled())
        local sent
        T.cancelAuction = function(auction) sent = auction.auctionID; return true end
        UI.relistOwned:Click()
        assert(sent == 6, 'one press cancels the selected auction')
        T.prices['i:30'] = { rows = {}, at = now }
        UI.refreshAuctions()
        assert(not UI.relistOwned:IsShown(), 'nobody below: nothing to relist')""")

    def test_undercut_values_preserve_losses_and_distinguish_unknown_from_zero(self):
        run(self.PLAN + """local plan=T.fightPlans()[1]
        plan.wait.unknown,plan.wait.ev=true,nil
        plan.undercut.ev=-41
        plan.vendor.ev=0
        T.fightPlans=function() return {plan} end
        UI.show('undercuts')
        UI.undercutTable.rows[1]:Click()
        local box=UI.fightBox
        local text=box.full()
        assert(text:find(F.Util.money(-41),1,true) and text:find(F.Util.money(0),1,true))
        assert(text:find('chance unknown',1,true) and text:find('—',1,true))
        plan.undercut.blocked='floor'
        plan.floor=30000
        UI.refreshUndercuts()
        assert(box.full():find('below your floor',1,true) and not UI.fightButtons.undercut:IsEnabled())""")

    def test_every_option_is_priced_and_the_best_advised(self):
        run(self.PLAN + '''local plan = T.fightPlans()[1]
        assert(plan and plan.ahead == 2 and plan.cheapest == 20000, 'the cheaper lots')
        for _, id in ipairs({'wait', 'undercut', 'buyout', 'vendor'}) do assert(plan[id], 'option ' .. id) end
        assert(plan.wait.p and plan.wait.p > 0 and plan.wait.p <= 1, 'a chance from the sales')
        local best = plan.best
        for _, o in ipairs(plan.options) do
            if o.ev and not o.blocked then assert(o.ev <= best.ev, o.id .. ' beats the advice') end
        end
        UI.show('undercuts'); UI.undercutTable.rows[1]:Click()
        local text = UI.fightBox.full()
        assert(text:find('(advised)', 1, true) and text:find('chance', 1, true), text)''')

    def test_undercut_below_the_floor_is_not_offered(self):
        run(self.PLAN + '''F.db.settings.minPricePercent = 0.96
        local plan = T.fightPlans()[1]
        assert(plan.undercut.blocked == 'floor' and plan.verdict ~= 'undercut')''')

    def test_buyout_goes_through_the_shopping_list(self):
        run(self.PLAN + '''local plan = T.fightPlans()[1]
        assert(T.fight(plan, 'buyout'))
        local e = F.Shopping.entry('i:30')
        assert(e and e.max < 25000 and e.qty == 2, 'the cheaper units, up to one step below my price')''')

    def test_answering_cancels_and_counts_the_rounds(self):
        run(self.PLAN + '''local plan = T.fightPlans()[1]
        assert(T.fight(plan, 'undercut') and T.rounds('i:30') == 1)
        assert(#T.fightPlans() == 0, 'a cancelled auction leaves the list')''')

class UndercutModelTests(unittest.TestCase):
    PLAN = AntiUndercutTests.PLAN

    def test_thin_sales_keep_the_chances_wide(self):
        run(QUIET_SETUP + '''local M = F.Market
        -- P(N >= k) for N ~ Poisson(m): the chances of a plain, known rate.
        local function atLeast(k, m)
            local term, below = math.exp(-m), 0
            for i = 0, k - 1 do below = below + term; term = term * m / (i + 1) end
            return 1 - below
        end
        -- 4 units seen in 1 hour: a plain rate says 2 sales in 5 hours are nearly certain.
        local thin = M.saleChances(4, 1, 5)(2)
        local plain = atLeast(2, 4 / (1 + 4) * 5)
        assert(thin < plain - 0.05, thin .. ' vs ' .. plain)
        -- With many sales the belief narrows to the plain rate.
        local rich = M.saleChances(4000, 1000, 5)(2)
        assert(math.abs(rich - atLeast(2, 4000 / 1004 * 5)) < 0.02, tostring(rich))
        assert(M.saleChances(3, 10, 0)(1) == 0 and M.saleChances(3, 10, 5)(0) == 1)''')

    def test_a_stack_sells_in_part(self):
        run(QUIET_SETUP + '''local M = F.Market
        local tail = M.saleChances(2000, 96, 24) -- about 500 a day
        local units = M.expectedSold(tail, 0, 80)
        assert(units > 79, 'a big demand sells the stack: ' .. units)
        local slow = M.saleChances(40, 96, 24) -- about 10 a day
        local part = M.expectedSold(slow, 0, 80)
        assert(part > 5 and part < 20, 'part of the stack, not nothing: ' .. part)''')

    def test_wait_counts_the_deposit_back_and_own_lots_ahead(self):
        run(self.PLAN + '''local alone = T.fightPlans()[1]
        owned[2] = {auctionID = 5, itemKey = {itemID = 30}, quantity = 1, buyoutAmount = 24000, status = 0, timeLeftSeconds = 43200}
        fire('OWNED_AUCTIONS_UPDATED')
        local plan
        for _, p in ipairs(T.fightPlans()) do if p.auction.auctionID == 6 then plan = p end end
        assert(plan.ownAhead == 1, 'my cheaper lot is ahead of this one')
        assert(plan.wait.p < alone.wait.p, 'and lowers its chance')
        local w = alone.wait
        local floorValue = w.units * F.Market.net(25000, 1) + (1 - w.units) * alone.fallback
        assert(w.ev > floorValue, 'the deposit comes back with the sale')''')

    def test_rival_answers_are_shown_and_taken_off_nothing(self):
        run(self.PLAN + '''F.db.settings.duration = 2 -- Auto would post for a shorter time
        local calm = T.fightPlans()[1]
        F.Market.undercutRate = function() return { cuts = 30, perHour = 30 / 14 } end
        F.Market.priceWar = function() return true end
        local fire_ = T.fightPlans()[1]
        assert(fire_.answers > 24, 'about 2 answers an hour: ' .. fire_.answers)
        assert(fire_.war, 'a price war')
        assert(calm.undercut.answered < 0.1 and fire_.undercut.answered > 0.9, 'a rival comes first')
        assert(fire_.undercut.units == calm.undercut.units, 'the sales were counted while rivals undercut')
        UI.show('undercuts'); UI.undercutTable.rows[1]:Click()
        local message = UI.warBar.text:GetText()
        assert(message:find('Linen Bag') and message:find('deposit'), message)
        T.fightPlans=function() return {fire_,fire_,fire_} end
        UI.refreshUndercuts()
        message = UI.warBar.text:GetText()
        assert(message:find('3 auctions') and not message:find('Linen Bag'), message)
        assert(UI.fightBox.full():find('Answer about', 1, true), UI.fightBox.full())''')

    def test_raise_clears_the_shelf_below_the_next_seller(self):
        run(self.PLAN + '''T.prices['i:30'].rows = {{unit = 20000, qty = 2}, {unit = 40000, qty = 1}}
        local plan = T.fightPlans()[1]
        local o = plan.raise
        assert(o and not o.blocked and o.target < 40000 and o.target > 25000, tostring(o and o.target))
        assert(o.units == 2 and o.cost == 40000 and o.ev, 'buys the two cheaper units')
        UI.show('undercuts'); UI.undercutTable.rows[1]:Click()
        assert(UI.fightBox.full():find('post all at', 1, true), UI.fightBox.full())
        assert(T.fight(plan, 'raise'))
        local e = F.Shopping.entry('i:30')
        assert(e and e.max < o.target and e.qty == 2 and e.resell == o.target)
        assert(#T.fightPlans() == 0, 'the auction was cancelled to post again at the target')''')

    def test_a_raise_the_order_cannot_cover_keeps_the_auction(self):
        run(self.PLAN + '''T.prices['i:30'].rows = {{unit = 20000, qty = 2}, {unit = 40000, qty = 1}}
        local plan = T.fightPlans()[1]
        plan.raise.units = 0
        local ok, why = T.fight(plan, 'raise')
        assert(not ok and why == 'nothing_to_fight', tostring(why))
        assert(#T.fightPlans() == 1, 'not cancelled')
        assert(not lastCall('CancelAuction'), 'no cancel was sent')''')

    def test_no_raise_without_room_above(self):
        run(self.PLAN + '''local plan = T.fightPlans()[1]
        assert(not plan.raise, 'nobody above and no sale price: nothing to raise to')''')

    def test_undercut_posts_are_counted_between_scans(self):
        run(QUIET_SETUP + '''local M = F.Market
        local function seq(t) local o = {} for _, l in ipairs(t) do for _, v in ipairs(l) do o[#o + 1] = v end end return o end
        local _, _, _, _, _, cuts = M.trackSales(seq{{100, 1, 3}, {150, 1, 3}}, seq{{100, 1, 3}, {150, 1, 3}, {90, 1, 3}, {95, 2, 3}}, 900)
        assert(cuts == 2, tostring(cuts))
        local h = {}
        M.recordSales(h, {}, 900, now, nil, 2)
        local r = M.undercutRate(h)
        assert(r and r.cuts == 2 and math.abs(r.perHour - 2 / (0.25 + 4)) < 1e-9, tostring(r and r.perHour))''')

class VendorMarginTests(unittest.TestCase):
    def test_the_old_default_margin_is_reset_once(self):
        run('''local D = ForeverFlip.Data
        local db = D.open({ settings = { vendorMargin = 20 } })
        assert(db.settings.vendorMargin == 0 and db.vendorMarginReset, 'the old default goes')
        db.settings.vendorMargin = 20
        db = D.open(db)
        assert(db.settings.vendorMargin == 20, 'a margin set again by the player stays')
        local fresh = D.open({})
        assert(fresh.settings.vendorMargin == 0, 'new players start without a margin')''')

class PacedVendorSaleTests(unittest.TestCase):
    def test_sell_all_sells_every_stack_in_batches_and_resends_dropped_ones(self):
        run(QUIET_SETUP + '''F.db.settings.vendorMargin = 0
        addItem(71, 'Murloc Fin', 28, 'commodity')
        local slot = 0
        for bag = 0, 1 do for s = 1, 12 do putBag(bag, s, 71, 1); slot = slot + 1 end end
        F.Data.market(F.db, F.Engine.scope()).history['c:71'] = { scan = { at = now, market = 20 } }
        T.setRouteChoice('c:71', 'vendor') -- both routes pay: the player chose the merchant
        -- The server ignores the first sale of every third stack (as in game: 17 of 24 taken).
        local use, n, tried = C_Container.UseContainerItem, 0, {}
        C_Container.UseContainerItem = function(bag, s)
            local k = bag .. ':' .. s
            n = n + 1
            if tried[k] or n % 3 ~= 0 then use(bag, s) end
            tried[k] = true
        end
        MerchantFrame:Show()
        local stacks = T.sellAllToVendor()
        assert(stacks == 24 and #soldToVendor <= T.VENDOR_BATCH, 'a first batch, not all 24 in one frame')
        assert(T.sellingToVendor())
        for _ = 1, 100 do run(0.1); if not T.sellingToVendor() then break end end
        assert(not T.sellingToVendor() and #soldToVendor == 24, #soldToVendor .. ' of 24 sold')
        local last = ForeverFlip.Log.last('trade')
        assert(last:find('sold 24 stacks'), last)''')

    def test_stock_left_in_the_bags_is_not_booked_as_sold(self):
        run(QUIET_SETUP + '''F.db.settings.vendorMargin = 0
        addItem(71, 'Murloc Fin', 28, 'commodity'); putBag(0, 1, 71, 4)
        local c = F.Data.char(F.db, F.Engine.owner())
        F.Data.addPosition(c, 'c:71', 'Murloc Fin', 4, 40, 'vendor', 28, now)
        C_Container.UseContainerItem = function() end -- the merchant never takes it
        MerchantFrame:Show(); T.sellAllToVendor()
        for _ = 1, 100 do run(0.1); if not T.sellingToVendor() then break end end
        assert(c.positions['c:71'] and c.positions['c:71'].qty == 4, 'still held')
        assert(ForeverFlip.Log.last('trade'):find('did not sell'), ForeverFlip.Log.last())''')


if __name__ == "__main__":
    unittest.main()
