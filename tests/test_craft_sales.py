"""Crafted stock is booked under its item's name, so a sale or a returned post that comes by mail
finds it (issue 18: Bronze Bars kept as "Smelt Bronze"), and stock saved under a recipe's name is
put right once with the sales it missed."""

import unittest

from test_addon import SETUP, run

SMELT = SETUP + r'''local F = ForeverFlip
local D, T = F.Data, F.Trade
addItem(2770, 'Copper Bar', 5, 'commodity')
addItem(2841, 'Bronze Bar', 50, 'commodity')
C_TradeSkillUI = {
    GetAllRecipeIDs = function() return { 2659 } end,
    GetRecipeSchematic = function() return { name = 'Smelt Bronze', outputItemID = 2841, quantityMin = 2,
        reagentSlotSchematics = { { required = true, quantityRequired = 1, reagents = { { itemID = 2770 } } } } } end,
    GetRecipeQualityItemIDs = function() end,
}
C_CraftingOrders = { GetClaimedOrder = function() end }
fullScan()
fire('TRADE_SKILL_SHOW')
local c = D.char(F.db, F.Engine.owner())
local function smelt(times)
    for i = 1, times do fire('UNIT_SPELLCAST_SUCCEEDED', 'player', 'g' .. i, 2659) end
end
local function sold(count, bid)
    return { sender = 'Auction House', subject = 'Auction successful: Bronze Bar (' .. count .. ')', money = bid * 0.95,
        invoice = { kind = 'seller', item = 'Bronze Bar', bid = bid, cut = bid * 0.05, count = count } }
end
local function read(...)
    inbox = { ... }
    fire('MAIL_SHOW')
    fire('MAIL_INBOX_UPDATE')
end
'''

BARS = "D.addPosition(c, 'c:2770', 'Copper Bar', 10, 1000, 'flip', nil, now - 60)\n"

# What releases up to 3.8.0-beta.1 saved: bars smelted a day ago under the recipe's name, and invoices nothing was booked for.
OLD = SMELT + r'''local DAY = 86400
local function smelted(qty, cost, at)
    D.addPosition(c, 'c:2770', 'Copper Bar', qty, cost, 'flip', nil, at - 60)
    assert(D.convert(c, 'craft', { { key = 'c:2770', qty = qty } }, { { key = 'c:2841', name = 'Smelt Bronze', qty = qty } }, at))
end
local function invoice(at, qty, net)
    c.invoices = c.invoices or {}
    table.insert(c.invoices, 1, { at = at, item = 'Bronze Bar', qty = qty, net = net, cut = 0 })
end
local function repair()
    c.craftNames = nil
    T.repairCrafts()
    return c.positions['c:2841']
end
'''


class CraftNameTests(unittest.TestCase):
    def test_a_craft_is_booked_under_the_name_of_its_item(self):
        for retail in ("false", "true"):
            with self.subTest(retail=retail):
                run(SMELT + BARS + "F.AH.isRetail = function() return " + retail + r''' end
                smelt(1)
                fire('TRADE_SKILL_ITEM_CRAFTED_RESULT', { itemID = 2841, quantity = 2, hyperlink = link(2841), operationID = 7 })
                run(1)
                assert(c.positions['c:2841'].name == 'Bronze Bar', c.positions['c:2841'].name)
                assert(c.chains[1].outputs[1].name == 'Bronze Bar' and D.lots(c)[2].name == 'Bronze Bar')''')

    def test_bars_posted_on_the_games_own_tab_leave_the_stock_when_sold(self):
        run(SMELT + BARS + r'''smelt(3)
        read(sold(4, 800))
        local p, e = c.positions['c:2841'], c.journal[#c.journal]
        assert(p.qty == 2 and p.cost == 100, p.qty)
        assert(e.kind == 'sell' and e.key == 'c:2841' and e.qty == 4 and e.amount == 760 and e.profit == 560)''')

    def test_bars_bought_and_smelted_are_one_stock(self):
        run(SMELT + BARS + r'''D.addPosition(c, 'c:2841', 'Bronze Bar', 4, 400, 'flip', nil, now - 60)
        smelt(1)
        read(sold(6, 1200))
        assert(not c.positions['c:2841'], 'a craft does not hide the bought bars from the sale')''')

    def test_a_returned_post_charges_its_deposit_to_the_bars(self):
        run(SMELT + BARS + r'''smelt(3)
        T.depositFor = function(key, qty) return key == 'c:2841' and qty * 5 or 0 end
        read({ subject = 'Auction expired: Bronze Bar (4)', items = 1 })
        F.Mail.record(1)
        assert(c.positions['c:2841'].cost == 320 and c.journal[#c.journal].key == 'c:2841', c.positions['c:2841'].cost)''')

    def test_a_craft_booked_before_its_item_loaded_is_found_by_its_mail(self):
        run(SMELT + BARS + r'''local info = F.Util.itemInfo
        F.Util.itemInfo = function(id) if id ~= 2841 then return info(id) end end
        smelt(3)
        assert(c.positions['c:2841'].name == nil, 'never the name of the recipe')
        F.Util.itemInfo = info
        read(sold(6, 1200))
        assert(not c.positions['c:2841'])''')


class CraftRepairTests(unittest.TestCase):
    def test_missed_sales_are_booked_at_their_own_time(self):
        run(OLD + r'''smelted(100, 1000, now - 5 * DAY)
        D.log(c, { at = now - DAY, kind = 'buy', key = 'c:10', name = 'Linen Cloth', qty = 1, amount = 5 })
        invoice(now - 3 * DAY, 20, 400)
        invoice(now - 2 * DAY, 30, 600)
        c.rates = { ['bronze bar'] = { sold = 50, failed = 0 } }
        c.stats['c:2841'] = { name = 'Smelt Bronze', bought = 0, spent = 0, sold = 0, earned = 0, profit = 0, days = 0,
            lastSale = now - DAY }
        for _, lot in ipairs(D.lots(c)) do lot.soldAt = lot.chain and now - DAY end
        F.Plans.find = function() return { id = 'today' } end
        local p, s = repair(), c.stats['c:2841']
        assert(p.qty == 50 and p.cost == 500 and p.name == 'Bronze Bar', p.qty)
        assert(s.sold == 50 and s.earned == 1000 and s.profit == 500 and s.name == 'Bronze Bar')
        assert(s.lastSale == now - DAY and c.rates['bronze bar'].sold == 50, 'the rate had counted them')
        local n = #c.journal
        assert(c.journal[n].kind == 'buy' and c.journal[n - 1].amount == 600 and c.journal[n - 2].amount == 400)
        assert(c.journal[n - 1].at == now - 2 * DAY and c.journal[n - 1].source == 'seller_invoice')
        assert(c.journal[n - 1].plan == nil, 'a plan of today did not make a sale of the past')
        assert(D.daily(c)[math.floor((now - 3 * DAY) / DAY)].profit == 200)
        for _, lot in ipairs(D.lots(c)) do assert(lot.key ~= 'c:2841' or lot.name == 'Bronze Bar' and lot.left == 50 and lot.soldAt == now - DAY) end
        assert(c.chains[1].outputs[1].name == 'Bronze Bar')
        T.repairCrafts()
        assert(#c.journal == n and repair().qty == 50 and #c.journal == n, 'booked once')''')

    def test_sales_already_booked_are_left_alone(self):
        run(OLD + r'''smelted(100, 1000, now - 5 * DAY)
        -- Posted with Forever Flip: the auction list booked the sale, the invoice came a day later.
        D.sale(c, 'c:2841', 'Bronze Bar', 20, 400, now - 4 * DAY)
        D.log(c, { at = now - 4 * DAY, kind = 'sell', key = 'c:2841', name = 'Bronze Bar', qty = 20, amount = 400, profit = 200 })
        invoice(now - 3 * DAY, 20, 400)
        -- Booked from the mail while a purchase had given the stock its right name.
        D.sale(c, 'c:2841', 'Bronze Bar', 10, 200, now - 2 * DAY)
        D.log(c, { at = now - 2 * DAY, kind = 'sell', source = 'seller_invoice', key = 'c:2841', name = 'Bronze Bar',
            qty = 10, amount = 200, profit = 100 })
        invoice(now - 2 * DAY, 10, 200)
        local n = #c.journal
        assert(repair().qty == 70 and #c.journal == n, #c.journal - n)
        -- The journal has dropped both since: the history of the lot still holds them.
        c.journal = {}
        for _, lot in ipairs(D.lots(c)) do lot.name = lot.chain and 'Smelt Bronze' or lot.name end
        assert(repair().qty == 70 and #c.journal == 0)''')

    def test_only_bars_made_before_the_sale_are_taken(self):
        run(OLD + r'''invoice(now - 6 * DAY, 40, 800) -- bars of the player's own ore, never in the books
        smelted(10, 100, now - 5 * DAY)
        invoice(now - 4 * DAY, 30, 600)
        smelted(50, 1000, now - 3 * DAY)
        local p, s = repair(), c.stats['c:2841']
        assert(p.qty == 50 and p.since == now - 3 * DAY, p.qty)
        assert(s.sold == 10 and s.earned == 200, 'the share of the ten bars held: ' .. s.earned)''')

    def test_stock_the_player_had_removed_by_hand_is_sold_first(self):
        run(OLD + r'''smelted(100, 1000, now - 5 * DAY)
        invoice(now - 4 * DAY, 100, 2000)
        assert(F.Advisor.hideStock('c:2841'))
        smelted(20, 400, now - DAY)
        local p = repair()
        assert(p.qty == 20 and D.stockLeft(p) == 20 and p.hidden == nil, D.stockLeft(p))''')

    def test_a_full_journal_keeps_its_newer_entries(self):
        run(OLD + r'''smelted(100, 1000, now - 20 * DAY)
        invoice(now - 15 * DAY, 100, 2000)
        for i = 1, 500 do
            D.log(c, { at = now - 10 * DAY + i, kind = 'buy', key = 'c:10', name = 'Linen Cloth', qty = 1, amount = 5 })
        end
        assert(not repair() and c.stats['c:2841'].profit == 1000)
        assert(#c.journal == 500 and c.journal[1].at == now - 10 * DAY + 1 and c.journal[500].kind == 'buy')
        assert(D.daily(c)[math.floor((now - 15 * DAY) / DAY)].profit == 1000, 'the day counts it')''')

    def test_it_waits_for_the_name_of_the_item(self):
        run(OLD + r'''smelted(10, 100, now - 5 * DAY)
        invoice(now - 4 * DAY, 10, 200)
        local info = F.Util.itemInfo
        F.Util.itemInfo = function(id) if id ~= 2841 then return info(id) end end
        assert(repair().qty == 10 and c.craftNames == nil)
        F.Util.itemInfo = info
        now = now + 5
        T.step()
        assert(not c.positions['c:2841'] and c.craftNames == T.CRAFT_NAMES)''')

    def test_a_craft_named_like_its_item_is_not_looked_at_again(self):
        run(OLD + r'''D.addPosition(c, 'c:2770', 'Copper Bar', 10, 100, 'flip', nil, now - 6 * DAY)
        D.convert(c, 'craft', { { key = 'c:2770', qty = 10 } }, { { key = 'c:2841', name = 'Bronze Bar', qty = 10 } }, now - 5 * DAY)
        invoice(now - 4 * DAY, 10, 200)
        assert(repair().qty == 10)''')


if __name__ == '__main__':
    unittest.main()
