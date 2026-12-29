"""The merchant window: purchases, layout, scrolling and refresh."""

import unittest

from test_addon import AXE, QUIET_SETUP, SETUP, run, runtime
from test_classic_ui import classic


class MerchantTests(unittest.TestCase):
    def test_items_that_do_not_stack_are_bought_one_call_each_and_only_what_fits(self):
        run(QUIET_SETUP + AXE + '''local offer = axeOffer(9)
        freeBagSlots = 5
        local ok, bought = F.Merchant.buy(offer)
        assert(ok and bought == 5, 'only what the bags hold: ' .. tostring(bought))
        assert(#merchantBought == 5 and merchantBought[1][2] == 1, 'one item per call (no Internal Bag Error)')''')

    def test_the_sell_list_holds_what_a_merchant_pays_most_for_except_hidden(self):
        run(QUIET_SETUP + '''F.db.settings.vendorMargin = 0
        addItem(71, 'Murloc Fin', 28, 'commodity'); addItem(72, 'Healing Potion', 75, 'commodity')
        addItem(73, 'Silk Cloth', 150, 'commodity'); addItem(74, 'Wool Cloth', 33, 'commodity')
        putBag(0, 1, 71, 4); putBag(0, 2, 72, 1); putBag(0, 3, 73, 2); putBag(0, 4, 74, 5)
        local history = F.Data.market(F.db, F.Engine.scope()).history
        for _, k in ipairs({ 'c:71', 'c:72', 'c:73' }) do history[k] = { scan = { at = now, market = 20 } } end
        history['c:74'] = { scan = { at = now, market = 5000 } } -- the auction house pays more
        T.hide('c:72', 'Healing Potion')
        local keys = {}
        for _, v in ipairs(T.vendorSellList()) do keys[#keys + 1] = v.key end
        assert(table.concat(keys, ',') == 'c:73,c:71', table.concat(keys, ','))
        MerchantFrame:Show()
        local stacks, money = T.sellAllToVendor()
        assert(stacks == 2 and money == 412 and soldToVendor[1].itemID == 73)''')

    def test_the_merchant_tab_and_button_sell_the_list(self):
        run(QUIET_SETUP + '''F.db.settings.vendorMargin = 0
        addItem(71, 'Murloc Fin', 28, 'commodity'); putBag(0, 1, 71, 4)
        F.Data.market(F.db, F.Engine.scope()).history['c:71'] = { scan = { at = now, market = 20 } }
        MerchantFrame:Show(); fire('MERCHANT_SHOW')
        assert(UI.merchantButton:IsShown() and UI.merchantButton:GetText() == 'Sell to vendor (1)', UI.merchantButton:GetText())
        UI.merchantTab:Click()
        assert(UI.merchantView:IsShown() and UI.merchantView.sellRows[1]:IsShown())
        UI.merchantView.sellAll:Click()
        assert(#soldToVendor == 1, 'one click sells it all')''')

OFFER = QUIET_SETUP + '''local h = F.Data.market(F.db, F.Engine.scope()).history
addItem(601, 'Ware A', 5, 'commodity'); addItem(602, 'Ware B', 5, 'commodity')
h['c:601'] = { scan = { at = now, market = 501 },
    flow = { hours = 20, sold = { 48, 48, 48, 48 }, pairs = 3, at = now, market = 501 } }
merchantItems = { { id = 601, price = 100 } }
local sent = {}
function BuyMerchantItem(i, n) sent[#sent + 1] = n end
MerchantFrame:Show(); fire('MERCHANT_SHOW'); UI.merchantTab:Click()
local row = UI.merchantView.rows[1]
local offer = row.buy.offer
'''


class MerchantOfferTests(unittest.TestCase):
    def test_a_second_click_does_not_count_the_first_delivery_again(self):
        run(OFFER + '''row.buy:Click()
        assert(#F.Merchant.offers() == 0, 'what is on its way is a day of sales already')
        assert(F.Merchant.buy(offer), 'a click on the row as it was')
        putBag(0, 1, 601, offer.qty); fire('BAG_UPDATE_DELAYED') -- the merchant refused the second one
        run(12); fire('BAG_UPDATE_DELAYED')
        local c = F.Engine.char()
        assert(#sent == 2 and #c.journal == 1 and c.positions['c:601'].qty == offer.qty, c.positions['c:601'].qty)''')

    def test_both_purchases_are_booked_when_both_arrive(self):
        run(OFFER + '''assert(F.Merchant.buy(offer) and F.Merchant.buy(offer))
        putBag(0, 1, 601, offer.qty); fire('BAG_UPDATE_DELAYED')
        putBag(0, 2, 601, offer.qty); fire('BAG_UPDATE_DELAYED')
        local c = F.Engine.char()
        assert(c.positions['c:601'].qty == 2 * offer.qty and c.positions['c:601'].cost == 200 * offer.qty)''')

    def test_a_row_the_merchant_changed_buys_nothing(self):
        for change in ('price = 1000', 'id = 602'):
            with self.subTest(change=change):
                run(OFFER + 'merchantItems[1].%s\nrow.buy:Click()\nassert(#sent == 0, sent[1])' % change)


class MerchantLayoutTests(unittest.TestCase):
    def test_one_sell_button_at_a_time_and_tooltips_on_rows(self):
        run(QUIET_SETUP + '''F.db.settings.vendorMargin = 0
        addItem(71, 'Murloc Fin', 28, 'commodity'); putBag(0, 1, 71, 4)
        F.Data.market(F.db, F.Engine.scope()).history['c:71'] = { scan = { at = now, market = 20 } }
        MerchantFrame:Show(); fire('MERCHANT_SHOW')
        assert(UI.merchantButton:IsShown(), 'the Merchant tab has the button')
        UI.merchantTab:Click()
        assert(not UI.merchantButton:IsShown(), 'the Forever Flip tab has Sell all instead')
        UI.merchantSelect(false)
        assert(UI.merchantButton:IsShown(), 'back on the Merchant tab')
        UI.merchantTab:Click()
        local row = UI.merchantView.sellRows[1]
        assert(row.bag == 0 and row.slot == 1 and type(row.scripts.OnEnter) == 'function', 'the row shows the bag item tooltip')
        fire('MERCHANT_CLOSED')
        assert(not UI.merchantButton:IsShown() and not UI.merchantView:IsVisible())''')

class MerchantScrollTests(unittest.TestCase):
    def test_more_offers_than_rows_scroll_with_the_mouse_wheel(self):
        run(QUIET_SETUP + '''local h = F.Data.market(F.db, F.Engine.scope()).history
        merchantItems = {}
        for i = 1, 7 do
            local id = 600 + i
            addItem(id, 'Ware ' .. i, 5, 'commodity')
            h['c:' .. id] = { scan = { at = now, market = 500 + i }, flow = { hours = 20, sold = { 48, 48, 48, 48 }, pairs = 3, at = now, market = 500 + i } }
            merchantItems[i] = { id = id, price = 100 }
        end
        MerchantFrame:Show(); fire('MERCHANT_SHOW'); UI.merchantTab:Click()
        local view = UI.merchantView
        assert(view.pages:GetText() == '1–3 / 7', view.pages:GetText())
        view.buyWheel(nil, -1); view.buyWheel(nil, -1); view.buyWheel(nil, -1); view.buyWheel(nil, -1)
        assert(view.pages:GetText() == '5–7 / 7', 'scrolled to the end: ' .. view.pages:GetText())
        view.pager[1]:Click()
        assert(view.pages:GetText() == '4–6 / 7', view.pages:GetText())
        view.pager[1]:Click()
        assert(view.pages:GetText() == '1–3 / 7' and not view.pager[1]:IsEnabled(), view.pages:GetText())''')

    def test_a_price_line_too_wide_for_the_row_drops_its_labels(self):
        # Vendor 36s 40c • AH 46s 00c ran onto a second line, over the next offer.
        run(QUIET_SETUP + '''measureText = true
        local h = F.Data.market(F.db, F.Engine.scope()).history
        addItem(601, 'Fine Light Crossbow', 5, 'commodity')
        h['c:601'] = { scan = { at = now, market = 4600 }, flow = { hours = 20, sold = { 48, 48, 48, 48 }, pairs = 3, at = now, market = 4600 } }
        merchantItems = { { id = 601, price = 3640 } }
        MerchantFrame:Show(); fire('MERCHANT_SHOW'); UI.merchantTab:Click()
        local row = UI.merchantView.rows[1]
        assert(row:IsShown() and row.prices:GetText():find('Vendor', 1, true), row.prices:GetText())
        assert(row.gain:GetText():find('each', 1, true), row.gain:GetText())
        row.prices.GetWidth = function() return 60 end
        UI.merchant(true)
        assert(not row.prices:GetText():find('Vendor', 1, true) and row.prices:GetText():find('->', 1, true), row.prices:GetText())
        assert(row.cost:GetText():find('/day', 1, true), row.cost:GetText())''')


    def test_the_deals_total_ends_before_buy_first_and_shows_whole_on_hover(self):
        # "Deals: 5 • all: cost ..., profit ..., expected 33s" ran under Buy first and Stop.
        classic().execute('''local UI=ForeverFlip.UI UI.show('deals:all') measureText = true
        local fs = UI.pageText
        fs:SetText('Deals: 5  •  all: cost 6g 18s, profit 1g 83s, expected 33s')
        fs.GetLeft = function() return 100 end
        UI.runButton:Show(); UI.runStop:Hide()
        UI.runButton.GetLeft = function() return 400 end
        UI.fitPageText()
        assert(fs.width == 400 - 100 - UI.PAGE_TEXT_GAP, tostring(fs.width))
        assert(UI.pageCut == fs:GetText(), 'the whole line on hover')
        UI.runButton.GetLeft = function() return 900 end
        UI.fitPageText()
        assert(fs.width == 0 and UI.pageCut == nil, 'room enough: nothing cut')
        UI.runStop:Show()
        UI.runStop.GetLeft = function() return 300 end
        UI.runButton.GetLeft = function() return 380 end
        UI.fitPageText()
        assert(fs.width == 300 - 100 - UI.PAGE_TEXT_GAP, 'Stop and Buy first stand at the end of this line')''')

class GoodsPurchaseTests(unittest.TestCase):
    OPEN = SETUP + r'''local F, UI = ForeverFlip, ForeverFlip.UI
        local said = {}
        F.Log.say = function(text) said[#said + 1] = text end
        local wallet = 1000000
        GetMoney = function() return wallet end
        addItem(72, 'Copper Rod', 10); addItem(73, 'Simple Wood', 10, 'commodity'); addItem(74, 'Arrows', 1, 'commodity')
        merchantItems = { { id = 72, price = 124 }, { id = 73, price = 35 }, { id = 74, price = 10, quantity = 80 } }
        MerchantFrame:Show(); fire('MERCHANT_SHOW')
        local MW = UI.merchantWin
        local function buy(row, amount)
            merchantBought = {}
            MW.amount:SetText(tostring(amount)); MW.refreshGoods(); MW.goods[row].buy:Click()
            local out = {}
            for _, b in ipairs(merchantBought) do out[#out + 1] = b[2] end
            return table.concat(out, ' ')
        end
    '''

    def test_more_than_a_stack_goes_in_calls_of_one_stack(self):
        run(self.OPEN + r'''
        assert(buy(1, 3) == '1 1 1', 'items that do not stack go one by one')
        assert(buy(2, 450) == '200 200 50', 'whole stacks, then the rest')
        assert(buy(3, 1) == '80' and MW.goods[3].buy:GetText() == 'Buy', 'a bundle is bought whole')
        assert(buy(3, 170) == '160 80' and MW.goods[3].buy:GetText() == 'Buy 240', MW.goods[3].buy:GetText())
        assert(#said == 0)''')

    def test_what_the_money_or_the_bags_do_not_allow(self):
        run(self.OPEN + r'''
        wallet = 300
        assert(buy(1, 3) == '' and said[1]:find('Not enough money', 1, true), 'no part of it is bought')
        wallet, freeBagSlots = 1000000, 2
        assert(buy(1, 3) == '1 1' and said[2]:find('room for 2 of 3', 1, true), tostring(said[2]))
        putBag(0, 1, 73, 150); freeBagSlots = 0
        assert(buy(2, 60) == '50' and said[3]:find('room for 50 of 60', 1, true), 'the open stack takes 50')
        assert(buy(1, 3) == '1', 'the game itself says that the bags are full')''')

    def test_a_purchase_redraws_once_a_frame_and_the_sale_lists_when_the_bags_rest(self):
        for start in (run, lambda code: classic().execute(code)):
            start(self.OPEN + r'''
            addItem(71, 'Murloc Fin', 28, 'commodity'); putBag(0, 1, 71, 4); putBag(0, 2, 73, 1)
            F.UI.merchant(true)
            local lists, ways, goods = 0, {}, 0
            local list, way, drawn = F.Trade.vendorSellList, F.Trade.sellWay, F.UI.merchantGoods
            F.Trade.vendorSellList = function(...) lists = lists + 1 return list(...) end
            F.Trade.sellWay = function(key, ...) ways[#ways + 1] = key return way(key, ...) end
            if drawn then F.UI.merchantGoods = function() goods = goods + 1 drawn() end end
            for i = 1, 5 do
                putBag(0, 2, 73, 1 + i)
                fire('PLAYER_MONEY'); fire('MERCHANT_UPDATE'); fire('BAG_UPDATE', 0); fire('BAG_UPDATE_DELAYED')
                F.Engine.merchantMoved()
                assert(lists == 0)
                run(0.05)
            end
            assert(lists == 0 and (not drawn or goods == 5), lists .. ' ' .. goods)
            run(0.4)
            assert(lists == 1, 'once the bags rest: ' .. lists)
            assert(#ways == 1 and ways[1] == 'c:73', 'only the item bought: ' .. table.concat(ways, ' '))
            F.Trade.hide('c:71', 'Murloc Fin'); F.UI.merchant(true)
            assert(lists == 2)''')


class MerchantRefreshTests(unittest.TestCase):
    def test_the_sell_list_empties_once_the_bags_settle(self):
        run(QUIET_SETUP + '''F.db.settings.vendorMargin = 0
        addItem(71, 'Murloc Fin', 28, 'commodity'); putBag(0, 1, 71, 4)
        F.Data.market(F.db, F.Engine.scope()).history['c:71'] = { scan = { at = now, market = 20 } }
        MerchantFrame:Show(); fire('MERCHANT_SHOW'); UI.merchantTab:Click()
        assert(UI.merchantView.sellRows[1]:IsShown(), 'listed before the sale')
        F.Trade.sellAllToVendor(); run(0.1); fire('BAG_UPDATE_DELAYED'); run(0.4)
        assert(not UI.merchantView.sellRows[1]:IsShown(), 'gone without another click')''')



class MerchantWindowTests(unittest.TestCase):
    def test_the_setting_keeps_the_games_merchant_window_with_a_way_to_ours(self):
        # A player asked to turn Forever Flip's merchant window off.
        run(SETUP + r'''local F, UI = ForeverFlip, ForeverFlip.UI
        addItem(72, 'Linen Cloth', 10); merchantItems[1] = { id = 72, price = 40 }
        assert(F.db.settings.merchantWindow == true, 'ours by default')
        MerchantFrame:Show(); fire('MERCHANT_SHOW')
        local MW = UI.merchantWin
        assert(MW.frame:IsShown() and not MW.back:IsShown(), 'ours opens')
        MerchantFrame:Hide(); fire('MERCHANT_CLOSED')
        F.db.settings.merchantWindow = false
        local alpha = 0
        function MerchantFrame:SetAlpha(a) alpha = a end
        function MerchantFrame:GetAlpha() return alpha end
        MerchantFrame:Show(); fire('MERCHANT_SHOW')
        assert(not MW.frame:IsShown() and MW.back:IsShown(), 'the game window, with Forever Flip beside it')
        fire('MERCHANT_UPDATE'); F.Engine.update(0.1)
        assert(not MW.frame:IsShown(), 'it stays on the game window for the visit')
        MW.back:Click()
        assert(MW.frame:IsShown() and not MW.back:IsShown(), 'the button opens ours')
        MerchantFrame:Hide(); fire('MERCHANT_CLOSED')
        MerchantFrame:Show(); fire('MERCHANT_SHOW')
        assert(not MW.frame:IsShown() and MW.back:IsShown(), 'the next visit starts on the game window again')''')

    def test_game_window_gives_back_a_visible_frame_even_when_it_was_read_faded(self):
        run(SETUP + r'''local F, UI = ForeverFlip, ForeverFlip.UI
        local alpha, scale = 0, 1 -- the game's frame still fading in when ours opened
        function MerchantFrame:SetAlpha(a) alpha = a end
        function MerchantFrame:GetAlpha() return alpha end
        function MerchantFrame:SetScale(s) scale = s end
        function MerchantFrame:GetScale() return scale end
        addItem(72, 'Linen Cloth', 10); merchantItems[1] = { id = 72, price = 40 }
        MerchantFrame:Show(); fire('MERCHANT_SHOW')
        local MW = UI.merchantWin
        MW.game:Click()
        assert(MerchantFrame:IsShown() and alpha == 1 and scale == 1, 'the game window is back: ' .. alpha .. ' ' .. scale)''')

    def test_game_window_puts_the_frame_back_where_the_panel_layout_had_it(self):
        run(SETUP + r'''local F, UI = ForeverFlip, ForeverFlip.UI
        local scale, points = 1, { { 'TOPLEFT', UIParent, 'TOPLEFT', 16, -116 } }
        function MerchantFrame:SetScale(s) scale = s end
        function MerchantFrame:GetScale() return scale end
        function MerchantFrame:GetNumPoints() return #points end
        function MerchantFrame:GetPoint(i) return unpack(points[i]) end
        function MerchantFrame:ClearAllPoints() points = {} end
        function MerchantFrame:SetPoint(p, rel, rp, x, y) points[#points + 1] = { p, rel, rp, x, y } end
        addItem(72, 'Linen Cloth', 10); merchantItems[1] = { id = 72, price = 40 }
        MerchantFrame:Show(); fire('MERCHANT_SHOW')
        -- the game's panel layout runs while the frame is shrunk: offsets divided by its scale
        points = { { 'TOPLEFT', UIParent, 'TOPLEFT', 16 / scale, -116 / scale } }
        UI.merchantWin.game:Click()
        assert(scale == 1 and #points == 1 and points[1][4] == 16 and points[1][5] == -116,
            'back on screen: ' .. tostring(points[1] and points[1][4]))''')

    def test_game_window_brings_the_frame_on_screen_when_the_layout_ran_after_it_opened(self):
        run(SETUP + r'''local F, UI = ForeverFlip, ForeverFlip.UI
        local scale, points = 1, {} -- the merchant event came before the panel layout anchored it
        function MerchantFrame:SetScale(s) scale = s end
        function MerchantFrame:GetScale() return scale end
        function MerchantFrame:GetNumPoints() return #points end
        function MerchantFrame:GetPoint(i) return unpack(points[i]) end
        function MerchantFrame:ClearAllPoints() points = {} end
        function MerchantFrame:SetPoint(p, rel, rp, x, y) points[#points + 1] = { p, rel, rp, x, y } end
        addItem(72, 'Linen Cloth', 10); merchantItems[1] = { id = 72, price = 40 }
        MerchantFrame:Show(); fire('MERCHANT_SHOW')
        points = { { 'TOPLEFT', UIParent, 'TOPLEFT', 16 / scale, -116 / scale } }
        UI.merchantWin.game:Click()
        assert(scale == 1 and #points == 1 and points[1][4] == 16 and points[1][5] == -116,
            'on screen: ' .. tostring(points[1] and points[1][4]))''')

    def test_the_game_window_is_parked_at_its_size_not_shrunk(self):
        run(SETUP + r'''local F, UI = ForeverFlip, ForeverFlip.UI
        enableHooks()
        function UpdateUIPanelPositions() MerchantFrame:ClearAllPoints(); MerchantFrame:SetPoint('TOPLEFT', UIParent, 'TOPLEFT', 16, -116) end
        local scale, alpha, points = 1, 1, {}
        function MerchantFrame:SetScale(s) scale = s end
        function MerchantFrame:GetScale() return scale end
        function MerchantFrame:SetAlpha(a) alpha = a end
        function MerchantFrame:GetAlpha() return alpha end
        function MerchantFrame:GetNumPoints() return #points end
        function MerchantFrame:GetPoint(i) return unpack(points[i]) end
        function MerchantFrame:ClearAllPoints() points = {} end
        function MerchantFrame:SetPoint(p, rel, rp, x, y) points[#points + 1] = { p, rel, rp, x, y } end
        addItem(72, 'Linen Cloth', 10); merchantItems[1] = { id = 72, price = 40 }
        local layout = UpdateUIPanelPositions
        MerchantFrame:Show(); UpdateUIPanelPositions(); fire('MERCHANT_SHOW')
        assert(scale == 1 and alpha == 0 and points[1][4] == -4000, 'parked off screen at its size')
        assert(UpdateUIPanelPositions == layout, 'no code of ours runs inside the game panel layout')
        local watch = UI.merchantWin.parkWatch
        UpdateUIPanelPositions() -- another panel opened: the layout brings it back
        watch:GetScript('OnUpdate')(watch, .016)
        assert(points[1][4] == -4000, 'parked again on the next frame')
        UI.merchantWin.game:Click()
        assert(alpha == 1 and points[1][4] == 16 and points[1][5] == -116, 'back where the layout had it')
        UpdateUIPanelPositions()
        watch:GetScript('OnUpdate')(watch, .016)
        assert(points[1][4] == 16 and not watch:IsShown(), 'the game window stays when it is the one in front')''')

    def test_game_window_gives_the_tabs_back_their_width(self):
        run(SETUP + r'''local F, UI = ForeverFlip, ForeverFlip.UI
        local scale = 1
        function MerchantFrame:SetScale(s) scale = s end
        function MerchantFrame:GetScale() return scale end
        local widths = {}
        for i = 1, 2 do
            local tab = CreateFrame('Button', 'MerchantFrameTab' .. i, MerchantFrame)
            widths[i] = 90 + i
            function tab:GetWidth() return widths[i] end
            function tab:SetWidth(w) widths[i] = w end
        end
        addItem(72, 'Linen Cloth', 10); merchantItems[1] = { id = 72, price = 40 }
        MerchantFrame:Show(); fire('MERCHANT_SHOW')
        -- the game sizes a tab to its caption while the frame is shrunk
        widths[1] = 14186
        UI.merchantWin.game:Click()
        assert(widths[1] == 91 and widths[2] == 92, 'tab widths: ' .. widths[1] .. ' ' .. widths[2])''')

    def test_game_window_keeps_a_frame_the_player_sees(self):
        run(SETUP + r'''local F, UI = ForeverFlip, ForeverFlip.UI
        local points = {}
        function MerchantFrame:GetNumPoints() return #points end
        function MerchantFrame:GetPoint(i) return unpack(points[i]) end
        function MerchantFrame:ClearAllPoints() points = {} end
        function MerchantFrame:SetPoint(p, rel, rp, x, y) points[#points + 1] = { p, rel, rp, x, y } end
        addItem(72, 'Linen Cloth', 10); merchantItems[1] = { id = 72, price = 40 }
        MerchantFrame:Show(); fire('MERCHANT_SHOW')
        points = { { 'TOPLEFT', UIParent, 'TOPLEFT', 300, -200 } } -- moved by another addon
        UI.merchantWin.game:Click()
        assert(points[1][4] == 300 and points[1][5] == -200, 'left where it was')''')

    def test_a_click_buys_the_amount_set_and_rows_say_what_you_hold(self):
        run(SETUP + r'''local F, UI = ForeverFlip, ForeverFlip.UI
        addItem(72, 'Linen Cloth', 10, 'commodity'); merchantItems[1] = { id = 72, price = 40 }
        putBag(0, 1, 72, 7)
        local bought
        F.Compat.merchantBuy = function(i, qty) bought = { i, qty } end
        MerchantFrame:Show(); fire('MERCHANT_SHOW')
        local MW = UI.merchantWin
        local row = MW.goods[1]
        assert(row.info:GetText():find('you have 7', 1, true), row.info:GetText())
        MW.amount:SetText('5')
        row:Click()
        assert(not bought, 'a click on the item itself never buys')
        row.buy:Click()
        assert(bought and bought[1] == 1 and bought[2] == 5, 'five bought with one click')
        merchantItems[1].available=2
        row.buy:Click()
        assert(bought[2]==2,'use current stock when a merchant sells out')''')

    def test_long_totals_share_the_footer_with_the_wallet_and_repair_cost(self):
        run(SETUP + r'''
        local F, UI=ForeverFlip, ForeverFlip.UI
        F.Compat.repairCost=function() return 12345678 end
        F.Trade.vendorSellList=function()
            return {{bag=0,slot=1,id=10,key='c:10',price=12345678,count=1}}
        end
        MerchantFrame:Show(); fire('MERCHANT_SHOW')
        local win, sell=UI.merchantWin, UI.merchantButton
        win.money.GetStringWidth=function() return 140 end
        UI.merchant(true)
        assert(sell:IsShown() and sell:GetText()=='Sell to vendor (1)', sell:GetText())
        -- The line in front of the buttons is the short one of the page.
        local line=#win.status:GetText()*7
        local function room() return win.repair:GetSize()+sell:GetSize()+line+52 end
        local shown=win.repair:GetText():gsub('|c%x%x%x%x%x%x%x%x',''):gsub('|r','')
        assert(win.repair:GetSize()-(#win.repair:GetText()-#shown)*7+sell:GetSize()+line+52<=win.frame:GetSize(),room())
        tooltipLines={}
        sell.scripts.OnEnter(sell)
        assert(GameTooltip:GetText()=='Sell to this merchant' and table.concat(tooltipLines,'\n'):find('1,234',1,true))
        ''')

    def test_the_hover_lists_what_goes_and_for_how_much(self):
        for in_classic in (False, True):
            with self.subTest(classic=in_classic):
                lua = classic() if in_classic else runtime()
                lua.execute(('' if in_classic else SETUP) + r'''
                local F, UI=ForeverFlip, ForeverFlip.UI
                addItem(71,'Murloc Fin',28,'commodity'); addItem(72,'Linen Cloth',10,'commodity')
                F.Trade.vendorSellList=function()
                    return {{bag=0,slot=1,id=71,key='c:71',link='|Hitem:71|h[Murloc Fin]|h',price=100,count=5},
                        {bag=0,slot=2,id=71,key='c:71',link='|Hitem:71|h[Murloc Fin]|h',price=60,count=3},
                        {bag=0,slot=3,id=72,key='c:72',link='|Hitem:72|h[Linen Cloth]|h',price=900,count=9}}
                end
                MerchantFrame:Show(); fire('MERCHANT_SHOW')
                local sell=UI.merchantButton
                assert(sell:GetText():find('(3)',1,true), sell:GetText()) -- three slots, two items
                tooltipLines={}
                sell.scripts.OnEnter(sell)
                local said=table.concat(tooltipLines,'\n')
                local cloth, fin=said:find('Linen Cloth x9',1,true), said:find('Murloc Fin x8',1,true)
                assert(cloth and fin and cloth<fin, said)
                assert(said:find('Bag slots emptied = 3',1,true), said)
                assert(said:find('You receive = '..F.Util.money(1060),1,true), said)''')

    def test_the_window_has_its_own_switch(self):
        run(SETUP + r'''local F, UI=ForeverFlip, ForeverFlip.UI
        MerchantFrame:Show(); fire('MERCHANT_SHOW')
        local MW=UI.merchantWin
        assert(MW.always:GetChecked())
        MW.always:SetChecked(false); MW.always:Click()
        assert(F.db.settings.merchantWindow==MW.always:GetChecked() and MW.frame:IsShown(), 'this visit goes on')
        F.db.settings.merchantWindow=false
        MerchantFrame:Hide(); fire('MERCHANT_CLOSED'); MerchantFrame:Show(); fire('MERCHANT_SHOW')
        assert(not MW.frame:IsShown() and MW.back:IsShown())
        MW.back:Click()
        assert(MW.frame:IsShown() and not MW.always:GetChecked(), 'and can be turned on again there')''')


FILTER = SETUP + r'''local F, UI = ForeverFlip, ForeverFlip.UI
for i = 1, 4 do addItem(80 + i, 'Ware ' .. i, 5, 'commodity') end
local purse = 100
GetMoney = function() return purse end
merchantItems = { { id = 81, price = 40 }, { id = 82, price = 500 }, { id = 83, price = 60, available = 0 }, { id = 84, price = 90 } }
MerchantFrame:Show(); fire('MERCHANT_SHOW')
local MW = UI.merchantWin
local pointed
for _, r in ipairs(MW.goods) do r.IsMouseOver = function() return r == pointed end end
local function listed()
    local out = {}
    for _, r in ipairs(MW.goods) do if r:IsShown() then out[#out + 1] = r.goods end end
    return table.concat(out, ',')
end
local function filter(on) MW.buyable:SetChecked(on); MW.buyable:GetScript('OnClick')(MW.buyable) end
'''


class BuyableFilterTests(unittest.TestCase):
    def test_only_goods_in_stock_that_the_player_can_pay_for(self):
        run(FILTER + r'''assert(listed() == '1,2,3,4' and not MW.buyable:GetChecked(), 'off by default')
        filter(true)
        assert(listed() == '1,4', listed())
        assert(F.db.settings.merchantBuyable == true)
        MW.goods[2].buy:Click()
        assert(#merchantBought == 1 and merchantBought[1][1] == 4, 'the merchant\'s own number of the item')
        purse = 1000; UI.merchant(true)
        assert(listed() == '1,2,4', listed())
        filter(false)
        assert(listed() == '1,2,3,4' and F.db.settings.merchantBuyable == false)''')

    def test_tokens_the_player_lacks_count_as_well(self):
        run(FILTER + r'''CanAffordMerchantItem = function(i) return i ~= 1 end
        filter(true)
        assert(listed() == '4', listed())
        CanAffordMerchantItem = nil
        UI.merchant(true)
        assert(listed() == '1,4', listed())''')

    def test_nothing_to_buy_is_said_and_the_choice_is_remembered(self):
        run(FILTER + r'''purse = 0
        filter(true)
        assert(listed() == '' and MW.goodsEmpty:IsShown())
        fire('MERCHANT_CLOSED'); MerchantFrame:Hide()
        purse = 100
        MerchantFrame:Show(); fire('MERCHANT_SHOW')
        assert(MW.buyable:GetChecked() and listed() == '1,4' and not MW.goodsEmpty:IsShown(), listed())''')

    def test_rows_do_not_move_under_the_pointer_after_a_purchase(self):
        # The next item would slide under the pointer and a second click would buy it.
        run(FILTER + r'''filter(true)
        local row = MW.goods[1]
        pointed = row
        purse = 30; UI.merchant(true)
        assert(listed() == '1,4' and row.goods == 1, 'held: ' .. listed())
        pointed = nil
        row:GetScript('OnLeave')(row)
        assert(listed() == '', 'filtered once the pointer is gone: ' .. listed())''')


class ItemClickTests(unittest.TestCase):
    CLICKS = FILTER + r'''
    local held, asked = {}, {}
    IsModifiedClick = function(action) return held[action] or false end
    HandleModifiedItemClick = function(item, place)
        asked[#asked + 1] = { item, place }
        return held.DRESSUP or false
    end
    '''

    def test_ctrl_click_opens_the_dressing_room_beside_our_window(self):
        run(self.CLICKS + r'''
        held.DRESSUP = true
        local points
        DressUpFrame = CreateFrame('Frame', 'DressUpFrame', UIParent)
        DressUpFrame:Show()
        local function box(f, left, right) f.GetLeft = function() return left end; f.GetRight = function() return right end
            f.GetEffectiveScale = function() return 1 end; f.GetWidth = function() return right - left end end
        box(UIParent, 0, 1400); box(MW.frame, 40, 540); box(DressUpFrame, 370, 820)
        DressUpFrame.SetPoint = function(_, ...) points = { ... } end
        MW.goods[3]:GetScript('OnClick')(MW.goods[3], 'LeftButton')
        assert(#asked == 1 and asked[1][1] == link(83), 'a sold-out item can be looked at too')
        assert(points[1] == 'TOPLEFT' and points[2] == MW.frame and points[3] == 'TOPRIGHT', 'at the right')
        box(MW.frame, 880, 1380)
        MW.goods[1]:GetScript('OnClick')(MW.goods[1], 'LeftButton')
        assert(points[1] == 'TOPRIGHT' and points[3] == 'TOPLEFT', 'at the left where the screen ends')
        assert(#merchantBought == 0)''')

    def test_no_click_on_an_item_buys(self):
        run(self.CLICKS + r'''
        local row, bought = MW.goods[1], 0
        F.Compat.buyback = function() bought = bought + 1 end
        for _, mouse in ipairs({ 'LeftButton', 'RightButton' }) do
            row:GetScript('OnClick')(row, mouse)
            MW.buyback[1]:GetScript('OnClick')(MW.buyback[1], mouse)
        end
        assert(#merchantBought == 0 and bought == 0)''')

    def test_shift_click_on_buy_takes_a_stack_but_links_while_chat_is_typed(self):
        run(self.CLICKS + r'''
        local typing, linked = true, 0
        held.CHATLINK = true
        IsShiftKeyDown = function() return true end
        GetMoney = function() return 1000000 end
        F.Compat.typingChat = function() return typing end
        F.Compat.insertLink = function() linked = linked + 1 return true end
        MW.goods[1].buy:Click()
        assert(linked == 1 and #merchantBought == 0)
        typing = false
        MW.goods[1].buy:Click()
        assert(linked == 1 and #merchantBought == 1 and merchantBought[1][2] == 200, merchantBought[1][2])''')


class MerchantPlaceTests(unittest.TestCase):
    def test_sell_junk_stands_between_repair_and_sell_to_vendor(self):
        run(FILTER + r'''F.Compat.repairCost = function() return 0 end
        local rightOf = {}
        for _, b in ipairs({ MW.repair, MW.junk }) do
            b.SetPoint = function(self, _, rel) rightOf[self] = rel end
        end
        UI.merchant(true)
        assert(MW.junk:IsShown() and MW.repair:IsShown())
        assert(rightOf[MW.junk] == UI.merchantButton and rightOf[MW.repair] == MW.junk)
        MW.page('buyback')
        assert(not MW.junk:IsShown())''')

    def test_the_three_buttons_stay_inside_the_window_in_both_languages(self):
        for language, short in (('en', 'Repair: '), ('uk', 'Ремонт: ')):
            with self.subTest(language=language):
                run(FILTER + r'''measureText = true
                F.Locale.apply('LANG')
                local many = {}
                for i = 1, 14 do many[i] = { bag = 0, slot = i, id = 81, key = 'c:81', price = 100, count = 1 } end
                F.Trade.vendorSellList = function() return many end
                F.Trade.junkList = function() return many end
                F.Compat.repairCost = function() return 12345678 end
                for _, b in ipairs({ MW.repair, MW.junk, UI.merchantButton }) do
                    local label = {}
                    function label:GetUnboundedStringWidth()
                        local plain = b:GetText():gsub('|c%x%x%x%x%x%x%x%x', ''):gsub('|r', ''):gsub('|T.-|t', '  ')
                        return select(2, plain:gsub('[^\128-\191]', '')) * CHAR_WIDTH
                    end
                    b.GetFontString = function() return label end
                end
                UI.merchant(true)
                local taken = 8.8 + 7 + 7
                for _, b in ipairs({ MW.repair, MW.junk, UI.merchantButton }) do taken = taken + (b:GetSize()) end
                assert(taken <= 496.9 - 2 * 14.9, taken)
                assert((MW.repair:GetText():find('SHORT', 1, true) ~= nil) == ('LANG' == 'uk'), MW.repair:GetText())
                assert(MW.status:GetText() == '', 'no half word in front of them')
                F.Compat.repairCost = function() return 0 end
                F.Trade.junkList = function() return {} end
                F.Trade.vendorSellList = function() return {} end
                UI.merchant(true)
                assert(not MW.repair:GetText():find('SHORT', 1, true))'''.replace('LANG', language).replace('SHORT', short))


if __name__ == "__main__":
    unittest.main()
