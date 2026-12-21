"""Names already on screen survive a busy auction house in both layouts."""

import unittest

from test_addon import runtime
from test_classic_ui import classic


class ShownNameTests(unittest.TestCase):
    def test_only_visible_rows_and_active_tooltips_survive_cache_turnover(self):
        for build in (runtime, classic):
            with self.subTest(layout=build.__name__):
                build().execute(r'''
                    local F, UI = ForeverFlip, ForeverFlip.UI
                    local nameOf, limit = UI.shared.nameOf, UI.common.NAME_KEEP
                    F.Deals.list = {}
                    for id=701,702 do
                        addItem(id, "Ore "..id, 500, "commodity")
                        table.insert(F.Deals.list, {key="c:"..id, id=id, kind="commodity", mode="vendor",
                            qty=1, cost=100, profit=400, maxUnit=100, exit=500, verified=now})
                    end
                    UI.show("deals:all")
                    local row = UI.dealTable.rows[2]
                    local key, other = row.key, "i:703"
                    assert(row:IsVisible() and key and key ~= UI.selected)
                    local id = tonumber(key:sub(3))
                    local visible = link(id)
                    items[id].cached = false
                    addItem(703, "Hearthstone", 0, "item")
                    local hovered = nameOf(other)
                    items[703].cached = false
                    local owner = CreateFrame("Frame")
                    function GameTooltip:SetOwner(widget) self.owner=widget end
                    function GameTooltip:IsOwned(widget) return self.owner==widget end
                    UI.showTooltip(owner, other)
                    local function fill(base)
                        for i=base,base+limit do
                            local value = link(i, "Dust "..i)
                            assert(nameOf("i:"..i, value)==value)
                        end
                        local n=0
                        for _ in pairs(UI.shownNames) do n=n+1 end
                        assert(n <= limit)
                    end
                    fill(10000)
                    fill(20000)
                    assert(not UI.shownNames["i:10000"])
                    assert(nameOf(key)==visible and nameOf(other)==hovered)
                    assert(GameTooltip:IsShown() and GameTooltip:IsOwned(owner))
                    GameTooltip:Hide()
                    row:Hide()
                    fill(30000)
                    assert(not UI.shownNames[key] and not UI.shownNames[other])
                ''')

    def test_missing_and_late_item_info_do_not_replace_gear_endings(self):
        for build in (runtime, classic):
            with self.subTest(layout=build.__name__):
                build().execute(r'''
                    local UI = ForeverFlip.UI
                    local nameOf = UI.shared.nameOf
                    local a,b = "g:712:helm of the owl","g:712:helm of the bear"
                    local owl,bear = link(712, "Helm of the Owl"),link(712, "Helm of the Bear")
                    assert(nameOf(a,owl)==owl and nameOf(b,bear)==bear)
                    assert(nameOf(a)==owl and nameOf(b)==bear)
                    assert(nameOf("c:711")=="item:711" and not UI.shownNames["c:711"])
                    addItem(711,"Tin Ore",60,"commodity")
                    fire("ITEM_DATA_LOAD_RESULT",711,true)
                    assert(nameOf("c:711")==link(711))
                    items[711].name="Copper Ore"
                    assert(nameOf("c:711")==link(711))
                    items[711].cached=false
                    assert(nameOf("c:711")==link(711))
                ''')
