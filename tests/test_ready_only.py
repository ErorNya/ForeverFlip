"""Modern Deals' optional ready-only view, on All and on the pages of the strategies."""

import unittest

from test_addon import run


BASE = r'''
local F, D, T, UI = ForeverFlip, ForeverFlip.Deals, ForeverFlip.Trade, ForeverFlip.UI
local s = F.db.settings
s.profileLimits = false
s.allReadyOnly = true
s.allFlip, s.allMedian, s.allVendor, s.allDisenchant, s.allShop = true, true, true, true, true
local ready = { key = "c:10", id = 10, kind = "commodity", mode = "vendor", qty = 1,
    cost = 100, profit = 10, exit = 200, verified = now }
local stale = { key = "c:20", id = 20, kind = "commodity", mode = "vendor", qty = 1,
    cost = 100, profit = 10, exit = 200 }
D.list = { ready, stale }
UI.section, UI.filter, UI.selected = "deals", "all", nil
'''


class ReadyOnlyTests(unittest.TestCase):
    def test_selecting_and_confirming_a_commodity_keep_the_row_visible(self):
        run(BASE + r'''
        UI.show("deals:all")
        UI.selected = ready.key
        ready.verified = nil
        D.queued[ready.key] = {key=ready.key, source="manual"}
        UI.refreshDeals()
        assert(UI.selected == ready.key and not UI.buyButton:IsEnabled())
        D.queued[ready.key] = nil
        ready.verified = now
        local op = {key=ready.key, state="quote", route="vendor", cost=100, qty=1, estimate=100}
        T.op = op
        UI.refreshDeals()
        assert(T.op == op and UI.selected == ready.key and not UI.buyButton:IsEnabled())
        op.state = "quoted"
        UI.refreshDeals()
        assert(T.op == op and UI.selected == ready.key and UI.buyButton:IsEnabled())
        assert(UI.buyButton:GetText():find("Confirm", 1, true))
        ''')

    def test_all_uses_trade_buy_readiness_and_reacts_to_freshness_updates(self):
        run(BASE + r'''
        local list = UI.dealsForView("all")
        assert(#list == 1 and list[1].key == ready.key, "only the fresh deal is visible")
        ready.verified = nil
        stale.verified = now
        list = UI.dealsForView("all")
        assert(#list == 1 and list[1].key == stale.key, "the view follows updated verification")
        now = now + F.Deals.FRESH + 1
        assert(#UI.dealsForView("all") == 0, "an expired verification is not buy-ready")
        ''')

    def test_ready_only_holds_on_every_page_and_selected_rows_cannot_bypass_it(self):
        run(BASE + r'''
        UI.selected = stale.key
        assert(#UI.dealsForView("all") == 1 and UI.dealsForView("all")[1].key == ready.key,
            "selected stale rows do not bypass All")
        UI.show("deals:all")
        UI.refreshDeals()
        assert(UI.selected == nil, "a hidden selected row is dropped from the detail pane")
        local vendor = UI.dealsForView("vendor")
        assert(#vendor == 1 and vendor[1].key == ready.key, "the strategy page hides it too")
        s.allReadyOnly = false
        assert(#UI.dealsForView("vendor") == 2)
        ''')

    def test_empty_ready_only_state_explains_manual_refresh_without_starting_checks(self):
        run(BASE + r'''
        ready.verified, stale.verified = nil, nil
        D.list = { ready, stale }
        local calls = 0
        local verify = D.verify
        D.verify = function(...) calls = calls + 1 end
        UI.show("deals:all")
        UI.refreshDeals()
        local text = UI.dealTable.empty:GetText()
        assert(text:find("No deals are ready to buy.", 1, true), text)
        assert(text:find("Only deals ready to buy", 1, true), text)
        assert(calls == 0, "rendering the filter never starts a check")
        D.verify = verify
        ''')

    def test_check_all_uses_only_rows_visible_in_ready_only_all(self):
        run(BASE + r'''
        UI.show("deals:all")
        UI.refreshDeals()
        local scope, keys = UI.statusTargets()
        assert(scope == "deals:all" and #keys == 1 and keys[1] == ready.key,
            "Check all receives the visible ready row only")
        ''')


if __name__ == "__main__":
    unittest.main()
