-- The answers to an undercut, priced beside each other, and the order they are carried out in (Undercuts).
-- Adds to F.Trade and loads after Trade.lua.
local F = ForeverFlip
local U = F.Util
local M = F.Market
local T = F.Trade
local shownOrder = T.shared.shownOrder

local function clock()
    return F.Engine.clock()
end

local function char()
    return F.Engine.char()
end

-- Anti-undercut
-- When another seller lists an item cheaper than the player's auction, every way out is priced and
-- the player chooses. Each option's value is its expected money, from the item's measured sales.
--
-- When scans measure the item, Market.saleChance supplies the distribution
-- of units sold, including the cheaper queue. For imported rates Market.rateTail
-- uses the shelf rate for that queue. Each option uses its own listing time.
-- The chance for the whole lot is tail(qty). The expected number sold includes
-- partial fills and determines the value of the remaining stock.
--
-- Deposits come back with a sale and are lost on expiry or cancel. Unsold units come back by mail
-- and are worth what posting them again brings (F.Trade.quote), at least a merchant's price.
--
-- Rival undercutters. The answer rate c per hour is the item's undercuts seen between full scans
-- (M.undercutRate) or the player's own answers in the last day / 24, the higher. It is shown (a rival
-- answers first in 1 - e^(-ct) of cases) and takes nothing off the units: the sales were counted while
-- rivals undercut. Lots first in line sold 87% of a quarter of a day's units in a day, where the plan
-- says 73%.
--   wait     keep the auction until it ends;
--   undercut cancel (deposit lost, and the game may charge more) and post one step below the cheaper
--            seller (T.undercut) for the duration the item needs;
--   buyout   buy the cheaper units (shopping list) so yours is first again; sell them at your price;
--   raise    buy every other seller's lot below a higher target (the next seller above yours less
--            a step, at most the price sales reach, M.saleCap), cancel yours and post all at the
--            target: a shelf cleared of cheap lots sells at the price buyers pay;
--   vendor   cancel and sell to a merchant.
-- Not offered: undercut below the item's floor; buyout and raise when the units cost more than
-- the money one deal may use or are more than T.BUYOUT_UNITS. Without measured sales the chances
-- are not known: wait and buyout are not priced, raise is not offered, and the advice is to wait.
T.WAR_ROUNDS = M.WAR_ROUNDS
T.WAR_RATE = M.WAR_RATE
T.BUYOUT_UNITS = 50

local function fights()
    F.db.fights = type(F.db.fights) == "table" and F.db.fights or {}
    return F.db.fights
end

-- Times the player answered an undercut of the item in the last day.
function T.rounds(key, now)
    local list = type(F.db.fights) == "table" and F.db.fights[key]
    if type(list) ~= "table" then
        return 0
    end
    now = now or clock()
    local n = 0
    for _, at in ipairs(list) do
        if U.finite(at) and at <= now and now - at <= 86400 then
            n = n + 1
        end
    end
    return n
end

-- The answer rate of rival sellers per hour (see the comment above) and where it comes from.
function T.answerRate(key, h)
    local own = T.rounds(key) / 24
    local seen = M.undercutRate(h)
    if not seen or (seen.cuts or 0) == 0 then
        -- No undercut measured by scan pairs: the price falls of the hourly price history.
        seen = M.hourlyCuts(h, clock()) or seen
    end
    local scans = seen and seen.perHour or 0
    return math.max(own, scans), seen
end

-- Two scans minutes apart that saw no sale measure nothing: "0 sold in 0 h" still got a 50% Sale chance, and
-- the page advised to pay 31g and ask twelve times that for both.
local function measured(d)
    return (d.sold or 0) > 0 or (d.hours or 0) >= M.PRIOR_HOURS
end

-- Demand at `price` when the player's own scans do not lead: the Est./day every page shows (the site's
-- sales, similar items, the falls of its listings; Deals.rateOf). Nil when nothing at all is known.
function T.estimatedDemand(key, h, price, qty)
    if not (U.finite(price) and price > 0) then
        return nil
    end
    local e = F.Deals.rateOf(key, h, price, clock(), qty)
    if not e.known or not U.finite(e.perDay) or e.perDay < 0 then
        return nil
    end
    local source = e.siteAt and "site" or e.churn and "listings" or (e.sibling or e.peers) and "similar" or "scans"
    if source == "scans" and not measured(e) then
        return nil
    end
    return {
        perDay = e.perDay,
        estimated = source,
        -- Keep the source timestamp with the estimate. The common tail applies the
        -- same freshness weight as Deals, including to a site-only forecast.
        at = e.siteAt or e.at,
        siteAt = e.siteAt,
        hours = e.hours,
        sold = e.sold,
    }
end

function T.fightPlan(a)
    if not a or a.sold or not a.key then
        return nil
    end
    local status, cheapest = T.ownedStatus(a)
    if status ~= "undercut" or not cheapest then
        return nil
    end
    local item = U.parseKey(a.key)
    if not item then
        return nil
    end
    local qty, price = a.qty or 1, a.price or 0
    local check = T.prices[a.key]
    local rows = check and check.rows or {}
    local ahead, buyCost = 0, 0
    local endsFirst, endsLast, untimed -- the time-left bands of the cheaper lots
    local wall -- the cheapest other seller above the player's price
    for _, r in ipairs(rows) do
        if r.unit < price then
            ahead = ahead + (r.qty or 1)
            buyCost = buyCost + r.unit * (r.qty or 1)
            untimed = untimed or r.band == nil
            endsFirst = math.min(endsFirst or 3, r.band or 3)
            endsLast = math.max(endsLast or 0, r.band or 0)
        elseif r.unit > price and (not wall or r.unit < wall) then
            wall = r.unit
        end
    end
    -- The player's own lots of the item that buyers reach before a lot at `at`: worked out for each
    -- price an option posts at (an own lot between the new and the old price is behind the new one).
    local function ownBelow(at)
        local n = 0
        for o in T.eachOwned(a.key) do
            if
                o ~= a
                and not o.sold
                and o.key == a.key
                and (o.price or 0) > 0
                and (o.price < at or (o.price == at and (o.auctionID or 0) < (a.auctionID or 0)))
            then
                n = n + (o.qty or 1)
            end
        end
        return n
    end
    local ownAhead = ownBelow(price)
    local floor = T.floorFor({ key = a.key, kind = item.kind })
    local new = T.answerPrice(cheapest, floor)
    -- A post of `units` at `at` pays the deposit the post itself books (T.depositFor, for the
    -- duration T.post would pick); cancelling gives up the deposit the cancel books (T.cancel).
    local function depositFor(units, at, d)
        return T.depositFor(a.key, units, d or T.durationFor(a.key, units, at)) or 0
    end
    local deposit, depositGuess = T.cancelDeposit(char(), a, qty)
    local okCost, extra = pcall(F.AH.cancelCost, a.auctionID)
    local fee = okCost and U.finite(extra) and extra or 0
    local cancel = deposit + fee -- what cancelling gives up, for the page: the deposit and the fee
    local vendor = (F.AH.vendorPrice(item.id, true) or 0)
    -- An unsold unit comes back: worth posting again (the quote), at least a merchant's price.
    local again = 0
    local okQuote, q = pcall(T.quote, a.key, item.id)
    if okQuote and type(q) == "table" and U.finite(q.value) then
        again = q.value
    end
    local fallback = math.max(vendor, again)
    local h = F.Data.market(F.db, F.Engine.scope()).history[a.key]
    h = type(h) == "table" and h or nil
    local now = clock()
    local siteLeads = F.Deals.siteLeads(a.key, h, price, now)
    -- Demand at a price: the sales Deals goes by, nil when none are known.
    local function demandAt(at)
        local own = not siteLeads and M.demandAt(h, at)
        if own and (own.pairs or 0) > 0 and measured(own) then
            return own
        end
        return T.estimatedDemand(a.key, h, at, qty)
    end
    local d = demandAt(price)
    local known = d ~= nil
    d = d or {}
    -- Buyers of whatever is cheapest: they clear the lots in front of this one.
    local shelf = known and demandAt(cheapest) or d
    if d.estimated == "site" then
        shelf = {
            perDay = M.shelfRate(h, shelf.perDay, now),
            estimated = "site",
            at = shelf.at,
        }
    end
    local trust = F.Deals.trust(a.key, now)
    local function rateOf(demand)
        if demand and U.finite(demand.sold) and U.finite(demand.hours) then
            return (math.max(0, demand.sold) + 0.5) / (math.max(0, demand.hours) + M.PRIOR_HOURS) * 24
        end
        return demand and U.finite(demand.perDay) and math.max(0, demand.perDay) or 0
    end
    local function ageOf(demand)
        local at = demand and (demand.at or demand.siteAt)
        if not at then
            local sample = h and (h.sales or h.flow)
            at = sample and sample.at
        end
        return U.finite(at) and math.max(0, now - at) or 0
    end
    local function lotChances(at, demand, before, t, shelfDemand)
        if demand and not demand.estimated then
            local tail = M.saleChance(h, at, qty, now, trust, { ahead = before }, nil, nil, t, true)
            if tail then
                return tail
            end
        end
        local rate = rateOf(demand)
        local shelfAt = shelfDemand or shelf
        local shelfRate = rateOf(shelfAt)
        if shelfAt and shelfAt.estimated == "site" then
            shelfRate = M.shelfRate(h, shelfRate, now)
        end
        return M.rateTail(rate, shelfRate, before, t, trust, ageOf(demand))
    end
    local c, seen = T.answerRate(a.key, h)
    local left = (a.timeLeft or 0) / 3600
    local plan = {
        auction = a,
        key = a.key,
        new = new,
        cheapest = cheapest,
        ahead = ahead,
        ownAhead = ownAhead,
        floor = floor,
        cancel = cancel,
        cancelDeposit = deposit,
        cancelFee = fee,
        estimatedDeposit = depositGuess,
        endsFirst = not untimed and endsFirst or nil,
        endsLast = not untimed and endsLast or nil,
        fallback = fallback,
        rate = known and d.perDay or nil,
        sold = d.sold,
        hours = d.hours,
        thin = known and d.estimated ~= "site" and (d.estimated or d.sold < 10 or d.hours < 6) and true or nil,
        estimated = d.estimated,
        answers = c * 24,
        answersHourly = seen and seen.hourly or nil,
        cutsSeen = seen and seen.cuts or nil,
        rounds = T.rounds(a.key),
        options = {},
    }
    local function add(o)
        plan.options[#plan.options + 1] = o
        plan[o.id] = o
    end
    -- Money of `units` sold out of `lot` at `at` each: the sale, its deposit back, the rest again.
    local function value(units, lot, at, dep)
        return units * M.net(at, 1) + dep * units / math.max(lot, 1) + (lot - units) * fallback
    end
    -- Wait: behind the cheaper units and own cheaper lots until the auction ends.
    if known then
        local tail = lotChances(price, d, ahead + ownAhead, left)
        local units = M.expectedSold(tail, 0, qty)
        add({
            id = "wait",
            p = tail(qty),
            units = units,
            ev = value(units, qty, price, deposit),
        })
    else
        add({ id = "wait", unknown = true, ev = nil })
    end
    -- Undercut: cancel, then first in line at the new price.
    if floor and new < floor then
        add({ id = "undercut", blocked = "floor" })
    else
        local dNew = T.durationFor(a.key, qty, new)
        local hours = F.Compat.auctionHours(dNew)
        local newDeposit = depositFor(qty, new, dNew)
        if known then
            local newDemand = demandAt(new) or d
            local tail = lotChances(new, newDemand, ownBelow(new), hours, newDemand)
            local units = M.expectedSold(tail, 0, qty)
            add({
                id = "undercut",
                p = tail(qty),
                units = units,
                answered = 1 - math.exp(-c * hours),
                ev = value(units, qty, new, newDeposit) - newDeposit - fee,
                hours = hours,
            })
        else
            add({ id = "undercut", ev = M.net(new, qty) - fee, guess = true, hours = hours })
        end
    end
    -- The least a new post must bring over waiting (setting relistGain), when both are known.
    local gain = M.relistGain(F.db.settings, M.net(price, 1), qty)
    local wait, repost = plan.wait, plan.undercut
    if gain > 0 and wait.ev and repost.ev and not repost.guess and repost.ev - wait.ev < gain then
        repost.blocked, plan.gain = "gain", gain
    end
    -- Buy out the cheaper units: yours is first again, theirs follow for the new listing time.
    local budget = F.Deals.budget()
    if ahead > 0 and ahead <= T.BUYOUT_UNITS and buyCost <= budget then
        if known then
            local tail = lotChances(price, d, ownAhead, left, d)
            local mine = M.expectedSold(tail, 0, qty)
            local duration = T.durationFor(a.key, ahead, price)
            local resell = depositFor(ahead, price, duration)
            local theirs =
                M.expectedSold(lotChances(price, d, ownAhead, F.Compat.auctionHours(duration), d), qty, ahead)
            add({
                id = "buyout",
                cost = buyCost,
                units = ahead,
                p = tail(qty),
                ev = value(mine, qty, price, deposit) + value(theirs, ahead, price, resell) - resell - buyCost,
            })
        else
            add({ id = "buyout", cost = buyCost, units = ahead, unknown = true })
        end
    else
        add({ id = "buyout", blocked = ahead > T.BUYOUT_UNITS and "many" or "money", cost = buyCost, units = ahead })
    end
    -- Raise: clear the shelf below a higher target, then post everything at the target.
    if known then
        local cap = M.saleCap(h)
        local target = wall and U.below(wall) or nil
        if cap then
            target = target and math.min(target, cap) or cap
        end
        if target and target > price then
            local units, cost = 0, 0
            for _, r in ipairs(rows) do
                if r.unit < target then
                    units = units + (r.qty or 1)
                    cost = cost + r.unit * (r.qty or 1)
                end
            end
            if units > T.BUYOUT_UNITS or cost > budget then
                add({
                    id = "raise",
                    blocked = units > T.BUYOUT_UNITS and "many" or "money",
                    cost = cost,
                    units = units,
                    target = target,
                })
            else
                local lot = qty + units
                local duration = T.durationFor(a.key, lot, target)
                local hours = F.Compat.auctionHours(duration)
                local targetDemand = demandAt(target) or { perDay = 0 }
                local tail = lotChances(target, targetDemand, ownBelow(target), hours, targetDemand)
                local all = depositFor(lot, target, duration)
                local sold = M.expectedSold(tail, 0, lot)
                add({
                    id = "raise",
                    cost = cost,
                    units = units,
                    target = target,
                    expect = sold,
                    hours = hours,
                    p = tail(lot),
                    ev = value(sold, lot, target, all) - all - fee - cost,
                })
            end
        end
    end
    -- Vendor: cancel now and sell to a merchant.
    if vendor > 0 then
        add({ id = "vendor", ev = vendor * qty - fee })
    end
    local best
    for _, o in ipairs(plan.options) do
        if o.ev and not o.blocked and (not best or o.ev > best.ev) then
            best = o
        end
    end
    -- Without measured sales waiting is not priced: it stays the advice unless a merchant is.
    if not known and best and best.id ~= "vendor" then
        best = plan.wait
    end
    plan.best = best or plan.wait
    plan.verdict = plan.best.id
    plan.war = M.priceWar(h, now, plan.rounds) ~= nil
    plan.net = plan.best.ev or 0
    return plan
end

-- Plans of every undercut auction: those where acting pays most first. An auction whose buy-out is
-- running is marked (plan.ordering) rather than dropped: it is no longer an undercut to answer, but
-- the row must stay, because the panel of its item carries the order on. The mark
-- goes for good once the order ends: T.fightOrderActive clears the job, or T.fightOrderDone says
-- the buy-out was carried out and the position is no longer that undercut.
local ORDER = { undercut = 1, raise = 2, buyout = 3, vendor = 4, wait = 5 }
function T.fightPlans()
    local out = {}
    local job = T.fightOrderActive()
    for _, a in ipairs(T.owned or {}) do
        local plan = not T.cancelSent(a.auctionID) and T.fightPlan(a)
        if plan then
            plan.ordering = job ~= nil and job.auctionID == a.auctionID
            out[#out + 1] = plan
        end
    end
    table.sort(out, function(x, y)
        if ORDER[x.verdict] ~= ORDER[y.verdict] then
            return ORDER[x.verdict] < ORDER[y.verdict]
        end
        if x.net ~= y.net then
            return x.net > y.net
        end
        return x.auction.auctionID < y.auction.auctionID
    end)
    return out
end

-- T.waiting: the undercut auctions left as they are (Wait, or a buy-out that ended), by auction ID,
-- with the cheapest price they were left at. Another price asks for an answer again.

-- T.fightOrder: the buy-out under way, one at a time, for Buy out and Raise:
-- { key, auctionID, link, cheapest, units, cost (as the plan had them), resell }.
-- It runs until its units are bought, none is left at its price, or the player cancels it.
function T.fightOrderActive()
    local job = T.fightOrder
    if job and not F.Shopping.orderEntry(job.key) then
        -- The order is done (its units bought): Answer next leaves the auction until its prices
        -- change, and a check of the item is sent so the row shows what is left after the buy,
        -- not the lots just bought. The row says "bought", not "wait": the player did not choose
        -- to wait, and every button stays usable on it.
        T.waiting = T.waiting or {}
        T.waiting[job.auctionID] = job.cheapest
        T.waitWhy = T.waitWhy or {}
        T.waitWhy[job.auctionID] = "bought"
        T.fightOrder = nil
        F.Log.trace(
            "fight.done",
            "%s auction %s: order ended, checked again",
            tostring(job.key),
            tostring(job.auctionID)
        )
        T.checkPrice(job.key)
        job = nil
    end
    return job
end

-- Auctions worth answering (Answer next). `plans`: T.fightPlans() when the caller has them already
-- (each plan prices every option: building them twice per page refresh doubled its cost). An auction
-- whose buy-out runs is not counted: its decision is taken, and Answer next carries that order on
-- itself (the job counts as the one answerable thing).
function T.fightCount(plans)
    local job = T.fightOrderActive()
    local n = job and 1 or 0
    for _, plan in ipairs(plans or T.fightPlans()) do
        local waited = T.waiting and T.waiting[plan.auction.auctionID] == plan.cheapest
        if
            plan.verdict ~= "wait"
            and not waited
            and not plan.ordering
            and not (job and job.auctionID == plan.auction.auctionID)
            and plan[plan.verdict]
            and not plan[plan.verdict].blocked
            and not T.noRepost(plan.key)
        then
            n = n + 1
        end
    end
    return n
end

-- The red count at Selling: the undercut auctions whose advice still waits for the player's answer,
-- the same ones Answer next goes through. Advice to wait needs no answer, so it is not counted (the
-- badge counted auctions advised to wait too). Planning walks the sale model for every
-- auction, so the count is kept for T.ANSWER_KEEP seconds; the Undercuts page, which plans anyway,
-- passes its plans and refreshes it.
T.ANSWER_KEEP = 2
function T.unanswered(plans)
    local now = clock()
    local kept = T.answerCount
    if not plans and kept and now - kept.at < T.ANSWER_KEEP and now >= kept.at then
        return kept.n
    end
    local n = T.fightCount(plans)
    T.answerCount = { n = n, at = now }
    return n
end

local OP_STEP = { quote = "asking", quoted = "confirm", awaiting = "buying" }

-- The final price asked for the running order, not paid yet. It holds the way to the auction house for up to a
-- minute, and an answer to another undercut gives it back.
local function unpaidOffer()
    local job, op = T.fightOrder, T.op
    if job and op and op.key == job.key and op.order and (op.state == "quote" or op.state == "quoted") then
        return op
    end
end

-- Whether the button of a way out is shown pressable. Background searches make way at the click, so they do not
-- turn it off (T.wayShown). A buy out only starts with a check, which waits for its turn by itself.
function T.fightShown(id)
    if id == "wait" then
        return true
    end
    local offer = unpaidOffer()
    if not F.AH.isOpen() or F.AH.restricted() or T.postingNow() or T.busy() and not offer then
        return false
    end
    return id == "buyout" or offer ~= nil or T.wayShown()
end

-- What the running order waits for, and the purchase or the deal its figures come from:
--   checking  a search reads the cheaper units;
--   buy       a click buys the next auction, or asks the final price of a commodity;
--   asking    the auction house works out that price;
--   confirm   a click pays it;
--   buying    the purchase waits for its answer;
--   recheck   nothing can be bought by the last check: a click sends another one;
--   busy      something else has the way for a moment.
function T.fightOrderState()
    local job = T.fightOrderActive()
    if not job then
        return nil
    end
    local op = T.op
    if op and op.key == job.key and op.order and OP_STEP[op.state] then
        return OP_STEP[op.state], op
    elseif T.busy() then
        return "busy"
    elseif F.Deals.pending(job.key) then
        return "checking"
    end
    local deal = F.Deals.forPurchase(job.key, "shop")
    if deal and deal.order and T.checked(job.key, "shop") then
        return T.buyShown(deal) and "buy" or "busy", deal
    end
    return "recheck"
end

-- Whether a click on the running order's button does something.
function T.fightOrderClickable()
    local state = T.fightOrderState()
    return state == "buy" or state == "confirm" or state == "recheck" and T.wayShown() or false
end

-- The item's deal worked out from rows read at `at`, without a search.
local function evaluate(key, rows, at)
    F.Deals.verifyCallback(key, rows, true)
    for route in F.Deals.eachRoute(F.Deals.get(key, "all")) do
        route.verified = not route.pendingDeposit and at or nil
    end
end

-- Takes the running order back. The item's deal is worked out again, so none is left that asks for its units.
local function dropOrder(job)
    local deal = F.Deals.forPurchase(job.key, "shop")
    F.Shopping.dropOrder(job.key)
    T.fightOrder, T.answerCount = nil, nil
    if deal and deal.order and type(deal.rows) == "table" then
        evaluate(job.key, deal.rows, deal.verified)
    end
    F.Engine.changed()
end

function T.fightOrderCancel()
    local job = T.fightOrder
    if not job then
        return false
    end
    local op = T.op
    if op and op.key == job.key and op.order then
        if op.state == "awaiting" then
            return false, "busy"
        end
        T.cancel()
    end
    F.Log.trace("fight.cancel", "%s auction %s", tostring(job.key), tostring(job.auctionID))
    dropOrder(job)
    return true
end

-- Reads the order's lots again. An order that finds no unit left at its price ends here: it stayed for
-- the whole visit, and no other item could be bought out.
function T.checkOrder()
    local job = T.fightOrder
    job.limited = nil
    job.checked = job.checked
        or function(live, _, rows)
            if T.fightOrder ~= job or not rows then
                return
            end
            T.rememberPrice(job.key, rows)
            local entry = F.Shopping.orderEntry(job.key)
            local deal = F.Deals.forPurchase(job.key, "shop")
            if not entry or live and deal and deal.order then
                return
            end
            for _, r in ipairs(rows) do
                if r.unit <= entry.max then
                    job.limited = true
                    return
                end
            end
            F.Log.trace("fight.gone", "%s auction %s", tostring(job.key), tostring(job.auctionID))
            dropOrder(job)
            F.Engine.notify("fight_gone")
        end
    F.Deals.verify(job.key, job.checked)
end

function T.fightOrderClick()
    local state = T.fightOrderState()
    if not state then
        return false, "nothing_to_fight"
    elseif state == "confirm" then
        return T.confirmClick()
    elseif state == "buy" then
        return T.buy(T.fightOrder.key, "shop")
    elseif state == "recheck" then
        F.Log.trace("fight.recheck", "%s auction %s", tostring(T.fightOrder.key), tostring(T.fightOrder.auctionID))
        T.checkOrder()
        F.Engine.changed()
        return true
    end
    return false
end

-- The rows of the item's last search and its time, while they are fresh enough to buy by.
local function freshRows(key)
    local check = T.prices[key]
    if check and not (check.scan or check.silent) and clock() - check.at <= F.Deals.FRESH and check.rows[1] then
        return check.rows, check.at
    end
end

local function startFightOrder(plan, id)
    local a, o = plan.auction, plan[id]
    local target = o.target or a.price or 0
    if not F.Shopping.order(plan.key, U.below(target), o.units, U.linkName(a.link), target) then
        return false
    end
    T.fightOrder = {
        key = plan.key,
        auctionID = a.auctionID,
        link = a.link,
        cheapest = plan.cheapest,
        units = o.units,
        cost = o.cost,
        resell = target,
    }
    -- A commodity is bought by the price the auction house confirms, and Confirm shows it: lots read a moment ago
    -- are enough to ask for it at once. Buying an auction spends the money, so an item is always checked first.
    local item = U.parseKey(plan.key)
    local rows, at = freshRows(plan.key)
    if item.kind == "commodity" and rows then
        evaluate(plan.key, rows, at)
        local deal = F.Deals.forPurchase(plan.key, "shop")
        if deal and deal.order and T.canBuy(deal) then
            if T.readyToBuy(deal) then
                T.buy(plan.key, "shop")
            end
            F.Engine.changed()
            return true
        end
    end
    T.checkOrder()
    F.Engine.changed()
    return true
end

-- One order runs at a time. The player's newer choice takes the place of an order that is not being paid for: it
-- kept Buy out and Raise of every other item off until it was found again, pages away, and finished.
local function switchOrder(plan, id, other)
    if other then
        dropOrder(T.fightOrder)
    end
    return startFightOrder(plan, id), other and "fight_switched" or nil
end

local function remember(key)
    local list = fights()[key]
    list = type(list) == "table" and list or {}
    local now = clock()
    for i = #list, 1, -1 do
        if now - list[i] > 86400 then
            table.remove(list, i)
        end
    end
    list[#list + 1] = now
    fights()[key] = list
end

-- Carries out an option of a plan. undercut: cancels (the item comes back by mail and is posted
-- again from My items, one step below the cheaper seller). vendor: cancels and marks the item for
-- the merchant's Sell all. buyout: starts the order for the cheaper units (T.fightOrder), up to one
-- step below your price. raise: cancels the auction and starts the order for every lot below the target.
-- wait: nothing changes; the auction is left out of Answer next until the prices change.
function T.fight(plan, id)
    id = id or plan.verdict
    local o = plan[id]
    if not o or o.blocked then
        return false
    end
    F.Log.trace("fight.click", "%s auction %s: %s", tostring(plan.key), tostring(plan.auction.auctionID), id)
    if id == "wait" then
        T.waiting = T.waiting or {}
        T.waiting[plan.auction.auctionID] = plan.cheapest
        T.waitWhy = T.waitWhy or {}
        T.waitWhy[plan.auction.auctionID] = nil
        F.Engine.changed()
        return true
    end
    local job = T.fightOrderActive()
    local other = job and job.key ~= plan.key
    if other and unpaidOffer() then
        T.cancel()
    end
    if id == "buyout" then
        if job and not other then
            return T.fightOrderClick()
        end
        if T.busy() then
            return false, "buy_busy"
        end
        return switchOrder(plan, id, other)
    end
    if id == "raise" then
        -- The order is checked before the cancel: a refused order (a target with no price below it,
        -- no units left) after the cancel lost the auction and its deposit and bought nothing.
        local item = U.parseKey(plan.key)
        local max = U.finite(o.target) and U.below(o.target)
        if job and not other or not (item and U.finite(max) and max > 0 and U.finite(o.units) and o.units >= 1) then
            return false, job and "busy" or "nothing_to_fight"
        end
        local sent, why = T.cancelClick(plan.auction)
        if not sent then
            return false, why or "post_busy"
        end
        remember(plan.key)
        return switchOrder(plan, id, other)
    end
    local sent, why = T.cancelClick(plan.auction)
    if not sent then
        return false, why
    end
    remember(plan.key)
    if id == "vendor" then
        F.db.toVendor = type(F.db.toVendor) == "table" and F.db.toVendor or {}
        F.db.toVendor[plan.key] = clock()
        local reposts = char().reposts
        if type(reposts) == "table" then
            reposts[plan.key] = nil -- it goes to a merchant, not back on sale
        end
    end
    return true
end

-- One click: the next actionable auction plan is answered, including buyout, raise and vendor.
function T.fightNext()
    if T.fightOrderActive() then
        return T.fightOrderClick()
    end
    local plans = U.inOrder(T.fightPlans(), shownOrder("undercuts"), function(plan)
        return plan.auction.auctionID
    end)
    for _, plan in ipairs(plans) do
        local waited = T.waiting and T.waiting[plan.auction.auctionID] == plan.cheapest
        if
            plan.verdict ~= "wait"
            and not waited
            and not plan.ordering -- its buy-out already runs: not another undercut to answer
            and plan[plan.verdict]
            and not plan[plan.verdict].blocked
            and not T.noRepost(plan.key)
        then
            local ok, why = T.fight(plan)
            if not ok then
                return false, why or "post_busy"
            end
            return true, why or plan.verdict ~= "buyout" and "cancelled" or nil
        end
    end
    return false, "nothing_to_fight"
end

-- After a full scan: a line in the chat when auctions of the player are worth answering.
function T.afterScan()
    T.noticeUndercuts()
    local n = T.fightCount()
    if n > 0 and n ~= T.toldFights then
        local L = F.Locale.text
        F.Log.add(
            "trade",
            string.format(L("%d of your auctions were undercut and are worth answering: Selling, Undercuts."), n)
        )
    end
    T.toldFights = n
end
