-- Between houses: buy at one auction house of the realm, carry, sell at the other. The two are the
-- faction's own house and the neutral one of the goblin towns ("out" and "back"). A trip is the
-- list taken for one direction: what to buy, how many, and the most to pay each. It buys nothing
-- by itself: its items become shopping deals at the house they are bought in, and the stock they
-- bring is kept out of Post next and Post all until the player stands at the house it was bought
-- for. Prices come from F.Advisor.houses (the player's own scans of both houses, or newer shared
-- ones).
local F = ForeverFlip
local U = F.Util
local T = {}
F.Transfer = T

-- The return the sale must still bring (setting tripMinReturn).
local function minReturn()
    return F.Market.check(F.db.settings, "tripMinReturn")
end

-- What the prices of the "Buy up to" column still leave, for its tooltip.
function T.maxTip()
    local share = U.percent(minReturn())
    if share <= 0 then
        return F.Locale.text("The most to pay each without a loss after the other house's cut and deposit.")
    end
    return string.format(
        F.Locale.text("The most to pay each and still make %d%% after the other house's cut and deposit."),
        share
    )
end

-- The two houses of a direction as scopes: from, to. Nil on a client with one house per realm.
function T.houses(direction)
    local side = F.Engine.homeSide()
    if side ~= "Alliance" and side ~= "Horde" then
        return nil
    end
    local home = F.Engine.realm() .. "-" .. side
    local neutral = F.Engine.realm() .. "-Neutral"
    if direction == "back" then
        return neutral, home
    end
    return home, neutral
end

-- When the house was last scanned, by the player or in the shared data; nil when never.
function T.scannedAt(scope)
    local market = F.db.markets and F.db.markets[scope] or {}
    local live = F.Scan and F.Scan.last
    local at = math.max(
        market.last and market.last.at or 0,
        market.syncScanAt or 0,
        live and live.scope == scope and live.at or 0
    )
    return at > 0 and at or nil
end

-- The rows worth carrying from one house to the other, best first. Kept with the comparison's rows
-- until their age is judged again: the Deals page asks at each redraw, and sorting several hundred
-- rows was a tenth of it.
local function candidatesOf(offers, from, to)
    local way = from .. "|" .. to
    local kept, least = offers.trips, minReturn()
    if not kept or kept.judged ~= offers.judged or kept.least ~= least then
        kept = { judged = offers.judged, least = least, ways = {} }
        offers.trips = kept
    end
    if kept.ways[way] then
        return kept.ways[way]
    end
    local candidates = {}
    for _, row in ipairs(offers) do
        if row.from == from and row.to == to and row.fresh and row.gain >= least and row.carryMost > 0 then
            local item = F.Util.parseKey(row.key)
            if not (item and F.Season.resaleOff(item.id)) then
                candidates[#candidates + 1] = row
            end
        end
    end
    local function worth(row)
        return row.profit * math.max(1, row.carry)
    end
    table.sort(candidates, function(a, b)
        local x, y = worth(a), worth(b)
        if x ~= y then
            return x > y
        end
        return a.key < b.key
    end)
    kept.ways[way] = candidates
    return candidates
end

-- The trip worth taking now: { lines = { { key, name, qty, max, sell, net, cost, profit,
-- slots } }, cost, profit, slots, from, to }, best first, within the money one
-- deal may use of the gold on hand and the free bag slots.
local function planTrip(direction, budget, slots, countOnly, defer)
    local from, to = T.houses(direction)
    if not from then
        return nil
    end
    local offers = F.Advisor.houses(countOnly and "count" or defer)
    if not offers and defer then
        local a, b = F.db.markets[from], F.db.markets[to]
        -- A full scan or a shared import stops the comparison (Advisor.pauseHouses), so the page
        -- must not say it is comparing until the job runs again.
        local paused = not F.Advisor.housesJob
        if paused or not (a and a.history and next(a.history) and b and b.history and next(b.history)) then
            offers = {}
        end
    end
    if not offers then
        return nil
    end
    local s = F.db.settings
    budget = budget or F.Deals.budget()
    slots = slots or F.AH.freeBagSlots()
    local candidates, least = candidatesOf(offers, from, to), minReturn()
    local lines = not countOnly and {}
    local cost, gain, used, count = 0, 0, 0, 0
    -- A trip's own budget stands for the money on hand.
    local perItem = F.Market.goldLimit(s, "itemShare", budget, 0.3) or budget
    for _, row in ipairs(candidates) do
        if used >= slots or cost >= budget then
            break
        end
        local stack = row.stack or 1
        local room = math.min(budget - cost, perItem)
        local qty = math.min(math.max(1, row.carry), math.floor(room / row.buy), (slots - used) * stack)
        local proceeds = qty >= 1 and F.Advisor.tripNet(row, qty)
        local profit = proceeds and proceeds - row.buy * qty
        local floorProfit, floorROI = F.Market.floors(s)
        local minProfit = s.minProfit or 0
        if F.Market.unit(s, "minProfit") == "percent" then
            minProfit, floorROI = 0, math.max(floorROI, F.Market.returnOf(minProfit))
        end
        minProfit = math.max(minProfit, floorProfit, row.buy * qty * math.max(least, floorROI))
        if profit and profit >= minProfit then
            local spend, space = row.buy * qty, math.ceil(qty / stack)
            cost, gain, used, count = cost + spend, gain + profit, used + space, count + 1
            if lines then
                local net = proceeds / qty
                lines[count] = {
                    key = row.key,
                    name = F.Util.realName(row.name, row.key),
                    qty = qty,
                    max = math.floor(net / (1 + least)),
                    sell = row.sell,
                    net = net,
                    cost = spend,
                    profit = profit,
                    perDay = row.perDay,
                    slots = space,
                }
            end
        end
    end
    return countOnly and count or { lines = lines, cost = cost, profit = gain, slots = used, from = from, to = to }
end

function T.plan(direction, budget, slots, defer)
    return planTrip(direction, budget, slots, false, defer)
end

function T.offerCount(direction)
    return planTrip(direction, nil, nil, true)
end

-- The trip under way
function T.trip()
    local trip = F.db and F.db.trip
    return type(trip) == "table" and type(trip.items) == "table" and trip or nil
end

local function carried()
    F.db.carried = type(F.db.carried) == "table" and F.db.carried or {}
    return F.db.carried
end

function T.start(direction)
    local plan = T.plan(direction)
    if not plan or #plan.lines == 0 then
        return false
    end
    local items = {}
    for _, line in ipairs(plan.lines) do
        items[line.key] = {
            name = line.name,
            qty = line.qty,
            bought = 0,
            max = line.max,
            sell = line.sell,
            net = line.net,
            profit = line.profit,
            perDay = line.perDay,
            cost = line.cost,
        }
    end
    F.db.trip = { direction = direction, from = plan.from, to = plan.to, at = F.Engine.clock(), items = items }
    F.Engine.changed()
    return true
end

-- Ends the trip: what was bought for it is ordinary stock again.
function T.cancel()
    local trip = T.trip()
    for key in pairs(trip and trip.items or {}) do
        F.Deals.removeShop(key, true)
    end
    F.db.trip = nil
    F.db.carried = nil
    F.Engine.changed()
end

-- The keys still to buy, when the open house is the one the trip buys at.
function T.wanted()
    local trip, out = T.trip(), {}
    if trip and F.Engine.scope() == trip.from then
        for key, e in pairs(trip.items) do
            if e.bought < e.qty then
                out[#out + 1] = key
            end
        end
        table.sort(out)
    end
    return out
end

-- The shopping entry of an item of the trip (F.Shopping.entry), at the buying house only.
function T.order(key)
    local trip = T.trip()
    local e = trip and trip.items[key]
    if not e or e.bought >= e.qty or F.Engine.scope() ~= trip.from then
        return nil
    end
    return {
        max = e.max,
        qty = e.qty - e.bought,
        name = e.name,
        resell = e.sell,
        net = e.net,
        transfer = true,
    }
end

function T.bought(key, qty, paid)
    local trip = T.trip()
    local e = trip and trip.items[key]
    if not e or F.Engine.scope() ~= trip.from then
        return
    end
    qty = qty or 1
    if F.Util.finite(paid) and paid >= 0 and e.cost and e.qty > 0 then
        e.unitCost = e.unitCost or e.cost / e.qty
        e.cost = e.cost + paid - e.unitCost * qty
        e.profit = math.floor(e.net * e.qty - e.cost + 0.5)
    end
    e.bought = e.bought + qty
    carried()[key] = trip.to
end

-- Stock bought for the other house, while the player is not there.
function T.carrying(key)
    local to = F.db and type(F.db.carried) == "table" and F.db.carried[key]
    if not to or to == F.Engine.scope() then
        return false
    end
    local p = F.Engine.char().positions[key]
    return p ~= nil and p.strategy == "transfer" and (p.qty or 0) > 0
end
