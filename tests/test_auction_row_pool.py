"""Both skins keep the same auction row controls and callbacks after scrolling."""
import unittest

from test_addon import runtime
from test_classic_ui import classic


ROWS = r'''
local page = ...
local F, UI = ForeverFlip, ForeverFlip.UI
local D, B, S = F.Deals, F.Bids, F.Shopping
F.db.settings.autoVerify, F.db.settings.autoScan = false, false
F.db.settings.allBids = false -- the bids of this test have a page of their own
local deals, bids, mine = {}, {}, {}
for id = 1, 35 do
    local name, key = string.format("Ore %02d", id), "c:" .. id
    addItem(id, name, 500, "commodity")
    deals[id] = {key=key, id=id, kind="commodity", link=link(id), mode="vendor",
        qty=1, cost=id, profit=500-id, maxUnit=id, exit=500, verified=now}
    bids[id] = {key=key, id=id, kind="commodity", route="vendor", count=1,
        bid=id, value=500, exit=500, band=0}
    mine[id] = {key=key, id=id, auctionID=1000+id, qty=1, name=name,
        mine=id, next=id+1, value=500, status="leading", live=true}
    if page == "shop" then assert(S.add(key, 500, 1, name)) end
end
D.list = deals
B.current = function() return bids end
B.mine = function() return mine end
UI.show(page)
local t = ({["deals:all"]=UI.dealTable, ["deals:vendor"]=UI.vendorTable,
            bids=UI.bidTable, mybids=UI.myBidTable, shop=UI.shopTable})[page]
assert(t and t.total == 35 and t.size < t.total)
local first, second = t.rows[1], t.rows[2]
local secondKey = second.key
local writes = {}
local function count(widget, method, row)
    local original = widget[method]
    widget[method] = function(self, ...)
        writes[row] = (writes[row] or 0) + 1
        return original(self, ...)
    end
end
for _,row in ipairs(t.rows) do
    count(row.name, "SetText", row)
    count(row.icon, "SetTexture", row)
    for _,cell in ipairs(row.cols) do count(cell, "SetText", row) end
end
local widgetsBefore = #widgets
for i=1,100 do UI.refresh() end
assert(not next(writes), "unchanged rows were repainted")
assert(#widgets == widgetsBefore, "unchanged refresh created controls")
t.bar.forward:Click()
assert(t.offset == 1 and t.rows[1] == second and second.key == secondKey)
assert(t.rows[t.size] == first and writes[first])
writes[first] = nil
assert(not next(writes), "scroll repainted a retained row")
for i,row in ipairs(t.rows) do
    assert(row.ffIndex == i and row.stripe:IsShown() == (i%2 == 0))
end
local id = tonumber(secondKey:sub(3))
local changed = second.cols[1]
local before = changed:GetText()
if page == "shop" then
    S.saved(secondKey).qty = 8
    changed = second.cols[2]
    before = changed:GetText()
elseif page == "bids" then bids[id].count = 8
elseif page == "mybids" then mine[id].qty = 8
elseif page == "deals:vendor" then deals[id].offer.qty = 8
else deals[id].qty = 8 end
F.Engine.changed()
UI.refresh()
assert(changed:GetText() ~= before and writes[second])
writes[second] = nil
assert(not next(writes), "one edit repainted another row")
local clicked
if page == "shop" then
    UI.selectShopping = function(key) clicked=key UI.shopSelected=key UI.refresh() end
elseif page == "bids" then
    B.check = function(key) clicked=key end
elseif page == "mybids" then
    assert(second.auctionID == 1000+id)
else
    UI.selectDeal = function(key) clicked=key UI.selected=key UI.refresh() end
end
second:Click()
if page == "mybids" then
    assert(UI.myBidSelected == 1000+id)
else
    assert(clicked == secondKey, tostring(clicked))
end
assert(second.selected:IsShown(), "click lost its highlight")
t.bar.back:Click()
assert(t.rows[2] == second and second.selected:IsShown())
assert(not t.rows[1].selected:IsShown())
if not UI.classic then
    t.measure = {}
    local slot
    UI.rangeClick = function(_, i) slot=i return true end
    t.bar.forward:Click()
    t.rows[1]:Click()
    assert(slot == 1, "range click used the old physical index")
    t.measure = nil
end
if page == "shop" then
    S.keys = function() return {} end
elseif page == "bids" then bids={}
elseif page == "mybids" then mine={}
else D.list={} end
F.Engine.changed()
UI.refresh()
for _,row in ipairs(t.rows) do
    assert(not row:IsShown() and not row.selected:IsShown())
    assert(not rawget(row, "key") and not rawget(row, "auctionID") and not rawget(row, "link"))
end
'''


class AuctionRowPoolTests(unittest.TestCase):
    def test_long_price_is_fitted_once_and_remeasured_when_the_cell_widens(self):
        for build in (runtime, classic):
            with self.subTest(layout=build.__name__):
                build().execute(r'''
                    local F, UI = ForeverFlip, ForeverFlip.UI
                    F.Util.coins = false
                    UI.show("deals:all")
                    local cell = UI.dealTable.rows[1].cols[3]
                    local width, writes = 80, 0
                    function cell:GetWidth() return width end
                    function cell:IsTruncated() return #self:GetText() > 10 and width == 80 end
                    local set = cell.SetText
                    function cell:SetText(text) writes=writes+1 return set(self,text) end
                    UI.common.priceCell(cell, 12345678)
                    local fitted = cell:GetText()
                    assert(writes > 1)
                    writes = 0
                    for i=1,100 do UI.common.priceCell(cell, 12345678) end
                    assert(writes == 0)
                    width = 190
                    UI.common.priceCell(cell, 12345678)
                    assert(writes == 1 and fitted ~= cell:GetText())
                ''')

    def test_idle_scroll_edit_click_and_clear(self):
        for build in (runtime, classic):
            for page in ("deals:all", "deals:vendor", "shop", "bids", "mybids"):
                with self.subTest(layout=build.__name__, page=page):
                    build().execute(ROWS, page)
