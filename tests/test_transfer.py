"""The Between houses strategy: the trip between the faction's auction house and the neutral one."""
import unittest

from test_addon import SETUP, run, runtime
from test_purchase_preferences import PURCHASE
from test_classic_ui import classic as classic_client

TWO_HOUSES = """local F, UI = ForeverFlip, ForeverFlip.UI
local home, neutral = F.Transfer.houses('out')
assert(home and neutral:match('%-Neutral$'), tostring(home))
assert(F.Engine.scope() == home, F.Engine.scope())
F.Advisor.houses = function()
    return { { from = home, to = neutral, key = 'c:100', name = 'Cloth', fresh = true, gain = 1,
        buy = 100, profit = 100, sell = 260, carry = 10, carryMost = 20, perDay = 20, listed = 0 },
        { from = neutral, to = home, key = 'c:100', name = 'Cloth', fresh = false, gain = 2,
        buy = 100, profit = 200, sell = 320, carry = 10, carryMost = 20, perDay = 20, listed = 0 } }, 2
end
F.AH.freeBagSlots = function() return 16 end
F.Market.postDeposit = function(_, _, qty) return qty * 4.2 end
F.db.settings.minProfit = 0
"""


class TransferTests(unittest.TestCase):
    def test_stack_uses_destination_cut_and_actual_minimum_deposit(self):
        run(SETUP + """
        local F = ForeverFlip
        local home, neutral = F.Transfer.houses('out')
        F.db.settings.minProfit = 0
        F.Market.postDeposit = function(id, kind, qty)
            assert(id == 100 and kind == 'commodity')
            return math.max(100, qty * 5)
        end
        F.Advisor.houses = function()
            return {{from=home,to=neutral,key='c:100',name='Cloth',fresh=true,gain=1,
                buy=100,profit=100,sell=260,carry=10,carryMost=20,stack=20}}
        end
        -- 10 x 260 less the neutral house's 15% cut and 5 x 100 deposit.
        local plan=F.Transfer.plan('out',100000,16)
        assert(plan.cost==1000 and plan.profit==710 and plan.lines[1].max==136)
        -- A smaller stack cannot earn 25% after the same minimum deposit.
        assert(#F.Transfer.plan('out',1000,16).lines==0)
        F.AH.freeBagSlots = function() return 16 end
        assert(F.Transfer.start('out'))
        local e=F.Transfer.trip().items['c:100']
        F.Shopping.bought('c:100',4,'transfer',{cost=480, shopMax=e.max, resell=e.sell})
        assert(e.cost==1080 and e.profit==630 and e.bought==4)
        F.Shopping.bought('c:100',6,'transfer',{cost=690, shopMax=e.max, resell=e.sell})
        assert(e.cost==1170 and e.profit==540 and e.bought==10)
        """)

    def test_all_names_an_item_the_game_loads_after_the_trip_was_worked_out(self):
        # After /reload nothing is loaded yet, and the houses are compared once in a while.
        for classic in (False, True):
            with self.subTest(classic=classic):
                lua = classic_client() if classic else runtime()
                lua.execute(("" if classic else SETUP) + TWO_HOUSES.replace("name = 'Cloth'", "name = 'item:100'") + """
                F.db.settings.allTransfer, F.db.settings.allReadyOnly = true, false
                F.Data.market(F.db, home).history['c:100'] = {}
                F.Data.market(F.db, neutral).history['c:100'] = {}
                if not items[100] then addItem(100, 'Linen Cloth', 13, 'commodity') end
                local real = items[100].name
                items[100].cached = false
                UI.shownNames = {}
                F.Engine.changed(); now = now + 2
                local function shown()
                    for _, r in ipairs(UI.dealTable.rows) do
                        local info = rawget(r, 'ffInfo')
                        if r:IsShown() and info and info.itemKey == 'c:100' then return r.name:GetText() end
                    end
                end
                UI.show('deals:all'); UI.refresh()
                assert(shown() == 'item:100', tostring(shown()))
                run(1)
                local asked
                for _, id in ipairs(requestedItems) do asked = asked or id == 100 end
                assert(asked, 'the name is asked for')
                items[100].cached = true
                fire('ITEM_DATA_LOAD_RESULT', 100, true)
                run(2)
                assert(shown():find(real, 1, true), 'the row names it when the game does: ' .. shown())
                assert(F.Transfer.start('out'))
                assert(F.Transfer.trip().items['c:100'].name == nil, 'a number is not saved as a name')
                UI.refresh()
                assert(shown():find(real, 1, true), shown())
                """)

    def test_a_trip_fits_the_money_and_keeps_a_return(self):
        run(SETUP + TWO_HOUSES + """local plan = F.Transfer.plan('out', 100000, 16)
        assert(#plan.lines == 1 and plan.lines[1].qty == 10, #plan.lines)
        assert(plan.lines[1].max == 160 and plan.cost == 1000 and plan.profit == 1000)
        assert(F.Transfer.plan('out', 1000, 16).lines[1].qty == 3) -- one item takes 30% of it
        assert(#F.Transfer.plan('out', 100000, 0).lines == 0)
        assert(#F.Transfer.plan('back', 100000, 16).lines == 0) -- that price is a day old""")

    def test_all_shows_the_sales_of_the_house_the_goods_go_to(self):
        for classic in (False, True):
            with self.subTest(classic=classic):
                lua = classic_client() if classic else runtime()
                lua.execute(("" if classic else SETUP) + TWO_HOUSES + """
                F.db.settings.allTransfer, F.db.settings.allReadyOnly = true, false
                F.Data.market(F.db, home).history['c:100'] = {} -- both houses were scanned
                F.Data.market(F.db, neutral).history['c:100'] = {}
                F.Engine.changed(); now = now + 2
                local asked
                F.Deals.houseSales = function(scope, key, price)
                    asked = scope .. key .. price
                    return 12.4, 0.73, false
                end
                UI.show('deals:all'); UI.refresh()
                local row
                for _, r in ipairs(UI.dealTable.rows) do
                    if type(rawget(r,'ffInfo'))=='table' and rawget(r,'ffInfo').info == 'transfer' then row = r end
                end
                assert(row, 'the trip is listed in All')
                assert(asked == neutral .. 'c:100260', asked)
                assert(row.cols[5]:GetText():find('^12'), row.cols[5]:GetText())
                assert(row.cols[6]:GetText():find('73%', 1, true), row.cols[6]:GetText())
                -- No sales of its own there: the rate the comparison of the houses found.
                F.Deals.houseSales = function() end
                F.Engine.changed(); now = now + 2; UI.refresh()
                assert(row.cols[5]:GetText():find('20'), row.cols[5]:GetText())""")

    def test_a_trip_is_bought_at_one_house_and_posted_at_the_other(self):
        run(SETUP + TWO_HOUSES + """assert(F.Transfer.start('out'))
        local e = F.Shopping.entry('c:100')
        assert(e.transfer and e.max == 160 and e.qty == 10 and e.resell == 260)
        assert(F.Transfer.wanted()[1] == 'c:100')
        local deal = F.Shopping.evaluate({ { unit = 150, qty = 4 }, { unit = 200, qty = 9 } }, 'c:100', 100000)
        assert(deal.transfer and deal.qty == 4 and deal.profit == 4 * 200 - 600, deal.profit)
        F.Shopping.bought('c:100', 3, 'median') -- not the trip's purchase
        assert(F.Shopping.entry('c:100').qty == 10)
        F.Shopping.bought('c:100', 4, 'transfer')
        assert(F.Shopping.entry('c:100').qty == 6)
        F.Data.addPosition(F.Engine.char(), 'c:100', 'Cloth', 4, 600, 'flip', 260, F.Engine.clock(), nil, 'addon', nil,
            'transfer')
        assert(F.Transfer.carrying('c:100'))
        F.Engine.house = 'Neutral'
        assert(not F.Transfer.carrying('c:100') and not F.Shopping.entry('c:100'))
        F.Engine.house = nil
        F.Transfer.cancel()
        assert(not F.Transfer.carrying('c:100') and not F.Shopping.entry('c:100'))""")

    def test_route_controls_live_in_footer_and_trip_preserves_the_plan_cost(self):
        run(SETUP + TWO_HOUSES + """
        UI.show('transfer')
        local t=UI.transferState
        local r=t.table.rows[1]
        assert(t.bar.text:GetText():find('Alliance AH.*Neutral AH') and t.bar.text:IsShown(), 'the bar names the direction')
        assert(t.swap:GetParent()==t.bar, 'and turns it round, not a menu')
        tooltipLines={}
        t.bar.middle:GetScript('OnEnter')(t.bar.middle)
        local whole=GameTooltip:GetText()..table.concat(tooltipLines,'|')
        assert(whole:find('never scanned'), whole)
        assert(t.take:IsEnabled() and t.swap:IsShown() and UI.transferCount()==1)
        assert(r.name:GetText()=='Cloth' and r.cols[1]:GetText()=='10')
        assert(r.cols[2]:GetText()==F.Util.tableMoney(160) and r.cols[3]:GetText()==F.Util.tableMoney(260))
        t.swap:Click()
        assert(t.bar.text:GetText():find('Neutral AH.*Alliance AH'))
        assert(not t.take:IsEnabled() and not r:IsShown() and UI.transferCount()==0)
        t.swap:Click()
        local cost
        local summary=t.summary
        t.summary=function(n,price,profit,sell)
            cost=price
            summary(n,price,profit,sell)
        end
        UI.refreshTransfer()
        assert(cost==1000)
        t.take:Click()
        local trip=F.Transfer.trip()
        assert(trip and trip.items['c:100'].cost==1000 and cost==1000)
        assert(not t.swap:IsShown() and not t.take:IsShown() and t.check:IsEnabled() and t.cancel:IsShown())
        assert(t.table.rows[1].cols[1]:GetText()=='0 / 10')
        assert(t.bar.text:GetText():find('Trip under way'))
        t.cancel:Click()
        assert(not F.Transfer.trip() and t.swap:IsShown() and t.take:IsShown())
        """)

    def test_trip_buy_follows_the_shown_rule_and_never_checks_a_ready_deal_again(self):
        # While the sniper had a search out, the button read Check price and its click threw the check away.
        run(SETUP + TWO_HOUSES + """
        UI.show('transfer')
        local t=UI.transferState
        t.take:Click()
        local T=F.Trade
        local deal={key='c:100'}
        F.Deals.forPurchase=function(key) if key=='c:100' then return deal end end
        T.readyToBuy=function() return false end
        T.buyShown=function(d) return d==deal end
        local bought, checked
        T.buy=function(key, mode) bought=key..':'..mode; return false, 'buy_busy' end
        T.checkSelection=function() checked=true end
        UI.refreshTransfer()
        assert(t.check:GetText()=='Buy', t.check:GetText())
        t.check:Click()
        assert(bought=='c:100:shop' and not checked and F.Engine.message=='buy_busy')
        """)

    def test_live_scan_date_updates_the_correct_side_of_the_route(self):
        run(SETUP + TWO_HOUSES + """
        F.Scan.last={scope=home, at=now}
        assert(F.Transfer.scannedAt(home)==now and F.Transfer.scannedAt(neutral)==nil)
        F.Data.market(F.db,home).syncScanAt=now-100
        assert(F.Transfer.scannedAt(home)==now)
        F.Scan.last={scope=neutral, at=now-300}
        assert(F.Transfer.scannedAt(home)==now-100 and F.Transfer.scannedAt(neutral)==now-300)
        """)

    def test_the_trip_page_draws(self):
        run(SETUP + TWO_HOUSES + """UI.show('transfer')
        UI.refresh()
        assert(F.Transfer.start('out'))
        UI.refresh()""")

    def test_strategy_tiles_name_their_amounts(self):
        run(SETUP + TWO_HOUSES + """UI.show('transfer'); UI.refresh()
        local tiles=F.UI.transferState.summary.tiles
        assert(tiles[1].value:GetText()=='1 item',tiles[1].value:GetText())
        assert(tiles[2].sub:GetText()=='purchase cost',tiles[2].sub:GetText())
        assert(tiles[3].sub:GetText()=='after fees',tiles[3].sub:GetText())
        assert(tiles[4].sub:GetText()=='at the selling house',tiles[4].sub:GetText())
        """)



class BetweenHousesTests(unittest.TestCase):
    def test_est_day_and_sale_chance_use_the_selling_house(self):
        run(SETUP + TWO_HOUSES + '''local D = F.Deals
        local there = F.Data.market(F.db, neutral)
        there.history['c:100'] = { days = { { d = math.floor(now / 86400), m = 260, min = 260, n = 50 } },
            community = { s = 40, h = 24 } }
        local here = F.Data.market(F.db, home)
        here.history['c:100'] = { days = { { d = math.floor(now / 86400), m = 100, min = 100, n = 50 } } }
        local perDay, saleChance, site = D.houseSales(neutral, 'c:100', 260, now)
        assert(perDay and perDay > 0 and site, 'the selling house has a site rate')
        assert(D.houseSales(home, 'c:100', 100, now) == nil, 'the buying house has no sales figure')
        UI.show('transfer'); UI.refresh()
        local r = UI.transferState.table.rows[1]
        assert(r.cols[5]:GetText():find(tostring(math.floor(perDay + 0.5)), 1, true), r.cols[5]:GetText())
        assert(saleChance == nil or r.cols[6]:GetText() ~= '-', 'Sale chance is shown when the selling house has one')''')

    def test_the_status_says_how_old_the_price_is_and_what_the_trip_bought(self):
        run(SETUP + TWO_HOUSES + '''
        local at = now - 60
        F.Transfer.scannedAt = function() return at end
        UI.show('transfer'); UI.refresh()
        local t = UI.transferState.table
        local r = t.rows[1]
        assert(t.headers[8]:GetText() == 'Status' and r.cols[7]:GetText():find('From scan'), r.cols[7]:GetText())
        at = now - 7200
        UI.refresh()
        assert(r.cols[7]:GetText():find('Old scan'), r.cols[7]:GetText())
        assert(F.Transfer.start('out'))
        F.Transfer.trip().items['c:100'].bought = 10
        UI.refresh()
        assert(r.cols[7]:GetText():find('Bought'), r.cols[7]:GetText())''')

    def test_the_sale_chance_meter_leaves_room_for_the_estimate_marker(self):
        run(SETUP + TWO_HOUSES + '''
        UI.show('transfer'); UI.refresh()
        local r = UI.transferState.table.rows[1]
        local x
        r.chanceBar.track.SetPoint = function(_, _, _, _, to) x = to end
        UI.showSaleChance(r, 6, 1, true)
        local widest = x
        UI.showSaleChance(r, 6, .6, true)
        local estimate = x
        UI.showSaleChance(r, 6, .6, false)
        assert(widest < estimate and estimate < x, widest .. ' ' .. estimate .. ' ' .. x)''')

    def test_the_buying_limit_is_explained_with_the_chosen_return(self):
        for classic in (False, True):
            with self.subTest(classic=classic):
                lua = classic_client() if classic else runtime()
                lua.execute(("" if classic else SETUP) + TWO_HOUSES + """
                for share, text in pairs({ [0] = 'without a loss', [0.15] = '15%', [0.25] = '25%', [0.4] = '40%' }) do
                    F.db.settings.RETURN = share
                    assert(F.Transfer.maxTip():find(text, 1, true), share .. ': ' .. F.Transfer.maxTip())
                end""".replace('RETURN', 'tripMinReturn'))


class TripBookingTests(unittest.TestCase):
    TRIP = SETUP + TWO_HOUSES.replace("key = 'c:100', name = 'Cloth'", "key = 'c:10', name = 'Linen Cloth'") + (
        "local Sh, D, T, c = F.Shopping, F.Deals, F.Trade, F.Engine.char()\n" + PURCHASE + '''
        assert(F.Transfer.start('out'))
        local trip = F.Transfer.trip()
        local function deal() return assert(Sh.evaluate(rows, key, 100000)) end
        ''')

    def test_a_small_lot_shows_the_deposit_it_pays_itself(self):
        run(SETUP + TWO_HOUSES + '''F.Market.postDeposit = function() return 20 end
        assert(F.Transfer.start('out'))
        local item = F.Transfer.trip().items['c:100']
        local function shown(qty) return F.Shopping.evaluate({ { unit = 150, qty = qty } }, 'c:100', 100000).profit end
        local row = { key = 'c:100', to = neutral, sell = 260 }
        for _, qty in ipairs({ 10, 4, 1 }) do
            assert(shown(qty) == F.Advisor.tripNet(row, qty) - 150 * qty, qty .. ': ' .. shown(qty))
        end
        assert(shown(1) < 0, 'one unit does not cover the deposit')
        item.bought = 9
        assert(shown(1) == math.floor(F.Advisor.tripNet(row, 10) / 10 - 150 + 0.5), 'the last of ten shares it')''')

    def test_a_purchase_settled_at_home_is_booked_where_it_was_made(self):
        run(self.TRIP + '''order(deal(), 'shop'); run(32)
        assert(#c.unknown == 1)
        fire('AUCTION_HOUSE_CLOSED')
        F.Engine.detectHouse = function() return 'Neutral' end
        fire('AUCTION_HOUSE_SHOW')
        assert(F.Engine.scope() == neutral)
        T.settle(1, true)
        assert(trip.items[key].bought == 3, 'the trip counts it')
        assert(c.journal[#c.journal].scope == home, tostring(c.journal[#c.journal].scope))''')

    def test_stock_of_a_trip_is_not_posted_after_another_purchase(self):
        for mode in ('flip', 'vendor'):
            with self.subTest(mode=mode):
                run(self.TRIP + f'''settled(deal(), 'shop')
                run(1.2); if D.search then answer() end; run(.5)
                settled({{ mode = '{mode}', qty = 3, cost = 180, exit = 100, lots = rows, profit = 120 }}, '{mode}')
                assert(c.positions[key].qty == 6 and F.Transfer.carrying(key))
                putBag(0, 1, 10, 6); fire('BAG_UPDATE_DELAYED')
                T.prices[key] = {{ at = now, rows = {{ {{ unit = 180, qty = 100 }} }} }}
                T.setRouteChoice(key, 'auction')
                assert(#T.toPost() == 0 and not T.postNext() and not T.postAll())
                assert(not lastCall('PostCommodity'), 'nothing is posted at the house it was bought at')''')


if __name__ == "__main__":
    unittest.main()
