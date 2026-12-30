"""The recommendation for a soulbound copy: a player's report of 29 December 2026 that the tooltip still sent some
to the auction house. A bind-on-equip piece has an auction price, but the copy a player has worn cannot be posted."""
import unittest

from test_addon import SETUP, run, runtime
from test_classic_ui import classic

BOUND = SETUP + r'''
local F, UI = ForeverFlip, ForeverFlip.UI
for i = 1, 6 do addAuction(20, 50000 + i, 1) end
fullScan()
putBag(0, 3, 20, 1)
local free, soulbound = { lines = {} }, { lines = { { leftText = ITEM_SOULBOUND } } }
local under = { GetBagID = function() return 0 end, GetID = function() return 3 end }
GameTooltip.GetOwner = function() return under end
-- What the tooltip of the sword recommends ("" for nothing), and all of its lines.
local function advice(data)
    tooltipLines = {}
    GameTooltip.itemLink = link(20)
    for _, fn in ipairs(tooltipCalls) do fn(GameTooltip, data) end
    local text = table.concat(tooltipLines, ' ## '):gsub('|c%x%x%x%x%x%x%x%x', ''):gsub('|r', '')
    return text:match('Recommendation = (.-) ##') or '', text
end
local function expect(wanted, data, why)
    local best, text = advice(data)
    assert(wanted == '' and best == '' or wanted ~= '' and best:find(wanted, 1, true) == 1, why .. ': ' .. best .. '\n' .. text)
end
'''

# The Retail client, with the scan of the house it calls by another name.
RETAIL = """local scanned = F.Data.market(F.db, F.Engine.scope())
GetBuildInfo = function() return '12.1.7', '71586', 'Dec 1 2026', 120107 end
local house = F.Data.market(F.db, F.Engine.scope())
assert(house ~= scanned)
house.history, house.scannedAt = scanned.history, scanned.scannedAt
"""


class BoundAdviceTests(unittest.TestCase):
    def both(self, code):
        for look, client in (('modern', runtime), ('classic', classic)):
            with self.subTest(look=look):
                client().execute(BOUND + code)

    def test_a_worn_copy_goes_to_a_merchant_and_a_free_one_to_the_auction_house(self):
        self.both('''expect('Auction at', free, 'nobody has worn it')
        expect('Vendor at', soulbound, 'worn')
        expect('Auction at', free, 'the next copy is free again')''')

    def test_the_bag_slot_says_it_when_the_game_hides_the_lines(self):
        self.both('''bags[0][3].isBound = true
        expect('Vendor at', nil, 'a fight in an instance')
        bags[0][3].isBound = false
        expect('Auction at', nil, 'the copy in the slot is free')
        bags[0][3].isBound, bags[0][3].itemID = true, 10
        expect('Auction at', nil, 'another item lies in the slot')''')

    def test_an_enchanter_is_told_to_disenchant_when_it_brings_more(self):
        self.both('''F.Disenchant.canDisenchant = function() return true end
        F.Disenchant.value = function() return 3000 end
        expect('Disenchant', soulbound, 'its materials bring more than a merchant')
        F.Disenchant.value = function() return 500 end
        F.Engine.version = F.Engine.version + 1
        expect('Vendor at', soulbound, 'a merchant pays more')''')

    def test_nothing_is_recommended_when_no_merchant_buys_it(self):
        self.both('''F.AH.vendorPrice = function() return nil, 'seen' end
        expect('Auction at', free, 'only the auction house is left')
        expect('', soulbound, 'nobody takes it')''')

    def test_items_that_bind_before_they_are_worn(self):
        for kind in (1, 4, 7, 8, 9):
            with self.subTest(bind=kind):
                self.both('''local info = F.Util.itemInfo
                F.Util.itemInfo = function(id)
                    local r = { info(id) }
                    if id == 20 then r[14] = %d end
                    return unpack(r, 1, 15)
                end
                expect('Vendor at', free, 'bound by its type')''' % kind)


    def test_it_says_why_the_merchant_page_does_not_offer_it(self):
        # The tooltip sent a soulbound bag to a merchant, and the merchant page had nothing to sell.
        for client in ('', RETAIL):
            with self.subTest(client=client and 'Retail' or 'Forever'):
                self.both(client + """
                bags[0][3].isBound = true
                assert(#F.Trade.vendorSellList() == 0, 'a bound item is not sold with one click')
                local best, text = advice(nil)
                assert(best:find('Vendor at', 1, true) == 1, best)
                assert(text:find('stay out of Sell all', 1, true), text)
                bags[0][3].isBound = false
                best, text = advice(nil)
                assert(not text:find('Sell all', 1, true), text)""")

    def test_a_bound_item_that_another_button_sells(self):
        self.both("""bags[0][3].isBound = true
        F.AH.unusableGear = function() return true end
        local _, text = advice(nil)
        assert(not text:find('Sell all', 1, true), 'Gear I can not use sells it: ' .. text)""")
        # Grey: the merchant page of the Modern look has Sell junk, the Classic one has not.
        for client, noted in ((runtime, False), (classic, True)):
            client().execute(BOUND + """bags[0][3].isBound, bags[0][3].quality = true, 0
            local _, text = advice(nil)
            assert((text:find('Sell all', 1, true) ~= nil) == %s, text)""" % str(noted).lower())

    def test_a_bound_copy_of_an_item_sent_to_the_auction_house(self):
        self.both("""F.Trade.setRouteChoice(F.AH.keyFor(20, link(20)), 'auction')
        bags[0][3].isBound = true
        local best, text = advice(nil)
        assert(best:find('Vendor at', 1, true) == 1 and text:find('stay out of Sell all', 1, true), text)""")

    def test_no_reason_for_a_piece_that_is_not_in_the_bags(self):
        self.both("""bags = { [0] = {} }
        local best, text = advice(soulbound)
        assert(best:find('Vendor at', 1, true) == 1 and not text:find('Sell all', 1, true), text)""")


# Every reason a merchant's list leaves an item whose best way is a merchant, as the tooltip words it.
LEFT = SETUP + r"""
local F, T, UI = ForeverFlip, ForeverFlip.Trade, ForeverFlip.UI
F.db.settings.vendorMargin = 0
addItem(2589, 'Linen Cloth', 13, 'commodity'); putBag(0, 1, 2589, 5)
F.Data.market(F.db, F.Engine.scope()).scannedAt = now -- the tooltip needs a scan of today
T.sellWay = function() return 'vendor', 13, { best = 'vendor', vendor = 13 } end
UI.chainFor = function() return { routes = { { route = 'vendor', value = 13 } } } end
local under = { GetBagID = function() return 0 end, GetID = function() return 1 end }
GameTooltip.GetOwner = function() return under end
local slot, position = bags[0][1], function(mode)
    F.Engine.char().positions['c:2589'] = mode and { qty = 5, cost = 20, mode = mode, since = now } or nil
end
local function tip()
    UI.tipCache = nil; tooltipLines = {}; GameTooltip.itemLink = link(2589)
    for _, fn in ipairs(tooltipCalls) do fn(GameTooltip) end
    return table.concat(tooltipLines, ' ## '):gsub('|c%x%x%x%x%x%x%x%x', ''):gsub('|r', '')
end
local function agrees(words, why)
    local offered, text = #T.vendorSellList() > 0, tip()
    assert(text:find('Recommendation = Vendor at', 1, true), why .. ': ' .. text)
    assert(offered == (words == nil), why .. ': offered ' .. tostring(offered))
    if words then
        assert(text:find(words, 1, true), why .. ': ' .. text)
    else
        assert(not text:find('Sell all', 1, true), why .. ': ' .. text)
    end
end
"""


class LeftOutTests(unittest.TestCase):
    def test_the_tooltip_and_the_merchant_page_agree(self):
        for look, client in (('modern', runtime), ('classic', classic)):
            with self.subTest(look=look):
                client().execute(LEFT + r"""
                agrees(nil, 'sold with one click')
                slot.isBound = true
                agrees('stay out of Sell all', 'bound')
                slot.isBound = false
                position('shop')
                agrees('for your own use', 'shopping list')
                position('disenchant')
                agrees('to disenchant', 'bought to disenchant')
                position()
                slot.hasLoot = true
                agrees('closed boxes', 'a box')
                slot.hasLoot = nil
                F.AH.isTool = function() return true end
                agrees('profession tool', 'a tool')
                F.AH.isTool = function() return false end
                F.Compat.inEquipmentSet = function() return true end
                agrees('equipment set', 'a set')
                F.Compat.inEquipmentSet = function() return false end
                F.Transfer.carrying = function() return true end
                agrees('another auction house', 'a trip')""")

    def test_looking_at_the_tooltip_changes_nothing_on_the_page(self):
        run(LEFT + r"""
        F.Compat.inEquipmentSet = function() return true end
        T.vendorSellList()
        assert(#T.heldNames() == 1)
        F.Compat.inEquipmentSet = function() return false end
        tip()
        assert(#T.heldNames() == 1, 'the names are those of the list the page made')""")

    def test_the_empty_page_names_soulbound_items(self):
        run(LEFT + r"""
        MerchantFrame:Show(); fire('MERCHANT_SHOW')
        UI.merchantWin.page('codex')
        assert(UI.merchantView.sellNote:GetText() == '')
        slot.isBound = true
        UI.merchant(true)
        assert(UI.merchantView.sellNote:GetText() == 'Nothing to list. Sell soulbound items by hand.',
            UI.merchantView.sellNote:GetText())
        bags = { [0] = {} }
        UI.merchant(true)
        assert(UI.merchantView.sellNote:GetText() == 'No item in your bags is worth more to a merchant.')""")


if __name__ == '__main__':
    unittest.main()
