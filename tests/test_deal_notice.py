"""A click on the deal notice opens the deal with its item already chosen, or says what became of it."""
import unittest

from test_addon import SNIPE, run
from test_classic_ui import classic, clean


# One checked deal (Wool Cloth, 2s a piece below the vendor's 3s) with its notice on screen, and the
# player on another page. `sent()` counts the searches of the click.
FOUND = SNIPE + """
local F = ForeverFlip
local UI, D, T, s = F.UI, F.Deals, F.Trade, F.db.settings
fullScan()
s.alerts, s.alertDuration, s.alertMinProfit = true, 30, 0
local lot
local function find(item, unit, count)
    lot = addAuction(item or 40, unit or 200, count or 4)
    D.verify('c:' .. (item or 40)); run(0.1)
    if D.search then answer() end
    assert(D.get('c:' .. (item or 40)) and UI.dealNotice and UI.dealNotice:IsShown(), 'the notice')
end
local function gone()
    for i = #auctions, 1, -1 do if auctions[i] == lot then table.remove(auctions, i) end end
end
local function settle()
    for _ = 1, 4 do run(0.3); if D.search then answer() end end
    UI.refresh()
end
local function lit()
    local out
    for _, r in ipairs(UI.dealView().rows) do
        if r:IsShown() and r.ffDealSelected then out = r.ffDealKey end
    end
    return out
end
local function checkErrors()
    assert(not (F.db.errors and F.db.errors[1]), F.db.errors and F.db.errors[1] and F.db.errors[1].message)
end
"""


class OpenTests(unittest.TestCase):
    def test_the_item_is_chosen_and_the_check_it_was_found_by_still_counts(self):
        run(FOUND + """
        find()
        UI.show('sell:sale')
        local at = D.get('c:40').verified
        UI.dealNotice.open:Click()
        assert(UI.section == 'deals' and UI.filter == 'all' and UI.selected == 'c:40', tostring(UI.selected))
        assert(not UI.dealNotice:IsShown())
        UI.refresh()
        assert(lit() == 'c:40', 'its row is lit')
        assert(D.get('c:40').verified == at and not D.pending('c:40'), 'no second search')
        assert(UI.buyButton:IsEnabled(), UI.buyButton:GetText())
        checkErrors()
        """)

    def test_an_old_check_is_made_again_and_the_item_stays_chosen(self):
        run(FOUND + """
        find()
        now = now + D.FRESH + 1
        UI.openNoticeDeal('c:40')
        assert(UI.selected == 'c:40' and D.pending('c:40'))
        settle()
        assert(UI.selected == 'c:40' and lit() == 'c:40' and UI.buyButton:IsEnabled())
        """)

    def test_a_deal_the_filters_of_all_hide_opens_on_its_own_page(self):
        for hide in ("s.allVendor = false", "F.Rules.apply(s, { allMaxGold = 0.01 }, { allMaxGold = 'exact' })"):
            with self.subTest(hide):
                run(FOUND + """
                find()
                """ + hide + """
                assert(not UI.matchesAll(D.get('c:40', 'all'), F.Engine.clock()))
                UI.show('sell:sale')
                UI.dealNotice.open:Click()
                assert(UI.section == 'deals' and UI.filter == 'vendor', UI.filter)
                assert(UI.selected == 'c:40')
                settle()
                assert(UI.selected == 'c:40' and lit() == 'c:40')
                """)

    def test_all_with_only_ready_deals_keeps_the_item(self):
        run(FOUND + """
        find()
        s.allReadyOnly = true
        UI.show('sell:sale')
        UI.dealNotice.open:Click()
        assert(UI.section == 'deals' and UI.selected == 'c:40', tostring(UI.selected))
        settle()
        assert(UI.selected == 'c:40' and lit() == 'c:40')
        """)

    def test_one_item_stays_chosen_while_the_sniper_searches_on(self):
        # Gear and single items are bought from the last search only, so another search asks again.
        for ready in ("false", "true"):
            with self.subTest(only_ready=ready):
                run(FOUND + """
                addItem(50, 'Codex: Prayer of Fortitude II', 300, 'item')
                addItem(30, 'Linen Bag', 2000, 'item')
                addAuction(50, 272, 1)
                D.verify('i:50'); run(0.1); answer()
                s.allReadyOnly = """ + ready + """
                UI.show('sell:sale')
                F.AH.noteItemSearch({ itemID = 30 })
                UI.dealNotice.open:Click()
                assert(UI.section == 'deals' and UI.selected == 'i:50' and D.pending('i:50'))
                settle()
                assert(UI.selected == 'i:50' and lit() == 'i:50' and UI.buyButton:IsEnabled())
                UI.show('deals:all')
                UI.selectDeal('i:50', true); settle()
                F.AH.noteItemSearch({ itemID = 30 })
                F.Engine.changed(); UI.refresh()
                assert(UI.selected == 'i:50' and lit() == 'i:50', 'the next search took the choice away')
                checkErrors()
                """)

    def test_a_lot_sold_before_the_click_is_named_in_words(self):
        run(FOUND + """
        find()
        D.remove('c:40')
        UI.openNoticeDeal('c:40', 'Wool Cloth')
        assert(UI.section == 'deals', 'not the shopping list: ' .. UI.section)
        assert(not UI.selected)
        UI.refresh()
        assert(UI.status:GetText():find('Wool Cloth', 1, true), UI.status:GetText())
        """)

    def test_a_chosen_item_whose_known_versions_are_gone_is_browsed_again_at_once(self):
        # Its versions are remembered from an earlier browse. None of them listed any more used to end
        # the click's check without an answer, and the next automatic check took the row in silence.
        run(FOUND + """
        enableBrowse(6)
        addItem(50, 'Codex: Prayer of Fortitude II', 300, 'item')
        addAuction(50, 272, 1)
        D.verify('i:50'); run(0.1); answer(); settle()
        F.db.itemKeys = { [50] = { at = F.Engine.clock(), list = { { l = 0, s = 0 } } } }
        UI.show('deals:all')
        UI.selectDeal('i:50', true); settle()
        assert(UI.selected == 'i:50' and UI.buyButton:IsEnabled())
        for i = #auctions, 1, -1 do
            if auctions[i].item == 50 then table.remove(auctions, i) end
        end
        UI.selectDeal('i:50', true)
        for _ = 1, 6 do run(0.3); if D.search then answer() end end
        UI.refresh()
        assert(not D.pending('i:50') and UI.selected == nil and not D.get('i:50'), 'answered by one click')
        assert(UI.status:GetText():find('Codex', 1, true) and UI.status:GetText():find('Gone at that price', 1, true),
            UI.status:GetText())
        checkErrors()
        """)

    def test_a_check_without_an_answer_keeps_watching_the_choice(self):
        run(FOUND + """
        find()
        now = now + D.FRESH + 1
        UI.show('deals:all')
        UI.selectDeal('c:40', true); run(0.1)
        assert(D.search and D.search.key == 'c:40')
        for _ = 1, 60 do if not D.pending('c:40') then break end; run(1) end
        UI.refresh()
        assert(not D.pending('c:40') and UI.selected == 'c:40' and not UI.common.dealNote(),
            'no answer proves nothing')
        gone()
        assert(D.verify('c:40', nil, 'auto')); run(0.1); answer(); UI.refresh()
        assert(UI.selected == nil and UI.status:GetText():find('Gone at that price', 1, true), UI.status:GetText())
        checkErrors()
        """)

    def test_a_shopping_list_find_still_opens_the_list(self):
        run(FOUND + """
        find()
        D.remove('c:40')
        F.Shopping.add('c:40', 500)
        UI.openNoticeDeal('c:40', 'Wool Cloth')
        assert(UI.section == 'shop' and UI.shopSelected == 'c:40')
        """)

    def test_a_lot_sold_during_the_check_is_named_in_words(self):
        run(FOUND + """
        find()
        now = now + D.FRESH + 1
        UI.openNoticeDeal('c:40', 'Wool Cloth')
        gone(); settle()
        assert(not UI.selected and not D.get('c:40', 'all'))
        local text = UI.status:GetText()
        assert(text:find('Wool Cloth', 1, true) and text:find('Gone at that price', 1, true), text)
        now = now + 60
        UI.refresh()
        assert(not UI.status:GetText():find('Wool Cloth', 1, true), 'for a while only')
        checkErrors()
        """)

    def test_a_row_the_player_clicked_says_it_too_but_a_purchase_does_not(self):
        run(FOUND + """
        find()
        UI.show('deals:all')
        UI.selectDeal('c:40', true)
        gone(); settle()
        assert(UI.status:GetText():find('Wool Cloth', 1, true), UI.status:GetText())
        find()
        UI.selectDeal('c:40', true)
        assert(not UI.common.dealNote(), 'another choice takes the words away')
        settle()
        D.remove('c:40') -- bought: nothing was being checked
        UI.refresh()
        assert(not UI.selected and not UI.common.dealNote())
        """)

    def test_classic_chooses_the_item_and_names_a_lost_one(self):
        lua = classic()
        lua.execute(r"""
            local D, s = F.Deals, F.db.settings
            s.alerts, s.alertDuration, s.alertMinProfit = true, 30, 0
            s.sniper, s.autoVerify = false, false
            fullScan()
            D.verify('c:10'); run(0.1); answer()
            assert(UI.dealNotice:IsShown())
            UI.show('sell:sale')
            local at = D.get('c:10').verified
            UI.dealNotice.open:Click()
            assert(UI.section == 'deals' and UI.selected == 'c:10' and D.get('c:10').verified == at)
            UI.selectDeal('c:10', true)
            auctions = {}
            for _ = 1, 4 do run(0.3); if D.search then answer() end end
            UI.refresh()
            assert(not UI.selected and UI.status:GetText():find('Linen Cloth', 1, true), UI.status:GetText())
        """)
        clean(lua)


class LostLotTests(unittest.TestCase):
    def test_the_notice_goes_with_its_deal(self):
        run(FOUND + """
        find()
        local w = UI.dealNotice
        function w:IsMouseOver() return true end
        D.remove('c:40')
        w:GetScript('OnUpdate')(w, 0.1)
        assert(w:IsShown(), 'not from under the pointer')
        function w:IsMouseOver() return false end
        w:GetScript('OnUpdate')(w, 0.1)
        assert(not w:IsShown())
        """)

    def test_no_notice_for_a_find_the_list_does_not_take(self):
        run(FOUND + """
        local said = 0
        D.alert = function() said = said + 1 return true end
        D.add = function() end -- another language's ending, an excluded seller
        addAuction(40, 200, 4)
        D.verify('c:40'); run(0.1); answer()
        assert(not D.get('c:40', 'all') and said == 0)
        """)

    def test_quick_scan_leaves_the_chosen_row_to_its_own_check(self):
        run(FOUND + """
        find()
        UI.show('deals:all')
        UI.selectDeal('c:40', true)
        assert(D.pending('c:40') and not D.get('c:40').verified)
        local chosen = D.get('c:40', 'all')
        assert(not D.addFound('c:40', 210, now), 'the browse price does not replace it')
        assert(D.get('c:40', 'all') == chosen)
        chosen.quick = true
        D.withdrawQuick({ [40] = true })
        assert(D.get('c:40', 'all') == chosen, 'nor takes it away')
        D.replace({}, D.scope)
        assert(D.get('c:40', 'all') == chosen, 'nor does a full scan')
        settle()
        assert(UI.selected == 'c:40' and D.get('c:40').verified and not D.get('c:40').quick)
        D.addFound('c:40', 210, now)
        D.withdrawQuick({ [40] = true })
        assert(D.get('c:40', 'all'))
        """)

    def test_quick_scan_does_not_list_a_price_that_may_be_the_players_own_lot(self):
        run(FOUND + """
        local S = F.Sniper
        enableBrowse(6)
        s.autoVerify = false
        assert(S.startQuick())
        local function read(own)
            S.judged, S.candidates = {}, {}
            S.read({ { id = 40, minPrice = 200, qty = 4, containsOwnerItem = own } })
        end
        read(true)
        assert(not D.get('c:40', 'all'), 'listed the own lot')
        assert(S.candidates[1] and S.candidates[1].key == 'c:40', 'the exact check still tells')
        read(nil)
        assert(D.get('c:40', 'all') and D.get('c:40', 'all').quick)
        """)


if __name__ == "__main__":
    unittest.main()
