"""The recommendation for a soulbound copy: a player's report of 29 December 2026 that the tooltip still sent some
to the auction house. A bind-on-equip piece has an auction price, but the copy a player has worn cannot be posted."""
import unittest

from test_addon import SETUP, runtime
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


if __name__ == '__main__':
    unittest.main()
