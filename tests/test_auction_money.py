"""The money around an own auction: when a sale's gold comes, the deposits held, what a cancel gives
up, and how long the cheaper lots of an undercut still run."""
import unittest

from test_addon import SETUP, run
from test_classic_ui import classic, clean

OWNED = '''local F, UI, T, U = ForeverFlip, ForeverFlip.UI, ForeverFlip.Trade, ForeverFlip.Util
addItem(40, 'Silk Bag', 100, 'item')
local c = F.Data.char(F.db, F.Engine.owner())
c.listings = { { key = 'i:40', scope = F.Engine.scope(), name = 'Silk Bag', ids = { 21, 22 }, qty = 2, open = 2,
    price = 9000, deposit = 300, at = now } }
owned = {
    { auctionID = 21, itemKey = { itemID = 40 }, itemLink = link(40), quantity = 1, buyoutAmount = 9000, status = 0,
        timeLeftSeconds = 40000 },
    { auctionID = 23, itemKey = { itemID = 40 }, itemLink = link(40), quantity = 1, buyoutAmount = 9100, status = 0,
        timeLeftSeconds = 41000 }, -- posted without the addon
    { auctionID = 24, itemKey = { itemID = 40 }, itemLink = link(40), quantity = 1, buyoutAmount = 8000, status = 1,
        timeLeftSeconds = 2520 },
}
fire('OWNED_AUCTIONS_UPDATED')
'''
PAGE = OWNED + '''UI.show('auctions')
local function row(id)
    for _, r in ipairs(UI.auctionTable.rows) do
        if r:IsShown() and r.auction and r.auction.auctionID == id then return r end
    end
end
local function hover()
    tooltipLines = {}
    UI.cancelAuction.scripts.OnEnter(UI.cancelAuction)
    return tostring(GameTooltip:GetText()) .. ' ' .. table.concat(tooltipLines, ' ')
end
assert(row(24).cols[5]:GetText():find('42 min', 1, true), row(24).cols[5]:GetText())
local total = UI.auctionTotal:GetText()
assert(total:find('Deposits held: ' .. U.money(150), 1, true), total)
UI.ownedSelected = 21
UI.refresh()
assert(hover():find(U.money(150), 1, true), hover())
UI.ownedSelected = 23
UI.refresh()
assert(hover():find('~', 1, true), 'an estimate for a post the addon did not make: ' .. hover())
UI.ownedSelected = nil
UI.refresh()
assert(not hover():find('~', 1, true), hover())
'''
RIVALS = OWNED + '''local function ends(...)
    local rows = {}
    for i, band in ipairs({ ... }) do rows[i] = { unit = 5000 + i, qty = 1, band = band >= 0 and band or nil } end
    rows[#rows + 1] = { unit = 20000, qty = 1, band = 0 } -- dearer than the player's lot
    T.prices['i:40'] = { rows = rows, at = now }
    return T.fightPlan(T.owned[1])
end
'''


class MoneyOfAuctionsTests(unittest.TestCase):
    def test_a_sale_says_when_its_gold_comes_and_a_cancel_what_it_loses(self):
        run(SETUP + PAGE)

    def test_classic_says_the_same(self):
        lua = classic()
        lua.execute(PAGE)
        clean(lua)

    def test_no_deposits_are_named_when_none_is_known(self):
        run(SETUP + OWNED + '''c.listings = {}
        UI.show('auctions')
        assert(not UI.auctionTotal:GetText():find('Deposits', 1, true), UI.auctionTotal:GetText())''')

    def test_the_plan_knows_how_long_the_cheaper_lots_run(self):
        run(SETUP + RIVALS + '''local plan = ends(1, 3, 2)
        assert(plan.endsFirst == 1 and plan.endsLast == 3)
        plan = ends(2)
        assert(plan.endsFirst == 2 and plan.endsLast == 2)
        plan = ends(1, -1)
        assert(plan.endsFirst == nil and plan.endsLast == nil, 'one lot without a time: nothing is claimed')''')

    CARD = RIVALS + '''local text = %s
        assert(text(ends(1, 3)):find('Cheaper lots end: the first in under 2 h, the last in 12 h or more', 1, true), text(ends(1, 3)))
        assert(text(ends(0, 0)):find('Cheaper lots end in under 30 min', 1, true), text(ends(0, 0)))
        assert(not text(ends(-1)):find('Cheaper lots end', 1, true))'''

    def test_the_undercuts_card_says_it(self):
        run(SETUP + self.CARD % '''function(plan)
            T.fightPlans = function() return { plan } end
            UI.fightSelected = 21
            UI.show('undercuts')
            UI.refresh()
            return UI.fightBox.full()
        end''')

    def test_classic_says_it_too(self):
        lua = classic()
        lua.execute(self.CARD % '''function(plan)
            T.fightPlans = function() return { plan } end
            UI.fightSelected = 21
            UI.show('undercuts')
            UI.refresh()
            return UI.fightBox.full()
        end''')
        clean(lua)


if __name__ == '__main__':
    unittest.main()
