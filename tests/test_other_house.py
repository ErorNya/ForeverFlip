"""My auctions names the auctions left in the other house, greyed, with the age of what is known."""
import unittest

from test_addon import SETUP, run
from test_classic_ui import classic

HOUSES = '''local F = ForeverFlip
local T, E, UI = F.Trade, F.Engine, F.UI
local now, realm = E.clock(), E.realm()
local home = E.scope()
F.AH.keyFor = function(id) return 'c:' .. id end
local lot = { id = 10, qty = 1, price = 90, auctionID = 1, hasBuyout = true, timeLeft = 5000, title = 'Cloth' }
F.AH.owned = function() return { lot }, true end
E.char().ownedSnapshots = {
    [home] = { at = now - 60, complete = true, rows = { ['7'] = { key = 'c:12', price = 5, qty = 1, expires = now + 900 } } },
    [realm .. '-Neutral'] = { at = now - 7200, complete = true, rows = {
        ['8'] = { key = 'c:11', price = 700, qty = 3, expires = now + 9000 },
        ['9'] = { key = 'c:13', price = 50, qty = 2, expires = now + 3600 },
        ['10'] = { key = 'c:14', price = 50, qty = 2, expires = now - 1 },
    } },
}
T.onOwned()
'''


class OtherHouseTests(unittest.TestCase):
    def test_only_lots_still_running_in_another_house_are_named(self):
        run(SETUP + HOUSES + '''local list = T.ownedEverywhere()
        assert(#list == 3 and list[1] == T.owned[1], #list)
        assert(list[2].key == 'c:13' and list[3].key == 'c:11', 'the first to end stands first')
        assert(list[3].away == 'Neutral' and list[3].qty == 3 and list[3].price == 700)
        assert(list[3].seen == now - 7200 and list[3].timeLeft == 9000 and not list[3].auctionID)
        assert(#T.owned == 1, 'nothing else counts them')
        E.char().ownedSnapshots = {}
        assert(T.ownedEverywhere() == T.owned)''')

    PAGE = '''UI.show('auctions')
        local rows = UI.auctionTable.rows
        assert(rows[1].auction and rows[1]:GetAlpha() == 1)
        assert(rows[2]:IsShown() and not rows[2].auction and rows[2]:GetAlpha() < 1)
        assert(rows[3].cols[4]:GetText():find('Neutral') and rows[3].cols[4]:GetText():find('2'))
        UI.auctionTable.setSort(3, true); UI.refresh()
        assert(rows[1].auction, 'they stay under the open house')
        rows[2]:Click()
        assert(not UI.ownedSelected, 'nothing to do from here')
        E.char().ownedSnapshots = {}; T.onOwned(); UI.refresh()
        assert(not rows[2]:IsShown())'''

    def test_they_stand_greyed_under_the_open_house(self):
        run(SETUP + HOUSES + self.PAGE)

    def test_classic_shows_them_too(self):
        classic().execute(HOUSES + self.PAGE)

    def test_check_all_asks_only_for_the_lots_of_the_open_house(self):
        code = HOUSES + '''UI.show('auctions')
        local _, keys = UI.statusTargets()
        assert(#keys == 1 and keys[1] == 'c:10', table.concat(keys, ' '))
        lot = nil
        F.AH.owned = function() return {}, true end
        T.onOwned(); UI.refresh()
        assert(UI.auctionTable.rows[1]:IsShown() and not UI.hasStatusTargets(), 'nothing on sale here')'''
        run(SETUP + code)
        classic().execute(code)


if __name__ == '__main__':
    unittest.main()
