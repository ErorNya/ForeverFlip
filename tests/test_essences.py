"""Turning essences: three lesser ones make a greater one and a greater one splits into three. The rule that
says when it pays, the Advisor step, the tooltip, and the journal that moves the cost to what was made."""

import unittest

from test_addon import HERE, SETUP, load_lua, run, runtime
from test_classic_ui import classic
from test_deal_display import TIP


RULE = SETUP + """
local M = ForeverFlip.Market
-- 45s for a greater essence, 10 a day, 5% cut. No deposit unless a test sets one.
local function convert(o)
    local ask = {
        lots = { { unit = 900, qty = 10 }, { unit = 1000, qty = 20 }, { unit = 1600, qty = 100 } },
        sell = 4500, perDay = 10, take = 3, give = 1, cut = 0.05, deposit = 0,
        settings = { minROI = 0.2, minProfit = 0 },
    }
    for k, v in pairs(o or {}) do ask[k] = v end
    return M.convert(ask)
end
"""


class Rule(unittest.TestCase):
    def test_three_lesser_into_one_greater(self):
        run(RULE + """
        -- 45s less 5% is 42s 75c, 14s 25c a unit used, 11s 87c for a 20% return: the lots at 9s and 10s.
        local c = convert()
        assert(c.qty == 30 and c.makes == 10 and c.maxUnit == 1000, c.qty)
        assert(c.cost == 29000 and c.sell == 4500 and c.profit == 42750 - 29000 and c.perDay == 10, c.profit)
        """)

    def test_one_greater_into_three_lesser(self):
        run(RULE + """
        -- Three at 5s bring 14s 25c, 11s 87c for the return. 10 sell a day, so three are split.
        local c = convert({ lots = { { unit = 900, qty = 5 } }, sell = 500, take = 1, give = 3 })
        assert(c.qty == 3 and c.makes == 9 and c.cost == 2700 and c.profit == 4275 - 2700, c.profit)
        """)

    def test_a_pair_at_even_prices_pays_neither_way(self):
        run(RULE + """
        assert(not convert({ lots = { { unit = 1500, qty = 90 } } }))
        assert(not convert({ lots = { { unit = 4500, qty = 90 } }, sell = 1500, take = 1, give = 3 }))
        """)

    def test_too_few_lots_for_one_run(self):
        run(RULE + "assert(not convert({ lots = { { unit = 900, qty = 2 }, { unit = 1600, qty = 9 } } }))")

    def test_a_result_nobody_buys(self):
        run(RULE + """
        assert(not convert({ perDay = 0 }) and not convert({ perDay = 0.9 }))
        assert(not convert({ lots = { { unit = 900, qty = 5 } }, sell = 500, take = 1, give = 3, perDay = 2 }))
        """)

    def test_the_deposit_counts(self):
        run(RULE + """
        local c = convert({ deposit = 100 })
        assert(c.profit == 42750 - 1000 - 29000, c.profit)
        assert(not convert({ lots = { { unit = 1180, qty = 30 } }, deposit = 100 }), 'over the limit with it')
        assert(convert({ lots = { { unit = 1180, qty = 30 } } }), 'under the limit without')
        """)

    def test_only_whole_runs_are_bought_cheapest_first(self):
        run(RULE + """
        local c = convert({ lots = { { unit = 1000, qty = 7 }, { unit = 900, qty = 4 } } })
        assert(c.qty == 9 and c.cost == 4 * 900 + 5 * 1000, c.cost)
        """)

    def test_a_profit_under_the_setting_is_no_step(self):
        run(RULE + """
        assert(convert({ settings = { minROI = 0.2, minProfit = 13750 } }))
        assert(not convert({ settings = { minROI = 0.2, minProfit = 13751 } }))
        """)


LESSER, GREATER = 10998, 11082
PAIR = SETUP + """
local F = ForeverFlip
local A, D, M, DE, UI, U = F.Advisor, F.Deals, F.Market, F.Disenchant, F.UI, F.Util
local LESSER, GREATER = 10998, 11082
addItem(LESSER, 'Lesser Astral Essence', 0, 'commodity')
addItem(GREATER, 'Greater Astral Essence', 0, 'commodity')
local market = F.Data.market(F.db, F.Engine.scope())
local c = F.Data.char(F.db, F.Engine.owner())
F.db.settings.minROI, F.db.settings.minProfit = 0.2, 0
local function sold(id, price, units)
    local key = 'c:' .. id
    local h = market.history[key] or {}
    M.recordSales(h, { [price] = units }, 24 * 3600, now)
    h.sales.pairs = 4
    h.scan = { market = price, at = now }
    market.history[key] = h
end
local function listed(id, unit, qty)
    local h = market.history['c:' .. id]
    h.lots, h.lotsAt = M.packLots({ unit, qty, 1 }), now
end
sold(LESSER, 1500, 30); listed(LESSER, 900, 60)
sold(GREATER, 4500, 10); listed(GREATER, 4500, 10)
local function step()
    A.cache.plan = nil
    for _, a in ipairs(A.plan()) do if a.id == 'essences' then return a end end
end
"""


class Step(unittest.TestCase):
    def test_the_plan_names_what_to_buy_and_what_it_makes(self):
        run(PAIR + """
        local a = assert(step(), 'no step')
        local e = a.items[1]
        assert(a.count == 1 and #a.items == 1, #a.items)
        assert(e.key == 'c:' .. LESSER and e.goal == 'c:' .. GREATER, e.key)
        assert(e.qty == 3 * e.makes and e.makes >= 1 and e.cost == e.qty * 900 and e.sell == 4500, e.qty)
        assert(a.gold == e.gold and e.gold > 0 and a.minutes > 0)
        """)

    def test_what_the_player_already_holds_is_not_bought_again(self):
        run(PAIR + """
        local full = step().items[1].makes
        putBag(0, 1, GREATER, 2)
        assert(step().items[1].makes == full - 2, 'two fewer sell today')
        putBag(0, 2, LESSER, 6)
        assert(step().items[1].makes == full - 4, 'six lesser ones are two more')
        putBag(0, 1, GREATER, 20)
        assert(not step(), 'a day of sales is in the bags')
        """)

    def test_old_listings_make_no_step(self):
        run(PAIR + """
        market.history['c:' .. LESSER].lotsAt = now - DE.LOTS_AGE - 1
        assert(not step())
        """)

    def test_a_result_sold_by_no_scan_makes_no_step(self):
        run(PAIR + """
        market.history['c:' .. GREATER].sales = nil
        D.chanceCache = {}
        assert(not step())
        """)

    def test_an_ignored_essence_makes_no_step(self):
        run(PAIR + """
        F.Shopping.block('c:' .. LESSER)
        assert(not step())
        """)

    def test_the_row_says_it_and_opens_the_buy_tab(self):
        run(PAIR + """
        enableBrowse(50)
        UI.show('advisor:plan'); UI.refresh()
        local row
        for _, r in ipairs(UI.advisorTables.plan.rows) do if r:IsShown() and r.action == 'essences' then row = r end end
        assert(row, 'no row')
        local e = step().items[1]
        assert(row.name:GetText() == 'Turn essences (1)', row.name:GetText())
        local want = 'Buy ' .. e.qty .. ' Lesser Astral Essence for ' .. U.money(e.cost) .. ', make ' .. e.makes
            .. ' Greater Astral Essence and post them at 45s.'
        local function plain(t) return (tostring(t):gsub('|c%x%x%x%x%x%x%x%x', ''):gsub('|r', '')) end
        assert(plain(row.reason) == plain(want), plain(row.reason))
        local opened
        UI.openHouseItem = function(key, qty) opened = key .. ' ' .. qty return true end
        row:Click()
        assert(opened == 'c:' .. LESSER .. ' ' .. e.qty, tostring(opened))
        """)

    def test_classic_shows_the_row_and_searches_for_it(self):
        classic().execute(PAIR + """
        UI.show('advisor:plan'); UI.refresh()
        local row
        for _, r in ipairs(UI.advisorTables.plan.rows) do if r:IsShown() and r.action == 'essences' then row = r end end
        assert(row and row.name:GetText() == 'Turn essences (1)', 'no row')
        local looked
        UI.common.lookUp = function(key) looked = key end
        row:Click()
        assert(looked == 'c:' .. LESSER, tostring(looked))
        """)


class Tooltip(unittest.TestCase):
    def test_it_says_what_the_other_form_brings(self):
        run(PAIR + TIP.replace("local market = F.Data.market(F.db, F.Engine.scope())\n", "") + """
        GameTooltip:SetHyperlink(link(LESSER))
        assert(read():find('As Greater Astral Essence', 1, true), read())
        local function plain(copper) return (U.money(copper):gsub('|c%x%x%x%x%x%x%x%x', ''):gsub('|r', '')) end
        assert(read():find('As Greater Astral Essence = ' .. plain(math.floor(M.net(4500, 1) / 3)), 1, true), read())
        GameTooltip:SetHyperlink(link(GREATER))
        assert(read():find('As Lesser Astral Essence = ' .. plain(M.net(1500, 3)), 1, true), read())
        """)


JOURNAL = PAIR + """
for _, name in ipairs({ 'MailFrame', 'MerchantFrame', 'TradeFrame' }) do
    if _G[name] then _G[name]:Hide() end -- the simulated client has them open
end
local USE = { [LESSER] = 13361, [GREATER] = 13362 }
C_Item.GetItemSpell = function(id) if USE[id] then return 'Turn', USE[id] end end
local function bags(lesser, greater)
    bags_(lesser, greater)
    fire('BAG_UPDATE_DELAYED')
end
function bags_(lesser, greater)
    _G.bags[0] = nil
    if lesser > 0 then putBag(0, 1, LESSER, lesser) end
    if greater > 0 then putBag(0, 2, GREATER, greater) end
end
local function use(id) fire('UNIT_SPELLCAST_SUCCEEDED', 'player', 'cast', USE[id]) end
local function held(id)
    local p = c.positions['c:' .. id]
    return p and p.qty or 0, p and p.cost or 0
end
local function bought(id, qty, cost) F.Data.addPosition(c, 'c:' .. id, items[id].name, qty, cost, 'flip', nil, now - 60) end
"""


class Journal(unittest.TestCase):
    def test_the_cost_moves_to_what_was_made(self):
        run(JOURNAL + """
        bought(LESSER, 6, 5400); bags(6, 0)
        use(LESSER); bags(3, 1)
        local n, cost = held(LESSER)
        assert(n == 3 and cost == 2700, cost)
        n, cost = held(GREATER)
        assert(n == 1 and cost == 2700, cost)
        local chain = c.chains[c.chainSeq]
        assert(chain.op == 'essence' and not chain.partial)
        """)

    def test_a_split_shares_the_cost(self):
        run(JOURNAL + """
        bought(GREATER, 1, 3000); bags(0, 1)
        use(GREATER); bags(3, 0)
        local n, cost = held(LESSER)
        assert(n == 3 and cost == 3000 and held(GREATER) == 0, cost)
        """)

    def test_two_in_a_row(self):
        run(JOURNAL + """
        bought(LESSER, 6, 5400); bags(6, 0)
        use(LESSER); bags(3, 1); use(LESSER); bags(0, 2)
        local n, cost = held(GREATER)
        assert(n == 2 and cost == 5400 and held(LESSER) == 0, cost)
        """)

    def test_two_uses_answered_by_one_bag_update(self):
        run(JOURNAL + """
        bought(LESSER, 6, 5400); bags(6, 0)
        use(LESSER); use(LESSER); bags(0, 2)
        local n, cost = held(GREATER)
        assert(n == 2 and cost == 5400, cost)
        """)

    def test_the_two_forms_may_move_in_two_updates(self):
        run(JOURNAL + """
        bought(LESSER, 3, 2700); bags(3, 0)
        use(LESSER); bags(0, 0)
        assert(held(LESSER) == 3 and held(GREATER) == 0, 'half of it says nothing yet')
        bags(0, 1)
        assert(held(LESSER) == 0 and held(GREATER) == 1)
        """)

    def test_nothing_is_booked_with_the_mail_a_merchant_or_a_trade_open(self):
        run(JOURNAL + """
        bought(LESSER, 9, 8100); bags(9, 0)
        for i, name in ipairs({ 'MailFrame', 'MerchantFrame', 'TradeFrame' }) do
            local old = _G[name]
            local f = CreateFrame('Frame'); f:Show(); _G[name] = f
            use(LESSER); bags(9 - 3 * i, i)
            assert(held(LESSER) == 9 and held(GREATER) == 0, name)
            f:Hide(); _G[name] = old
            run(DE.TURN_WAIT + 1)
        end
        """)

    def test_a_move_without_a_use_is_no_conversion(self):
        run(JOURNAL + """
        bought(LESSER, 3, 2700); bags(3, 0)
        bags(0, 1)
        assert(held(LESSER) == 3 and held(GREATER) == 0)
        fire('UNIT_SPELLCAST_SUCCEEDED', 'player', 'cast', 133)
        bags(3, 0); bags(0, 1)
        assert(held(LESSER) == 3 and held(GREATER) == 0, 'another spell')
        """)

    def test_other_figures_are_no_conversion(self):
        run(JOURNAL + """
        bought(LESSER, 6, 5400); bags(6, 0)
        use(LESSER); bags(2, 1)
        run(1); bags(3, 1)
        assert(held(LESSER) == 6 and held(GREATER) == 0, 'four went')
        """)

    def test_a_reload_between_the_use_and_the_bags(self):
        lua = runtime()
        lua.execute(JOURNAL + """
        bought(LESSER, 3, 2700); bags(3, 0)
        use(LESSER)
        bagsNow, heldNow = bags, held
        """)
        load_lua(lua, HERE.parent / "ForeverFlip/Modules/Disenchant.lua")  # a reload forgets what it was waiting for
        lua.execute("""
        bagsNow(0, 1); bagsNow(0, 1)
        assert(heldNow(10998) == 3 and heldNow(11082) == 0, 'nothing is guessed')
        """)

    def test_essences_the_journal_never_saw_bought(self):
        run(JOURNAL + """
        bought(LESSER, 2, 1800); bags(3, 0)
        use(LESSER); bags(0, 1)
        local n, cost = held(GREATER)
        assert(n == 1 and cost == 1800 and c.chains[c.chainSeq].partial, 'two of three have a price')
        bags(3, 0); use(LESSER); bags(0, 1)
        assert(held(GREATER) == 1, 'none of these was bought')
        """)

    def test_the_journal_names_it(self):
        run(JOURNAL + """
        bought(LESSER, 3, 2700); bags(3, 0)
        use(LESSER); bags(0, 1)
        local function words(key)
            for _, lot in ipairs(F.Data.lots(c)) do
                if lot.key == key then return table.concat(UI.lotHistory(lot), ' ## ') end
            end
        end
        local from, to = words('c:' .. LESSER), words('c:' .. GREATER)
        assert(from:find('Turned into another essence (Greater Astral Essence)', 1, true), from)
        assert(to:find('Made from essences', 1, true) and to:find('Chain (essences)', 1, true), to)
        """)


if __name__ == '__main__':
    unittest.main()
