"""List rendering must not change the order or the item targeted by a click."""
import unittest

from test_addon import run
from test_classic_ui import classic


ROWS = """
local F, UI = ForeverFlip, ForeverFlip.UI
local D, T = F.Deals, F.Trade
F.db.settings.autoVerify, F.db.settings.autoScan = false, false
for id = 1, 60 do
    addItem(id, 'Ore '..id, 500, 'commodity')
    D.list[id] = {key='c:'..id, id=id, kind='commodity', link=link(id), mode='vendor',
        qty=1, cost=id, profit=500-id, maxUnit=id, exit=500, verified=now}
end
UI.show('deals:all')
local function tooltip(owner)
    function GameTooltip:SetOwner(w) self.owner = w end
    function GameTooltip:IsOwned(w) return self.owner == w end
    function GameTooltip:SetHyperlink(s) self.last = s end
    owner:GetScript('OnEnter')(owner)
    assert(GameTooltip.last == link(1))
end
"""


class OptimizedListTests(unittest.TestCase):
    def test_both_layouts_reuse_only_an_order_that_still_matches_every_offer(self):
        script = ROWS + """
        local sorts, sort = 0, table.sort
        function table.sort(rows, compare)
            if #rows == 60 then sorts = sorts + 1 end
            return sort(rows, compare)
        end
        for i = 1, 100 do
            now = now + 1
            UI.refreshDeals()
        end
        assert(sorts == 0, sorts)
        local replacement = {}
        for k, v in pairs(D.list[60]) do replacement[k] = v end
        D.list[60] = replacement
        UI.refreshDeals()
        assert(UI.dealSorted[60] == replacement and sorts == 1)
        replacement.profit = 9999
        UI.refreshDeals()
        assert(UI.dealSorted[1] == replacement and sorts == 2)
        UI.dealDescending = false
        UI.refreshDeals()
        assert(UI.dealSorted[60] == replacement and sorts == 3)
        UI.dealSort = 7
        function UI.dealSaleChance(d) return d.id % 3 ~= 0 and d.id / 100 or nil, false end
        UI.refreshDeals()
        assert(UI.dealSorted[1].id == 1 and UI.dealSorted[40].id == 59)
        local expected = UI.dealSorted
        UI.refreshDeals()
        assert(sorts == 4)
        UI.dealSorted = nil
        UI.refreshDeals()
        for i, d in ipairs(expected) do assert(d == UI.dealSorted[i]) end
        """
        run(script)
        classic().execute(script)

    def test_scrolling_one_row_works_out_only_the_new_rows_figures(self):
        run(ROWS + """
        local reads, saleChances = 0, 0
        for _, d in ipairs(D.list) do d.mode = 'flip' end
        function D.rateOf(key)
            reads = reads + 1
            return {known=true, perDay=tonumber(key:sub(3))}
        end
        local saleChance = UI.dealSaleChance
        function UI.dealSaleChance(d, ...) saleChances = saleChances + 1 return saleChance(d, ...) end
        local t = UI.dealTable
        UI.refreshDeals()
        local size = t.size
        assert(reads == size and saleChances == size, reads .. ' ' .. saleChances)
        reads, saleChances = 0, 0
        t.scroll(1)
        -- One wheel step moves the offset; only the rows it brings in are worked out.
        local step = t.offset
        assert(step > 0 and reads == step and saleChances == step, 'new rows only: ' .. reads .. ' ' .. saleChances)
        assert(t.rows[size].key == UI.dealSorted[size + step].key)
        reads, saleChances = 0, 0
        t.scroll(-1)
        assert(reads == 0 and saleChances == 0, 'scrolling back reuses the figures')
        assert(t.rows[1].key == UI.dealSorted[1].key)
        -- A change to the deals works everything out again.
        F.Engine.changed()
        reads, saleChances = 0, 0
        UI.refreshDeals()
        assert(reads == size, reads)
        """)

    def test_classic_only_prices_visible_resales_until_sorting_by_demand(self):
        classic().execute(ROWS + """
        local reads = 0
        for _, d in ipairs(D.list) do d.mode = 'flip' end
        function D.rateOf(key)
            reads = reads + 1
            return {known=true, perDay=tonumber(key:sub(3))}
        end
        UI.refreshDeals()
        assert(reads == UI.dealView().size, reads)
        reads, UI.dealSort, UI.dealDescending = 0, 6, true
        UI.refreshDeals()
        assert(reads == #D.list and UI.dealSorted[1].id == 60)
        local rank = {}
        for i, d in ipairs(UI.dealSorted) do rank[d.key] = i end
        D.batch = {active=true, scope='deals:all', keySet=rank}
        UI.dealSort, reads = 5, 0
        UI.refreshDeals()
        assert(UI.dealSorted[1].id == 60 and reads == UI.dealView().size)
        """)

    def test_scrolling_moves_the_tooltip_and_preview_without_sorting(self):
        run(ROWS + """
        local t, sorted = UI.dealTable, UI.dealSorted
        tooltip(t.rows[1].iconTip)
        local insight = UI.updateDealInsight
        local first
        function UI.updateDealInsight(d, ...)
            first = d
            return insight(d, ...)
        end
        t.scroll(1)
        assert(sorted == UI.dealSorted and first == sorted[4])
        assert(t.rows[1].key == 'c:4' and GameTooltip.last == link(4))
        local _, keys = UI.statusTargets()
        assert(#keys == 60 and keys[1] == 'c:1' and keys[60] == 'c:60')
        D.remove('c:1')
        t.scroll(1)
        assert(UI.dealSorted ~= sorted and #UI.dealSorted == 59)
        assert(t.rows[1].key == 'c:8' and GameTooltip.last == link(8))
        D.list = {}
        F.Engine.changed()
        UI.refresh()
        assert(not GameTooltip:IsShown() and not t.rows[1]:IsShown())
        """)

    def test_clock_tick_urgent_update_and_quote_force_full_refresh(self):
        run(ROWS + """
        local t = UI.dealTable
        local function check()
            local sorted = UI.dealSorted
            t.scroll(1)
            assert(sorted ~= UI.dealSorted)
        end
        now = now + 1
        check()
        F.Engine.input()
        check()
        T.op = {state='quote', key='c:11'}
        check()
        assert(T.op.state == 'quote' and T.op.key == 'c:11')
        """)

    def test_counters_and_check_all_obey_the_filters(self):
        run(ROWS + """
        local layout, count = UI.layoutChips, 0
        function UI.layoutChips(chips) count = count + 1; return layout(chips) end
        UI.show('deals:vendor')
        assert(count == 1 and UI.menuKids['deals:vendor'].count == 60)
        local original = D.visible
        D.visible = function() error('settings queried hidden Deals') end
        UI.show('settings:display')
        D.visible = original
        F.db.settings.allVendor = false
        UI.show('deals:all')
        assert(not UI.bulkButton:IsEnabled() and #UI.dealSorted == 0)
        -- A strategy switched off stays out of All, the selected deal included.
        UI.selected = 'c:10'
        UI.refresh()
        assert(not UI.bulkButton:IsEnabled() and #UI.dealSorted == 0)
        F.db.settings.allVendor = true
        F.db.settings.allMaxGold = 0.0005
        UI.refresh()
        local scope, keys = UI.statusTargets()
        assert(scope == 'deals:all' and #keys == 5 and UI.bulkButton:IsEnabled(), #keys)
        assert(UI.menuKids['deals:all'].count == 5)
        """)

    def test_simple_formats_visible_rows_and_retains_offscreen_selection(self):
        run(ROWS + """
        UI.setMode('simple')
        local w, state = UI.simple, UI.simpleState
        tooltip(w.rows[1])
        local formats, format = 0, UI.dealStateText
        function UI.dealStateText(d) formats = formats+1; return format(d) end
        state.selected = 'c:60'
        w:GetScript('OnMouseWheel')(w,-1)
        assert(formats == w.shownRows and state.selected == 'c:60')
        assert(w.rows[1].key == 'c:2' and GameTooltip.last == link(2))
        w:GetScript('OnMouseWheel')(w,-100)
        assert(w.rows[w.shownRows].key == 'c:60' and w.rows[w.shownRows].mark:IsShown())
        D.remove('c:60')
        UI.refreshSimple()
        assert(state.selected == nil and w.rows[w.shownRows].key == 'c:59')
        """)

    def test_browse_sorts_only_after_results_or_order_change(self):
        run(ROWS + """
        UI.win.show('buy')
        local row, head
        for _,w in ipairs(widgets) do
            if rawget(w, 'entry') and w.entry.values and w:IsVisible() then row = w; break end
        end
        assert(row and row.entry.price == 1)
        for _,w in ipairs(widgets) do
            if w.parent == row.parent and w.width == 164 and w.scripts.OnClick then head = w; break end
        end
        local sorts, sort = 0, table.sort
        function table.sort(data, cmp)
            if #data == 60 then sorts = sorts + 1 end
            return sort(data,cmp)
        end
        row.parent:GetScript('OnMouseWheel')(row.parent,-1)
        assert(row.entry.price == 4 and sorts == 0)
        row:Click()
        assert(not row:IsVisible() and sorts == 0)
        local back
        for _,w in ipairs(widgets) do
            if w:IsVisible() and w.scripts.OnClick and w:GetText()=='Back' then back=w;break end
        end
        assert(back):Click()
        assert(row:IsVisible() and row.entry.price == 4 and sorts == 0)
        head:Click()
        assert(row.entry.price == 60 and sorts == 1)
        D.list[1].cost = 100
        UI.housePage('buy')
        assert(row.entry.price == 100 and sorts == 2)
        """)
