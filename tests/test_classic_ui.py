"""The original tab, compact window and dialogs running on the current trading engine."""

import unittest

from test_addon import HERE, SETUP, load_lua, lupa, toc_files
from test_site_demand import SITE


def classic(language="en", welcome=False):
    lua = lupa.LuaRuntime(unpack_returned_tuples=True)
    load_lua(lua, HERE / "mock.lua")
    for path in toc_files():
        load_lua(lua, path)
    lua.globals().savedLanguage = language
    lua.globals().showWelcome = welcome
    lua.execute("""
        ForeverFlipData = {settings={language=savedLanguage, classicUI=true}, introSeen=not showWelcome}
        fire('ADDON_LOADED','ForeverFlip')
        F, UI = ForeverFlip, ForeverFlip.UI
        assert(UI.classic and not UI.win and not UI.theme)
        local s=F.db.settings
        for _,k in ipairs(F.Rules.CORE) do s[k]=F.Data.PRESETS.balanced[k] end
        s.mode, s.vendorMargin, s.vendorMinDeal, s.vendorMinROI='expert',0,0,0
        fire('AUCTION_HOUSE_SHOW')
        if not showWelcome then UI.frame:Show() end
    """)
    lua.execute(SETUP)
    return lua


def clean(lua):
    lua.execute("assert(not (F.db.errors and F.db.errors[1]), F.db.errors and F.db.errors[1] and F.db.errors[1].message)")


class ClassicUI(unittest.TestCase):
    def test_classic_opens_as_its_settings_say(self):
        lua = classic()
        lua.execute(r"""
            local s = F.db.settings
            UI.show('settings:display')
            local function press(caption)
                for _, w in ipairs(widgets) do
                    if w.kind == 'Button' and w:IsVisible() and w:GetText() == caption then w:Click() return end
                end
                error('missing ' .. caption)
            end
            local function visit()
                fire('AUCTION_HOUSE_CLOSED')
                UI.frame:Hide()
                fire('AUCTION_HOUSE_SHOW')
                return UI.frame:IsShown(), UI.simple and UI.simple:IsShown() or false
            end
            assert(s.openSimple == nil and s.mode == 'expert')
            press('Selling')
            assert(s.openPage == 'sell:sale')
            local tab, simple = visit()
            assert(tab and not simple and UI.section == 'sell', 'the Forever Flip tab at My items')
            UI.show('settings:display')
            press('Buy')
            assert(s.startTab == 'buy')
            tab, simple = visit()
            assert(not tab and not simple, "the game's own Buy tab")
            UI.frame:Show()
            UI.show('settings:display')
            press('Simple')
            assert(s.openSimple == true)
            s.mode = 'expert' -- switched during the visit
            tab, simple = visit()
            assert(simple and s.mode == 'simple')
        """)
        clean(lua)

    def test_classic_shows_the_deal_notice_with_its_two_buttons(self):
        lua = classic()
        lua.execute(r"""
            local s = F.db.settings
            s.alerts, s.alertDuration = true, 4
            F.Engine.emit('dealNotice', 'Copper Ore', 1200, 'c:71')
            local w = UI.dealNotice
            assert(w:IsShown() and w.caption:GetText() == 'Copper Ore' and w.gain:GetText():find('+', 1, true))
            assert(w.open:GetText() == 'Open Buy' and w.hide:GetText() == 'Hide 4s', w.hide:GetText())
            w.IsMouseOver = function() return false end
            w.scripts.OnUpdate(w, 1.5)
            assert(w.hide:GetText() == 'Hide 3s', w.hide:GetText())
            w.hide:Click()
            assert(not w:IsShown())
        """)
        clean(lua)

    def test_classic_offers_approve_once_beyond_the_selling_limits(self):
        lua = classic()
        lua.execute(r"""
            local T, s = F.Trade, F.db.settings
            s.maxPricePercent = 0
            C_AuctionHouse.GetAvailablePostCount = function() return 20 end
            T.wayFree = function() return true end
            T.postShown = function() return true end
            local function price() T.prices['c:10'] = { at = F.Engine.clock(), rows = { { unit = 90000, qty = 100 } } } end
            UI.show('sell:sale')
            putBag(0, 1, 10, 20)
            fire('BAG_UPDATE_DELAYED')
            price()
            F.Rules.apply(s, { listingCap = 1 }, { listingCap = 'exact' })
            owned = { { auctionID = 5, itemKey = { itemID = 10 }, quantity = 1, buyoutAmount = 99000, status = 0 } }
            fire('OWNED_AUCTIONS_UPDATED')
            UI.selectSell(F.AH.bagItems()[1])
            price()
            UI.refresh()
            assert(UI.postButton:GetText() == 'Approve once' and UI.postButton:IsEnabled(), UI.postButton:GetText())
            assert(rawget(UI.postButton, 'limits'):find('Active listing cap: 1 allowed, 1 on sale now.', 1, true))
            assert(not lastCall('PostCommodity'))
            UI.setMode('simple')
            UI.simpleState.tab = 'sell'
            UI.refresh()
            local w = UI.simple
            assert(w.main:GetText() == 'Approve once' and w.rows[1].key == 'c:10', w.main:GetText())
            w.wheelPress:Click()
            assert(not lastCall('PostCommodity'), 'the wheel keeps to the limits')
            w.main:Click()
            assert(lastCall('PostCommodity')[4] == 20, tostring(F.Engine.message))
        """)
        clean(lua)

    def test_classic_merchant_restores_only_native_controls_that_were_visible(self):
        lua = classic()
        lua.execute(r'''
            MerchantItem1 = CreateFrame('Frame'); MerchantItem1:Show()
            MerchantItem2 = CreateFrame('Frame'); MerchantItem2:Hide()
            MerchantRepairAllButton = CreateFrame('Frame'); MerchantRepairAllButton:Hide()
            fire('MERCHANT_SHOW')
            UI.merchantTab:Click()
            assert(not MerchantItem1:IsShown() and not MerchantItem2:IsShown())
            UI.merchantSelect(false)
            assert(MerchantItem1:IsShown() and not MerchantItem2:IsShown() and not MerchantRepairAllButton:IsShown())
        ''')
        clean(lua)

    def test_classic_approximate_sale_chance_keeps_status_colour(self):
        lua = classic()
        lua.execute(r'''
            F.Deals.saleChanceOf = function(key, price, qty)
                assert(key == 'g:500:sword of the eagle' and price == 25000 and qty == 1)
                return 0.5, true
            end
            local text = UI.dealSaleChanceText({key='g:500:sword of the eagle', mode='flip', exit=25000}, now)
            assert(text:find('~50%', 1, true) and text:find(UI.C.gold, 1, true), text)
        ''')
        clean(lua)

    def test_classic_transfer_shows_selling_house_demand_and_scan_ages(self):
        lua = classic()
        lua.execute(r'''
            local now = F.Engine.clock()
            F.Transfer.trip = function() return nil end
            F.Transfer.plan = function()
                return {from='Me-Realm-Alliance', to='Me-Realm-Neutral', cost=100, profit=50, slots=1,
                    lines={{key='c:10', name='Linen Cloth', qty=2, max=40, sell=100, profit=20}}}
            end
            F.Transfer.scannedAt = function(scope) return scope == 'Me-Realm-Alliance' and now - 60 or now - 120 end
            F.Deals.houseSales = function() return 3.5, 0.5, true end
            UI.show('transfer'); UI.refresh()
            local row = UI.transferState.table.rows[1]
            assert(row.cols[5]:GetText():find('~3.5', 1, true), row.cols[5]:GetText())
            assert(row.cols[6]:GetText():find('~50%', 1, true), row.cols[6]:GetText())
            assert(not UI.transferState.totals:GetText():find('Alliance AH', 1, true))
            assert(UI.transferState.totals:GetText():find('min ago', 1, true))
        ''')
        clean(lua)

    def test_classic_transfer_names_an_item_the_game_loads_after_the_trip_was_worked_out(self):
        # The trip has no name for an item the client had not loaded yet, and its row stayed without one.
        lua = classic()
        lua.execute(r'''
            F.Transfer.scannedAt = function() return now - 60 end
            F.Transfer.plan = function()
                return {from='Me-Realm-Alliance', to='Me-Realm-Neutral', cost=100, profit=50, slots=1,
                    lines={{key='c:10', qty=2, max=40, sell=100, profit=20}}}
            end
            local info, loaded = F.Compat.itemInfo, false
            F.Compat.itemInfo = function(id) if id ~= 10 or loaded then return info(id) end end
            local asked
            F.AH.requestItem = function(id) asked = id end
            local name = info(10)
            UI.show('transfer'); UI.refresh()
            local row = UI.transferState.table.rows[1]
            assert(row.name:GetText() == 'item:10' and asked == 10, row.name:GetText())
            loaded = true
            UI.refresh()
            assert(row.name:GetText():find(name, 1, true), row.name:GetText())
            -- The same on a trip under way.
            F.Transfer.trip = function()
                return {from='Me-Realm-Alliance', to='Me-Realm-Neutral',
                    items={['c:10']={qty=2, bought=0, max=40, sell=100, net=50}}}
            end
            UI.refresh()
            assert(row.name:GetText():find(name, 1, true), row.name:GetText())
        ''')
        clean(lua)

    def test_advisor_formatting_is_shared_with_the_modern_window(self):
        lua = classic()
        lua.execute(r'''
            assert(UI.common.returnText(0.35) == '+35%')
            assert(UI.common.returnText(9) == 'x10')
            assert(UI.common.returnText(12.4) == 'x13')
            assert(UI.common.houseName('realm-neutral') == 'neutral')
            assert(UI.common.houseName('realm-alliance') == 'alliance')
            assert(UI.common.houseName('realm') == 'realm')
        ''')
        clean(lua)

    def test_classic_tooltip_reuses_shared_price_and_money_formatting(self):
        lua = classic()
        lua.execute(r'''
            assert(UI.priceWhy == UI.common.priceWhy)
            assert(UI.signed == UI.common.signed)
            assert(UI.signed(125):sub(1, 10) == '|cff40ff40' and UI.signed(125):find('+', 11, true))
            assert(UI.signed(-125):sub(1, 10) == '|cffff6060' and UI.signed(-125):find('-', 11, true))
        ''')
        clean(lua)

    def test_classic_analytics_views_clear_rows_between_lists(self):
        lua = classic()
        lua.execute(r'''
            F.Analytics.market = function()
                return {gaps={{key='c:10', market=100, cheap=90, change=0.1, perDay=2}}, items=1}
            end
            UI.marketView = 'gaps'
            UI.refreshAnalytics()
            assert(UI.marketTable.rows[1]:IsShown() and not UI.marketTable.rows[2]:IsShown())
            UI.refreshResults({items={{key='c:10', profit=10, earned=20, sales=2, roi=0.5}}})
            assert(UI.marketTable.rows[1]:IsShown() and not UI.marketTable.rows[2]:IsShown())
            F.Analytics.strategies = function()
                return {{label='resale', profit=10, sold=1, qty=2, roi=0.5, perDay=1, lots=2, held=3, lost=4}}
            end
            UI.refreshStrategies(7)
            assert(UI.marketTable.rows[1]:IsShown() and not UI.marketTable.rows[2]:IsShown())
        ''')
        clean(lua)

    def test_classic_bid_pages_keep_their_compact_tables_and_footers(self):
        lua = classic()
        lua.execute(r'''
            assert(#UI.bidTable.rows == 15 and UI.bidText)
            assert(#UI.myBidTable.rows == 15 and UI.myBidText)
            assert(#UI.undercutTable.rows == 10 and UI.fightBox)
            UI.show('bids')
            assert(UI.bidButton:IsShown() and UI.bidCheck:IsShown())
            UI.show('mybids')
            assert(UI.myBidBuyout:IsShown() and UI.myBidAgain:IsShown())
        ''')
        clean(lua)

    def test_classic_item_action_opens_the_shopping_list_with_quantity(self):
        lua = classic()
        lua.execute(r'''
            F.Shopping.add('c:10', 500, 20, 'Linen Cloth')
            UI.shopLink('c:10', link(10), 7)
            assert(UI.section == 'shop' and UI.shopSelected == 'c:10')
            assert(UI.shopTable and UI.shopTable.rows[1].key == 'c:10')
            assert(UI.shopBar:IsShown(), 'the selected rule keeps its purchase controls')
        ''')
        clean(lua)

    def test_classic_item_action_can_start_a_new_shopping_rule(self):
        lua = classic()
        lua.execute(r'''
            UI.shopLink('c:10', link(10), 7)
            assert(UI.section == 'shop' and UI.shopItem:GetText() == 'Linen Cloth')
            assert(UI.shopQty:GetText() == '7' and UI.shopMax ~= nil)
            assert(F.Deals.search and F.Deals.search.key == 'c:10')
        ''')
        clean(lua)

    def test_classic_shopping_add_accepts_a_link_and_keeps_vendor_recipe_columns(self):
        lua = classic()
        lua.execute(r'''
            UI.show('shop')
            UI.shopItem:SetText(link(30)); UI.shopMax:SetText('3g'); UI.shopQty:SetText('2')
            UI.shopAdd:Click()
            assert(F.Shopping.saved('i:30') and F.Shopping.saved('i:30').max == 30000)
            UI.refresh()
            local row = UI.shopTable.rows[1]
            assert(row.cols[5]:GetText() ~= nil and row.cols[6]:GetText() ~= nil,
                'vendor and recipe estimates remain visible')
        ''')
        clean(lua)

    def test_the_shopping_list_works_as_the_modern_one(self):
        for language in ("en", "uk"):
            with self.subTest(language=language):
                lua = classic(language)
                lua.execute(r'''
                    fullScan(); UI.show('shop')
                    assert(not UI.shopRemove:IsEnabled() and not UI.shopRemoveAll:IsEnabled())
                    -- Add item: a name typed in the window lists what the house knows, a click fills the limits.
                    UI.shopAddItem:Click()
                    local w=UI.itemPicker
                    assert(w:IsShown() and not UI.shopAdd:IsEnabled())
                    UI.shopItem:SetText('Linen Cl'); UI.shopItem:GetScript('OnTextChanged')(UI.shopItem)
                    assert(w.list.rows[1]:IsShown(), 'items of that name are listed')
                    w.list.rows[1]:Click()
                    assert(UI.shopItem:GetText():find('Linen'), UI.shopItem:GetText())
                    UI.shopMax:SetText('3s'); UI.shopQty:SetText('4')
                    assert(UI.shopAdd:IsEnabled()); UI.shopAdd:Click(); UI.refresh()
                    local key=UI.shopSelected
                    assert(key and F.Shopping.saved(key).max==300 and not w:IsShown(), tostring(key))
                    -- Edit opens the same window with the limits of the item.
                    UI.shopEdit:Click()
                    assert(w:IsShown() and UI.shopMax:GetText()==F.Util.plainMoney(300) and UI.shopQty:GetText()=='4')
                    UI.shopQty:SetText('9'); UI.shopAdd:Click()
                    assert(F.Shopping.saved(key).qty==9)
                    -- Hide item moves it to the page of its own, Show again brings it back.
                    UI.shopIgnore:Click()
                    assert(not F.Shopping.saved(key) and F.Shopping.blocked(key) and #UI.shopTable.sorted==0)
                    UI.show('shop:hidden'); UI.refresh()
                    assert(UI.shopTable==UI.hiddenTable and UI.hiddenTable.rows[1].key==key)
                    assert(not UI.shopBuy:IsShown() and not UI.shopRemove:IsShown() and not UI.shopShow:IsEnabled())
                    UI.hiddenTable.rows[1]:Click(); assert(UI.shopShow:IsEnabled()); UI.shopShow:Click()
                    assert(not F.Shopping.blocked(key))
                    UI.show('shop'); UI.refresh()
                    assert(UI.shopTable==UI.watchTable and F.Shopping.saved(key))
                ''')
                clean(lua)

    def test_classic_draft_uses_exact_key_and_edits_survive_refresh(self):
        lua = classic()
        lua.execute(r'''
            UI.shopLink('c:10', link(10), 7)
            F.Shopping.find = function() error('a draft already has its exact item key') end
            UI.shopMax:SetText('5s')
            UI.shopQty:SetText('0')
            UI.shopAdd:Click()
            assert(not F.Shopping.saved('c:10'))
            UI.shopQty:SetText('7')
            UI.shopAdd:Click()
            assert(F.Shopping.saved('c:10').qty==7)
            local plan=UI.shopPlanner
            assert(UI.shopSelected=='c:10' and not UI.itemPicker:IsShown() and not plan:IsShown())
            UI.shopPlanButton:Click()
            assert(plan:IsShown() and not UI.shopBar.text:IsShown(), 'the plan takes the place of the lines')
            plan.budget:SetText('1g')
            UI.refresh()
            assert(plan.budget:GetText()=='1g')
            plan.save:Click()
            assert(F.Shopping.saved('c:10').plan.budget==10000 and not plan:IsShown())
        ''')
        clean(lua)

    def test_classic_my_bids_disables_a_planned_answer_and_shows_the_reason(self):
        lua = classic()
        lua.execute(r'''
            F.Bids.mine = function()
                return {{ auctionID = 77, key = 'i:30', id = 30, name = 'Linen Bag', qty = 1,
                    mine = 500, next = 700, buyout = 900, value = 2000, status = 'outbid',
                    advice = 'planned_later', waiting = 'hours', waitingArg = 23, live = true,
                    plan = { budget = 1000, spent = 0, perDay = 1 } }}
            end
            UI.show('mybids'); UI.refresh()
            UI.myBidTable.rows[1]:Click(); UI.refresh()
            assert(not UI.myBidAgain:IsEnabled() and not UI.myBidBuyout:IsEnabled())
            assert(UI.myBidText:GetText():find('waits until', 1, true))
        ''')
        clean(lua)

    def test_all_pages_and_dialogs_empty_and_after_a_scan(self):
        for language in ("en", "uk"):
            with self.subTest(language=language):
                lua = classic(language)
                lua.execute("""
                    local function visitAll()
                        local seen = {}
                        for _,group in ipairs(UI.GROUPS) do
                            local function visit(id)
                                assert(not seen[id], id .. ' is listed twice')
                                seen[id]=true
                                UI.show(id)
                                UI.refresh()
                                assert(UI.pages[UI.section]:IsShown() and UI.groupOf(id)==group, id)
                            end
                            for _,page in ipairs(group.pages) do
                                visit(page[1])
                                for _,kid in ipairs(page.kids or {}) do visit(kid[1]) end
                            end
                        end
                        assert(UI.groupOf('deals:disenchant').label=='Professions')
                        for _,st in ipairs(F.STRATEGIES) do
                            assert(seen['journal:'..st.id] and (not st.page or seen[st.page]),st.id)
                        end
                    end
                    visitAll()
                    fullScan()
                    visitAll()
                    UI.show('deals:all')
                    for _,action in ipairs({UI.showExport,UI.showReport,UI.showDump}) do
                        action()
                        assert(UI.exportFrame:IsShown())
                        UI.exportFrame.close:Click()
                        assert(not UI.exportFrame:IsShown())
                    end
                    UI.showHistory('c:10',link(10))
                    assert(UI.historyFrame:IsShown() and UI.historyFrame.book.rows[1].level)
                    UI.historyFrame.close:Click()
                    UI.launcherTooltip(UI.tab)
                    GameTooltip.itemLink=link(10)
                    tooltipLines={}
                    assert(#tooltipCalls==1)
                    tooltipCalls[1](GameTooltip)
                    assert(#tooltipLines>0)
                    fire('MAIL_SHOW');fire('MAIL_CLOSED')
                    fire('MERCHANT_SHOW');fire('MERCHANT_CLOSED')
                    fire('PLAYER_ENTERING_WORLD')
                """)
                clean(lua)

    def test_simple_expert_and_reopen_use_the_same_engine(self):
        lua = classic(welcome=True)
        lua.execute("""
            assert(UI.welcomeFrame:IsShown())
            local first, asked = UI.welcomeFrame, 0
            UI.common.askReload = function() asked = asked + 1 end
            first.languageButtons.uk:Click()
            assert(UI.welcomeFrame ~= first and UI.welcomeFrame:IsShown() and not first:IsShown())
            assert(asked == 0 and not UI.welcomeFrame.languageButtons.uk:IsEnabled())
            UI.welcomeFrame.languageButtons.en:Click()
            assert(UI.welcomeFrame == first and first:IsShown())
            UI.welcomeFrame.simpleChoice:Click()
            UI.frame:Hide()
            assert(UI.simple:IsShown() and F.Engine.screen().simple)
            for _,tab in ipairs({'sell','auctions','buy'}) do
                UI.simple.tabs[tab]:Click()
                UI.refresh()
                assert(UI.simpleState.tab==tab)
            end
            fullScan()
            F.Engine.emit('select','c:10')
            UI.refresh()
            assert(UI.simpleState.selected=='c:10')
            local tab=UI.tab
            fire('AUCTION_HOUSE_CLOSED')
            assert(not UI.simple:IsShown())
            fire('AUCTION_HOUSE_SHOW')
            assert(UI.simple:IsShown() and UI.tab==tab)
            UI.simple.expert:Click()
            assert(not UI.simple:IsShown() and F.db.settings.mode=='expert')
            assert(#F.Engine.listeners.select==2 and #tooltipCalls==1)
        """)
        clean(lua)

    def test_live_quote_confirmation_and_stale_selection(self):
        for simple in (False, True):
            with self.subTest(simple=simple):
                lua = classic()
                lua.globals().simple = simple
                lua.execute("""
                    fullScan()
                    local key='c:10'
                    F.Deals.verify(key); answer()
                    local buy
                    if simple then
                        UI.show('deals:flip') -- the hidden expert filter must not override Buy
                        UI.frame:Hide()
                        UI.showSimple()
                        F.Engine.emit('select',key)
                        buy=UI.simple.main
                    else
                        UI.show('deals:vendor')
                        UI.selectDeal(key)
                        buy=UI.buyButton
                    end
                    UI.refresh()
                    assert(buy:IsEnabled())
                    buy:Click()
                    assert(lastCall('StartCommoditiesPurchase')[3]==15)
                    fire('COMMODITY_PRICE_UPDATED',60,900)
                    UI.refresh()
                    assert(F.Trade.op.state=='quoted' and buy:IsEnabled())
                    buy:Click()
                    assert(not lastCall('ConfirmCommoditiesPurchase'))
                    run(1)
                    buy:Click()
                    assert(lastCall('ConfirmCommoditiesPurchase'))
                    fire('COMMODITY_PURCHASE_SUCCEEDED')
                    local stock=F.Data.char(F.db,F.Engine.owner()).positions[key]
                    assert(stock.qty==15 and stock.cost==900)
                """)
                clean(lua)

    def test_another_route_of_the_same_item_never_confirms_the_quote(self):
        lua = classic()
        lua.execute("""
            fullScan()
            F.Deals.verify('c:10'); answer()
            UI.show('deals:vendor')
            UI.selectDeal('c:10')
            UI.buyButton:Click()
            fire('COMMODITY_PRICE_UPDATED',60,900)
            run(1)
            assert(F.Trade.op.state=='quoted')
            F.Trade.op.route='flip'
            local _,ready=UI.buyState(F.Deals.get('c:10'))
            assert(not ready)
            UI.confirmButton:Click()
            UI.buyDeal('c:10')
            assert(not lastCall('ConfirmCommoditiesPurchase'))
            assert(lastCall('CancelCommoditiesPurchase') and not F.Trade.op)
        """)
        clean(lua)

    def test_post_one_item_and_cancel_an_owned_auction(self):
        lua = classic()
        lua.execute("""
            fullScan()
            F.Scan.last.groups=nil
            putBag(0,1,30,1)
            UI.show('sell')
            for _,row in ipairs(UI.sellTable.rows) do
                if row.key=='i:30' then row:Click(); break end
            end
            run(1.1);answer();UI.refresh()
            assert(UI.sellPrice:GetText()~='' and not lastCall('PostItem'))
            UI.postButton:Click()
            assert(lastCall('PostItem') and not UI.sellSelected)
            fire('AUCTION_HOUSE_AUCTION_CREATED',777)
            owned={{auctionID=5,itemKey={itemID=10},quantity=20,buyoutAmount=150,status=0,timeLeftSeconds=7200}}
            fire('OWNED_AUCTIONS_UPDATED')
            UI.show('auctions')
            UI.auctionTable.rows[1]:Click()
            assert(UI.cancelAuction:IsEnabled() and not lastCall('CancelAuction'))
            UI.cancelAuction:Click()
            assert(lastCall('CancelAuction')[2]==5)
        """)
        clean(lua)

    def test_undercuts_show_one_batch_chance_from_site_sales(self):
        lua = classic()
        lua.execute("""
            local T = F.Trade
            fullScan(); F.Scan.last.groups = nil
            owned = {{auctionID = 6, itemKey = {itemID = 30}, quantity = 1, buyoutAmount = 25000, status = 0, timeLeftSeconds = 43200}}
            fire('OWNED_AUCTIONS_UPDATED')
            T.prices['i:30'] = { rows = {{unit = 20000, qty = 2}}, at = now }
            F.Deals.rateOf = function() return { known = true, perDay = 4, siteAt = now } end
            UI.show('undercuts')
            UI.fightSelected = 6
            UI.refreshUndercuts()
            local said = {}
            for _, w in ipairs(widgets) do
                local text = w:IsVisible() and w.GetText and w:GetText()
                if type(text) == 'string' then said[#said + 1] = text end
            end
            said = table.concat(said, ' ')
            local wait = T.fightPlans()[1].wait
            assert(wait.one == nil and said:find('Sale chance ' .. UI.pct(wait.p) .. '% in the ', 1, true), said)
            assert(not said:find('chance one sells', 1, true), said)
            assert(said:find("from the site's sales", 1, true) and not said:find('few seen', 1, true), said)
        """)
        clean(lua)

    def test_post_and_cancel_stay_on_while_a_sniper_search_holds_the_way(self):
        # Modern keeps them on (T.postShown, T.wayShown); Classic still blinked with every search of the sniper.
        lua = classic()
        lua.execute("""
            fullScan()
            F.Scan.last.groups=nil
            putBag(0,1,30,1)
            UI.show('sell')
            for _,row in ipairs(UI.sellTable.rows) do
                if row.key=='i:30' then row:Click(); break end
            end
            run(1.1);answer();UI.refresh()
            local sniper={key='c:999',item={id=999,kind='commodity'},source='sniper',at=now,callbacks={}}
            local function frame() UI.postButton:GetScript('OnUpdate')(UI.postButton, 0.05) end
            pointerAway=true
            F.Deals.search=sniper;UI.refresh()
            assert(UI.postButton:IsEnabled(), 'Post stays on')
            pointerAway=false;frame()
            assert(not UI.postButton:IsEnabled(), 'over the window it waits for the last answer')
            F.Deals.search=nil;frame()
            assert(UI.postButton:IsEnabled(), 'and is on with it')
            owned={{auctionID=6,itemKey={itemID=10},quantity=20,buyoutAmount=150,status=0,timeLeftSeconds=7200}}
            fire('OWNED_AUCTIONS_UPDATED')
            UI.show('auctions')
            UI.auctionTable.rows[1]:Click()
            F.Deals.search=sniper;UI.refresh()
            assert(UI.cancelAuction:IsEnabled(), 'Cancel stays on')
            UI.cancelAuction:Click()
            assert(not lastCall('CancelAuction') and F.Engine.message=='post_busy', 'the click says the way is busy')
            F.Deals.search=nil
            UI.cancelAuction:Click()
            assert(lastCall('CancelAuction')[2]==6, 'the next click cancels')
        """)
        clean(lua)

    def test_summary_stops_above_the_mode_button_and_recovers(self):
        lua = classic()
        lua.execute(r"""
            fullScan()
            UI.show('deals:all')
            local capacity = 3
            UI.leftPanel.GetHeight=function()
                return -UI.summaryTop + UI.SUMMARY_BOTTOM + capacity * UI.SUMMARY_LINE
            end
            UI.refreshSummary()
            assert(select(2,UI.summary:GetText():gsub('\n',''))==2)
            capacity=0
            UI.refreshSummary()
            assert(not UI.summary:IsShown() and UI.summary:GetText()=='')
            capacity=12
            UI.refreshSummary()
            assert(UI.summary:IsShown() and UI.summary:GetText():find('Sniper'))
        """)
        clean(lua)

    def test_site_history_ranges_local_priority_and_missing_buckets(self):
        for language in ("en", "uk"):
            with self.subTest(language=language):
                lua = classic(language)
                lua.execute("""
                    local M, scope = F.Market, F.Engine.scope()
                    local market = F.Data.market(F.db,scope)
                    local hour,day=math.floor(now/3600),math.floor(now/86400)
                    local h={days={{d=day,min=79,s=7}},shared={from='community',at=now,m=100}}
                    market.siteAt,market.history['c:10']=now,h
                    for i=29,0,-1 do h.sharedDays=M.ringPut(h.sharedDays,day-i,100+i,30) end
                    for i=23,0,-1 do h.siteHours=M.ringPut(h.siteHours,hour-i,100+i,24) end
                    h.hr=M.ringPut(nil,hour,112,24)
                    h.mo=M.ringPut(nil,day,111,30)
                    local original=h.sharedDays
                    UI.showHistory('c:10',link(10))
                    local w=UI.historyFrame
                    assert(w.range=='month' and not w.ranges.month:IsEnabled())
                    assert(#w.chart.series.usual==30 and #w.bars==30)
                    assert(w.chart.series.usual[30].v==111 and w.bars[30].sold:IsShown())
                    assert(w.bars[30].cheap:IsShown() and w.bars[30].price:IsShown())
                    assert(not w.bars[1].cheap:IsShown() and not w.bars[1].sold:IsShown())
                    w.ranges.week:Click()
                    assert(w.range=='week' and #w.chart.series.usual==7)
                    assert(not w.bars[8].price:IsShown() and w.bars[7].sold:IsShown())
                    w.ranges.hours:Click()
                    assert(w.range=='hours' and #w.chart.series.usual==24)
                    assert(w.summary:GetText():find(F.Locale.text('Hourly prices • yellow: usual • blue: cheapest'),1,true))
                    assert(w.chart.series.usual[24].v==112)
                    assert(not w.bars[24].cheap:IsShown() and not w.bars[24].sold:IsShown())
                    UI.hoverChart(w.chart,UI.CHART.width)
                    assert(w.chart.cross:IsShown() and w.chart.read:GetText():find(date('%H:%M',hour*3600),1,true))
                    w.ranges.month:Click()
                    assert(not w.chart.cross:IsShown() and w.chart.read:GetText()=='')
                    assert(h.sharedDays==original and not h.days[1].m)
                    UI.showHistory('c:20',link(20))
                    assert(w.chart.empty:IsShown() and not w.bars[30].price:IsShown())
                    local other={siteHours=M.ringPut(nil,hour-4,120,24)}
                    other.siteHours=M.ringPut(other.siteHours,hour-1,102,24)
                    market.history['c:20']=other
                    w.ranges.hours:Click()
                    assert(w.key=='c:20' and #w.chart.series.gaps>0 and #w.chart.series.usual==2)
                    assert(w.bars[20].price:IsShown() and w.bars[23].price:IsShown())
                    assert(not w.bars[21].price:IsShown() and not w.bars[22].price:IsShown())
                """)
                clean(lua)

    def test_observed_times_change_with_range_and_keep_posting_forecast_separate(self):
        lua = classic()
        lua.execute(r"""
            local market,M,U=F.Data.market(F.db,F.Engine.scope()),F.Market,F.Util
            local day,hour=math.floor(now/86400),math.floor(now/3600)
            local h={days={{d=day,min=12}},t={site=true,w={1,1.2,1,1},p={1,1,1},wn={1,1,1,1},pn={2,2,2}}}
            market.history['c:10']=h
            for _,p in ipairs({{29,61},{22,170},{6,90},{5,152},{3,90},{0,102}}) do
                h.sharedDays=M.ringPut(h.sharedDays,day-p[1],p[2],30)
            end
            for _,p in ipairs({{23,92},{19,124},{6,101},{1,124}}) do
                h.siteHours=M.ringPut(h.siteHours,hour-p[1],p[2],24)
            end
            h.hr=M.ringPut(nil,hour-6,75,24)
            UI.showHistory('c:10',link(10))
            local w=UI.historyFrame
            local forecast=w.reference:GetText()
            assert(
                forecast:find('Site estimate')
                    and (forecast:find('AM') or forecast:find('PM') or forecast:find('Any time')),
                forecast
            )
            local function observed(unit,low,lowPrice,high,highPrice)
                local fmt=unit==3600 and '%d.%m %H:%M' or '!%d.%m'
                local buy,sell=w.timing:GetText():match('([^\n]+)\n([^\n]+)')
                assert(buy and buy:find('Best time to buy') and buy:find('Observed low'))
                assert(sell and sell:find('Best time to sell') and sell:find('Observed high'))
                assert(buy:find(date(fmt,low*unit),1,true) and buy:find(U.exactMoney(lowPrice),1,true),buy)
                assert(sell:find(date(fmt,high*unit),1,true) and sell:find(U.exactMoney(highPrice),1,true),sell)
                assert(w.reference:GetText()==forecast)
            end
            observed(86400,day-29,61,day-22,170)
            w.ranges.week:Click()
            observed(86400,day-3,90,day-5,152)
            w.ranges.hours:Click()
            observed(3600,hour-6,75,hour-1,124)
            w.ranges.month:Click()
            observed(86400,day-29,61,day-22,170)
            UI.showHistory('c:20',link(20))
            assert(w.timing:GetText()=='')
            market.history['c:20']={days={{d=day-1,min=50},{d=day,min=50}}}
            UI.showHistory('c:20',link(20))
            assert(w.timing:GetText():find('Cheapest') and w.timing:GetText():find('Same price'))
            assert(not w.timing:GetText():find('Best time'))
            w.ranges.hours:Click()
            assert(w.timing:GetText()=='')
        """)
        clean(lua)

    def test_best_time_distinguishes_flat_partial_and_missing_patterns(self):
        lua = classic()
        lua.execute("""
            local market=F.Data.market(F.db,F.Engine.scope())
            local h={scan={at=now,market=100}}
            market.scannedAt=now
            market.history['c:10']=h
            UI.showHistory('c:10',link(10))
            local w=UI.historyFrame
            assert(w.timing:GetText():find('Only one price') and w.reference:GetText():find('not enough scans'))
            h.t={site=true,w={1,1,1,1},p={1,1,1},wn={1,1,1,1},pn={2,2,2}}
            UI.showHistory('c:10',link(10))
            assert(w.timing:GetText():find('Only one price') and w.reference:GetText():find('No clear pattern'))
            for _,axis in ipairs({'p','w'}) do
                h.t[axis][2]=1.20
                UI.showHistory('c:10',link(10))
                local t=w.timing:GetText()
                assert(t:find('Only one price') and not t:find('Best time'))
                local expected = axis == 'p' and '6 AM - 12 PM' or 'Any time'
                assert(w.reference:GetText():find(expected, 1, true), w.reference:GetText())
                assert(w.reference:GetText():find('Site estimate'))
                UI.tipCache=nil
                tooltipLines={}
                GameTooltip.itemLink=link(10)
                tooltipCalls[1](GameTooltip)
                assert(table.concat(tooltipLines,' '):find(axis=='p' and '~6 AM - 12 PM' or '~Any time',1,true))
                h.t[axis][2]=1
            end
        """)
        clean(lua)

    def test_classic_tooltip_coin_markup_and_repeated_hover(self):
        for language in ("en", "uk"):
            with self.subTest(language=language):
                lua = classic(language)
                lua.execute(SITE[len(SETUP):] + r"""
                    measureText,F.Util.coins=true,true
                    UI.tipTextWidth("")
                    -- Simulate a hidden FontString counting raw texture file names.
                    UI.tipMeter.GetUnboundedStringWidth=function(self)
                        local text=self:GetText()
                        local _,letters=text:gsub("[^\128-\191]", "")
                        return letters*6
                    end
                    local coins=F.Util.money(435)
                    assert(coins:find("|T",1,true))
                    assert(UI.tipTextWidth(coins)==4*6+2*10)
                    F.Util.moneyIcons=nil
                    assert(UI.tipTextWidth(F.Util.money(435))==4*6+2*10)
                    GameTooltip.itemLink=link(10)
                    local function hover()
                        tooltipLines={}
                        tooltipCalls[1](GameTooltip)
                        local top,bottom=tooltipLines[1],tooltipLines[#tooltipLines]
                        assert(top:find("^|T.*FOREVER FLIP.*|t$") and bottom:find("^|T.* X .*|t$"))
                        assert(UI.tipTextWidth(top)<=420 and UI.tipTextWidth(bottom)<=420)
                        assert(math.abs(UI.tipTextWidth(top)-UI.tipTextWidth(bottom))<=6)
                        local tip=table.concat(tooltipLines," | ")
                        assert(tip:find(UI.siteDemandNote(),1,true) and tip:find("|T",1,true))
                        return tip
                    end
                    local first=hover()
                    assert(hover()==first)
                    UI.tipCache=nil
                    assert(hover()==first)
                    local found=false
                    for i,c in ipairs(UI.tipCache.calls) do
                        if c[2]:find(F.Locale.text("Median AH price"),1,true) then
                            local nextLine=UI.tipCache.calls[i+1]
                            assert(c[1]=="AddDoubleLine" and c[3]:find("|T",1,true))
                            assert(nextLine[1]=="AddLine" and nextLine[6]==true)
                            assert(nextLine[2]:find(F.Locale.text("shared by"),1,true))
                            found=true
                        end
                    end
                    assert(found)
                """)
                clean(lua)

    def test_classic_tooltip_measures_with_the_font_the_tooltip_has(self):
        # The font was given through the Modern theme, which Classic does not have. The error was caught, so
        # every line was measured in the default font whatever font another addon had given the tooltip.
        lua = classic()
        lua.execute(SITE[len(SETUP):] + r"""
            GameTooltip.GetName = function() return 'GameTooltip' end
            for i = 1, 60 do _G['GameTooltipTextLeft' .. i] = GameTooltip:CreateFontString() end
            GameTooltipTextLeft2:SetFont('Fonts\\OTHER.TTF', 17, 'OUTLINE')
            GameTooltip.itemLink = link(10)
            tooltipLines = {}
            tooltipCalls[1](GameTooltip)
            assert(#tooltipLines > 0)
            local file, size, flags = UI.tipMeter:GetFont()
            assert(file == 'Fonts\\OTHER.TTF' and size == 17 and flags == 'OUTLINE', tostring(file) .. ' ' .. size)
            assert(UI.tipFontSize == 17)
        """)
        clean(lua)

    def test_classic_tooltip_rules_reach_the_widest_line_and_end_together(self):
        # The header and the X line stopped short of the lines: they were fitted from below and the
        # header was then cut down to the X line. A space is 3 px here, a letter 7.
        lua = classic()
        lua.execute(r"""
            UI.tipTextWidth('')
            UI.tipMeter.GetUnboundedStringWidth = function(self)
                local _, spaces = self:GetText():gsub(' ', '')
                local _, letters = self:GetText():gsub('[^ \128-\191]', '')
                return spaces * 3 + letters * 7
            end
            for _, house in ipairs({ 'Alliance AH', 'Horde AH', 'Neutral AH, 15% cut' }) do
                -- A header is never narrower than its words and 54 px of line.
                local least = UI.tipTextWidth(' FOREVER FLIP: ' .. house:upper() .. ' ') + 54
                for width = 250, 400, 7 do
                    local layout = { house = house, colour = 'ffffff' }
                    UI.fitTipRules(layout, width)
                    local top, bottom = UI.tipTextWidth(layout.head), UI.tipTextWidth(layout.bottom)
                    local target = math.max(width, least)
                    assert(math.abs(top - target) < 2, house .. ' ' .. width .. ': header ' .. top)
                    assert(math.abs(top - bottom) <= 2, house .. ' ' .. width .. ': ' .. top .. ' / ' .. bottom)
                    assert(layout.bottom:find(' X ', 1, true) and layout.head:find('FOREVER FLIP', 1, true))
                end
            end
        """)
        clean(lua)

    def test_classic_tooltip_wraps_wide_pairs_and_bounds_unreliable_measurements(self):
        lua = classic()
        lua.execute("""
            measureText,CHAR_WIDTH=true,11
            local rec,out=UI.tipRecorder(),UI.tipRecorder()
            local value="(14 min ago, shared by Site)  2s 25c"
            UI.tipPair(rec,"Median AH price",value,1,1,1)
            assert(rec.calls[1][1]=="AddDoubleLine")
            out.Show=function() end
            out.NumLines=function() error("restricted") end
            out.GetName=function() error("restricted") end
            UI.tipBlock(out,rec.calls,"Alliance AH")
            assert(out.calls[2][1]=="AddLine" and out.calls[2][6]==true)
            assert(out.calls[2][2]:find(value,1,true))
            for _,width in ipairs({0.01,0,-1,math.huge,1e9,false}) do
                UI.tipMeter.GetUnboundedStringWidth=function(self)
                    if width==false then error("restricted") end
                    return width*#self:GetText()
                end
                UI.tipMeter.GetStringWidth=function() end
                UI.tipRules,out.calls=nil,{}
                UI.tipBlock(out,rec.calls,"Neutral AH")
                assert(#out.calls==3 and out.calls[1][2]:find("NEUTRAL AH"))
                for _,line in ipairs({out.calls[1][2],out.calls[3][2]}) do
                    local drawn=0
                    for w in line:gmatch("|T[^:]*:%d+:(%d+):") do drawn=drawn+tonumber(w) end
                    assert(drawn>0 and drawn<=420,drawn)
                end
            end
        """)
        clean(lua)

    def test_site_demand_labels_on_history_tooltip_price_check_and_sell(self):
        lua = classic()
        lua.execute(SITE + """
            local h=F.db.markets[scope].history[key]
            tooltipLines={}
            GameTooltip.itemLink=link(10)
            for _, fn in ipairs(tooltipCalls) do fn(GameTooltip) end
            local tip=table.concat(tooltipLines, ' | ')
            assert(tip:find('shared by Site',1,true),tip)
            assert(tip:find('Estimated sales / day',1,true) and tip:find(UI.siteDemandNote(),1,true),tip)
            UI.showHistory(key,link(10))
            local w=UI.historyFrame
            assert(w.summary:GetText():find('(Site)',1,true),w.summary:GetText())
            F.db.settings.autoVerify=false
            putBag(0,1,10,2)
            F.AH.invalidateBags()
            UI.show('sell')
            UI.selectSell(F.AH.bagItems()[1])
            assert(UI.sellSelected and UI.sellSelected.key==key)
            UI.refreshSell()
            UI.sellPrice:SetText('2s')
            UI.refreshSell()
            local msg=UI.sellBox.full()
            assert(msg:find(UI.siteDemandNote(),1,true),msg)
            assert(msg:find(UI.C.warn..'~0.5|r',1,true),msg)
            local old=D.rateOf(key,h,100,at+4*3600,2)
            local check=UI.perDayText(old.perDay,D.qualityAt(key,100,at+4*3600),old)..' | '..UI.rateSource(old)
            assert(check:find(UI.C.dim..'~7.2|r',1,true) and check:find('Site (old data)',1,true),check)
            M.recordSales(h,{},900,now)
            UI.showHistory(key,link(10))
            assert(w.summary:GetText():find('(FF + Site)',1,true),w.summary:GetText())
        """)
        clean(lua)

    def test_the_overview_and_the_item_list_draw_with_the_games_fonts_and_names(self):
        # In game every text has a font, and the overview fitted its lines through the Modern theme,
        # which Classic does not have: the page stayed empty and the status line froze with it.
        lua = classic()
        lua.execute("""
            local at=F.Engine.clock()
            F.Engine.char().stats={['c:10']={bought=5,sold=2,profit=300,days=1}}
            F.Engine.char().journal={{at=at,kind='sale',key='c:10',qty=2,amount=500,profit=300}}
            for _,days in ipairs({1,7,30}) do
                UI.analyticsDays=days
                UI.show('analytics'); UI.refresh()
            end
            assert(UI.resultsText:GetText() and UI.resultsText:GetText()~='')
            UI.show('stats'); UI.refresh()
            local name=UI.statsTable.rows[1].name:GetText()
            assert(name:find('Linen Cloth',1,true),name)
            items[10].cached=false
            UI.shownNames={}
            UI.refresh()
            name=UI.statsTable.rows[1].name:GetText()
            assert(not name:find('c:10',1,true),name)
        """)
        clean(lua)

    def test_classic_scan_button_queues_and_cancels_like_the_modern_one(self):
        lua = classic()
        lua.execute("""
            F.db.lastScan=nil
            throttleReady=false
            UI.refresh()
            assert(UI.scanButton:IsEnabled())
            UI.scanButton:Click(); UI.refresh()
            assert(F.Scan.wanted and UI.scanButton:GetText()=='Cancel queued scan', UI.scanButton:GetText())
            assert(UI.status:GetText():find('Full scan queued',1,true), UI.status:GetText())
            UI.scanButton:Click(); UI.refresh()
            assert(not F.Scan.wanted and UI.scanButton:GetText()=='Full scan')
        """)
        clean(lua)

    def test_classic_advisor_plan_has_no_sniper_learning_or_reset_controls(self):
        lua = classic()
        lua.execute("""
            UI.show('advisor:plan')
            UI.refresh()
            assert(not UI.advisorButtons.sniper)
            assert(not UI.advisorButtons.adaptive)
            assert(not UI.advisorReset)
            assert((UI.advisorText:GetText() or '') == '')
        """)
        clean(lua)

    def test_classic_advisor_can_remove_a_site_section(self):
        lua = classic()
        lua.execute('''
            ForeverFlipPlans={generated=now,plans={{id=77,title='Classic plan',state='active',scope=F.Engine.scope(),
                items={{item=10,action='buy_and_sell',quantity=2,max=100,target=120}}}}}
            StaticPopupDialogs={};local asked
            StaticPopup_Show=function(name) asked=name end
            UI.show('advisor:plan');UI.refresh()
            local item
            for _,r in ipairs(UI.advisorTables.plan.rows) do
                if r:IsShown() and r.action=='siteitem' then item=r end
            end
            assert(item,'site section is shown')
            item.scripts.OnClick(item,'RightButton')
            assert(asked=='FOREVERFLIP_ADVISOR_DELETE','section asks first')
            StaticPopupDialogs[asked].OnAccept();UI.refresh()
            assert(#F.Plans.list(F.Engine.scope())==0,'section is hidden')
        ''')
        clean(lua)


class ClassicUnderElvUITests(unittest.TestCase):
    def test_classic_hands_its_game_templates_to_elvui(self):
        # The Classic window kept the game's art (column headers, insets, the tab) beside ElvUI's
        # flat windows. ElvUI's skin module is simulated: each call is recorded.
        lua = lupa.LuaRuntime(unpack_returned_tuples=True)
        load_lua(lua, HERE / "mock.lua")
        lua.execute("""
            handled = {}
            local skins = {}
            for _, name in ipairs({ 'HandleButton', 'HandleEditBox', 'HandleCheckBox', 'HandleScrollBar',
                'HandleFrame', 'HandleInsetFrame', 'HandlePortraitFrame', 'HandleTab' }) do
                skins[name] = function(_, frame) handled[name] = (handled[name] or 0) + 1 end
            end
            stripped = 0
            ElvUI = { { private = { skins = { blizzard = { enable = true } } },
                GetModule = function(_, name) return name == 'Skins' and skins or nil end } }
            -- ElvUI puts these two on every frame.
            local create = CreateFrame
            CreateFrame = function(...)
                local frame = create(...)
                frame.StripTextures, frame.CreateBackdrop = function() end, function() end
                return frame
            end
        """)
        for path in toc_files():
            load_lua(lua, path)
        lua.execute("""
            ForeverFlipData = {settings={classicUI=true}, introSeen=true}
            fire('ADDON_LOADED','ForeverFlip')
            F, UI = ForeverFlip, ForeverFlip.UI
            fire('AUCTION_HOUSE_SHOW')
            UI.frame:Show()
            UI.show('advisor:positions')
        """)
        lua.execute(SETUP)
        lua.execute("""
            for _, name in ipairs({ 'HandleButton', 'HandleEditBox', 'HandleCheckBox' }) do
                assert((handled[name] or 0) > 0, name)
            end
            local t = UI.advisorTables.positions
            local h = t.headers and t.headers[1]
            assert(h and rawget(h, 'ffSkinned'), 'column headers lose the game art')
            UI.showSimple()
            assert((handled.HandlePortraitFrame or 0) > 0, 'the simple window takes the ElvUI frame')
            ElvUI[1].private.skins.blizzard.enable = false
            local before = handled.HandleButton
            UI.common.button(UIParent, 'Test', 80, function() end)
            assert(handled.HandleButton == before, 'with its skins off ElvUI is left alone')
        """)
        clean(lua)


class ClassicCommunityTests(unittest.TestCase):
    def test_the_data_settings_page_offers_discord_and_github(self):
        lua = classic()
        lua.execute("""
            local shown
            StaticPopupDialogs = {}
            StaticPopup_Show = function(name, text, _, data) shown = data end
            UI.show('settings:data')
            assert(UI.settingsTab == 'data' or UI.settingFrames.data:IsVisible())
            assert(UI.discordButton:IsVisible() and UI.githubButton:IsVisible())
            UI.discordButton:Click()
            assert(shown == 'https://discord.gg/4GCQkCXE2S', tostring(shown))
        """)
        clean(lua)
