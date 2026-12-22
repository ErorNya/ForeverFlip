"""Both auction windows use the filtered rows and recheck spending limits before each click."""

import unittest

from test_addon import SETUP, runtime
from test_classic_ui import classic
from test_my_bids import BIDS


class PlannerRefreshTests(unittest.TestCase):
    def both(self, code):
        for build in (runtime, classic):
            with self.subTest(layout=build.__name__):
                client = build()
                client.execute(code.removeprefix(SETUP) if build is classic else code)
                client.execute("""
                    local errors = ForeverFlip.db.errors
                    assert(not (errors and errors[1]), errors and errors[1] and errors[1].message)
                """)

    def test_bid_buttons_respect_cap_budget_pending_and_filtered_selection(self):
        self.both(BIDS + """
            live(700,650,'Player-2',900)
            UI.show('mybids')
            local r = UI.myBidTable.rows[1]
            r:Click()
            local function actions(bid, buy)
                UI.refresh()
                assert(UI.myBidAgain:IsEnabled() == bid and UI.myBidBuyout:IsEnabled() == buy)
                assert(not lastCall('PlaceBid'))
            end
            actions(true, true)
            B.setCap(77, 700)
            actions(true, false)
            B.setPlan(77, {budget=749, spent=50})
            actions(false, false)
            B.setPlan(77, {budget=750})
            actions(true, false)
            c.bids[77].pending = {amount=700, at=now}
            actions(false, false)
            c.bids[77].pending = nil
            UI.myBidSearch:SetText("missing")
            actions(false, false)
            assert(not UI.myBidPlanSave:IsEnabled() and not UI.myBidBudget:IsEnabled())
            assert(not r:IsShown() and not r.selected:IsShown() and not rawget(r,'auctionID'))
            assert(r.name:GetText()=='' and not rawget(r,'ffTexture'))
            local _,keys = UI.statusTargets()
            assert(#keys == 0)
            UI.myBidSearch:SetText('30')
            actions(true, false)
            assert(r:IsShown() and r.auctionID == 77 and r.selected:IsShown())
            local _,shown = UI.statusTargets()
            assert(#shown == 1 and shown[1] == 'i:30')
            assert(r.cols[UI.classic and 4 or 5]:GetText()==F.Util.tableMoney(row().value))
        """)

    def test_shopping_range_time_and_vendor_values_use_the_same_model(self):
        self.both(SETUP + """
            local F, UI = ForeverFlip, ForeverFlip.UI
            local S = F.Shopping
            assert(S.add('c:10', 500, 7, 'Linen Cloth', nil, nil, 250))
            local hour = date('*t', now).hour
            assert(S.setPlan('c:10', {from=(hour+1)%24, to=(hour+3)%24}))
            S.cheapest = function() return 125 end
            S.sources = function() return {merchant=75, estimated=true, craft=56.4} end
            UI.show('shop')
            local r = UI.shopTable.rows[1]
            assert(r.cols[1]:GetText():find('2s', 1, true) and r.cols[1]:GetText():find('5s',1,true))
            assert(r.cols[2]:GetText()=='7' and r.cols[4]:GetText():lower():find('waits until',1,true))
            assert(r.cols[5]:GetText()=='~'..F.Util.tableMoney(75))
            assert(r.cols[6]:GetText()=='~'..F.Util.tableMoney(57))
            S.setPlan('c:10', nil)
            UI.refresh()
            assert(r.cols[4]:GetText():lower():find('below your minimum',1,true))
            S.block('i:30', 'Linen Bag')
            UI.refresh()
            local _,keys = UI.statusTargets()
            assert(#keys == 1 and keys[1]=='c:10')
        """)

    def test_sort_reuses_only_an_order_valid_for_the_new_rows_and_ties(self):
        self.both(SETUP + """
            local F, UI = ForeverFlip, ForeverFlip.UI
            UI.show('mybids')
            local t = UI.myBidTable
            t.sortIndex, t.descending = 2, false
            F.Log.setDev(true)
            local function ordered(list, expected)
                local view = t.sort(list, function(e) return e.qty end)
                assert(#view == #expected and next(t.sortKeys) == nil)
                for i, index in ipairs(expected) do assert(view[i] == list[index]) end
            end
            ordered({{qty=3}, {qty=1}, {}, {qty=2}}, {2,4,1,3})
            local before = F.Log.phases.tableSorts or 0
            for i = 1,100 do
                ordered({{qty=3}, {qty=1}, {}, {qty=2}}, {2,4,1,3})
            end
            assert(F.Log.phases.tableSorts == before)
            ordered({{}, {qty=1}, {qty=1}, {qty=2}}, {2,3,4,1})
            assert(F.Log.phases.tableSorts == before + 1)
            t.descending = true
            local same = {qty=2}
            ordered({same, {}, same, {qty=3}}, {4,1,3,2})
            ordered({same, {qty=3}, {qty=4}, {}}, {3,2,1,4})
            ordered({}, {})
            assert(not next(t.permutation))
        """)

    def test_identical_planner_snapshot_reuses_the_materialized_order(self):
        self.both(SETUP + """
            local F, UI = ForeverFlip, ForeverFlip.UI
            UI.show('mybids')
            local t = UI.myBidTable
            t.sortIndex, t.descending = 2, false
            F.Log.setDev(true)
            local list = {{qty=3}, {qty=1}, {qty=2}}
            local before = F.Log.phases.tableSorts or 0
            local first = t.sort(list, function(e) return e.qty end)
            local sorted = F.Log.phases.tableSorts
            assert(sorted == before + 1 and first[1].qty == 1)
            local reused = F.Log.phases.tableSortReuse or 0
            for _ = 1, 50 do
                local again = t.sort(list, function(e) return e.qty end)
                assert(again[1].qty == 1)
            end
            assert(F.Log.phases.tableSorts == sorted, 'unchanged planner data must not sort again')
            assert((F.Log.phases.tableSortReuse or 0) > reused, 'reuse is observable in diagnostics')
            F.Engine.changed()
            t.sort(list, function(e) return e.qty end)
            assert(F.Log.phases.tableSorts == sorted, 'a new revision keeps the existing permutation when values are unchanged')
        """)

    def test_unchanged_timers_skip_layout_and_summary_but_selection_and_wallet_repaint(self):
        self.both(BIDS + """
            live(700,650,'Player-2',900)
            UI.show('mybids')
            local E, log = F.Engine, F.Log
            log.setDev(true)
            UI.refresh()
            local passes = log.phases.paintPasses
            local summary, layout = log.phases.summaryPaints, log.phases.layoutPasses
            for i=1,100 do assert(UI.refreshDeferred() == false) end
            assert(passes == log.phases.paintPasses and layout == log.phases.layoutPasses)
            assert(summary == log.phases.summaryPaints)
            UI.myBidSelected = 77
            assert(UI.refreshDeferred() == true and UI.myBidAgain:IsEnabled())
            E.wallet = function() return 0 end
            assert(UI.refreshDeferred() == true and not UI.myBidAgain:IsEnabled())
            assert(log.phases.paintPasses == passes + 2)
        """)
