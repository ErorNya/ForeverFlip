-- What All shows: the deals and leads of every strategy with the bids and trips of their own pages,
-- each once, after the switches and limits of Settings, Buying. The page says what it has chosen
-- through a `view` (UI.common.allView): `selected`, the deal chosen on a page of Deals; `chosen`, the
-- same on All; `direction` and `offers`, the trip Between houses plans.
local F = ForeverFlip
local U = F.Util
local A = { round = 0 }
F.DealAll = A

-- Counts the redraws: what is the same for every deal of one is worked out once in it.
function A.nextRound()
    A.round = A.round + 1
end

-- The switch of each strategy in All (Settings, Buying), by the name its rows carry.
local allSwitch = {}
for _, strategy in ipairs(F.Rules.STRATEGIES) do
    allSwitch[strategy[3]] = strategy[1]
end

-- Whether All shows a strategy at all.
function A.shows(route)
    return F.db.settings[allSwitch[route]] ~= false
end

function A.anyShown()
    for route in pairs(allSwitch) do
        if A.shows(route) then
            return true
        end
    end
    return false
end

function A.readyOnly()
    return F.db.settings.allReadyOnly == true
end

-- The selected deal while its price is being checked, its quote waits for Confirm or its purchase
-- is on the way: a check clears the figures All filters by, and dropping the row would cancel it.
local function inUse(d, view)
    local op = F.Trade.op
    return view.chosen == d.key
        and not d.review
        and (op and op.key == d.key or F.Trade.quoteFor(d, op) or F.Deals.pending(d.key))
end

-- The limit is worked out once a redraw, not for every deal of it.
local costLimit = {}
local function costCap()
    local s, c = F.db.settings, costLimit
    local round, version = A.round, F.Engine.version
    if c.round ~= round or c.version ~= version or c.settings ~= s or c.value ~= s.allMaxGold then
        c.round, c.version, c.settings, c.value = round, version, s, s.allMaxGold
        c.cap = F.Market.goldLimit(s, "allMaxGold", F.Engine.wallet())
    end
    return c.cap
end

-- Hide resales with limited data: fewer than two pairs of scans compared at this price.
local function thinData(key, exit, now)
    if not F.db.settings.allHideWeak then
        return false
    end
    local h = F.Data.market(F.db, F.Engine.scope()).history[key]
    local sale = h and F.Market.saleability(h, exit, now)
    return not sale or not sale.known or (sale.pairs or 0) < 2
end

-- The bids, as rows that open their page (see INFO in UIDeals.lua).
local function bidInfo(out)
    local seen = {}
    for _, c in ipairs(F.Bids.current()) do
        -- One auction can be won once, though several scanned lots may point to it.
        if not seen[c.key] then
            seen[c.key] = true
            local row = F.Bids.figures(c)
            out[#out + 1] = {
                info = "bids",
                key = "info:bids:" .. c.key,
                itemKey = c.key,
                id = c.id,
                qty = row.qty,
                cost = row.cost,
                exit = row.exit,
                profit = row.profit,
                resale = row.route == "auction",
                route = row.route,
                sureOf = function(now)
                    return F.Bids.sure(c, now, row)
                end,
                rateOf = row.route == "auction" and function(now, history)
                    return F.Deals.rateOf(c.key, history[c.key], row.exit, now, row.qty)
                end or nil,
                target = c.key,
            }
        end
    end
end

-- The house the goods of Between houses are carried to: Est./day and Sure are its own, as that page shows them.
local function tripHouse(view)
    local trip = F.Transfer.trip()
    return trip and trip.to or select(2, F.Transfer.houses(view.direction))
end

-- Whether a trip's goods are as likely to sell there as Minimum Sure asks.
local function tripSells(to, key, price, now)
    local minimum = tonumber(F.db.settings.allMinSure) or 0
    if minimum <= 0 then
        return true
    end
    local _, sure = F.Deals.houseSales(to, key, price, now)
    return U.finite(sure) and sure >= minimum
end

-- The lots of the trip Between houses offers or has under way, the ones its tab counts. A lot found
-- at the auction house for a trip under way has the figures of its listings.
local function transferInfo(out, view)
    local found = {}
    for _, d in ipairs(F.Deals.list) do
        for route in F.Deals.eachRoute(d) do
            if route.transfer then
                found[d.key] = route
                break
            end
        end
    end
    local to = tripHouse(view)
    local function add(key, e, name)
        local item, sell = U.parseKey(key), e.sell or e.exit
        local rate = e.perDay
        out[#out + 1] = {
            info = "transfer",
            key = "info:transfer:" .. key,
            itemKey = key,
            id = item and item.id,
            link = e.link,
            name = name,
            qty = e.qty,
            cost = e.cost,
            exit = sell,
            profit = e.profit,
            to = to,
            sureOf = function(now)
                local _, sure, site = F.Deals.houseSales(to, key, sell, now)
                return sure, site
            end,
            rateOf = function(now)
                local perDay, _, site = F.Deals.houseSales(to, key, sell, now)
                perDay = perDay or rate
                return { known = perDay ~= nil, perDay = perDay, siteAt = site and now or nil }
            end,
            target = key,
        }
    end
    for _, line in ipairs(view.offers and view.offers() or {}) do
        if not line.bought or line.bought < line.qty then
            add(line.key, found[line.key] or line, line.name)
            found[line.key] = nil
        end
    end
    for key, route in pairs(found) do
        add(key, route)
    end
end

-- The rows as their pages have them, before the filters of All.
local infoKept = {}
local function infoSource(now, view)
    local version, scope = F.Engine.version, F.Engine.scope()
    local direction = view.direction
    local kept = infoKept
    if kept.version ~= version or kept.direction ~= direction or kept.scope ~= scope or kept.at ~= math.floor(now) then
        kept = { version = version, scope = scope, direction = direction }
        kept.at, kept.rows = math.floor(now), {}
        bidInfo(kept.rows)
        transferInfo(kept.rows, view)
        infoKept = kept
    end
    return kept.rows
end

-- The same filters as a deal's: the strategy's switch, the profile's limits, the cost, and for what
-- is sold at the auction house the data behind it and its Sure. None of them is ready to buy here.
-- Second value: the filter that hides the row (HIDDEN in UIDeals.lua), nil for a strategy switched off.
local asResale = { mode = "flip" }
local function infoAllowed(row, now)
    if not A.shows(row.info) then
        return false
    elseif A.readyOnly() then
        return false, "ready"
    end
    if row.info == "bids" then
        asResale.profit, asResale.cost = row.profit, row.cost
        if not F.Deals.profileAllows(asResale) then
            return false, "limits"
        end
    end
    local cap = costCap()
    if cap and row.cost and row.cost > cap then
        return false, "cost"
    end
    if row.info == "transfer" then
        local sells = tripSells(row.to, row.target, row.exit, now)
        return sells, not sells and "sure" or nil
    elseif not row.resale then
        return true
    end
    if thinData(row.itemKey, row.exit, now) then
        return false, "weak"
    end
    local minimum = tonumber(F.db.settings.allMinSure) or 0
    if minimum <= 0 then
        return true
    end
    local sure = row.sureOf(now)
    if U.finite(sure) and sure >= minimum then
        return true
    end
    return false, "sure"
end

local function countHidden(hidden, why)
    if hidden and why then
        hidden[why] = (hidden[why] or 0) + 1
    end
end

-- The rows All adds to the deals, filtered; `out` gets them at its end and `hidden` the count of
-- what each filter leaves out. Second value: how many there were before the filters.
function A.info(view, now, out, hidden)
    out = out or {}
    now = now or F.Engine.clock()
    local rows = infoSource(now, view)
    for _, row in ipairs(rows) do
        local shown, why = infoAllowed(row, now)
        if shown then
            out[#out + 1] = row
        else
            countHidden(hidden, why)
        end
    end
    return out, #rows
end

-- What the settings ask of every row of All, read once for a walk of the whole list: with 4,500 deals
-- reading them again for each one was the largest part of a redraw.
function A.rules(view)
    local shows = {}
    for route in pairs(allSwitch) do
        shows[route] = A.shows(route)
    end
    local s, cap = F.db.settings, costCap()
    local limits, readyOnly = F.Deals.limitsNow(), A.readyOnly()
    local sale = s.allHideWeak or (tonumber(s.allMinSure) or 0) > 0
    return {
        view = view,
        shows = shows,
        limits = limits,
        readyOnly = readyOnly,
        cap = cap,
        sale = sale,
        -- Only the strategy switches decide, so a deal's own route is enough to tell.
        open = not (limits or readyOnly or cap or sale),
    }
end

local function buyReady(d, view)
    if F.Trade.buyShown(d) then
        return true
    end
    -- The chosen row stays while its check is fresh: gear is bought from the last search only, and the
    -- sniper's next one took the row away from the player. Pointing at Buy asks its price again.
    return inUse(d, view) or view.selected == d.key and F.Trade.canBuy(d)
end

-- Whether a resale has the sales and the Sure All asks for, kept for each deal. Every redraw of any page
-- asks for every deal, for the count in the side menu. The answers run out after VERDICT_KEEP seconds (up
-- to half less, by the price), at a new scan, with the site's new prices and with another record of the
-- item. Asked again inside the redraw, 3,000 deals took 80 ms outside the game and more in it. So the
-- redraw keeps the old answer, and A.step asks again in the frames after it. A deal checked again,
-- stock bought or sold and the two settings do ask at once.
local VERDICT_KEEP = 10
local verdicts = setmetatable({}, { __mode = "k" })
local verdictRecord = setmetatable({}, { __mode = "kv" })
local basis = {}
local function verdictBasis()
    -- Read once a redraw: the same for every deal of it.
    local round, version = A.round, F.Engine.version
    local s, last = F.db.settings, F.Scan.last
    if basis.round ~= round or basis.version ~= version or basis.settings ~= s then
        local market = F.Data.market(F.db, F.Engine.scope())
        local char = F.Engine.char()
        basis.round, basis.version = round, version
        basis.settings, basis.history, basis.char = s, market.history, char
        basis.owner = tostring(F.Engine.scope()) .. "|" .. tostring(char)
        basis.prices = table.concat({
            tostring(market.siteAt),
            tostring(market.siteRevision),
            tostring(market.siteSalesRevision),
        }, "|")
    end
    basis.scan = last and last.at
    if basis.used ~= basis.owner or basis.minimum ~= s.allMinSure or basis.weak ~= s.allHideWeak then
        basis.used, basis.minimum, basis.weak = basis.owner, s.allMinSure, s.allHideWeak
        verdicts = setmetatable({}, { __mode = "k" })
        A.due = nil
    end
    return basis
end

local function askVerdict(d, now, score)
    local from = verdictBasis()
    local shown, why = true, nil
    if thinData(d.key, d.exit, now) then
        shown, why = false, "weak"
    else
        local minimum = tonumber(F.db.settings.allMinSure) or 0
        if minimum > 0 then
            local sure = (score or F.Deals.dealSure)(d, now)
            if not (U.finite(sure) and sure >= minimum) then
                shown, why = false, "sure"
            end
        end
    end
    local p, stats = from.char.positions[d.key], from.char.stats[d.key]
    local v = verdicts[d] or {}
    v.at, v.till = now, now + VERDICT_KEEP * (1 - (U.finite(d.exit) and d.exit or 0) % 97 / 194)
    v.prices, v.scan, v.waits = from.prices, from.scan, nil
    v.exit, v.qty, v.verified, v.checked = d.exit, d.qty, d.verified, d.checkedAt
    v.held, v.since, v.sold = p and p.qty, p and p.since, stats and stats.lastSale
    v.shown, v.why = shown, why
    verdicts[d], verdictRecord[d] = v, rawget(from.history, d.key)
    return shown, why
end

local function saleVerdict(d, now, score)
    local from = verdictBasis()
    local p, stats = from.char.positions[d.key], from.char.stats[d.key]
    local v = verdicts[d]
    if
        not v
        or v.exit ~= d.exit
        or v.qty ~= d.qty
        or v.verified ~= d.verified
        or v.checked ~= d.checkedAt
        or v.held ~= (p and p.qty)
        or v.since ~= (p and p.since)
        or v.sold ~= (stats and stats.lastSale)
    then
        return askVerdict(d, now, score)
    end
    if
        not v.waits
        and (
            now < v.at
            or now >= v.till
            or v.prices ~= from.prices
            or v.scan ~= from.scan
            or verdictRecord[d] ~= rawget(from.history, d.key)
        )
    then
        local job = A.due or { next = 1 }
        job[#job + 1], v.waits = d, true
        A.due = job
    end
    return v.shown, v.why
end

-- Asks again for the deals whose answer ran out, a slice a frame. The page is drawn again only when All
-- shows other deals than before.
function A.step()
    local job, now = A.due, F.Engine.clock()
    local done = F.Share.budget(1, 16, 4)
    verdictBasis()
    while A.due == job and job.next <= #job do
        local d = job[job.next]
        job.next = job.next + 1
        local v = verdicts[d]
        if v and v.waits then
            local shown, why = v.shown, v.why
            askVerdict(d, now)
            job.changed = job.changed or v.shown ~= shown or v.why ~= why
        end
        if done() then
            break
        end
    end
    if A.due == job and job.next > #job then
        A.due = nil
        if job.changed then
            F.Engine.changed()
        end
    end
end

-- Whether All shows this route, and else the filter that hides it (HIDDEN in UIDeals.lua). A market reset is a
-- resale too: it has a Sure, and Minimum Sure is about every row that has to sell.
local function matchesRoute(d, now, score, held, rules)
    if rules.shows[F.Deals.routeOf(d)] == false then
        return false
    elseif rules.limits and not F.Deals.profileAllows(d, rules.limits) then
        return false, "limits"
    end
    if rules.readyOnly and not buyReady(d, rules.view) then
        return false, "ready"
    end
    if held and inUse(d, rules.view) then
        return true
    end
    local cap, cost = rules.cap, d.offer and d.offer.cost or d.cost
    if cap and cost and cost > cap then
        return false, "cost"
    end
    if d.mode ~= "flip" or not rules.sale then
        return true
    end
    return saleVerdict(d, now, score)
end

-- The deal All shows for `d`: its first route that passes every filter. A lot bought for a trip is
-- one row of Between houses, so it is nil here while that strategy is on. Second value without a
-- route: the filter that hides the lot. Third: it is such a trip. `ignoreSelection`: as if the deal
-- were not the chosen one.
function A.route(rules, d, now, score, ignoreSelection)
    if rules.open and not d.transfer and rules.shows[F.Deals.routeOf(d)] ~= false then
        return d
    end
    local hiddenBy
    for route in F.Deals.eachRoute(d) do
        if route.transfer then
            local cap = rules.cap
            if
                rules.shows.transfer ~= false
                and not rules.readyOnly
                and not (cap and route.cost and route.cost > cap)
                and tripSells(tripHouse(rules.view), d.key, route.exit, now)
            then
                return nil, nil, true
            end
        else
            local shown, why = matchesRoute(route, now, score, not ignoreSelection, rules)
            if shown then
                return route
            end
            hiddenBy = hiddenBy or why
        end
    end
    return nil, hiddenBy
end

-- A.route for a walk that asks about many deals (Deals.appendReviews), with the settings read once.
local function routeByRules(rules)
    return function(d, now)
        return A.route(rules, d, now)
    end
end

-- The rows of a page of Deals. For All `counts` gets what stands among them: reviews, checked, ready,
-- the rows of other pages (info) and what each filter hides (hidden). `actionable`: deals only.
function A.list(view, filter, score, actionable, counts)
    local list = F.Deals.visible(filter)
    local offers = #list
    local rules = A.rules(view)
    if not actionable then
        F.Deals.appendReviews(filter, list, A.shows, counts, routeByRules(rules))
    end
    if filter ~= "all" then
        return list
    end
    local now, kept, reviews, checked, ready = F.Engine.clock(), 0, 0, 0, 0
    local hidden = counts and {}
    -- Items whose hidden deal gave its row to another strategy's review: they are on the list.
    local replaced = counts and counts.replaced
    for i, d in ipairs(list) do
        local route, why = A.route(rules, d, now, score)
        if not route then
            if not (replaced and replaced[d.key]) then
                countHidden(hidden, why)
            end
        else
            kept = kept + 1
            list[kept] = route
            if i > offers then
                reviews = reviews + 1
                checked = checked + ((d.checkedAt or d.verified) and 1 or 0)
            elseif route.verified then
                checked = checked + 1
                ready = ready + (F.Deals.readyNow(route, now) and 1 or 0)
            end
        end
    end
    if counts then
        counts.reviews, counts.checked, counts.ready, counts.hidden = reviews, checked, ready, hidden
    end
    for i = #list, kept + 1, -1 do
        list[i] = nil
    end
    if not actionable then
        A.info(view, now, list, hidden)
    end
    if counts then
        counts.info = #list - kept
    end
    return list
end

-- One count for a page, the same rows its table lists. Returns the count, the review leads among it and,
-- for "all", the checked deals among it, those whose check is still fresh enough to buy on, and the rows
-- of other pages (bids and trips), checked there.
function A.count(view, filter, score, firstOnly, counts)
    local now, count, checked, ready = F.Engine.clock(), 0, 0, 0
    local rules = A.rules(view)
    for _, d in ipairs(F.Deals.list) do
        local route
        if filter == "all" then
            route = A.route(rules, d, now, score)
        else
            route = F.Deals.route(d, filter)
        end
        if route and (filter == "all" or F.Deals.profileAllows(route, rules.limits)) then
            if firstOnly then
                return 1
            end
            count = count + 1
            if route.verified then
                checked = checked + 1
                ready = ready + (F.Deals.readyNow(route, now) and 1 or 0)
            end
        end
    end
    if firstOnly then
        return 0, 0
    end
    local reviews, info = 0, 0
    if filter == "all" then
        local leads = counts and counts.leads
        if not leads then
            leads = {}
            F.Deals.appendReviews("all", leads, A.shows, counts, routeByRules(rules))
        end
        for _, d in ipairs(leads) do
            if A.route(rules, d, now, score) then
                reviews = reviews + 1
                checked = checked + ((d.checkedAt or d.verified) and 1 or 0)
            end
        end
        info = #A.info(view, now)
        count = count + info
    else
        reviews = counts and counts[filter] or F.Deals.appendReviews(filter)
    end
    return count + reviews, reviews, checked, ready, info
end

-- Count the strategy badges in one pass. A lot can have several routes,
-- but each badge counts it once, using the same route as the table.
local seenScratch = {}
function A.countRoutes(skip)
    -- seen is cleared and kept (see Deals.lua, listedScratch); totals goes back to the caller.
    local totals, seen = {}, seenScratch
    for k in pairs(seen) do
        seen[k] = nil
    end
    local D = F.Deals
    local limits = D.limitsNow()
    for i, d in ipairs(D.list) do
        for route in D.eachRoute(d) do
            local mode = D.routeOf(route)
            if mode and mode ~= skip and seen[mode] ~= i and (route == d or D.route(d, mode) == route) then
                seen[mode] = i
                if not limits or D.profileAllows(route, limits) then
                    totals[mode] = (totals[mode] or 0) + 1
                end
            end
        end
    end
    return totals
end
