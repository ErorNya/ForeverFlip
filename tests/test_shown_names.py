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

    def test_a_number_saved_before_the_item_loaded_is_not_its_name(self):
        for build in (runtime, classic):
            with self.subTest(layout=build.__name__):
                build().execute(r'''
                    local F, UI, U = ForeverFlip, ForeverFlip.UI, ForeverFlip.Util
                    assert(U.realName("item:711")==nil and U.realName("c:711","c:711")==nil and U.realName("")==nil)
                    assert(U.realName("Tin Ore","c:711")=="Tin Ore")
                    local nameOf = UI.shared.nameOf
                    addItem(711,"Tin Ore",60,"commodity")
                    items[711].cached = false
                    assert(nameOf("c:711",nil,"Tin Ore")=="Tin Ore", "the saved name serves until the item loads")
                    -- A purchase, a stock row and a merchant's goods written down with the number only.
                    local c = F.Engine.char()
                    F.Data.addPosition(c,"c:711","item:711",2,100,"flip",150,now)
                    F.Data.log(c,{kind="buy",key="c:711",at=now,name="item:711",qty=2,amount=100})
                    F.db.limited = {[711]={name="item:711",npc="Vendor",zone="Zone",price=5,full=1,at=now}}
                    F.Engine.changed()
                    items[711].cached = true
                    local function named(t, page)
                        UI.show(page)
                        UI.refresh()
                        for _, r in ipairs(t().rows) do
                            local text = r:IsShown() and r.name:GetText()
                            if text and text:find("Tin Ore",1,true) then return true end
                            assert(not (text and text:find("item:711",1,true) and not text:find("Hitem",1,true)), page..": "..text)
                        end
                        error(page.." has no row of the item")
                    end
                    named(function() return UI.lotTable end, "journal")
                    named(function() return UI.advisorTables.positions end, "advisor:positions")
                    named(function() return UI.advisorTables.merchants end, "advisor:merchants")
                ''')

    def test_saved_gear_keeps_its_ending_its_capitals_and_its_quality_colour(self):
        # A bid sent before the game had loaded its item kept the small letters of the item's key, and
        # a gear name saved with its ending was written without the quality colour.
        for build in (runtime, classic):
            with self.subTest(layout=build.__name__):
                build().execute(r'''
                    local F, UI = ForeverFlip, ForeverFlip.UI
                    local nameOf = UI.shared.nameOf
                    addItem(712,"Holy Leggings",60,"gear")
                    local plain, owl = "g:712:holy leggings", "g:712:holy leggings of the owl"
                    items[712].cached = false
                    requestedItems = {}
                    assert(nameOf(owl,nil,"Holy Leggings of the Owl")=="Holy Leggings of the Owl")
                    F.AH.pump(1)
                    assert(requestedItems[1]==712, "the item is asked for, its colour comes with it")
                    assert(nameOf(plain,nil,"holy leggings")=="holy leggings", nameOf(plain,nil,"holy leggings"))
                    items[712].cached = true
                    local colored = link(712,"Holy Leggings of the Owl")
                    assert(nameOf(owl,nil,"Holy Leggings of the Owl")==colored, nameOf(owl,nil,"Holy Leggings of the Owl"))
                    assert(nameOf(owl,nil,"holy leggings of the owl")==colored)
                    assert(nameOf(owl)==colored, "the ending is in the key")
                    assert(nameOf(plain,nil,"holy leggings")==link(712))
                    assert(nameOf(owl,nil,"100% Leggings")==link(712,"100% Leggings"))
                    local c = F.Data.char(F.db, F.Engine.owner())
                    c.bids = {[77]={key=plain,name="holy leggings",qty=1,amount=500,at=now-60}}
                    UI.show("mybids"); UI.refresh()
                    local shown = UI.myBidTable.rows[1].name:GetText()
                    assert(shown:find("Holy Leggings",1,true) and shown:find("|cff",1,true), shown)
                    F.Trade.hide("i:712","Holy Leggings")
                    UI.show("sell:hidden"); UI.refresh()
                    shown = UI.sellTable.rows[1].name:GetText()
                    assert(shown:find("Holy Leggings",1,true) and shown:find("|cff",1,true), shown)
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
