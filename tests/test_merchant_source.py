"""Buy materials: auction or merchant for what both sell, who sells it, and the dot on the map."""

import unittest

from farm_world import world
from test_addon import run
from test_classic_ui import classic
from test_crafting import MaterialListTests

# 200 lutes: wood is 35c at a merchant, and 30 units are 20c at the auction house.
OPEN = MaterialListTests.LUTE + """
addAuction(4470, 20, 30); now = now + 901; F.db.lastScan = 0; fullScan()
local function open(count)
    UI.show('crafting'); UI.craftTable.rows[1]:Click()
    UI.craftCount:SetText(tostring(count)); UI.refreshCrafting(); UI.craftShop:Click()
    return UI.materialPopup
end
local function row(w, id)
    for _, r in ipairs(w.rows) do if r.item and r.item.id == id then return r end end
end
"""


def both(code):
    for start in (run, lambda body: classic().execute(body)):
        start(code)


class SourceTests(unittest.TestCase):
    def test_what_both_sell_can_be_bought_at_either(self):
        both(OPEN + """
        local w = open(200)
        local wood, dust = row(w, 4470), row(w, 10940)
        assert(wood.from:IsShown() and wood.from:GetText() == 'Both', tostring(wood.from:GetText()))
        assert(not dust.from:IsShown(), 'no merchant sells dust')
        wood.from:Click()
        wood = row(w, 4470)
        assert(wood.from:GetText() == 'Auction' and wood.qty:GetText() == '200', wood.qty:GetText())
        assert(w.merchantCost == 0, w.merchantCost)
        wood.from:Click()
        wood = row(w, 4470)
        assert(wood.from:GetText() == 'Merchant' and not wood.pick:IsShown())
        assert(w.merchantCost == 200 * 35, w.merchantCost)
        w.confirm:Click()
        local going = assert(UI.materialRun, tostring(F.Engine.message))
        assert(#going.items == 1 and going.items[1].id == 10940, 'the wood stays for the merchant')""")

    def test_a_merchant_material_moved_to_the_auction_house_is_bought_there(self):
        both(OPEN + """
        local w = open(200)
        row(w, 4470).from:Click() -- all of it at the auction house
        w.confirm:Click()
        local going = assert(UI.materialRun, tostring(F.Engine.message))
        local wood
        for _, item in ipairs(going.items) do if item.id == 4470 then wood = item end end
        assert(wood and wood.qty == 200, wood and wood.qty)
        assert(wood.max == 20, wood.max)""")


class SellerTests(unittest.TestCase):
    def test_the_list_names_the_nearest_merchant_of_the_own_side(self):
        world("""
        local V = F.Merchant
        local at = 1453
        F.FarmTrip.me = function() return { map = at, x = 0.64, y = 0.71 } end
        F.FarmTrip.between = function(me, to)
            return (to.map == me.map and 0 or 1000) + math.abs(to.x - me.x) + math.abs(to.y - me.y)
        end
        local s = assert(V.seller(2320))
        assert(s.name == 'Edna Mullby' and s.map == 1453 and s.x > 0.6 and s.y > 0.6, s.name)
        UnitFactionGroup = function() return 'Horde' end
        at = 1454
        s = assert(V.seller(2320))
        assert(s.side == 'H' and s.map == 1454, s.name .. ' ' .. s.map)
        assert(not V.seller(999999))""")

    def test_a_merchant_with_a_few_of_them_is_not_the_one_to_ask(self):
        world("""
        assert(F.FarmStock.good(4357), 'the list knows who has some')
        assert(not F.Merchant.seller(4357), 'and sends nobody there for a whole craft')""")

    def test_a_merchant_the_player_visited_comes_first(self):
        run("""
        local V = ForeverFlip.Merchant
        C_Map = { GetBestMapForUnit = function() return 1429 end,
            GetPlayerMapPosition = function() return { x = 0.42, y = 0.66 } end }
        UnitName = function() return 'Brother Danil' end
        addItem(2320, 'Coarse Thread', 2, 'commodity')
        merchantItems = { { id = 2320, price = 10 } }
        fire('MERCHANT_SHOW')
        local s = assert(V.seller(2320))
        assert(s.name == 'Brother Danil' and s.map == 1429 and s.x == 0.42 and s.y == 0.66, s.name)""")

    def test_the_question_mark_names_the_merchant_and_puts_a_dot_on_the_map(self):
        both(OPEN + """
        local pin, opened
        C_Map = { GetBestMapForUnit = function() return 1453 end,
            GetMapInfo = function() return { name = 'Stormwind City' } end,
            CanSetUserWaypointOnMap = function() return true end,
            SetUserWaypoint = function(point) pin = point end,
            OpenWorldMap = function(map) opened = map end }
        CreateVector2D = function(x, y) return { x = x, y = y } end
        F.db.sellers = { [4470] = { ['Old Man'] = { map = 1453, x = 0.5, y = 0.25, at = now } } }
        local w = open(200)
        local wood, dust = row(w, 4470), row(w, 10940)
        assert(wood.who:IsShown() and not dust.who:IsShown())
        wood.who:Click()
        assert(pin and pin.uiMapID == 1453 and pin.position.x == 0.5 and pin.position.y == 0.25)
        assert(opened == 1453, tostring(opened))""")


if __name__ == "__main__":
    unittest.main()
